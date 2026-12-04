extends Node
## 战斗地图扩容 + 战前编队衔接测试：
## 战场为 3600×2048、编队部署坐标落在新战场、开始战斗后镜头平滑聚焦。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . res://Tests/SystemTests/formation_battle_test.tscn

var _failed: bool = false
var _context: WorldContext = null
var _battle_scene: FormationBattleScene = null
var _session: BattleSession = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[formation_battle] 测试失败")
		get_tree().quit(1)
	else:
		print("[formation_battle] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)

	_context = WorldContext.new()
	_context.name = "FormationBattleTestContext"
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
		_battle_scene.battlefield_size == BattleScene.BATTLEFIELD_SIZE,
		"战斗地图扩大到 3600×2048"
	)
	_check(_battle_scene.is_prebattle(), "保留战前编队阶段")
	_check(
		_battle_scene.get_actor_count()
			== player.member_unit_ids.size() + enemy.member_unit_ids.size(),
		"战前生成全部参战士兵"
	)

	# 编队成员仍唯一覆盖全部玩家士兵。
	var model := _battle_scene.get_player_formation_model()
	_check(model != null, "生成玩家编队模型")
	if model == null:
		return
	var seen: Dictionary = {}
	var duplicate_found: bool = false
	for formation: BattleFormationData in model.get_active_formations():
		for unit_id: String in formation.member_unit_ids():
			if seen.has(unit_id):
				duplicate_found = true
			seen[unit_id] = true
	_check(not duplicate_found, "编队成员不重复")
	_check(
		seen.size() == player.member_unit_ids.size(),
		"编队覆盖全部玩家士兵"
	)

	# 在旧战场左侧半场部署，位置应直接映射到旧战场坐标。
	var deploy_index: int = 0
	for formation: BattleFormationData in model.get_active_formations():
		if not formation.has_members():
			continue
		_battle_scene.select_slot(formation.slot_index)
		_check(
			_battle_scene.try_deploy_selected_at(
				_deployment_point(deploy_index)
			),
			"旧战场合法位置部署编队 %d" % (formation.slot_index + 1)
		)
		deploy_index += 1
	_check(model.all_member_formations_deployed(), "全部有成员编队完成部署")

	var centers: Array[Vector2] = []
	for formation: BattleFormationData in model.get_active_formations():
		if not formation.has_members():
			continue
		centers.append(formation.center)
		_check(
			formation.center.x < _battle_scene.battlefield_size.x * 0.5,
			"玩家编队位于旧战场左侧半场"
		)
		var average := Vector2.ZERO
		var count: int = 0
		for unit_id: String in formation.member_unit_ids():
			var state := _session.get_unit_state(unit_id)
			if state != null and state.alive:
				average += state.battle_position
				count += 1
		if count > 0:
			average /= float(count)
			_check(
				average.distance_to(formation.center) < 400.0,
				"编队士兵靠近部署中心"
			)
	_check(_centers_distinct(centers), "不同编队保持相互区分")

	# 开始战斗前记录镜头，触发一次平滑过渡。
	var camera_rig := _battle_scene.get_camera_rig()
	_check(camera_rig != null, "存在战斗镜头")
	if camera_rig == null:
		return
	var camera_before: Vector2 = camera_rig.get_camera_position()
	_check(_battle_scene.start_battle_phase(), "开始正式战斗")
	_check(not _battle_scene.is_prebattle(), "进入正式战斗阶段")
	_check(camera_rig.is_focus_transition_active(), "开始战斗触发镜头过渡")
	_check(
		camera_rig.get_camera_position().is_equal_approx(camera_before),
		"过渡开始时不瞬移镜头"
	)
	# physics_frame 在节点 _physics_process 之前发出，等待两帧确保过渡已推进。
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(
		camera_rig.get_focus_transition_progress() > 0.0
			and camera_rig.get_focus_transition_progress() < 1.0,
		"镜头过渡按时间推进"
	)

	# 过渡尚未结束时切换操控角色，最终镜头应跟随最新控制目标。
	var mid_transition_replacement: UnitController = _find_other_ally(
		_battle_scene.get_controlled_unit_id()
	)
	_check(mid_transition_replacement != null, "找到可切换的友方单位")
	if mid_transition_replacement != null:
		_battle_scene.call("_set_controlled_controller", mid_transition_replacement)

	# 过渡结束后恢复跟随当前玩家操控角色与默认缩放。
	for _frame: int in range(75):
		await get_tree().physics_frame
	_check(not camera_rig.is_focus_transition_active(), "镜头过渡自动结束")
	_check(
		is_equal_approx(camera_rig.get_zoom_factor(), 1.0),
		"过渡后恢复默认战斗缩放倍率"
	)
	var controlled_id: String = _battle_scene.get_controlled_unit_id()
	_check(not controlled_id.is_empty(), "正式战斗分配玩家控制单位")
	if mid_transition_replacement != null:
		_check(
			controlled_id == mid_transition_replacement.unit_id,
			"过渡期间控制权转移保持最新目标"
		)
	var controlled: UnitController = _battle_scene.get_controller(controlled_id)
	if controlled != null:
		_check(
			camera_rig.get_camera_position().distance_to(
				controlled.get_position() + _battle_scene.camera_follow_offset
			) < 120.0,
			"镜头聚焦玩家操控角色"
		)

	# 切换操控角色后镜头按原有规则跟随新目标。
	var replacement := _find_other_ally(controlled_id)
	if replacement != null:
		_battle_scene.call("_set_controlled_controller", replacement)
		for _frame: int in range(40):
			await get_tree().physics_frame
		_check(
			camera_rig.get_camera_position().distance_to(
				replacement.get_position() + _battle_scene.camera_follow_offset
			) < 160.0,
			"切换操控角色后镜头继续跟随新角色"
		)


func _deployment_point(index: int) -> Vector2:
	const COLUMNS: int = 3
	const START_X: float = 250.0
	const START_Y: float = 300.0
	const STEP: float = 170.0
	@warning_ignore("integer_division")
	var row: int = index / COLUMNS
	var column: int = index % COLUMNS
	return Vector2(
		START_X + float(column) * STEP,
		START_Y + float(row) * STEP
	)


func _centers_distinct(centers: Array[Vector2]) -> bool:
	for i: int in range(centers.size()):
		for j: int in range(i + 1, centers.size()):
			if centers[i].distance_to(centers[j]) < 60.0:
				return false
	return true


func _find_other_ally(excluded_unit_id: String) -> UnitController:
	for unit_id: String in _session.get_side_unit_ids(0):
		if unit_id == excluded_unit_id:
			continue
		var controller: UnitController = _battle_scene.get_controller(unit_id)
		if controller != null and controller.is_alive():
			return controller
	return null


func _find_party_by_name(party_name: String) -> PartyData:
	for party: PartyData in _context.party_manager.get_all_parties():
		if party.party_name == party_name:
			return party
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[formation_battle] OK: %s" % message)
	else:
		_failed = true
		push_error("[formation_battle] FAIL: %s" % message)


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
