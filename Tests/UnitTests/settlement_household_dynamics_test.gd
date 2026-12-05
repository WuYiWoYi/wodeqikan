extends Node
## 城镇/城堡户数增长与流失规则测试：繁荣度相对户数偏差的区间表、村庄规则保持、
## 每日只结算一次，以及暂停/倍率/读档不会重复结算。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/UnitTests/settlement_household_dynamics_test.tscn

const DAY_SECONDS: float = 48.0

var _failed: bool = false
var _context: WorldContext = null
var _restored: WorldContext = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[household] 测试失败")
		get_tree().quit(1)
	else:
		print("[household] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	_test_boundary_table(SettlementData.SettlementType.TOWN)
	_test_boundary_table(SettlementData.SettlementType.CASTLE)
	_test_zero_households_guard()
	_test_village_rule_unchanged()
	_test_daily_entry()

	TimeManager.stop_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)


func _test_boundary_table(settlement_type: SettlementData.SettlementType) -> void:
	var type_name: String = (
		"城镇" if settlement_type == SettlementData.SettlementType.TOWN else "城堡"
	)
	var cases: Array[Dictionary] = [
		{"households": 100, "prosperity": 100.0, "expected": 0},
		{"households": 100, "prosperity": 110.0, "expected": 1},
		{"households": 100, "prosperity": 120.0, "expected": 1},
		{"households": 100, "prosperity": 121.0, "expected": 2},
		{"households": 100, "prosperity": 150.0, "expected": 2},
		{"households": 100, "prosperity": 151.0, "expected": 3},
		{"households": 100, "prosperity": 200.0, "expected": 3},
		{"households": 100, "prosperity": 201.0, "expected": 5},
		{"households": 100, "prosperity": 90.0, "expected": -1},
		{"households": 100, "prosperity": 80.0, "expected": -1},
		{"households": 100, "prosperity": 79.0, "expected": -2},
		{"households": 100, "prosperity": 50.0, "expected": -2},
		{"households": 100, "prosperity": 49.0, "expected": -3},
		{"households": 100, "prosperity": 0.0, "expected": -3},
	]
	var settlement := SettlementData.new()
	settlement.settlement_type = settlement_type
	for case: Dictionary in cases:
		settlement.households = int(case["households"])
		settlement.prosperity = float(case["prosperity"])
		var actual: int = SettlementEconomyManager.compute_prosperity_household_change(
			settlement
		)
		_check(
			actual == int(case["expected"]),
			"%s 户数 %d / 繁荣度 %.0f → %+d（实际 %+d）" % [
				type_name, settlement.households, settlement.prosperity,
				int(case["expected"]), actual,
			]
		)


func _test_zero_households_guard() -> void:
	var settlement := SettlementData.new()
	settlement.settlement_type = SettlementData.SettlementType.TOWN
	settlement.households = 0
	settlement.prosperity = 0.0
	_check(
		SettlementEconomyManager.compute_prosperity_household_change(settlement) == 0,
		"户数为 0 且繁荣度为 0 时不发生除零且不变化"
	)
	settlement.prosperity = 50.0
	_check(
		SettlementEconomyManager.compute_prosperity_household_change(settlement) == 5,
		"户数为 0 且有繁荣度时按最高增长档处理"
	)

	# 下界保护：即使按规则应流失，户数也不会变为负数。
	_context = WorldContext.new()
	_context.name = "HouseholdDynamicsContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化户数规则测试世界")
	if not _context.is_valid_world():
		return
	var manager: SettlementEconomyManager = _context.settlement_economy_manager
	var clamp_settlement := SettlementData.new()
	clamp_settlement.settlement_type = SettlementData.SettlementType.CASTLE
	clamp_settlement.households = 1
	clamp_settlement.prosperity = 0.0
	var report: Dictionary = {}
	var delta: int = int(manager.call(
		"_apply_household_dynamics", clamp_settlement, 0.0, report, 0
	))
	# 城堡保留繁荣度偏差 -3，同时叠加自然增长 +1。
	_check(delta == -2, "户数 1 / 繁荣度 0：繁荣度 -3 与自然增长 +1，净 -2")
	_check(int(report.get("natural_growth", 0)) == 1, "自然增长来源记录为 +1")
	_check(clamp_settlement.households == 0, "户数最低保持为 0，不出现负数")


func _test_village_rule_unchanged() -> void:
	if _context == null or not _context.is_valid_world():
		return
	var manager: SettlementEconomyManager = _context.settlement_economy_manager
	var config := manager.get_config()
	_check(config != null, "读取地点经济配置")
	if config == null:
		return
	var town := SettlementData.new()
	town.settlement_type = SettlementData.SettlementType.TOWN
	town.households = 100
	town.prosperity = 201.0
	var town_report: Dictionary = {}
	var town_delta: int = int(manager.call(
		"_apply_household_dynamics", town, 0.0, town_report, 0
	))
	# 繁荣度偏差 +5 保持，再叠加每日自然增长 +1。
	_check(town_delta == 6, "城镇 100 户 / 201 繁荣度当日 +6（繁荣度 +5、自然增长 +1）")
	_check(int(town_report.get("natural_growth", 0)) == 1, "城镇记录自然增长 +1")
	_check(int(town_report.get("prosperity_dynamic", 0)) == 5, "城镇保留繁荣度偏差 +5")

	var village := SettlementData.new()
	village.settlement_type = SettlementData.SettlementType.VILLAGE
	village.households = 100
	village.prosperity = 201.0
	var village_report: Dictionary = {}
	var village_delta: int = int(manager.call(
		"_apply_household_dynamics", village, 0.0, village_report, 0
	))
	_check(
		village_delta == config.household_natural_growth,
		"村庄继续使用原有自然增长规则，不套用繁荣度偏差区间"
	)


func _test_daily_entry() -> void:
	if _context == null or not _context.is_valid_world():
		return
	var castle := _find_castle()
	var town := _find_town()
	_check(castle != null, "找到用于每日结算的城堡")
	_check(town != null, "找到用于每日结算的城镇")
	if castle == null or town == null:
		return
	var config := _context.settlement_economy_manager.get_config()
	if config == null:
		return

	# 繁荣度与户数相等时偏差为 0，可单独验证城镇/城堡的每日自然增长 +1。
	castle.households = 100
	castle.prosperity = 100.0
	castle.last_food_settled_day = -1
	town.households = 100
	town.prosperity = 100.0
	town.last_food_settled_day = -1
	_prepare_food(castle, config)
	_prepare_food(town, config)
	_context.settlement_economy_manager.update_daily()
	_check(castle.households == 101, "跨日后城堡实际增加 1 户")
	_check(town.households == 101, "跨日后城镇实际增加 1 户")
	_check(
		int(castle.household_report.get("natural_growth", 0)) == 1,
		"城堡户数记录自然增长 +1"
	)
	_check(
		int(town.household_report.get("natural_growth", 0)) == 1,
		"城镇户数记录自然增长 +1"
	)

	var castle_day_households: int = castle.households
	var town_day_households: int = town.households
	_context.settlement_economy_manager.update_daily()
	_check(
		castle.households == castle_day_households,
		"城堡同一游戏日重复调用不会再次改变户数"
	)
	_check(
		town.households == town_day_households,
		"城镇同一游戏日重复调用不会再次改变户数"
	)

	# 暂停与倍率只影响世界时间推进，不改变“按日去重”的结果。
	TimeManager.push_pause(&"household_test")
	_context.settlement_economy_manager.update_daily()
	_check(
		castle.households == castle_day_households
			and town.households == town_day_households,
		"暂停状态下不会重复结算户数"
	)
	TimeManager.pop_pause(&"household_test")
	TimeManager.set_base_world_speed(TimeManager.SPEED_DOUBLE)
	_context.settlement_economy_manager.update_daily()
	_check(
		castle.households == castle_day_households
			and town.households == town_day_households,
		"倍率变化不会重复结算户数"
	)

	# 下一游戏日：保持繁荣度与户数相等，继续只按自然增长 +1 结算。
	castle.prosperity = float(castle.households)
	town.prosperity = float(town.households)
	TimeManager.world_elapsed_seconds += DAY_SECONDS
	_prepare_food(castle, config)
	_prepare_food(town, config)
	_context.settlement_economy_manager.update_daily()
	_check(
		castle.households == castle_day_households + 1,
		"城堡下一游戏日再次自然增长 1 户"
	)
	_check(
		town.households == town_day_households + 1,
		"城镇下一游戏日再次自然增长 1 户"
	)

	# 读档发生在同一游戏日：恢复“已结算日”，不得重复结算。
	var save := _context.to_save_data()
	_restored = WorldContext.new()
	_restored.name = "HouseholdDynamicsRestoredContext"
	add_child(_restored)
	_check(_restored.load_from_save_data(save), "户数规则存档可恢复")
	if not _restored.is_valid_world():
		return
	var restored_castle := _find_castle_in(_restored, castle.settlement_id)
	_check(restored_castle != null, "恢复后的城堡存在")
	if restored_castle == null:
		return
	var restored_households: int = restored_castle.households
	_restored.settlement_economy_manager.update_daily()
	_check(
		restored_castle.households == restored_households,
		"读档后同一游戏日不会补算户数"
	)


## 让当日粮食净变化固定为 +5，避免缺粮或溢出改变繁荣度，从而隔离户数规则。
func _prepare_food(castle: SettlementData, config: SettlementEconomyConfig) -> void:
	var production: float = (
		float(castle.households) * config.food_per_household_per_day
	)
	var garrison: int = _context.garrison_manager.get_garrison_count(
		castle.settlement_id
	)
	var consumption: float = (
		float(garrison) * config.food_per_garrison_per_day
		+ castle.prosperity * config.food_per_prosperity_per_day
	)
	castle.food_stock = maxf(0.0, consumption - production) + 5.0


func _find_castle() -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement != null \
				and settlement.settlement_type == SettlementData.SettlementType.CASTLE:
			return settlement
	return null


func _find_town() -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement != null \
				and settlement.settlement_type == SettlementData.SettlementType.TOWN:
			return settlement
	return null


func _find_castle_in(context: WorldContext, settlement_id: String) -> SettlementData:
	var settlement := context.settlement_manager.get_settlement(settlement_id)
	return settlement


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[household] OK: %s" % message)
	else:
		_failed = true
		push_error("[household] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	if is_instance_valid(_restored):
		_restored.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
