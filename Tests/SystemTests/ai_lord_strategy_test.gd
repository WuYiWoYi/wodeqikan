extends Node
## NPC 领主战略决策系统测试：
## - 性格配置加载与权重差异；
## - 战争时期筛选敌方封地并保持目标；
## - 家族领地受威胁时优先防御，威胁消失后结束任务；
## - 被明显更强的敌军追击时进入撤退；
## - 玩家领主不受 NPC 战略 AI 控制。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/ai_lord_strategy_test.tscn

const MILITIA_PATH: String = "res://Data/Units/infantry_militia.tres"

var _failed: bool = false
var _context: WorldContext = null
var _militia: UnitConfig = null
var _leader: LordData = null
var _leader_party: PartyData = null
var _bari: SettlementData = null
var _reserve_lord: LordData = null
var _reserve_party: PartyData = null


func _ready() -> void:
	_run()
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	if _failed:
		push_error("[lord-strategy] 测试失败")
		get_tree().quit(1)
	else:
		print("[lord-strategy] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	TimeManager.world_elapsed_seconds = 0.0

	_context = WorldContext.new()
	_context.name = "LordStrategyTestContext"
	add_child(_context)
	if not WorldInitializer.create_new_world(_context):
		_check(false, "初始化世界")
		return
	if not _context.is_valid_world():
		return
	_militia = load(MILITIA_PATH) as UnitConfig
	if _militia == null:
		_check(false, "加载兵种配置")
		return
	if not _prepare_bari_fixture():
		return

	_test_personality_configs()
	_test_player_lord_not_controlled()
	_test_war_attack_selection()
	_test_attack_target_retention()
	_test_peace_clears_attack()
	_test_defense_priority()
	_test_defense_ends_after_threat_gone()
	_test_support_ally_battle()
	_test_retreat_from_stronger_pursuer()

	_context.queue_free()


func _prepare_bari_fixture() -> bool:
	_bari = _find_settlement(WorldInitializer.BARI_VILLAGE_NAME)
	var bari_lords: Array[LordData] = []
	for lord: LordData in _context.lord_manager.get_all_lords():
		if lord == null or lord.is_player_lord:
			continue
		var noble := lord as NobleData
		if noble != null and noble.house_id == WorldInitializer.HOUSE_BARI_ID:
			bari_lords.append(lord)
	if _bari == null or bari_lords.size() < 2:
		_check(false, "巴里领主/村庄存在")
		return false
	_leader = bari_lords[0]
	_reserve_lord = bari_lords[1]
	_leader_party = _context.party_manager.get_party(_leader.party_id)
	_reserve_party = _context.party_manager.get_party(_reserve_lord.party_id)
	if _leader_party == null or _reserve_party == null:
		_check(false, "巴里领主部队存在")
		return false
	_add_units(_leader_party, 12)
	_add_units(_reserve_party, 12)
	_leader_party.world_position = _bari.world_position
	_leader_party.target_position = _bari.world_position
	_leader_party.movement_state = PartyData.MovementState.IDLE
	_reserve_party.world_position = _bari.world_position + Vector2(20.0, 0.0)
	_reserve_party.target_position = _reserve_party.world_position
	_reserve_party.movement_state = PartyData.MovementState.IDLE
	# 测试固定检查指定领主；同家族其他领主也会响应同一威胁，
	# 临时放宽防御名额，避免目标分散把该领主排除在外。
	_context.ai_manager._strategy_config.max_defenders_per_settlement = 999
	return true


func _test_personality_configs() -> void:
	_check(not _leader.personality_id.is_empty(), "新世界 NPC 领主拥有性格 ID")
	var aggressive := LordData.new()
	aggressive.personality_id = "AGGRESSIVE"
	var cautious := LordData.new()
	cautious.personality_id = "CAUTIOUS"
	var aggressive_ratio: float = _context.ai_manager._effective_attack_ratio(
		aggressive
	)
	var cautious_ratio: float = _context.ai_manager._effective_attack_ratio(
		cautious
	)
	_check(
		aggressive_ratio < cautious_ratio,
		"好战领主的进攻兵力要求低于谨慎领主"
	)


func _test_player_lord_not_controlled() -> void:
	var player_lord := _context.get_player_lord()
	if player_lord == null:
		_check(false, "存在玩家领主")
		return
	var before_state: String = player_lord.current_state
	var before_goal: String = player_lord.current_goal
	_context.ai_manager._tick_lord_strategic()
	_check(
		player_lord.current_state == before_state
		and player_lord.current_goal == before_goal,
		"玩家领主不被 NPC 战略 AI 改写"
	)


func _test_war_attack_selection() -> void:
	_check(
		_context.kingdom_manager.declare_war(
			WorldInitializer.KINGDOM_BURKNANIA_ID,
			WorldInitializer.KINGDOM_FRANI_ID
		),
		"伯克纳与弗拉尼开战"
	)
	_context.ai_manager._tick_lord_strategic()
	_check(
		_leader.current_state == AIManager.LORD_STATE_ATTACKING
		and _leader.current_goal == AIManager.LORD_GOAL_ATTACK_SETTLEMENT,
		"战争期间巴里领主选择进攻目标"
	)
	var target := _context.settlement_manager.get_settlement(
		_leader.current_target_settlement_id
	)
	_check(target != null, "进攻目标地点存在")
	if target != null:
		_check(
			_context.faction_manager.get_house_relation(
				WorldInitializer.HOUSE_BARI_ID, target.owner_house_id
			) == FactionManager.Relation.HOSTILE,
			"进攻目标属于敌对势力"
		)


func _test_attack_target_retention() -> void:
	if _leader.current_state != AIManager.LORD_STATE_ATTACKING:
		return
	var target_id: String = _leader.current_target_settlement_id
	_context.ai_manager._tick_lord_strategic()
	_check(
		_leader.current_state == AIManager.LORD_STATE_ATTACKING
		and _leader.current_target_settlement_id == target_id,
		"目标仍有效时不频繁切换进攻目标"
	)


func _test_peace_clears_attack() -> void:
	_check(
		_context.kingdom_manager.end_war(
			WorldInitializer.KINGDOM_BURKNANIA_ID,
			WorldInitializer.KINGDOM_FRANI_ID
		),
		"伯克纳与弗拉尼停战"
	)
	_context.ai_manager._tick_lord_strategic()
	_check(
		_leader.current_state != AIManager.LORD_STATE_ATTACKING,
		"停战后不再保持进攻任务"
	)


func _test_defense_priority() -> void:
	var bandit := _context.party_manager.create_party(
		"FACTION_BANDIT",
		_bari.world_position + Vector2(40.0, 0.0),
		"测试袭扰队",
		PartyData.PartyKind.BANDIT
	)
	if bandit == null:
		_check(false, "创建封地威胁部队")
		return
	_add_units(bandit, 10)
	_context.ai_manager._tick_lord_strategic()
	_check(
		_leader.current_state == AIManager.LORD_STATE_DEFENDING
		and _leader.current_goal == AIManager.LORD_GOAL_DEFEND_SETTLEMENT
		and _leader.current_target_settlement_id == _bari.settlement_id,
		"家族封地受威胁时优先前往防御"
	)
	_context.party_manager.remove_party(bandit.party_id)


func _test_defense_ends_after_threat_gone() -> void:
	_context.ai_manager._tick_lord_strategic()
	_check(
		_leader.current_state != AIManager.LORD_STATE_DEFENDING,
		"威胁消失后结束防御任务"
	)


func _test_support_ally_battle() -> void:
	# 把领主移到远离封地的位置，确保防御不会抢先于友军支援。
	_leader_party.world_position = Vector2(5000.0, 5000.0)
	_leader_party.target_position = _leader_party.world_position
	_leader_party.movement_state = PartyData.MovementState.IDLE
	var ally := _context.party_manager.create_party(
		"FACTION_LOCAL",
		Vector2(5100.0, 5000.0),
		"测试巴里友军",
		PartyData.PartyKind.FAMILY
	)
	var enemy := _context.party_manager.create_party(
		"FACTION_BANDIT",
		Vector2(5100.0, 5000.0),
		"测试战斗敌军",
		PartyData.PartyKind.BANDIT
	)
	if ally == null or enemy == null:
		_check(false, "创建支援测试部队")
		return
	ally.family_id = WorldInitializer.FAMILY_BARI_ID
	_add_units(ally, 6)
	_add_units(enemy, 6)
	var battle := _context.battle_manager.start_battle(
		[ally.party_id], [enemy.party_id], Vector2(5100.0, 5000.0), true
	)
	if battle == null:
		_check(false, "创建离屏友军战斗")
		return
	_context.ai_manager._tick_lord_strategic()
	_check(
		_leader.current_state == AIManager.LORD_STATE_SUPPORTING
		and _leader.current_goal == AIManager.LORD_GOAL_SUPPORT_ALLY
		and _leader_party.battle_response_id == battle.battle_id,
		"附近同家族友军交战时前往支援"
	)
	_context.battle_manager.abort_battle(battle.battle_id)
	_context.party_manager.remove_party(ally.party_id)
	_context.party_manager.remove_party(enemy.party_id)
	_leader_party.world_position = _bari.world_position
	_leader_party.target_position = _bari.world_position
	_leader_party.movement_state = PartyData.MovementState.IDLE


func _test_retreat_from_stronger_pursuer() -> void:
	var pursuer := _context.party_manager.create_party(
		"FACTION_BANDIT",
		_leader_party.world_position + Vector2(80.0, 0.0),
		"测试强敌",
		PartyData.PartyKind.BANDIT
	)
	if pursuer == null:
		_check(false, "创建强敌部队")
		return
	_add_units(pursuer, 60)
	pursuer.attack_intent = true
	pursuer.current_target_id = _leader_party.party_id
	_leader.current_state = AIManager.LORD_STATE_ATTACKING
	_leader.current_goal = AIManager.LORD_GOAL_ATTACK_SETTLEMENT
	_leader.current_target_settlement_id = _bari.settlement_id
	_context.ai_manager._tick_lord_strategic()
	_check(
		_leader.current_state == AIManager.LORD_STATE_RETREATING,
		"被明显更强的敌军追击时进入撤退"
	)
	# 敌人远离后重新评估，不再停留在撤退状态。
	pursuer.attack_intent = false
	pursuer.world_position = Vector2(10.0, 10.0)
	_context.ai_manager._tick_lord_strategic()
	_check(
		_leader.current_state != AIManager.LORD_STATE_RETREATING,
		"威胁解除后结束撤退任务"
	)
	_context.party_manager.remove_party(pursuer.party_id)


func _add_units(party: PartyData, count: int) -> void:
	if party == null or _militia == null:
		return
	for i: int in range(count):
		var unit := _context.unit_manager.create_unit(
			_militia, party.faction_id, "", 2
		)
		if unit == null:
			continue
		if not _context.party_manager.add_member(party.party_id, unit.unit_id):
			_context.unit_manager.remove_unit(unit.unit_id)


func _find_settlement(display_name: String) -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement != null and settlement.display_name == display_name:
			return settlement
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[lord-strategy] OK: %s" % message)
	else:
		_failed = true
		push_error("[lord-strategy] FAIL: %s" % message)
