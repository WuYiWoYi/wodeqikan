extends Node
## 城镇驻军初始化与家族封地税收/驻军工资结算验收测试。
## 覆盖需求测试 A–F：
## - A：城镇驻军 50–100 名真实单位、初始化标记与存档/旧档补齐；
## - B：税收 120、工资 20、4 名成员 → 玩家/NPC/金库各 +20；
## - C：税收 120、工资 140、金库 0 → 玩家/NPC 各 -5，工资足额支付；
## - D：税收 120、工资 140、金库 12 → 金库 -12、玩家/NPC 各 -2；
## - E：同一游戏日重复结算不重复收入、工资与日志；
## - F：存档恢复金币/金库/驻军工资，读档后同日不重复结算。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/fief_tax_wage_settlement_test.tscn

const IDENTITY_ID: String = "IDENTITY_EKTOR_SECOND_SON"
const HOUSE_EKTOR: String = "HOUSE_EKTOR"
const HOUSE_OTHER: String = "HOUSE_BURKNANIA"
const TARGET_TOWN_KEY: String = "ektor_town"
const BASE_DAY: int = 100
const TAX_PER_DAY: float = 120.0

var _failed: bool = false
var _context: WorldContext = null
var _target: SettlementData = null
var _house: HouseData = null
var _npc_lords: Array[NobleData] = []
var _day: int = BASE_DAY


func _ready() -> void:
	_run()
	if _failed:
		push_error("[fief-tax-wage] 测试失败")
		get_tree().quit(1)
	else:
		print("[fief-tax-wage] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	TimeManager.world_elapsed_seconds = 0.0

	var catalog := IdentityCatalog.load_default()
	var identity: IdentityDefinition = \
		catalog.get_identity(IDENTITY_ID) if catalog != null else null
	_check(identity != null, "身份配置存在")
	if identity == null:
		return
	_context = WorldContext.new()
	_context.name = "FiefTaxWageContext"
	add_child(_context)
	if not WorldInitializer.create_new_world(_context, identity):
		_check(false, "创建新世界")
		return
	_check(_context.is_valid_world(), "世界有效")

	_test_town_garrison_initialization()
	_prepare_house_scene()
	if _target == null or _house == null:
		return
	_test_surplus_distribution()
	_test_deficit_empty_treasury()
	_test_deficit_partial_treasury()
	_test_repeat_same_day()
	_test_save_roundtrip()


# ---------------------------------------------------------------------------
# 测试 A：城镇驻军初始化与存档
# ---------------------------------------------------------------------------


func _test_town_garrison_initialization() -> void:
	var town_count: int = 0
	var all_towns_ok: bool = true
	for settlement: SettlementData in \
			_context.settlement_manager.get_all_settlements():
		if settlement == null \
				or settlement.settlement_type != SettlementData.SettlementType.TOWN:
			continue
		town_count += 1
		var units: Array[UnitData] = \
			_context.garrison_manager.get_garrison_units(settlement.settlement_id)
		if units.size() < GarrisonManager.TOWN_GARRISON_COUNT_MIN \
				or units.size() > GarrisonManager.TOWN_GARRISON_COUNT_MAX:
			all_towns_ok = false
		if not settlement.garrison_initialized:
			all_towns_ok = false
		if units.size() != settlement.garrison_unit_ids.size():
			all_towns_ok = false
		for unit: UnitData in units:
			if unit == null or not unit.current_party_id.is_empty():
				all_towns_ok = false
				break
	_check(town_count > 0, "世界包含城镇")
	_check(all_towns_ok, "每座城镇驻军为 50–100 名真实单位且带初始化标记")

	_target = _find_settlement_by_map_key(_context, TARGET_TOWN_KEY)
	_check(_target != null, "存在目标城镇埃克托尼亚")
	if _target == null:
		return
	var town_id: String = _target.settlement_id
	var original_count: int = \
		_context.garrison_manager.get_garrison_count(town_id)

	# 正常存档往返：驻军数量与成员关系不重新随机。
	var loaded := _load_context(_context.to_save_data(), "LoadedGarrison")
	if loaded != null:
		var loaded_town := _find_settlement_by_map_key(loaded, TARGET_TOWN_KEY)
		_check(
			loaded_town != null
				and loaded.garrison_manager.get_garrison_count(
					loaded_town.settlement_id
				) == original_count,
			"存档往返保持城镇驻军人数"
		)
		_destroy_context(loaded)

	# 旧存档没有驻军字段：读档时只补齐一次，再次读档不重复随机。
	var legacy_save := _context.to_save_data()
	var payload: Variant = legacy_save.settlements.get(town_id)
	_check(payload is Dictionary, "存档包含目标城镇数据")
	if not payload is Dictionary:
		return
	var entry: Dictionary = payload as Dictionary
	entry["garrison_unit_ids"] = []
	entry["garrison_initialized"] = false
	var legacy := _load_context(
		SaveData.from_dict(legacy_save.to_dict()), "LegacyGarrison"
	)
	if legacy == null:
		return
	var legacy_settlement := _find_settlement_by_map_key(
		legacy, TARGET_TOWN_KEY
	)
	_check(legacy_settlement != null, "旧存档目标城镇可恢复")
	if legacy_settlement == null:
		_destroy_context(legacy)
		return
	var legacy_count: int = legacy.garrison_manager.get_garrison_count(
		legacy_settlement.settlement_id
	)
	_check(
		legacy_settlement.garrison_initialized,
		"旧存档缺少驻军时按兼容流程初始化一次"
	)
	_check(
		legacy_count >= GarrisonManager.TOWN_GARRISON_COUNT_MIN \
			and legacy_count <= GarrisonManager.TOWN_GARRISON_COUNT_MAX,
		"旧存档补齐后的城镇驻军为 50–100 名"
	)
	var second := _load_context(
		SaveData.from_dict(legacy.to_save_data().to_dict()),
		"LegacyGarrisonAgain"
	)
	if second != null:
		var second_settlement := _find_settlement_by_map_key(
			second, TARGET_TOWN_KEY
		)
		_check(
			second_settlement != null
				and second.garrison_manager.get_garrison_count(
					second_settlement.settlement_id
				) == legacy_count,
			"旧存档再次读档不会重新随机驻军"
		)
		_destroy_context(second)
	_destroy_context(legacy)


# ---------------------------------------------------------------------------
# 场景准备
# ---------------------------------------------------------------------------


## 将埃克托家族其他封地临时转给另一家族，使目标城镇成为唯一结算封地。
func _prepare_house_scene() -> void:
	_house = _context.house_manager.get_house(HOUSE_EKTOR)
	_check(_house != null, "玩家家族存在")
	if _house == null:
		return
	_house.is_player_house = true
	for settlement: SettlementData in \
			_context.house_manager.get_house_settlements(HOUSE_EKTOR):
		if settlement == null or settlement.settlement_id == _target.settlement_id:
			continue
		settlement.owner_house_id = HOUSE_OTHER
	var lords: Array[NobleData] = _context.family_economy_manager \
		.get_valid_economic_lords_of_house(HOUSE_EKTOR)
	_check(lords.size() == 4, "埃克托家族有 4 名有效经济成员（含玩家）")
	for noble: NobleData in lords:
		if noble.is_player_lord:
			continue
		_npc_lords.append(noble)
	_check(_npc_lords.size() == 3, "其中 3 名为 NPC 成员")
	_check(
		_context.house_manager.get_house_settlements(HOUSE_EKTOR).size() == 1,
		"目标城镇是埃克托家族唯一结算封地"
	)


func _prepare_scenario(
	wage_total: int, treasury_gold: float, member_gold: float
) -> void:
	_target.tax_income_per_day = TAX_PER_DAY
	_set_garrison_wage(wage_total)
	_house.treasury_gold = treasury_gold
	_context.player_profile.gold = member_gold
	# 本测试只验证封地税收/驻军工资；玩家部队日薪已由专项测试覆盖，
	# 清零后避免每日收支预览额外计入部队工资。
	var player_party := _context.get_player_party()
	if player_party != null:
		for unit: UnitData in _context.party_manager.get_units_of_party(
			player_party.party_id
		):
			if unit != null:
				unit.wage = 0
	for noble: NobleData in _npc_lords:
		var party := _context.party_manager.get_party(noble.party_id)
		if party != null:
			party.gold = member_gold


## 把目标城镇驻军工资总额精确设置为 total（单位工资之和）。
func _set_garrison_wage(total: int) -> void:
	var units: Array[UnitData] = \
		_context.garrison_manager.get_garrison_units(_target.settlement_id)
	for unit: UnitData in units:
		unit.wage = 0
	var count: int = units.size()
	if count <= 0:
		return
	@warning_ignore("integer_division")
	var base: int = total / count
	var remainder: int = total % count
	for index: int in range(count):
		units[index].wage = base + (1 if index < remainder else 0)


func _next_day() -> int:
	_day += 1
	return _day


func _npc_gold(noble: NobleData) -> float:
	var party := _context.party_manager.get_party(noble.party_id)
	return GoldUtils.normalize(party.gold) if party != null else 0.0


func _target_result() -> Dictionary:
	for result: Dictionary in \
			_context.family_economy_manager.get_last_settlement_results():
		if str(result.get("settlement_id", "")) == _target.settlement_id:
			return result
	return {}


# ---------------------------------------------------------------------------
# 测试 B：税收盈余平均分配
# ---------------------------------------------------------------------------


func _test_surplus_distribution() -> void:
	var day: int = _next_day()
	_prepare_scenario(20, 0.0, 100.0)
	# 金币悬浮预览只显示玩家本人份额，不显示封地税收总额 120。
	var preview: Dictionary = _context.get_daily_balance_preview()
	_check(
		is_equal_approx(float(preview.get("income_total", 0.0)), 20.0)
		and is_equal_approx(float(preview.get("expense_total", 0.0)), 0.0)
		and is_equal_approx(float(preview.get("net", 0.0)), 20.0),
		"B: 预览收入 +20、支出 0、净收支 +20"
	)
	_context.family_economy_manager.settle_day(day)

	_check(
		is_equal_approx(_context.player_profile.gold, 120.0),
		"B: 玩家获得 20 金币（100 → 120）"
	)
	var npcs_ok: bool = true
	for noble: NobleData in _npc_lords:
		if not is_equal_approx(_npc_gold(noble), 120.0):
			npcs_ok = false
	_check(npcs_ok, "B: 每名 NPC 获得 20 金币")
	_check(
		is_equal_approx(_house.treasury_gold, 20.0),
		"B: 家族金库获得等额 20 金币"
	)
	var result := _target_result()
	_check(
		is_equal_approx(float(result.get("tax", 0.0)), TAX_PER_DAY),
		"B: 封地税收为 120"
	)
	_check(
		is_equal_approx(float(result.get("wage", 0.0)), 20.0) \
			and is_equal_approx(float(result.get("wage_paid", 0.0)), 20.0),
		"B: 真实驻军工资 20 已从税收中支付"
	)
	var item := _find_player_item("的税收")
	_check(
		not item.is_empty() \
			and is_equal_approx(float(item.get("amount", 0.0)), 20.0),
		"B: 玩家每日明细显示埃克托尼亚的税收 +20"
	)


# ---------------------------------------------------------------------------
# 测试 C：税收不足且金库为空
# ---------------------------------------------------------------------------


func _test_deficit_empty_treasury() -> void:
	var day: int = _next_day()
	_prepare_scenario(140, 0.0, 100.0)
	var preview: Dictionary = _context.get_daily_balance_preview()
	_check(
		is_equal_approx(float(preview.get("income_total", 0.0)), 0.0)
		and is_equal_approx(float(preview.get("expense_total", 0.0)), 5.0)
		and is_equal_approx(float(preview.get("net", 0.0)), -5.0),
		"C: 预览收入 0、支出 5、净收支 -5"
	)
	_context.family_economy_manager.settle_day(day)

	_check(
		is_equal_approx(_context.player_profile.gold, 95.0),
		"C: 玩家承担 5 金币（100 → 95）"
	)
	var npcs_ok: bool = true
	for noble: NobleData in _npc_lords:
		if not is_equal_approx(_npc_gold(noble), 95.0):
			npcs_ok = false
	_check(npcs_ok, "C: 每名 NPC 承担 5 金币")
	_check(
		is_equal_approx(_house.treasury_gold, 0.0),
		"C: 金库保持 0，不产生负数"
	)
	var result := _target_result()
	_check(
		is_equal_approx(float(result.get("wage_paid", 0.0)), 140.0) \
			and is_equal_approx(float(result.get("wage_shortfall", 0.0)), 0.0),
		"C: 140 金币驻军工资足额支付"
	)
	var item := _find_player_item("驻军待支付薪资")
	_check(
		not item.is_empty() \
			and is_equal_approx(float(item.get("amount", 0.0)), -5.0),
		"C: 玩家每日明细显示驻军待支付薪资 -5"
	)


# ---------------------------------------------------------------------------
# 测试 D：税收不足但金库部分有钱
# ---------------------------------------------------------------------------


func _test_deficit_partial_treasury() -> void:
	var day: int = _next_day()
	_prepare_scenario(140, 12.0, 100.0)
	var preview: Dictionary = _context.get_daily_balance_preview()
	_check(
		is_equal_approx(float(preview.get("expense_total", 0.0)), 2.0)
		and is_equal_approx(float(preview.get("net", 0.0)), -2.0),
		"D: 金库承担 12 后，预览玩家支出 2、净收支 -2"
	)
	_context.family_economy_manager.settle_day(day)

	_check(
		is_equal_approx(_context.player_profile.gold, 98.0),
		"D: 玩家承担 2 金币（100 → 98）"
	)
	var npcs_ok: bool = true
	for noble: NobleData in _npc_lords:
		if not is_equal_approx(_npc_gold(noble), 98.0):
			npcs_ok = false
	_check(npcs_ok, "D: 每名 NPC 承担 2 金币")
	_check(
		is_equal_approx(_house.treasury_gold, 0.0),
		"D: 金库先支付 12 金币后归零"
	)
	var result := _target_result()
	_check(
		is_equal_approx(float(result.get("wage_paid", 0.0)), 140.0),
		"D: 140 金币驻军工资足额支付"
	)


# ---------------------------------------------------------------------------
# 测试 E：同一游戏日重复结算
# ---------------------------------------------------------------------------


func _test_repeat_same_day() -> void:
	var day: int = _next_day()
	_prepare_scenario(20, 0.0, 100.0)
	_context.family_economy_manager.settle_day(day)
	var player_after: float = _context.player_profile.gold
	var treasury_after: float = _house.treasury_gold
	var log_after: int = _context.world_log_manager.get_entry_count()
	var npc_after: Dictionary = {}
	for noble: NobleData in _npc_lords:
		npc_after[noble.lord_id] = _npc_gold(noble)

	_context.family_economy_manager.settle_day(day)

	_check(
		is_equal_approx(_context.player_profile.gold, player_after),
		"E: 同一游戏日不重复发放玩家收入"
	)
	_check(
		is_equal_approx(_house.treasury_gold, treasury_after),
		"E: 同一游戏日不重复入金库"
	)
	var npcs_ok: bool = true
	for noble: NobleData in _npc_lords:
		if not is_equal_approx(
			_npc_gold(noble), float(npc_after[noble.lord_id])
		):
			npcs_ok = false
	_check(npcs_ok, "E: 同一游戏日不重复发放 NPC 收入")
	_check(
		_context.world_log_manager.get_entry_count() == log_after,
		"E: 同一游戏日不重复写世界日志"
	)


# ---------------------------------------------------------------------------
# 测试 F：存档与同日幂等
# ---------------------------------------------------------------------------


func _test_save_roundtrip() -> void:
	var day: int = _next_day()
	_prepare_scenario(140, 0.0, 100.0)
	_context.family_economy_manager.settle_day(day)
	var player_after: float = _context.player_profile.gold
	var treasury_after: float = _house.treasury_gold
	var garrison_count: int = _context.garrison_manager.get_garrison_count(
		_target.settlement_id
	)
	var wage_after: int = _context.garrison_manager.get_garrison_wage(
		_target.settlement_id
	)

	var loaded := _load_context(_context.to_save_data(), "LoadedSettlement")
	if loaded == null:
		return
	var loaded_town := _find_settlement_by_map_key(loaded, TARGET_TOWN_KEY)
	_check(loaded_town != null, "F: 读档恢复目标城镇")
	if loaded_town == null:
		_destroy_context(loaded)
		return
	var loaded_house := loaded.house_manager.get_house(HOUSE_EKTOR)
	_check(
		is_equal_approx(loaded.player_profile.gold, player_after),
		"F: 读档恢复玩家金币"
	)
	_check(
		loaded_house != null
			and is_equal_approx(loaded_house.treasury_gold, treasury_after),
		"F: 读档恢复家族金库"
	)
	_check(
		loaded.garrison_manager.get_garrison_count(
			loaded_town.settlement_id
		) == garrison_count,
		"F: 读档恢复城镇驻军人数"
	)
	_check(
		loaded.garrison_manager.get_garrison_wage(
			loaded_town.settlement_id
		) == wage_after,
		"F: 读档恢复驻军工资总额"
	)
	_check(
		loaded.family_economy_manager.last_settled_day == day,
		"F: 读档恢复家族税收结算日"
	)
	var loaded_player_before: float = loaded.player_profile.gold
	var loaded_treasury_before: float = \
		loaded_house.treasury_gold if loaded_house != null else 0.0
	loaded.family_economy_manager.settle_day(day)
	_check(
		is_equal_approx(loaded.player_profile.gold, loaded_player_before),
		"F: 读档后同一游戏日不重复结算玩家金币"
	)
	_check(
		loaded_house != null and is_equal_approx(
			loaded_house.treasury_gold, loaded_treasury_before
		),
		"F: 读档后同一游戏日不重复结算家族金库"
	)
	_destroy_context(loaded)


# ---------------------------------------------------------------------------
# 辅助
# ---------------------------------------------------------------------------


func _find_settlement_by_map_key(
	context: WorldContext, map_key: String
) -> SettlementData:
	if context == null or map_key.is_empty():
		return null
	for settlement: SettlementData in \
			context.settlement_manager.get_all_settlements():
		if settlement != null and settlement.map_key == map_key:
			return settlement
	return null


func _find_player_item(keyword: String) -> Dictionary:
	for item: Dictionary in \
			_context.family_economy_manager.get_last_player_settlement_items():
		if str(item.get("label", "")).contains(keyword):
			return item
	return {}


func _load_context(save: SaveData, suffix: String) -> WorldContext:
	if save == null:
		_check(false, "存档可解析")
		return null
	var context := WorldContext.new()
	context.name = "FiefTaxWageLoaded_%s" % suffix
	add_child(context)
	if not context.load_from_save_data(save):
		_check(false, "读档成功: %s" % suffix)
		_destroy_context(context)
		return null
	return context


func _destroy_context(context: WorldContext) -> void:
	if context == null or not is_instance_valid(context):
		return
	if context.get_parent() == self:
		remove_child(context)
	context.free()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[fief-tax-wage] OK: %s" % message)
	else:
		_failed = true
		push_error("[fief-tax-wage] FAIL: %s" % message)
