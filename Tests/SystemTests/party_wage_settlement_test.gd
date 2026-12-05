extends Node
## 野外部队日薪实际扣款验收测试。
## 覆盖：
## - A：玩家部队日薪从 PlayerProfile.gold 实际扣除；
## - B：NPC 贵族部队从各自 PartyData.gold 扣除，其他贵族与玩家不受影响；
## - C：封地税收只支付驻军工资，玩家/NPC 野外部队日薪仍走各自个人账户；
## - D：同一游戏日重复结算不会重复扣除；
## - E：存档恢复日薪结算日，同日不再重复扣款。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/party_wage_settlement_test.tscn

const IDENTITY_ID: String = "IDENTITY_EKTOR_SECOND_SON"
const BASE_DAY: int = 0

var _failed: bool = false
var _context: WorldContext = null
var _player_party: PartyData = null
var _player_house_id: String = ""
var _npc_a: PartyData = null
var _npc_b: PartyData = null
var _last_day: int = BASE_DAY


func _ready() -> void:
	_run()
	if _failed:
		push_error("[party-wage] 测试失败")
		get_tree().quit(1)
	else:
		print("[party-wage] 全部通过")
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
	_context.name = "PartyWageContext"
	add_child(_context)
	if not WorldInitializer.create_new_world(_context, identity):
		_check(false, "创建新世界")
		return
	_check(_context.is_valid_world(), "世界有效")
	_player_party = _context.get_player_party()
	_player_house_id = _context.player_house_id
	_check(_player_party != null, "玩家部队存在")
	_check(not _player_house_id.is_empty(), "玩家家族存在")
	if _player_party == null or _player_house_id.is_empty():
		return
	_zero_all_unit_wages()
	if not _select_npc_parties():
		return

	_test_player_wage()
	_test_npc_wage()
	_test_fief_tax_isolation()
	_test_repeat_same_day()
	_test_save_roundtrip()


# ---------------------------------------------------------------------------
# A：玩家部队日薪
# ---------------------------------------------------------------------------


func _test_player_wage() -> void:
	var day: int = _next_day()
	_set_party_wage(_player_party, 10)
	_npc_a.gold = 100.0
	_npc_b.gold = 100.0
	_context.player_profile.gold = 1000.0
	_set_world_day(day)

	# 使用真实世界日边界入口，验证 WorldSimulation 调用的同一接口。
	_context.family_economy_manager.update_daily_party_wages()

	_check(
		is_equal_approx(_context.player_profile.gold, 990.0),
		"A: 玩家部队日薪 10 从个人金币扣除（1000 → 990）"
	)
	_check(
		is_equal_approx(_npc_a.gold, 100.0)
			and is_equal_approx(_npc_b.gold, 100.0),
		"A: 玩家缴薪不影响 NPC 贵族部队资金"
	)
	_check(
		_find_wage_result(_player_party.party_id, "player", 10.0),
		"A: 日薪结果记录玩家部队实付 10"
	)
	var after: float = _context.player_profile.gold
	_context.family_economy_manager.settle_party_wages(day)
	_check(
		is_equal_approx(_context.player_profile.gold, after),
		"A: 同一游戏日重复调用不重复扣款"
	)


# ---------------------------------------------------------------------------
# B：NPC 贵族部队日薪
# ---------------------------------------------------------------------------


func _test_npc_wage() -> void:
	var day: int = _next_day()
	_set_party_wage(_player_party, 0)
	_set_party_wage(_npc_a, 7)
	_set_party_wage(_npc_b, 0)
	_npc_a.gold = 100.0
	_npc_b.gold = 100.0
	var player_before: float = _context.player_profile.gold

	_context.family_economy_manager.settle_party_wages(day)

	_check(
		is_equal_approx(_npc_a.gold, 93.0),
		"B: 对应 NPC 贵族部队资金实际减少 7（100 → 93）"
	)
	_check(
		is_equal_approx(_npc_b.gold, 100.0),
		"B: 其他 NPC 贵族部队资金不被错误扣除"
	)
	_check(
		is_equal_approx(_context.player_profile.gold, player_before),
		"B: 玩家个人金币不被错误扣除"
	)
	_check(
		_find_wage_result(_npc_a.party_id, "noble", 7.0),
		"B: 日薪结果记录该 NPC 贵族实付 7"
	)


# ---------------------------------------------------------------------------
# C：封地税收与驻军工资隔离
# ---------------------------------------------------------------------------


func _test_fief_tax_isolation() -> void:
	var day: int = _next_day()
	var target := _pick_player_house_settlement()
	_check(target != null, "C: 存在玩家家族封地")
	if target == null:
		return
	_zero_all_unit_wages()
	_set_party_wage(_player_party, 10)
	_set_party_wage(_npc_a, 7)
	_set_party_wage(_npc_b, 0)

	# 只保留目标封地的税收与真实驻军工资，其余封地归零；
	# 这样可精确观察“税收只支付驻军工资”，不会与野外部队日薪混在一起。
	for settlement: SettlementData in \
			_context.settlement_manager.get_all_settlements():
		if settlement != null and settlement.settlement_id != target.settlement_id:
			settlement.tax_income_per_day = 0.0
	target.tax_income_per_day = 100.0
	_set_garrison_wage(target.settlement_id, 20)
	var house := _context.house_manager.get_house(_player_house_id)
	_check(house != null, "C: 玩家家族可查询")
	if house == null:
		return
	house.treasury_gold = 0.0

	_context.player_profile.gold = 1000.0
	_npc_a.gold = 1000.0
	_npc_b.gold = 1000.0
	var lords: Array[NobleData] = _context.family_economy_manager \
		.get_valid_economic_lords_of_house(_player_house_id)
	var plan: Dictionary = FamilyEconomyManager.compute_settlement_plan(
		100.0, 20, lords.size(), 0.0
	)
	var share: float = float(plan.get("member_income", 0.0))
	_check(share > 0.0, "C: 税收盈余分配给家族成员")

	_context.family_economy_manager.settle_party_wages(day)
	_context.family_economy_manager.settle_day(day)

	_check(
		is_equal_approx(_context.player_profile.gold, 990.0 + share),
		"C: 玩家先扣日薪 10，再获得封地税收份额"
	)
	_check(
		is_equal_approx(_npc_a.gold, 993.0 + share),
		"C: NPC 贵族先扣自己的日薪 7，再获得税收份额"
	)
	_check(
		is_equal_approx(_npc_b.gold, 1000.0),
		"C: 不属于该家族的 NPC 资金不受封地税收影响"
	)
	_check(
		is_equal_approx(house.treasury_gold, share),
		"C: 家族金库只获得税收净额份额"
	)
	_check(
		is_equal_approx(
			_context.family_economy_manager.last_wage_paid, 20.0
		),
		"C: 封地税收只支付 20 金币驻军工资"
	)
	_check(
		is_equal_approx(
			_context.family_economy_manager.last_party_wage_paid, 17.0
		),
		"C: 野外部队日薪独立结算 17（玩家 10 + NPC 7）"
	)


# ---------------------------------------------------------------------------
# D：同一游戏日重复结算
# ---------------------------------------------------------------------------


func _test_repeat_same_day() -> void:
	var day: int = _last_day
	var player_after: float = _context.player_profile.gold
	var npc_a_after: float = _npc_a.gold
	var npc_b_after: float = _npc_b.gold
	var house := _context.house_manager.get_house(_player_house_id)
	var treasury_after: float = house.treasury_gold if house != null else 0.0

	_context.family_economy_manager.settle_party_wages(day)
	_context.family_economy_manager.settle_day(day)

	_check(
		is_equal_approx(_context.player_profile.gold, player_after),
		"D: 同一游戏日不重复扣除玩家日薪/重复发放税收"
	)
	_check(
		is_equal_approx(_npc_a.gold, npc_a_after)
			and is_equal_approx(_npc_b.gold, npc_b_after),
		"D: 同一游戏日不重复扣除 NPC 日薪"
	)
	_check(
		house != null and is_equal_approx(house.treasury_gold, treasury_after),
		"D: 同一游戏日不重复入金库"
	)


# ---------------------------------------------------------------------------
# E：存档恢复结算日
# ---------------------------------------------------------------------------


func _test_save_roundtrip() -> void:
	var player_after: float = _context.player_profile.gold
	var loaded := _load_context(_context.to_save_data(), "LoadedWage")
	if loaded == null:
		return
	var loaded_player := loaded.get_player_party()
	_check(
		loaded_player != null
			and is_equal_approx(loaded.player_profile.gold, player_after),
		"E: 读档恢复玩家金币"
	)
	_check(
		loaded.family_economy_manager.last_party_wage_settled_day == _last_day,
		"E: 读档恢复部队日薪结算日"
	)
	var loaded_before: float = loaded.player_profile.gold
	loaded.family_economy_manager.settle_party_wages(_last_day)
	_check(
		is_equal_approx(loaded.player_profile.gold, loaded_before),
		"E: 读档后同一游戏日不重复扣除日薪"
	)
	_destroy_context(loaded)


# ---------------------------------------------------------------------------
# 场景辅助
# ---------------------------------------------------------------------------


func _select_npc_parties() -> bool:
	var house_nobles: Array[NobleData] = _context.family_economy_manager \
		.get_valid_economic_lords_of_house(_player_house_id)
	for noble: NobleData in house_nobles:
		if noble == null or noble.is_player_lord:
			continue
		var party := _context.party_manager.get_party(noble.party_id)
		if party != null:
			_npc_a = party
			break
	for house: HouseData in _context.house_manager.get_all_houses():
		if house == null or house.house_id == _player_house_id:
			continue
		for noble: NobleData in _context.family_economy_manager \
				.get_valid_ai_lords_of_house(house.house_id):
			var party := _context.party_manager.get_party(noble.party_id)
			if party != null and party != _npc_a:
				_npc_b = party
				break
		if _npc_b != null:
			break
	_check(_npc_a != null, "找到玩家家族内的 NPC 贵族部队")
	_check(_npc_b != null, "找到其他家族的 NPC 贵族部队")
	return _npc_a != null and _npc_b != null


## 优先选择城镇/城堡，确保目标封地存在真实驻军工资可被税收支付。
func _pick_player_house_settlement() -> SettlementData:
	var fallback: SettlementData = null
	for settlement: SettlementData in \
			_context.house_manager.get_house_settlements(_player_house_id):
		if settlement == null or settlement.is_destroyed():
			continue
		if settlement.settlement_type == SettlementData.SettlementType.TOWN \
				or settlement.settlement_type == SettlementData.SettlementType.CASTLE:
			return settlement
		if fallback == null:
			fallback = settlement
	return fallback


func _zero_all_unit_wages() -> void:
	for party: PartyData in _context.party_manager.get_all_parties():
		if party == null:
			continue
		for unit: UnitData in _context.party_manager.get_units_of_party(
			party.party_id
		):
			if unit != null:
				unit.wage = 0
	for settlement: SettlementData in \
			_context.settlement_manager.get_all_settlements():
		if settlement == null:
			continue
		_set_garrison_wage(settlement.settlement_id, 0)


## 把目标部队总日薪精确设置为 total，确保测试断言稳定。
func _set_party_wage(party: PartyData, total: int) -> void:
	if party == null:
		return
	var units: Array[UnitData] = _context.party_manager.get_units_of_party(
		party.party_id
	)
	for unit: UnitData in units:
		unit.wage = 0
	if units.is_empty():
		return
	@warning_ignore("integer_division")
	var base: int = total / units.size()
	var remainder: int = total % units.size()
	for index: int in range(units.size()):
		units[index].wage = base + (1 if index < remainder else 0)


func _set_garrison_wage(settlement_id: String, total: int) -> void:
	var units: Array[UnitData] = \
		_context.garrison_manager.get_garrison_units(settlement_id)
	for unit: UnitData in units:
		unit.wage = 0
	if units.is_empty():
		return
	@warning_ignore("integer_division")
	var base: int = total / units.size()
	var remainder: int = total % units.size()
	for index: int in range(units.size()):
		units[index].wage = base + (1 if index < remainder else 0)


func _find_wage_result(
	party_id: String, payer: String, expected_paid: float
) -> bool:
	for result: Dictionary in \
			_context.family_economy_manager.get_last_party_wage_results():
		if str(result.get("party_id", "")) != party_id:
			continue
		return str(result.get("payer", "")) == payer \
			and is_equal_approx(float(result.get("paid", 0.0)), expected_paid)
	return false


func _next_day() -> int:
	_last_day += 1
	return _last_day


## 把世界时间推进到指定游戏日 00:00；1 游戏日 = 48 世界秒。
func _set_world_day(day: int) -> void:
	var seconds: float = (
		float(day * TimeManager.HOURS_PER_DAY * 60)
		/ TimeManager.GAME_MINUTES_PER_ELAPSED_SECOND
	)
	TimeManager.restore_world_time(seconds, TimeManager.SPEED_PAUSED)


func _load_context(save: SaveData, suffix: String) -> WorldContext:
	if save == null:
		_check(false, "存档可解析")
		return null
	var context := WorldContext.new()
	context.name = "PartyWageLoaded_%s" % suffix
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
		print("[party-wage] OK: %s" % message)
	else:
		_failed = true
		push_error("[party-wage] FAIL: %s" % message)
