class_name FamilyEconomyManager
extends RefCounted
## 家族领地税收与王国贡金分配的每日经济结算入口。
##
## 唯一规则：
## - 家族税收先汇总全部有效封地，再平均分配给该家族的有效经济成员；
## - 贡金支付方按有效经济成员平均分摊，接收方按有效经济成员平均发放；
## - 玩家若属于该家族/王国，与 AI 贵族使用同一成员查询和平均规则；
## - 玩家金币始终写入 PlayerProfile.gold，NPC 写入 PartyData.gold；
## - 无有效成员时进入家族/王国财政兜底，不丢失金币、不除以 0。
##
## 政治归属每次结算都从贵族→家族→王国实时解析，因此改换家族/王国或
## 新建家族/王国后自动加入新经济体系，不会同时从旧家族/王国领取。
## 分配策略通过 policy id 预留；本次只实现 AVERAGE。

var _house_manager: HouseManager = null
var _party_manager: PartyManager = null
var _unit_manager: UnitManager = null
var _kingdom_manager: KingdomManager = null
var _noble_manager: NobleManager = null
var _player_profile: PlayerProfile = null
var _config: DiplomacyConfig = null
var _player_party_id: String = ""

## 家族金库记录上限：超过后丢弃最早记录，避免存档无限增长。
const MAX_TREASURY_RECORDS: int = 500

## 上一次完成税收结算的游戏日；-1 表示尚未初始化。
var last_settled_day: int = -1
## 只读统计：最近一次税收结算实际发放总额，供测试/调试使用。
var last_tax_distributed: float = 0.0


func setup(
	house_manager: HouseManager,
	party_manager: PartyManager,
	unit_manager: UnitManager,
	kingdom_manager: KingdomManager,
	noble_manager: NobleManager,
	player_profile: PlayerProfile
) -> void:
	_house_manager = house_manager
	_party_manager = party_manager
	_unit_manager = unit_manager
	_kingdom_manager = kingdom_manager
	_noble_manager = noble_manager
	_player_profile = player_profile


func set_config(config: DiplomacyConfig) -> void:
	_config = config


func set_player_party_id(party_id: String) -> void:
	_player_party_id = party_id


func initialize_last_day(day: int) -> void:
	last_settled_day = day


## 每日税收结算；同一天重复调用不会重复发放。
func settle_day(day: int) -> void:
	if day <= last_settled_day:
		return
	last_tax_distributed = 0.0
	for house: HouseData in _house_manager.get_all_houses():
		_settle_house_tax(house, day)
	last_settled_day = day


## 单一家族税收结算：
## - 先汇总该家族全部有效封地的实际税收；
## - 有符合条件 NPC 贵族时，按经济成员（NPC + 同家族玩家）平均分配；
## - 没有任何有效 NPC 贵族时，全部进入家族金库，绝不只发给玩家；
## - 分配失败产生的余额同样进入金库。每个家族每日只结算一次。
func _settle_house_tax(house: HouseData, day: int) -> void:
	if house == null or day <= house.last_tax_settled_day:
		return
	house.last_tax_settled_day = day
	var total_tax: float = 0.0
	for settlement: SettlementData in _house_manager.get_house_settlements(
		house.house_id
	):
		if settlement == null or settlement.is_destroyed():
			continue
		total_tax += maxf(0.0, settlement.tax_income_per_day)
	total_tax = GoldUtils.normalize(total_tax)
	if total_tax <= 0.0:
		return

	var npc_lords: Array[NobleData] = get_valid_ai_lords_of_house(house.house_id)
	var distributed: float = 0.0
	if npc_lords.is_empty():
		add_house_treasury(
			house.house_id,
			total_tax,
			"封地税收（无可用 NPC 贵族）",
			"tax",
			day
		)
	else:
		var lords: Array[NobleData] = get_valid_economic_lords_of_house(
			house.house_id
		)
		distributed = _distribute_float_amount_to_lords(lords, total_tax)
		var remainder: float = GoldUtils.normalize(total_tax - distributed)
		if remainder > 0.0:
			add_house_treasury(
				house.house_id,
				remainder,
				"封地税收余额（成员发放失败）",
				"tax",
				day
			)
	last_tax_distributed = GoldUtils.normalize(
		last_tax_distributed + distributed
	)


## 家族税收平均分配。返回实际写入成员个人金币的总额。
func distribute_to_house_lords(house_id: String, total: float) -> float:
	if total <= 0.0:
		return 0.0
	var lords: Array[NobleData] = get_valid_economic_lords_of_house(house_id)
	return _distribute_float_amount_to_lords(lords, total)


# ---------------------------------------------------------------------------
# 家族金库（公共资金）
# ---------------------------------------------------------------------------


func get_house_treasury(house_id: String) -> float:
	var house := _house_manager.get_house(house_id) if _house_manager != null else null
	return house.treasury_gold if house != null else 0.0


func get_house_treasury_records(house_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var house := _house_manager.get_house(house_id) if _house_manager != null else null
	if house == null:
		return result
	for record: Dictionary in house.treasury_records:
		result.append(record.duplicate(true))
	return result


## 金库收入：写入余额并记录来源。金额必须为正，写入前统一到两位小数。
func add_house_treasury(
	house_id: String,
	amount: float,
	reason: String,
	record_type: String = "income",
	day: int = -1
) -> bool:
	var house := _house_manager.get_house(house_id) if _house_manager != null else null
	if house == null:
		return false
	var normalized: float = GoldUtils.normalize(amount)
	if normalized <= 0.0:
		return false
	house.treasury_gold = GoldUtils.normalize(house.treasury_gold + normalized)
	_append_treasury_record(house, record_type, normalized, reason, day)
	return true


## 金库支出：统一余额检查，失败不扣除任何金额；成功才记录用途。
func spend_house_treasury(
	house_id: String,
	amount: float,
	purpose: String,
	day: int = -1
) -> bool:
	var house := _house_manager.get_house(house_id) if _house_manager != null else null
	if house == null:
		return false
	var normalized: float = GoldUtils.normalize(amount)
	if normalized <= 0.0:
		return false
	if not GoldUtils.can_afford(house.treasury_gold, normalized):
		return false
	house.treasury_gold = GoldUtils.normalize(house.treasury_gold - normalized)
	_append_treasury_record(house, "expense", normalized, purpose, day)
	return true


func _append_treasury_record(
	house: HouseData,
	record_type: String,
	amount: float,
	reason: String,
	day: int
) -> void:
	var parts: Dictionary = TimeManager.get_date_parts()
	var settled_day: int = int(parts.get("total_days", 0)) if day < 0 else day
	house.treasury_records.append({
		"house_id": house.house_id,
		"type": record_type,
		"amount": GoldUtils.normalize(amount),
		"reason": reason,
		"day": settled_day,
		"date_text": TimeManager.get_date_text(),
		"world_seconds": TimeManager.world_elapsed_seconds,
	})
	while house.treasury_records.size() > MAX_TREASURY_RECORDS:
		house.treasury_records.remove_at(0)


## 王国贡金收入平均分配；无有效成员时进入王国财政兜底。
## 返回实际分配的总额（等于 total）。
func distribute_to_kingdom_lords(kingdom_id: String, total: int) -> int:
	if total <= 0:
		return 0
	var lords: Array[NobleData] = get_valid_economic_lords_of_kingdom(kingdom_id)
	if lords.is_empty():
		var empty_kingdom := _kingdom_manager.get_kingdom(kingdom_id)
		if empty_kingdom != null:
			empty_kingdom.treasury_gold = GoldUtils.normalize(
				empty_kingdom.treasury_gold + float(total)
			)
		return total
	var distributed: int = _distribute_amount_to_lords(lords, total)
	var kingdom := _kingdom_manager.get_kingdom(kingdom_id)
	if distributed < total and kingdom != null:
		kingdom.treasury_gold = GoldUtils.normalize(
			kingdom.treasury_gold + float(total - distributed)
		)
	return total


## 贡金支付：从有效成员个人金币平均扣除；不足部分记为未缴。
## 返回 { paid, shortfall }，paid + shortfall 恒等于请求金额。
func collect_tribute_from_kingdom(kingdom_id: String, total: int) -> Dictionary:
	var result := {"paid": 0, "shortfall": 0}
	if total <= 0:
		return result
	var lords: Array[NobleData] = get_valid_economic_lords_of_kingdom(kingdom_id)
	if lords.is_empty():
		var kingdom := _kingdom_manager.get_kingdom(kingdom_id)
		var paid: int = 0
		if kingdom != null:
			paid = int(floor(minf(kingdom.treasury_gold, float(total))))
			kingdom.treasury_gold = GoldUtils.normalize(
				kingdom.treasury_gold - float(paid)
			)
		result["paid"] = paid
		result["shortfall"] = total - paid
		return result

	var shares: Array[int] = _split_evenly(total, lords.size())
	var paid_total: int = 0
	for index: int in range(lords.size()):
		var share: int = shares[index]
		if share <= 0:
			continue
		paid_total += _take_gold_from_lord(lords[index], share)
	result["paid"] = paid_total
	result["shortfall"] = total - paid_total
	return result


## 家族公共支出（例如城堡驻军工资）：由家族有效经济成员平均分摊。
## 返回 { paid, shortfall }；某成员金币不足时最多扣到 0，短缺如实返回。
## 没有有效成员时进入家族财政兜底，家族不足再由所属王国财政补足。
func collect_house_expense(house_id: String, total: int) -> Dictionary:
	var result := {"paid": 0, "shortfall": 0}
	if total <= 0:
		return result
	if house_id.is_empty():
		result["shortfall"] = total
		return result

	var lords: Array[NobleData] = get_valid_economic_lords_of_house(house_id)
	if lords.is_empty():
		return _collect_house_expense_from_treasury(house_id, total)

	var shares: Array[int] = _split_evenly(total, lords.size())
	var paid_total: int = 0
	for index: int in range(lords.size()):
		var share: int = shares[index]
		if share <= 0:
			continue
		paid_total += _take_gold_from_lord(lords[index], share)
	var remaining: int = total - paid_total
	if remaining > 0:
		# 成员金币不足时再由家族金库、所属王国金库补足，仍不足才记为短缺。
		var fallback: Dictionary = _collect_house_expense_from_treasury(
			house_id, remaining
		)
		paid_total += int(fallback.get("paid", 0))
		remaining = int(fallback.get("shortfall", remaining))
	result["paid"] = paid_total
	result["shortfall"] = remaining
	return result


## 无有效经济成员时的兜底：先扣家族金库，再扣所属王国金库。
func _collect_house_expense_from_treasury(
	house_id: String, total: int
) -> Dictionary:
	var result := {"paid": 0, "shortfall": total}
	var remaining: int = total
	var house := _house_manager.get_house(house_id) if _house_manager != null else null
	if house != null:
		var house_paid: int = int(floor(minf(
			maxf(0.0, house.treasury_gold), float(remaining)
		)))
		if house_paid > 0:
			house.treasury_gold = GoldUtils.normalize(
				house.treasury_gold - float(house_paid)
			)
			remaining -= house_paid
			result["paid"] = int(result["paid"]) + house_paid
	if remaining > 0 and house != null and not house.kingdom_id.is_empty() \
			and _kingdom_manager != null:
		var kingdom := _kingdom_manager.get_kingdom(house.kingdom_id)
		if kingdom != null:
			var kingdom_paid: int = int(floor(minf(
				maxf(0.0, kingdom.treasury_gold), float(remaining)
			)))
			if kingdom_paid > 0:
				kingdom.treasury_gold = GoldUtils.normalize(
					kingdom.treasury_gold - float(kingdom_paid)
				)
				remaining -= kingdom_paid
				result["paid"] = int(result["paid"]) + kingdom_paid
	result["shortfall"] = remaining
	return result


## 有效 AI 领主：存活、非玩家、拥有可用的个人部队。
## 玩家角色部队、空部队、已被俘虏/出售的领袖排除在分摊之外。
func get_valid_ai_lords_of_house(house_id: String) -> Array[NobleData]:
	var result: Array[NobleData] = []
	for noble: NobleData in _house_manager.get_house_nobles(house_id, false):
		if _is_valid_ai_lord(noble):
			result.append(noble)
	return result


func get_valid_ai_lords_of_kingdom(kingdom_id: String) -> Array[NobleData]:
	var result: Array[NobleData] = []
	var seen: Dictionary = {}
	for house: HouseData in _kingdom_manager.get_all_houses_of_kingdom(
		kingdom_id
	):
		for noble: NobleData in get_valid_ai_lords_of_house(house.house_id):
			if not seen.has(noble.lord_id):
				seen[noble.lord_id] = true
				result.append(noble)
	return result


## 统一经济成员查询：AI 有效领主 + 属于该家族的玩家（若存在）。
## 玩家按同一条平均规则只出现一次；家族归属实时读取，不缓存旧家族。
func get_valid_economic_lords_of_house(house_id: String) -> Array[NobleData]:
	var result: Array[NobleData] = []
	if house_id.is_empty():
		return result
	for noble: NobleData in _house_manager.get_house_nobles(house_id, false):
		if _is_valid_economic_lord(noble):
			result.append(noble)
	return result


## 王国经济成员：遍历王国当前统治/附庸家族，按 lord_id 去重。
func get_valid_economic_lords_of_kingdom(
	kingdom_id: String
) -> Array[NobleData]:
	var result: Array[NobleData] = []
	if kingdom_id.is_empty():
		return result
	var seen: Dictionary = {}
	for house: HouseData in _kingdom_manager.get_all_houses_of_kingdom(
		kingdom_id
	):
		for noble: NobleData in get_valid_economic_lords_of_house(house.house_id):
			if seen.has(noble.lord_id):
				continue
			seen[noble.lord_id] = true
			result.append(noble)
	return result


func _is_valid_economic_lord(noble: NobleData) -> bool:
	if noble == null or not noble.alive:
		return false
	if noble.is_player_lord:
		# 玩家政治归属由家族成员列表决定；金币账户始终是 PlayerProfile。
		return _player_profile != null
	return _is_valid_ai_lord(noble)


func _is_valid_ai_lord(noble: NobleData) -> bool:
	if noble == null or not noble.alive or noble.is_player_lord:
		return false
	if noble.party_id.is_empty() or noble.party_id == _player_party_id:
		return false
	var party := _party_manager.get_party(noble.party_id)
	if party == null or party.is_player_controlled():
		return false
	if _unit_manager == null or party.leader_unit_id.is_empty():
		return true
	var leader := _unit_manager.get_unit(party.leader_unit_id)
	if leader == null:
		return true
	if leader.is_player_character or leader.is_prisoner():
		return false
	if not leader.sold_to_settlement_id.is_empty():
		return false
	return true


## 整数平均分配；余数给第一位有效成员，保证总额不增不减。
func _distribute_amount_to_lords(lords: Array[NobleData], total: int) -> int:
	if lords.is_empty() or total <= 0:
		return 0
	var shares: Array[int] = _split_evenly(total, lords.size())
	var distributed: int = 0
	for index: int in range(lords.size()):
		var amount: int = shares[index]
		if amount <= 0:
			continue
		if _add_gold_to_lord(lords[index], float(amount)):
			distributed += amount
	return distributed


## 小数金额平均分配：以“分”为单位拆分，余数分给前几位成员，总额精确不增不减。
func _distribute_float_amount_to_lords(
	lords: Array[NobleData], total: float
) -> float:
	if lords.is_empty() or total <= 0.0:
		return 0.0
	var shares: Array[float] = _split_evenly_cents(total, lords.size())
	var distributed: float = 0.0
	for index: int in range(lords.size()):
		var amount: float = shares[index]
		if amount <= 0.0:
			continue
		if _add_gold_to_lord(lords[index], amount):
			distributed += amount
	return GoldUtils.normalize(distributed)


## 按“分”平均拆分小数金额；余数从第一位成员开始逐分补足。
func _split_evenly_cents(total: float, count: int) -> Array[float]:
	var result: Array[float] = []
	if count <= 0:
		return result
	var cents: int = GoldUtils.to_cents(total)
	@warning_ignore("integer_division")
	var base: int = cents / count
	var remainder: int = cents % count
	for index: int in range(count):
		result.append(GoldUtils.from_cents(
			base + (1 if index < remainder else 0)
		))
	return result


## 金币写入唯一账户：玩家 → PlayerProfile；AI → 其 PartyData。
func _add_gold_to_lord(noble: NobleData, amount: float) -> bool:
	if noble == null or amount <= 0.0:
		return false
	if noble.is_player_lord:
		if _player_profile == null:
			return false
		_player_profile.add_gold(amount)
		return true
	var party := _party_manager.get_party(noble.party_id)
	if party == null:
		return false
	party.add_gold(amount)
	return true


## 金币从唯一账户扣除：不足时最多扣到 0，绝不产生负数或扣物品。
func _take_gold_from_lord(noble: NobleData, amount: int) -> int:
	if noble == null or amount <= 0:
		return 0
	if noble.is_player_lord:
		if _player_profile == null:
			return 0
		var player_available: int = int(floor(maxf(0.0, _player_profile.gold)))
		var player_take: int = mini(amount, player_available)
		if player_take > 0 and _player_profile.spend_gold(float(player_take)):
			return player_take
		return 0
	var party := _party_manager.get_party(noble.party_id)
	if party == null:
		return 0
	var available: int = int(floor(maxf(0.0, party.gold)))
	var take: int = mini(amount, available)
	if take > 0 and party.spend_gold(float(take)):
		return take
	return 0


@warning_ignore("integer_division")
static func _split_evenly(total: int, count: int) -> Array[int]:
	var result: Array[int] = []
	if count <= 0:
		return result
	var base: int = int(total / count)
	var remainder: int = total % count
	for index: int in range(count):
		result.append(base + (remainder if index == 0 else 0))
	return result


## 政策预留：当前只实现 AVERAGE；未知策略回退到平均分配。
func get_tribute_payment_policy() -> String:
	return _config.tribute_payment_distribution_policy \
		if _config != null else "AVERAGE"


func get_tribute_income_policy() -> String:
	return _config.tribute_income_distribution_policy \
		if _config != null else "AVERAGE"


func get_family_tax_policy() -> String:
	return _config.family_tax_distribution_policy \
		if _config != null else "AVERAGE"
