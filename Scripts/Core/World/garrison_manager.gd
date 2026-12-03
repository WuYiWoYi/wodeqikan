class_name GarrisonManager
extends RefCounted
## 城堡人口与驻军的唯一写入接口。
##
## - 驻军由 SettlementData.garrison_unit_ids 持有成员关系；驻军单位仍是
##   UnitManager 中的真实 UnitData，current_party_id 为空，不创建普通 Party。
## - 城堡拥有完整驻军；城镇拥有少量巡逻守军。小场景只读取这些真实单位，
##   不创建第二套人数，也不会因为进入/离开场景增减驻军。
## - 村庄的采邑与冒险者机制不受影响。
## - 士兵在“玩家部队 ↔ 城堡驻军”之间转移时保留经验、装备、生命值与外观，
##   只按新归属更新 faction_id，不复制也不删除单位。
## - 驻军每日工资由城堡所属家族的有效经济成员平均分摊，复用
##   FamilyEconomyManager 的成员查询与金币扣除规则。

const INFANTRY_CONFIG_PATH: String = "res://Data/Units/infantry_militia.tres"
const ARCHER_CONFIG_PATH: String = "res://Data/Units/archer_militia.tres"
const CAVALRY_CONFIG_PATH: String = "res://Data/Units/mercenary_mounted_sergeant.tres"
## 驻军单位的招募来源标识；仅用于识别与存档，不参与兵种规则判断。
const RECRUIT_SOURCE: String = "castle_garrison"

const POPULATION_MIN: int = 80
const POPULATION_MAX: int = 120
const GARRISON_COUNT_MIN: int = 15
const GARRISON_COUNT_MAX: int = 25
## 城镇巡逻守军初始人数；明显少于城堡驻军。
const TOWN_GARRISON_COUNT_MIN: int = 5
const TOWN_GARRISON_COUNT_MAX: int = 8

var _unit_manager: UnitManager = null
var _party_manager: PartyManager = null
var _settlement_manager: SettlementManager = null
var _house_manager: HouseManager = null
var _kingdom_manager: KingdomManager = null
var _family_registry: FamilyRegistry = null
var _appearance_config: AppearanceConfig = null
var _family_economy_manager: FamilyEconomyManager = null
var _world_log_manager: WorldLogManager = null

## 上一次完成驻军工资结算的游戏日；-1 表示尚未同步。
var last_settled_day: int = -1


func setup(
	unit_manager: UnitManager,
	party_manager: PartyManager,
	settlement_manager: SettlementManager,
	house_manager: HouseManager,
	kingdom_manager: KingdomManager,
	family_registry: FamilyRegistry,
	appearance_config: AppearanceConfig,
	family_economy_manager: FamilyEconomyManager,
	world_log_manager: WorldLogManager
) -> void:
	_unit_manager = unit_manager
	_party_manager = party_manager
	_settlement_manager = settlement_manager
	_house_manager = house_manager
	_kingdom_manager = kingdom_manager
	_family_registry = family_registry
	_appearance_config = appearance_config
	_family_economy_manager = family_economy_manager
	_world_log_manager = world_log_manager


## 世界初始化/读档后调用：为缺少数据的城堡补一次人口与驻军，并为城镇补巡逻守军。
## 已有初始化标记的地点保持不变，不会重复随机或重复生成士兵。
func initialize_for_world() -> bool:
	if _settlement_manager == null or _unit_manager == null:
		return false
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement == null:
			continue
		if settlement.settlement_type == SettlementData.SettlementType.CASTLE:
			if not _ensure_population(settlement):
				return false
			if not _ensure_garrison(settlement):
				return false
		elif settlement.settlement_type == SettlementData.SettlementType.TOWN:
			if not _ensure_garrison(settlement):
				return false
	last_settled_day = _current_day()
	return true


## 读档/新世界后同步工资结算日，避免同一天重复扣款。
func sync_settle_day(day: int = -1) -> void:
	last_settled_day = _current_day() if day < 0 else day


func _ensure_population(settlement: SettlementData) -> bool:
	if settlement.population_initialized:
		return true
	if settlement.population > 0:
		settlement.population_initialized = true
		return true
	var rng := _make_rng(settlement, "population")
	settlement.population = rng.randi_range(POPULATION_MIN, POPULATION_MAX)
	settlement.population_initialized = true
	return true


func _ensure_garrison(settlement: SettlementData) -> bool:
	if settlement.garrison_initialized:
		_sanitize_garrison(settlement)
		return true
	if not settlement.garrison_unit_ids.is_empty():
		settlement.garrison_initialized = true
		_sanitize_garrison(settlement)
		return true

	var infantry_config := load(INFANTRY_CONFIG_PATH) as UnitConfig
	var archer_config := load(ARCHER_CONFIG_PATH) as UnitConfig
	var cavalry_config := load(CAVALRY_CONFIG_PATH) as UnitConfig
	if infantry_config == null or archer_config == null or cavalry_config == null:
		push_error("城堡驻军兵种配置加载失败")
		return false

	var rng := _make_rng(settlement, "garrison")
	var range_min: int = GARRISON_COUNT_MIN
	var range_max: int = GARRISON_COUNT_MAX
	if settlement.settlement_type == SettlementData.SettlementType.TOWN:
		range_min = TOWN_GARRISON_COUNT_MIN
		range_max = TOWN_GARRISON_COUNT_MAX
	var total: int = rng.randi_range(range_min, range_max)
	# 骑兵不超过总人数 5%：只有 20 人以上的城堡才可能出现 1 名骑兵。
	var cavalry_count: int = 1 if total >= 20 and rng.randf() < 0.25 else 0
	# 先定弓手比例，再按步兵 55–65% 校正，保证三类兵种都落在配置区间内。
	var archer_min: int = ceili(float(total) * 0.30)
	var archer_max: int = floori(float(total) * 0.40)
	var archer_count: int = clampi(
		roundi(float(total) * rng.randf_range(0.32, 0.40)),
		archer_min, archer_max
	)
	var infantry_min: int = ceili(float(total) * 0.55)
	var infantry_max: int = floori(float(total) * 0.65)
	var infantry_count: int = clampi(
		total - cavalry_count - archer_count,
		infantry_min, infantry_max
	)
	archer_count = total - cavalry_count - infantry_count

	var family: FamilyConfig = null
	if _family_registry != null and not settlement.family_id.is_empty():
		family = _family_registry.get_config(settlement.family_id)

	var created: Array[UnitData] = []
	var composition: Array[Dictionary] = [
		{"config": infantry_config, "count": infantry_count},
		{"config": archer_config, "count": archer_count},
		{"config": cavalry_config, "count": cavalry_count},
	]
	for entry: Dictionary in composition:
		var config := entry.get("config") as UnitConfig
		var count: int = int(entry.get("count", 0))
		for _i: int in range(count):
			var unit := _create_garrison_unit(
				settlement, config, family, rng
			)
			if unit == null:
				_rollback_units(created)
				push_error("驻军士兵创建失败: %s" % settlement.settlement_id)
				return false
			created.append(unit)

	for unit: UnitData in created:
		settlement.garrison_unit_ids.append(unit.unit_id)
	settlement.garrison_initialized = true
	return true


func _create_garrison_unit(
	settlement: SettlementData,
	config: UnitConfig,
	family: FamilyConfig,
	rng: RandomNumberGenerator
) -> UnitData:
	if _unit_manager == null or config == null:
		return null
	var unit := _unit_manager.create_unit(
		config, settlement.faction_id, config.display_name
	)
	if unit == null:
		return null
	unit.recruit_source = RECRUIT_SOURCE
	unit.recruit_settlement_id = settlement.settlement_id
	unit.origin_faction_id = settlement.faction_id
	unit.joined_at_game_time = TimeManager.world_elapsed_seconds
	if _appearance_config != null:
		UnitAppearance.ensure_random(
			unit, config, family, _appearance_config, false, rng
		)
	return unit


func _rollback_units(units: Array[UnitData]) -> void:
	if _unit_manager == null:
		return
	for unit: UnitData in units:
		if unit != null:
			_unit_manager.remove_unit(unit.unit_id)


## 清理旧存档中的无效/重复/已加入部队的驻军引用；不生成新单位。
func _sanitize_garrison(settlement: SettlementData) -> void:
	if _unit_manager == null:
		return
	var cleaned: Array[String] = []
	var seen: Dictionary = {}
	for unit_id: String in settlement.garrison_unit_ids:
		if unit_id.is_empty() or seen.has(unit_id):
			continue
		var unit := _unit_manager.get_unit(unit_id)
		if unit == null or unit.is_dead():
			continue
		if not unit.current_party_id.is_empty():
			continue
		seen[unit_id] = true
		cleaned.append(unit_id)
	settlement.garrison_unit_ids = cleaned


func _make_rng(
	settlement: SettlementData, purpose: String
) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	var key: String = "%s|%s|%s" % [
		settlement.settlement_id, settlement.map_key, purpose
	]
	rng.seed = key.hash()
	return rng


# ---------------------------------------------------------------------------
# 只读查询
# ---------------------------------------------------------------------------


func get_garrison_unit_ids(settlement_id: String) -> Array[String]:
	var settlement := _get_garrison_settlement(settlement_id)
	if settlement == null:
		return []
	return settlement.garrison_unit_ids.duplicate()


func get_garrison_units(settlement_id: String) -> Array[UnitData]:
	var result: Array[UnitData] = []
	var settlement := _get_garrison_settlement(settlement_id)
	if settlement == null or _unit_manager == null:
		return result
	for unit_id: String in settlement.garrison_unit_ids:
		var unit := _unit_manager.get_unit(unit_id)
		if unit != null and not unit.is_dead():
			result.append(unit)
	return result


func get_garrison_count(settlement_id: String) -> int:
	return get_garrison_units(settlement_id).size()


## 驻军每日工资总额；与普通部队工资使用同一个 UnitData.wage。
func get_garrison_wage(settlement_id: String) -> int:
	var total: int = 0
	for unit: UnitData in get_garrison_units(settlement_id):
		total += maxi(0, unit.wage)
	return total


func is_garrison_unit(settlement_id: String, unit_id: String) -> bool:
	var settlement := _get_garrison_settlement(settlement_id)
	return settlement != null and settlement.garrison_unit_ids.has(unit_id)


## 驻军管理权限只依据真实家族归属，不使用关系度或名称推断。
func can_manage_garrison(
	settlement: SettlementData, player_house_id: String
) -> bool:
	if settlement == null \
			or settlement.settlement_type != SettlementData.SettlementType.CASTLE:
		return false
	if settlement.owner_house_id.is_empty() or player_house_id.is_empty():
		return false
	return settlement.owner_house_id == player_house_id


## 当前工程没有部队人数上限规则；保留接口供未来容量系统接入。
## -1 表示不限制。
func get_party_member_capacity(_party: PartyData) -> int:
	return -1


# ---------------------------------------------------------------------------
# 双向调动
# ---------------------------------------------------------------------------


## 城堡驻军 → 玩家部队。返回 { success, transferred, error }。
func transfer_to_party(
	settlement_id: String, unit_ids: Array[String], party_id: String
) -> Dictionary:
	var result := {"success": false, "transferred": 0, "error": ""}
	var settlement := _get_garrison_settlement(settlement_id)
	var party := _party_manager.get_party(party_id) if _party_manager != null else null
	if settlement == null or party == null:
		result["error"] = "城堡或目标部队不存在。"
		return result
	if not party.is_player_controlled():
		result["error"] = "只能调动玩家自己的部队。"
		return result
	var valid_ids: Array[String] = _validate_garrison_ids(settlement, unit_ids)
	if valid_ids.is_empty():
		result["error"] = "请选择要调入的驻军士兵。"
		return result
	var capacity: int = get_party_member_capacity(party)
	if capacity >= 0 and party.member_unit_ids.size() + valid_ids.size() > capacity:
		result["error"] = "玩家部队容量不足。"
		return result

	var moved: Array[String] = []
	for unit_id: String in valid_ids:
		var unit := _unit_manager.get_unit(unit_id)
		if unit == null:
			continue
		var previous_faction: String = unit.faction_id
		var previous_origin: String = unit.origin_faction_id
		settlement.garrison_unit_ids.erase(unit_id)
		unit.faction_id = party.faction_id
		if unit.origin_faction_id.is_empty():
			unit.origin_faction_id = previous_faction
		if not _party_manager.add_member(party_id, unit_id):
			unit.faction_id = previous_faction
			unit.origin_faction_id = previous_origin
			settlement.garrison_unit_ids.append(unit_id)
			_rollback_transfers_to_party(settlement, party_id, moved)
			result["error"] = "士兵无法加入玩家部队。"
			return result
		moved.append(unit_id)

	result["success"] = true
	result["transferred"] = moved.size()
	return result


## 玩家部队 → 城堡驻军。返回 { success, transferred, error }。
func transfer_from_party(
	settlement_id: String, unit_ids: Array[String], party_id: String
) -> Dictionary:
	var result := {"success": false, "transferred": 0, "error": ""}
	var settlement := _get_garrison_settlement(settlement_id)
	var party := _party_manager.get_party(party_id) if _party_manager != null else null
	if settlement == null or party == null:
		result["error"] = "城堡或玩家部队不存在。"
		return result
	if not party.is_player_controlled():
		result["error"] = "只能调动玩家自己的部队。"
		return result

	var valid_ids: Array[String] = []
	for unit_id: String in unit_ids:
		if not party.member_unit_ids.has(unit_id):
			result["error"] = "所选士兵不在玩家部队中。"
			return result
		if unit_id == party.leader_unit_id:
			result["error"] = "不能把部队领袖存入驻军。"
			return result
		var unit := _unit_manager.get_unit(unit_id)
		if unit == null or unit.is_player_character or unit.is_prisoner() \
				or not unit.sold_to_settlement_id.is_empty():
			result["error"] = "所选单位不能作为驻军。"
			return result
		valid_ids.append(unit_id)
	if valid_ids.is_empty():
		result["error"] = "请选择要存入的士兵。"
		return result

	var moved: Array[String] = []
	for unit_id: String in valid_ids:
		var unit := _unit_manager.get_unit(unit_id)
		if unit == null:
			continue
		var previous_faction: String = unit.faction_id
		if not _party_manager.remove_member(party_id, unit_id):
			result["error"] = "士兵无法离开玩家部队。"
			_rollback_transfers_to_party(settlement, party_id, moved)
			return result
		unit.faction_id = settlement.faction_id
		if unit.origin_faction_id.is_empty():
			unit.origin_faction_id = previous_faction
		settlement.garrison_unit_ids.append(unit_id)
		# remove_member 已清空 current_party_id；这里再次确保不悬挂归属。
		unit.current_party_id = ""
		moved.append(unit_id)

	result["success"] = true
	result["transferred"] = moved.size()
	return result


func _validate_garrison_ids(
	settlement: SettlementData, unit_ids: Array[String]
) -> Array[String]:
	var result: Array[String] = []
	for unit_id: String in unit_ids:
		if not settlement.garrison_unit_ids.has(unit_id):
			continue
		var unit := _unit_manager.get_unit(unit_id)
		if unit == null or unit.is_prisoner() \
				or not unit.sold_to_settlement_id.is_empty():
			continue
		result.append(unit_id)
	return result


## 转移失败时把已经加入玩家部队的士兵放回驻军并恢复原阵营字段。
func _rollback_transfers_to_party(
	settlement: SettlementData, party_id: String, moved: Array[String]
) -> void:
	for unit_id: String in moved:
		_party_manager.remove_member(party_id, unit_id)
		var unit := _unit_manager.get_unit(unit_id)
		if unit != null:
			unit.current_party_id = ""
		if not settlement.garrison_unit_ids.has(unit_id):
			settlement.garrison_unit_ids.append(unit_id)


# ---------------------------------------------------------------------------
# 每日工资
# ---------------------------------------------------------------------------


## 每日结算一次：汇总所有城堡驻军与城镇守军工资，按所属家族成员平均分摊。
## 只按游戏日推进；调兵当天不会重复收取或返还工资。
func update_daily() -> void:
	var day: int = _current_day()
	if day <= last_settled_day:
		return
	last_settled_day = day
	if _settlement_manager == null or _family_economy_manager == null:
		return
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement == null:
			continue
		if settlement.settlement_type != SettlementData.SettlementType.CASTLE \
				and settlement.settlement_type != SettlementData.SettlementType.TOWN:
			continue
		var total: int = get_garrison_wage(settlement.settlement_id)
		if total <= 0:
			continue
		if settlement.owner_house_id.is_empty():
			continue
		var payment: Dictionary = _family_economy_manager.collect_house_expense(
			settlement.owner_house_id, total
		)
		var shortfall: int = int(payment.get("shortfall", 0))
		if shortfall > 0:
			_log_wage_shortage(settlement, int(payment.get("paid", 0)), shortfall)


func _log_wage_shortage(
	settlement: SettlementData, paid: int, shortfall: int
) -> void:
	if _world_log_manager == null:
		return
	_world_log_manager.add_event(
		WorldLogEntry.EventType.OTHER,
		"%s驻军工资短缺 %d 金币（已支付 %d）" % [
			settlement.display_name, shortfall, paid
		],
		{"house_id": settlement.owner_house_id},
		int(WorldLogEntry.Category.FAMILY),
		int(WorldLogEntry.Tone.NEGATIVE)
	)


func _current_day() -> int:
	return int(TimeManager.get_date_parts()["total_days"])


## 只有城堡与城镇拥有驻军；村庄返回 null。
func _get_garrison_settlement(settlement_id: String) -> SettlementData:
	if _settlement_manager == null:
		return null
	var settlement := _settlement_manager.get_settlement(settlement_id)
	if settlement == null or (
		settlement.settlement_type != SettlementData.SettlementType.CASTLE
		and settlement.settlement_type != SettlementData.SettlementType.TOWN
	):
		return null
	return settlement
