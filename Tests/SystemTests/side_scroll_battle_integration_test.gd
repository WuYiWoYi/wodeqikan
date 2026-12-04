extends Node
## 横板战斗接入验收（阶段 5）：
## 场景路由、100 人规模、编队不重复、战斗结束与结果写回。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . res://Tests/SystemTests/side_scroll_battle_integration_test.tscn

const TARGET_PLAYER_UNITS: int = 100

var _failed: bool = false
var _context: WorldContext = null
var _battle_scene: SideScrollBattleScene = null
var _session: BattleSession = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[side_scroll_integration] 测试失败")
		get_tree().quit(1)
	else:
		print("[side_scroll_integration] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)

	# 普通入口路由到横板场景；旧场景文件保留。
	_check(
		ResourceLoader.exists(SceneManager.FORMATION_BATTLE_SCENE),
		"编队战斗场景文件存在"
	)
	_check(
		ResourceLoader.exists(SceneManager.SIDE_SCROLL_BATTLE_SCENE),
		"横板战斗场景文件仍保留"
	)
	_check(
		ResourceLoader.exists(SceneManager.SIDE_SCROLL_VILLAGE_SCENE),
		"横板村庄场景文件仍保留"
	)
	_check(
		WorldInitializer.DEFAULT_VILLAGE_SCENE_PATH
			== SceneManager.VILLAGE_SCENE,
		"默认村庄入口恢复原有村庄"
	)

	_context = WorldContext.new()
	_context.name = "SideScrollIntegrationTestContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	WorldInitializer.spawn_transient_map_parties(_context, false)
	if not _context.is_valid_world():
		return
	_context.battle_manager.set_wounded_config(null)
	var player := _context.get_player_party()
	var enemy := _find_party_by_name(WorldInitializer.TEST_ENEMY_PARTY_NAME)
	_check(player != null and enemy != null, "双方部队存在")
	if player == null or enemy == null:
		return

	# 扩充到 100 人，验证大规模下编队与战斗流程不复制/不丢兵。
	var config := _pick_fill_config(player)
	_check(config != null, "找到可扩充的兵种配置")
	if config != null:
		while player.member_unit_ids.size() < TARGET_PLAYER_UNITS:
			var unit := _context.unit_manager.create_unit(
				config, player.faction_id
			)
			if unit == null:
				break
			if not _context.party_manager.add_member(player.party_id, unit.unit_id):
				break
	_check(
		player.member_unit_ids.size() == TARGET_PLAYER_UNITS,
		"玩家部队扩充到 %d 人" % TARGET_PLAYER_UNITS
	)

	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id
	_session = _context.battle_manager.start_battle(
		[player.party_id], [enemy.party_id], enemy.world_position
	)
	_check(_session != null, "创建战斗会话")
	if _session == null:
		return

	var packed := load(SceneManager.FORMATION_BATTLE_SCENE) as PackedScene
	_battle_scene = packed.instantiate() as FormationBattleScene
	add_child(_battle_scene)
	await get_tree().process_frame
	await get_tree().process_frame
	_battle_scene.set_result_delay_enabled(false)

	_check(
		_battle_scene.get_actor_count()
			== player.member_unit_ids.size() + enemy.member_unit_ids.size(),
		"百人规模下生成全部参战士兵"
	)
	var side_ids: Array[String] = _session.get_side_unit_ids(0)
	_check(
		side_ids.size() == player.member_unit_ids.size(),
		"战斗侧单位数量与玩家部队一致"
	)

	# 部署并开战。
	var model := _battle_scene.get_player_formation_model()
	_check(model != null, "生成玩家编队模型")
	if model == null:
		return
	var deploy_index: int = 0
	for formation: BattleFormationData in model.get_active_formations():
		if not formation.has_members():
			continue
		_battle_scene.select_slot(formation.slot_index)
		_check(
			_battle_scene.try_deploy_selected_at(
				_deployment_point(deploy_index)
			),
			"部署百人编队 %d" % (formation.slot_index + 1)
		)
		deploy_index += 1
	_check(model.all_member_formations_deployed(), "百人编队全部部署")
	_check(_battle_scene.start_battle_phase(), "百人规模可以开始战斗")

	# 编队成员覆盖全部士兵且无重复。
	var seen: Dictionary = {}
	var duplicate_found: bool = false
	for formation: BattleFormationData in model.get_active_formations():
		for unit_id: String in formation.member_unit_ids():
			if seen.has(unit_id):
				duplicate_found = true
			seen[unit_id] = true
	_check(not duplicate_found, "百人编队没有重复士兵")
	_check(
		seen.size() == player.member_unit_ids.size(),
		"百人编队覆盖全部玩家士兵"
	)

	# 击溃全部敌人，走现有战斗结束与结果生成流程。
	for unit_id: String in _session.get_side_unit_ids(1):
		var controller := _battle_scene.get_controller(unit_id)
		if controller != null and controller.is_alive():
			controller.apply_damage(999999)
	for _frame: int in range(4):
		await get_tree().physics_frame
	var result := _battle_scene.get_result_data()
	_check(result != null, "战斗结束生成结果数据")
	if result != null:
		_check(result.player_won, "玩家方获胜")
		_check(
			result.get_party_casualties(enemy.party_id) > 0,
			"结果记录敌方伤亡"
		)

	# 走正式结算入口，验证写回后玩家部队不重复、不丢兵。
	var result_code: int = int(result.result_code) if result != null else 0
	var finished: bool = _context.battle_manager.finish_battle(
		_session.battle_id, result_code
	)
	_check(finished, "战斗结算成功")
	var member_ids: Array[String] = _context.party_manager.get_member_ids(
		player.party_id
	)
	var player_seen: Dictionary = {}
	var player_duplicate: bool = false
	for unit_id: String in member_ids:
		if player_seen.has(unit_id):
			player_duplicate = true
		player_seen[unit_id] = true
	_check(not player_duplicate, "结算后玩家部队没有重复成员")
	_check(
		member_ids.size() == TARGET_PLAYER_UNITS,
		"结算后玩家部队人数不变"
	)
	_check(
		_context.party_manager.get_member_ids(enemy.party_id).is_empty(),
		"被击溃的敌方部队成员已清理"
	)


## 旧战场左侧半场的 3×3 部署网格，间距与编队最小间距一致。
func _deployment_point(index: int) -> Vector2:
	const COLUMNS: int = 3
	const START_X: float = 250.0
	const START_Y: float = 250.0
	const STEP: float = 170.0
	@warning_ignore("integer_division")
	var row: int = index / COLUMNS
	var column: int = index % COLUMNS
	return Vector2(
		START_X + float(column) * STEP,
		START_Y + float(row) * STEP
	)


func _pick_fill_config(player: PartyData) -> UnitConfig:
	for unit_id: String in player.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit != null and not unit.is_player_character:
			var config := _context.unit_manager.get_unit_config(unit.config_id)
			if config != null:
				return config
	var leader := _context.party_manager.get_leader_unit(player.party_id)
	if leader != null:
		return _context.unit_manager.get_unit_config(leader.config_id)
	return null


func _find_party_by_name(party_name: String) -> PartyData:
	for party: PartyData in _context.party_manager.get_all_parties():
		if party.party_name == party_name:
			return party
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[side_scroll_integration] OK: %s" % message)
	else:
		_failed = true
		push_error("[side_scroll_integration] FAIL: %s" % message)


func _cleanup() -> void:
	if _context != null and _session != null \
			and _context.battle_manager.current_battle == _session:
		_context.battle_manager.abort_battle(_session.battle_id)
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	if is_instance_valid(_battle_scene):
		_battle_scene.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
