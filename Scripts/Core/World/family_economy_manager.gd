class_name FamilyEconomyManager
extends RefCounted
## 每日经济结算入口：野外部队日薪、家族领地税收与王国贡金分配。
##
## 唯一规则：
## - 玩家/NPC 贵族的野外部队日薪先从各自个人金币账户扣除，与封地税收完全分开；
## - 每个封地每日先以税收支付真实驻军工资，再把净收入分配给该家族的有效经济成员；
## - 每名有效经济成员获得一份，家族金库另获得等额一份；
## - 税收不足时先由家族金库补差额，再由成员平均承担；成员不足只扣到 0 并记录缺口；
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
## 驻军工资的唯一数据来源；FamilyEconomyManager 在封地税收结算中读取真实工资。
var _garrison_manager: GarrisonManager = null
## 仅用于工资不足时记录事实；没有注入时静默跳过，不影响金币结算。
var _world_log_manager: WorldLogManager = null

## 家族金库记录上限：超过后丢弃最早记录，避免存档无限增长。
const MAX_TREASURY_RECORDS: int = 500

## 上一次完成税收结算的游戏日；-1 表示尚未初始化。
var last_settled_day: int = -1
## 上一次完成部队日薪结算的游戏日；-1 表示尚未初始化。
## 部队日薪与封地税收结算日分开：玩家/NPC 贵族的野外部队日薪不属于封地税收，
## 必须在税收分配前从各自个人金币账户扣除。
var last_party_wage_settled_day: int = -1
## 只读统计：最近一次部队日薪结算实际扣除总额与仍未支付的缺口。
var last_party_wage_paid: float = 0.0
var last_party_wage_shortfall: float = 0.0
## 最近一次部队日薪结算的逐部队结果，供测试/调试读取。
var last_party_wage_results: Array[Dictionary] = []
## 只读统计：最近一次税收结算实际发放到成员个人金币的总额，供测试/调试使用。
var last_tax_distributed: float = 0.0
## 只读统计：最近一次结算实际支付的驻军工资与仍未支付的工资缺口。
var last_wage_paid: float = 0.0
var last_wage_shortfall: float = 0.0
## 只读统计：最近一次结算因四舍五入产生的差额合计（不补发、不追扣）。
var last_rounding_difference: float = 0.0
## 最近一次日结算中每个封地的完整结果，供测试/调试读取。
var last_settlement_results: Array[Dictionary] = []
## 最近一次日结算中玩家实际获得/承担的金币明细。
var last_player_settlement_items: Array[Dictionary] = []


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


## 注入驻军工资查询入口；税收与工资必须在同一个日结算中完成。
func set_garrison_manager(garrison_manager: GarrisonManager) -> void:
	_garrison_manager = garrison_manager


## 注入世界日志；只在工资仍有缺口时记录事实。
func set_world_log_manager(world_log_manager: WorldLogManager) -> void:
	_world_log_manager = world_log_manager


func set_player_party_id(party_id: String) -> void:
	_player_party_id = party_id


func initialize_last_day(day: int) -> void:
	last_settled_day = day


## 读档/新游戏初始化部队日薪结算日；旧存档缺失该字段时由调用方传入
## 当前游戏日，避免读档后追溯扣除历史日薪。
func initialize_party_wage_day(day: int) -> void:
	last_party_wage_settled_day = day


## 世界日边界入口：只按游戏日推进，暂停与倍率变化不会重复结算。
func update_daily_party_wages() -> void:
	settle_party_wages(int(TimeManager.get_date_parts()["total_days"]))


## 部队日薪结算；与封地税收/驻军工资完全分开：
## - 玩家部队从 PlayerProfile.gold 扣除；
## - NPC 贵族部队从各自 PartyData.gold 扣除；
## - 城镇/城堡驻军不在此处结算，仍由封地税收先税后薪完成。
## 同一天重复调用安全；资金不足时最多扣到 0，不产生负数或负债。
func settle_party_wages(day: int) -> void:
	if day <= last_party_wage_settled_day:
		return
	last_party_wage_settled_day = day
	last_party_wage_paid = 0.0
	last_party_wage_shortfall = 0.0
	last_party_wage_results.clear()
	if _party_manager == null:
		return
	var parties: Array[PartyData] = _party_manager.get_all_parties()
	parties.sort_custom(func(a: PartyData, b: PartyData) -> bool:
		return a.party_id < b.party_id
	)
	for party: PartyData in parties:
		if not _should_settle_party_wage(party):
			continue
		var wage: int = _party_manager.get_total_wage(party.party_id)
		if wage <= 0:
			continue
		var paid: float = _take_party_wage(party, float(wage))
		var shortfall: float = GoldUtils.normalize(float(wage) - paid)
		last_party_wage_paid = GoldUtils.normalize(
			last_party_wage_paid + paid
		)
		last_party_wage_shortfall = GoldUtils.normalize(
			last_party_wage_shortfall + shortfall
		)
		last_party_wage_results.append({
			"party_id": party.party_id,
			"party_name": party.party_name,
			"payer": "player" if _is_player_party(party) else "noble",
			"noble_id": party.leader_noble_id,
			"wage": float(wage),
			"paid": paid,
			"shortfall": shortfall,
		})


func get_last_party_wage_results() -> Array[Dictionary]:
	return last_party_wage_results.duplicate(true)


## 只有玩家部队和有独立贵族领袖的 NPC 部队支付野外日薪。
## 强盗、村民、商队、驻军等没有贵族薪资主体的部队不进入本结算。
func _should_settle_party_wage(party: PartyData) -> bool:
	if party == null:
		return false
	if _is_player_party(party):
		return true
	if party.is_player_controlled() or party.leader_noble_id.is_empty():
		return false
	if _noble_manager == null:
		return false
	var noble: NobleData = _noble_manager.get_noble(party.leader_noble_id)
	if noble == null or not noble.alive or noble.is_player_lord:
		return false
	return noble.party_id == party.party_id


func _is_player_party(party: PartyData) -> bool:
	if party == null:
		return false
	if not _player_party_id.is_empty():
		return party.party_id == _player_party_id
	return party.is_player_controlled()


## 日薪只写唯一金币账户：玩家 → PlayerProfile；NPC 贵族 → 其 PartyData。
## 余额不足时最多扣到 0，返回实际扣除额。
func _take_party_wage(party: PartyData, amount: float) -> float:
	if party == null or amount <= 0.0:
		return 0.0
	if _is_player_party(party):
		if _player_profile == null:
			return 0.0
		var player_available: float = GoldUtils.normalize(
			maxf(0.0, _player_profile.gold)
		)
		var player_take: float = GoldUtils.normalize(
			minf(amount, player_available)
		)
		if player_take > 0.0 and _player_profile.spend_gold(player_take):
			return player_take
		return 0.0
	var available: float = GoldUtils.normalize(maxf(0.0, party.gold))
	var take: float = GoldUtils.normalize(minf(amount, available))
	if take > 0.0 and party.spend_gold(take):
		return take
	return 0.0


## 每日税收结算；同一天重复调用不会重复发放。
## 每个封地一次完成：税收 → 驻军工资 → 净收入在家族成员与金库之间分配。
func settle_day(day: int) -> void:
	if day <= last_settled_day:
		return
	last_tax_distributed = 0.0
	last_wage_paid = 0.0
	last_wage_shortfall = 0.0
	last_rounding_difference = 0.0
	last_settlement_results.clear()
	last_player_settlement_items.clear()
	if _house_manager == null:
		last_settled_day = day
		return
	for house: HouseData in _house_manager.get_all_houses():
		_settle_house_tax(house, day)
	last_settled_day = day


## 单一家族税收结算：逐个封地结算，每个家族每日只结算一次。
## 每个封地的顺序固定为：
## 1. 税收先支付当天真实驻军工资；
## 2. 有净收入时，每名有效经济成员获得一份，家族金库另获得等额一份；
## 3. 税收不足时，先由家族金库补差额，再由家族成员平均承担；
## 4. 成员金币不足时只扣到 0，并记录仍未支付的工资余额。
func _settle_house_tax(house: HouseData, day: int) -> void:
	if house == null or day <= house.last_tax_settled_day \
			or _house_manager == null:
		return
	var lords: Array[NobleData] = get_valid_economic_lords_of_house(
		house.house_id
	)
	for settlement: SettlementData in _house_manager.get_house_settlements(
		house.house_id
	):
		if settlement == null or settlement.is_destroyed():
			continue
		if settlement.owner_house_id != house.house_id:
			continue
		_settle_settlement(house, settlement, lords, day)
	house.last_tax_settled_day = day


## 单个封地的税收 + 驻军工资结算；金库和成员金币只在本函数内变化一次。
func _settle_settlement(
	house: HouseData,
	settlement: SettlementData,
	lords: Array[NobleData],
	day: int
) -> void:
	var tax: float = GoldUtils.normalize(
		maxf(0.0, settlement.tax_income_per_day)
	)
	var wage: int = _garrison_wage(settlement.settlement_id)
	if tax <= 0.0 and wage <= 0:
		return
	var result: Dictionary = {
		"settlement_id": settlement.settlement_id,
		"display_name": settlement.display_name,
		"owner_house_id": house.house_id,
		"tax": tax,
		"wage": float(wage),
		"member_count": lords.size(),
		"member_income": 0.0,
		"treasury_income": 0.0,
		"treasury_paid": 0.0,
		"member_cost": 0.0,
		"member_paid": 0.0,
		"wage_paid": 0.0,
		"wage_shortfall": 0.0,
		"rounding_difference": 0.0,
	}
	if lords.is_empty():
		_settle_settlement_without_members(
			house, settlement, tax, wage, day, result
		)
	else:
		var plan: Dictionary = compute_settlement_plan(
			tax, wage, lords.size(), house.treasury_gold
		)
		if tax >= float(wage):
			_settle_settlement_surplus(
				house, settlement, lords, plan, day, result
			)
		else:
			_settle_settlement_deficit(
				house, settlement, lords, plan, day, result
			)
	last_settlement_results.append(result)


## 无有效经济成员：税收进入家族金库，工资只能由金库支付，绝不发给玩家。
func _settle_settlement_without_members(
	house: HouseData,
	settlement: SettlementData,
	tax: float,
	wage: int,
	day: int,
	result: Dictionary
) -> void:
	if tax >= float(wage):
		var net_income: float = GoldUtils.normalize(tax - float(wage))
		if net_income > 0.0:
			add_house_treasury(
				house.house_id,
				net_income,
				"%s税收（无有效经济成员）" % settlement.display_name,
				"tax",
				day
			)
		result["treasury_income"] = net_income
		result["wage_paid"] = float(wage)
		last_wage_paid = GoldUtils.normalize(last_wage_paid + float(wage))
		return

	var deficit: float = GoldUtils.normalize(float(wage) - tax)
	var available: float = GoldUtils.normalize(maxf(0.0, house.treasury_gold))
	var treasury_paid: float = GoldUtils.normalize(minf(available, deficit))
	if treasury_paid > 0.0 and not spend_house_treasury(
		house.house_id,
		treasury_paid,
		"%s驻军工资" % settlement.display_name,
		day
	):
		treasury_paid = 0.0
	var paid_total: float = GoldUtils.normalize(tax + treasury_paid)
	var shortfall: float = GoldUtils.normalize(
		maxf(0.0, float(wage) - paid_total)
	)
	result["treasury_paid"] = treasury_paid
	result["wage_paid"] = paid_total
	result["wage_shortfall"] = shortfall
	last_wage_paid = GoldUtils.normalize(last_wage_paid + paid_total)
	last_wage_shortfall = GoldUtils.normalize(
		last_wage_shortfall + shortfall
	)
	if shortfall > 0.0:
		_log_wage_shortfall(settlement, paid_total, shortfall)


## 税收足够：税收先支付驻军工资；净收入由每名成员与家族金库各得一份。
func _settle_settlement_surplus(
	house: HouseData,
	settlement: SettlementData,
	lords: Array[NobleData],
	plan: Dictionary,
	day: int,
	result: Dictionary
) -> void:
	var member_income: float = float(plan.get("member_income", 0.0))
	var treasury_income: float = float(plan.get("treasury_income", 0.0))
	var distributed: float = 0.0
	var failed_count: int = 0
	var player_income: float = 0.0
	for noble: NobleData in lords:
		if member_income <= 0.0:
			break
		if _add_gold_to_lord(noble, member_income):
			distributed += member_income
			if noble.is_player_lord:
				player_income += member_income
		else:
			failed_count += 1
	if treasury_income > 0.0:
		add_house_treasury(
			house.house_id,
			treasury_income,
			"%s税收（家族金库份额）" % settlement.display_name,
			"tax",
			day
		)
	if failed_count > 0 and member_income > 0.0:
		add_house_treasury(
			house.house_id,
			GoldUtils.normalize(member_income * float(failed_count)),
			"%s税收（成员发放失败）" % settlement.display_name,
			"tax",
			day
		)
	var net_income: float = float(plan.get("net_income", 0.0))
	var rounding: float = _round_signed(
		net_income - GoldUtils.normalize(
			member_income * float(lords.size() + 1)
		)
	)
	result["member_income"] = member_income
	result["treasury_income"] = treasury_income
	result["wage_paid"] = float(plan.get("wage", 0.0))
	result["rounding_difference"] = rounding
	last_tax_distributed = GoldUtils.normalize(
		last_tax_distributed + distributed
	)
	last_wage_paid = GoldUtils.normalize(
		last_wage_paid + float(plan.get("wage", 0.0))
	)
	last_rounding_difference = _round_signed(
		last_rounding_difference + rounding
	)
	if player_income > 0.0:
		last_player_settlement_items.append({
			"settlement_id": settlement.settlement_id,
			"label": "%s的税收" % settlement.display_name,
			"amount": player_income,
		})


## 税收不足：税收全部用于工资；差额先由金库支付，再由成员平均承担。
func _settle_settlement_deficit(
	house: HouseData,
	settlement: SettlementData,
	lords: Array[NobleData],
	plan: Dictionary,
	day: int,
	result: Dictionary
) -> void:
	var tax: float = float(plan.get("tax", 0.0))
	var wage: float = float(plan.get("wage", 0.0))
	var treasury_paid: float = 0.0
	var planned_treasury: float = float(plan.get("treasury_paid", 0.0))
	if planned_treasury > 0.0 and spend_house_treasury(
		house.house_id,
		planned_treasury,
		"%s驻军工资" % settlement.display_name,
		day
	):
		treasury_paid = planned_treasury
	var member_cost: float = float(plan.get("member_cost", 0.0))
	var member_paid: float = 0.0
	var player_cost: float = 0.0
	for noble: NobleData in lords:
		if member_cost <= 0.0:
			break
		var paid: float = _take_gold_from_lord_amount(noble, member_cost)
		member_paid += paid
		if noble.is_player_lord:
			player_cost += paid
	var paid_total: float = GoldUtils.normalize(
		tax + treasury_paid + member_paid
	)
	var shortfall: float = GoldUtils.normalize(
		maxf(0.0, wage - paid_total)
	)
	var member_cost_total: float = float(plan.get("member_cost_total", 0.0))
	var rounding: float = _round_signed(member_paid - member_cost_total)
	result["treasury_paid"] = treasury_paid
	result["member_cost"] = member_cost
	result["member_paid"] = member_paid
	result["wage_paid"] = paid_total
	result["wage_shortfall"] = shortfall
	result["rounding_difference"] = rounding
	last_wage_paid = GoldUtils.normalize(last_wage_paid + paid_total)
	last_wage_shortfall = GoldUtils.normalize(
		last_wage_shortfall + shortfall
	)
	last_rounding_difference = _round_signed(
		last_rounding_difference + rounding
	)
	if shortfall > 0.0:
		_log_wage_shortfall(settlement, paid_total, shortfall)
	if player_cost > 0.0:
		last_player_settlement_items.append({
			"settlement_id": settlement.settlement_id,
			"label": "%s的税收" % settlement.display_name,
			"amount": 0.0,
		})
		last_player_settlement_items.append({
			"settlement_id": settlement.settlement_id,
			"label": "%s驻军待支付薪资" % settlement.display_name,
			"amount": -player_cost,
		})


## 计算单个封地的日结算计划；实际结算与金币明细预览共用同一公式。
## treasury_gold 是结算前的家族金库余额，只在税收不足时作为第一层兜底。
static func compute_settlement_plan(
	tax: float, wage: int, member_count: int, treasury_gold: float
) -> Dictionary:
	var normalized_tax: float = GoldUtils.normalize(maxf(0.0, tax))
	var normalized_wage: float = float(maxi(0, wage))
	var plan: Dictionary = {
		"tax": normalized_tax,
		"wage": normalized_wage,
		"member_count": maxi(0, member_count),
		"net_income": 0.0,
		"member_income": 0.0,
		"treasury_income": 0.0,
		"wage_deficit": 0.0,
		"treasury_paid": 0.0,
		"member_cost": 0.0,
		"member_cost_total": 0.0,
		"rounding_difference": 0.0,
	}
	if member_count <= 0:
		return plan
	if normalized_tax >= normalized_wage:
		var net_income: float = GoldUtils.normalize(
			normalized_tax - normalized_wage
		)
		# 每名成员一份、家族金库等额一份，因此净收入均分为 member_count + 1 份。
		var share: float = _round_cents(net_income, member_count + 1)
		plan["net_income"] = net_income
		plan["member_income"] = share
		plan["treasury_income"] = share
		plan["rounding_difference"] = _round_signed(
			net_income - GoldUtils.normalize(
				share * float(member_count + 1)
			)
		)
	else:
		var deficit: float = GoldUtils.normalize(
			normalized_wage - normalized_tax
		)
		var treasury_paid: float = GoldUtils.normalize(minf(
			GoldUtils.normalize(maxf(0.0, treasury_gold)),
			deficit
		))
		var member_total: float = GoldUtils.normalize(
			deficit - treasury_paid
		)
		var member_cost: float = _round_cents(member_total, member_count)
		plan["wage_deficit"] = deficit
		plan["treasury_paid"] = treasury_paid
		plan["member_cost_total"] = member_total
		plan["member_cost"] = member_cost
		plan["rounding_difference"] = _round_signed(
			GoldUtils.normalize(
				member_cost * float(member_count)
			) - member_total
		)
	return plan


## 把金额按“分”四舍五入后平均分成 divisor 份，返回每份金额。
static func _round_cents(amount: float, divisor: int) -> float:
	if divisor <= 0:
		return 0.0
	return GoldUtils.from_cents(
		roundi(float(GoldUtils.to_cents(amount)) / float(divisor))
	)


## 保留正负号的两位小数舍入；只用于记录舍入差额，不参与金币发放。
static func _round_signed(amount: float) -> float:
	return float(roundi(amount * 100.0)) / 100.0


## 家族税收平均分配。返回实际写入成员个人金币的总额。
func distribute_to_house_lords(house_id: String, total: float) -> float:
	if total <= 0.0:
		return 0.0
	var lords: Array[NobleData] = get_valid_economic_lords_of_house(house_id)
	return _distribute_float_amount_to_lords(lords, total)


## 预测指定封地下一次日结算对玩家个人的金币影响。
## 与真实结算共用 compute_settlement_plan；只返回玩家本人会获得/承担的明细。
## 玩家不属于该封地所属家族时返回空数组，不把家族税收误显示为玩家收入。
func preview_player_settlement_items(
	settlement: SettlementData
) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	if settlement == null or settlement.is_destroyed() \
			or _house_manager == null or settlement.owner_house_id.is_empty():
		return items
	var house := _house_manager.get_house(settlement.owner_house_id)
	if house == null:
		return items
	var lords: Array[NobleData] = get_valid_economic_lords_of_house(
		house.house_id
	)
	if not _contains_player_lord(lords):
		return items
	var tax: float = GoldUtils.normalize(
		maxf(0.0, settlement.tax_income_per_day)
	)
	var wage: int = _garrison_wage(settlement.settlement_id)
	var plan: Dictionary = compute_settlement_plan(
		tax, wage, lords.size(), house.treasury_gold
	)
	var income: float = float(plan.get("member_income", 0.0))
	var cost: float = float(plan.get("member_cost", 0.0))
	if tax >= float(wage):
		if income > 0.0:
			items.append({
				"settlement_id": settlement.settlement_id,
				"label": "%s的税收" % settlement.display_name,
				"amount": income,
			})
	elif cost > 0.0:
		items.append({
			"settlement_id": settlement.settlement_id,
			"label": "%s的税收" % settlement.display_name,
			"amount": 0.0,
		})
		items.append({
			"settlement_id": settlement.settlement_id,
			"label": "%s驻军待支付薪资" % settlement.display_name,
			"amount": -cost,
		})
	return items


func get_last_settlement_results() -> Array[Dictionary]:
	return last_settlement_results.duplicate(true)


func get_last_player_settlement_items() -> Array[Dictionary]:
	return last_player_settlement_items.duplicate(true)


func _contains_player_lord(lords: Array[NobleData]) -> bool:
	for noble: NobleData in lords:
		if noble != null and noble.is_player_lord:
			return true
	return false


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


## 小数金额扣除：不足时最多扣到 0，返回实际扣除额；绝不产生负数或扣物品。
func _take_gold_from_lord_amount(noble: NobleData, amount: float) -> float:
	if noble == null or amount <= 0.0:
		return 0.0
	if noble.is_player_lord:
		if _player_profile == null:
			return 0.0
		var player_available: float = GoldUtils.normalize(
			maxf(0.0, _player_profile.gold)
		)
		var player_take: float = GoldUtils.normalize(
			minf(amount, player_available)
		)
		if player_take > 0.0 and _player_profile.spend_gold(player_take):
			return player_take
		return 0.0
	if _party_manager == null:
		return 0.0
	var party := _party_manager.get_party(noble.party_id)
	if party == null:
		return 0.0
	var available: float = GoldUtils.normalize(maxf(0.0, party.gold))
	var take: float = GoldUtils.normalize(minf(amount, available))
	if take > 0.0 and party.spend_gold(take):
		return take
	return 0.0


## 读取封地真实驻军工资；没有注入驻军管理器或非城镇/城堡时返回 0。
func _garrison_wage(settlement_id: String) -> int:
	if _garrison_manager == null:
		return 0
	return maxi(0, _garrison_manager.get_garrison_wage(settlement_id))


## 工资仍有缺口时记录事实；日志按家族过滤，不会给其他家族刷屏。
func _log_wage_shortfall(
	settlement: SettlementData, paid: float, shortfall: float
) -> void:
	if _world_log_manager == null or settlement == null:
		return
	_world_log_manager.add_event(
		WorldLogEntry.EventType.OTHER,
		"%s驻军工资短缺 %s 金币（已支付 %s）" % [
			settlement.display_name,
			GoldUtils.format(shortfall),
			GoldUtils.format(paid),
		],
		{"house_id": settlement.owner_house_id},
		int(WorldLogEntry.Category.FAMILY),
		int(WorldLogEntry.Tone.NEGATIVE)
	)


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
