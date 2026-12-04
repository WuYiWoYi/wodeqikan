extends Node
## 士兵履历战斗统计测试：每场战斗结算各累加一次参战场次与击杀数，
## 重复结算不重复累计；旧存档缺失字段时安全默认为 0。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . \
##     res://Tests/SystemTests/unit_battle_history_test.tscn

const MILITIA_PATH: String = "res://Data/Units/infantry_militia.tres"

var _failed: bool = false
var _context: WorldContext = null
var _player: PartyData = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[history] 测试失败")
		get_tree().quit(1)
	else:
		print("[history] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)

	_context = WorldContext.new()
	_context.name = "UnitBattleHistoryContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	_player = _context.get_player_party()
	_check(_player != null, "玩家部队存在")
	if _player == null:
		return
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id

	var target_id: String = ""
	for unit_id: String in _player.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit != null:
			target_id = unit_id
			break
	_check(not target_id.is_empty(), "找到测试士兵")
	if target_id.is_empty():
		return

	var target := _context.unit_manager.get_unit(target_id)
	var battles_before: int = target.battles_participated
	var kills_before: int = target.kills

	var enemy := _create_enemy_party("履历测试敌人", 2)
	var session := _context.battle_manager.start_battle_by_sides(
		[[_player.party_id], [enemy.party_id]], enemy.world_position
	)
	_check(session != null, "创建测试战斗")
	if session == null:
		return
	var state := session.get_unit_state(target_id)
	_check(state != null, "目标士兵进入战斗状态")
	if state == null:
		return
	# 模拟目标士兵本场击杀 2 人；结算只应把该值累加一次。
	state.kills = 2
	_kill_side(session, 1)
	_check(
		_context.battle_manager.finish_battle(
			session.battle_id, BattleSession.BattleResult.ATTACKER_VICTORY
		),
		"战斗正常结算"
	)

	target = _context.unit_manager.get_unit(target_id)
	_check(
		target != null and target.battles_participated == battles_before + 1,
		"结算后参战场次 +1"
	)
	_check(
		target != null and target.kills == kills_before + 2,
		"结算后击杀数按本场击杀累加"
	)

	_check(
		not _context.battle_manager.finish_battle(
			session.battle_id, BattleSession.BattleResult.ATTACKER_VICTORY
		),
		"重复结算被拒绝"
	)
	target = _context.unit_manager.get_unit(target_id)
	_check(
		target != null and target.battles_participated == battles_before + 1,
		"重复结算不重复累计参战场次"
	)
	_check(
		target != null and target.kills == kills_before + 2,
		"重复结算不重复累计击杀"
	)

	# 履历初始化走统一入口：首次记录生效，后续转队/重新加入不覆盖原记录。
	var recruited := UnitData.new()
	recruited.unit_id = "UNIT_RECRUITED"
	recruited.record_initial_recruitment(
		120.0, "fief_recruitment", "SETTLEMENT_VILLAGE", "FACTION_A"
	)
	_check(
		recruited.joined_at_game_time == 120.0
			and recruited.recruit_source == "fief_recruitment"
			and recruited.recruit_settlement_id == "SETTLEMENT_VILLAGE"
			and recruited.origin_faction_id == "FACTION_A",
		"招募入口统一记录首次加入来源"
	)
	recruited.record_initial_recruitment(
		960.0, "adventurer_recruitment", "SETTLEMENT_OTHER", "FACTION_B"
	)
	_check(
		recruited.joined_at_game_time == 120.0
			and recruited.recruit_source == "fief_recruitment"
			and recruited.recruit_settlement_id == "SETTLEMENT_VILLAGE"
			and recruited.origin_faction_id == "FACTION_A",
		"重新加入不覆盖原始履历"
	)

	# 持久化往返保留统计。
	var payload: Dictionary = target.to_dict()
	payload["battles_participated"] = 7
	payload["kills"] = 11
	var restored := UnitData.from_dict(payload)
	_check(restored.battles_participated == 7, "存档读取保留参战场次")
	_check(restored.kills == 11, "存档读取保留击杀数")

	# 旧存档没有履历字段：安全默认为 0，不推断历史。
	var legacy := UnitData.from_dict({
		"unit_id": "UNIT_LEGACY",
		"config_id": "infantry_militia",
		"max_hp": 50,
		"current_hp": 50,
	})
	_check(legacy.battles_participated == 0, "旧存档参战场次默认为 0")
	_check(legacy.kills == 0, "旧存档击杀数默认为 0")


func _create_enemy_party(party_name: String, unit_count: int) -> PartyData:
	var militia: UnitConfig = load(MILITIA_PATH) as UnitConfig
	var party := _context.party_manager.create_party(
		WorldInitializer.BANDIT_FACTION_ID,
		_player.world_position + Vector2(60.0, 0.0),
		party_name,
		PartyData.PartyKind.BANDIT
	)
	for i: int in range(unit_count):
		var unit := _context.unit_manager.create_unit(
			militia, WorldInitializer.BANDIT_FACTION_ID
		)
		_context.party_manager.add_member(party.party_id, unit.unit_id)
	return party


func _kill_side(session: BattleSession, side_index: int) -> void:
	for unit_id: String in session.get_side_unit_ids(side_index):
		var state := session.get_unit_state(unit_id)
		if state != null:
			state.battle_hp = 0
			state.alive = false


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[history] OK: %s" % message)
	else:
		_failed = true
		push_error("[history] FAIL: %s" % message)


func _cleanup() -> void:
	if _context != null and _context.battle_manager.current_battle != null:
		_context.battle_manager.abort_battle(
			_context.battle_manager.current_battle.battle_id
		)
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	if is_instance_valid(_context):
		_context.queue_free()
