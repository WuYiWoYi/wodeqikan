extends Node
## 横板战斗（阶段 1）测试：加宽战场、左右部署、战前自由镜头/缩放、
## 开始战斗后恢复玩家控制与镜头跟随。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . res://Tests/SystemTests/side_scroll_battle_test.tscn

var _failed: bool = false
var _context: WorldContext = null
var _battle_scene: SideScrollBattleScene = null
var _session: BattleSession = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[side_scroll_battle] 测试失败")
		get_tree().quit(1)
	else:
		print("[side_scroll_battle] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)

	_context = WorldContext.new()
	_context.name = "SideScrollBattleTestContext"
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

	var packed := load(
		"res://Scenes/Battle/side_scroll_battle.tscn"
	) as PackedScene
	_battle_scene = packed.instantiate() as SideScrollBattleScene
	add_child(_battle_scene)
	await get_tree().process_frame
	await get_tree().process_frame

	_check(_battle_scene.is_prebattle(), "进入战前阶段")
	_check(
		_battle_scene.battlefield_size.x > BattleScene.BATTLEFIELD_WIDTH,
		"横板战场横向明显加宽"
	)
	_check(
		_battle_scene.get_actor_count()
			== player.member_unit_ids.size() + enemy.member_unit_ids.size(),
		"战前生成全部参战士兵"
	)
	_check(
		_battle_scene.get_camera_rig() != null
			and _battle_scene.get_camera_rig().is_free_mode(),
		"战前镜头为自由视角"
	)
	_check(
		is_equal_approx(
			_battle_scene.get_camera_rig().get_zoom_factor(), 1.0
		),
		"战前默认缩放倍率为 1"
	)

	# 友方在左、敌方在右。
	var ally_x: float = 0.0
	var enemy_x: float = 0.0
	for unit_id: String in _session.get_side_unit_ids(0):
		ally_x += _session.get_unit_state(unit_id).battle_position.x
	for unit_id: String in _session.get_side_unit_ids(1):
		enemy_x += _session.get_unit_state(unit_id).battle_position.x
	ally_x /= float(maxi(1, _session.get_side_unit_ids(0).size()))
	enemy_x /= float(maxi(1, _session.get_side_unit_ids(1).size()))
	_check(ally_x < enemy_x, "友方部署在左侧、敌方部署在右侧")
	_check(
		ally_x < _battle_scene.battlefield_size.x * 0.5
			and enemy_x > _battle_scene.battlefield_size.x * 0.5,
		"双方分别位于各自的半场"
	)

	# 战前 WASD 只移动镜头，不移动士兵。
	var camera_before: Vector2 = _battle_scene.get_camera_position()
	_battle_scene.set_test_prebattle_camera_input(Vector2.RIGHT, true)
	for i: int in range(4):
		await get_tree().physics_frame
	_battle_scene.set_test_prebattle_camera_input(Vector2.ZERO, false)
	_check(
		_battle_scene.get_camera_position().x > camera_before.x,
		"战前 WASD 移动镜头"
	)
	var ally_before: Vector2 = _session.get_unit_state(
		_session.get_side_unit_ids(0)[0]
	).battle_position
	await get_tree().physics_frame
	_check(
		_session.get_unit_state(
			_session.get_side_unit_ids(0)[0]
		).battle_position == ally_before,
		"战前镜头移动不改变士兵位置"
	)

	# 滚轮缩放。
	var zoom_before: float = _battle_scene.get_camera_rig().get_zoom_factor()
	_battle_scene.zoom_camera_steps(1)
	_check(
		_battle_scene.get_camera_rig().get_zoom_factor() > zoom_before,
		"滚轮放大镜头"
	)
	_battle_scene.zoom_camera_steps(-2)
	_check(
		_battle_scene.get_camera_rig().get_zoom_factor() < zoom_before,
		"滚轮缩小镜头"
	)

	# 战前编队：自动创建的编队覆盖全部玩家士兵且无重复。
	var player_model := _battle_scene.get_player_formation_model()
	_check(player_model != null, "生成玩家编队模型")
	if player_model != null:
		var seen: Dictionary = {}
		var duplicate_found: bool = false
		var total_members: int = 0
		for formation: BattleFormationData in player_model.get_active_formations():
			for unit_id: String in formation.member_unit_ids():
				if seen.has(unit_id):
					duplicate_found = true
				seen[unit_id] = true
				total_members += 1
		_check(not duplicate_found, "编队成员不重复")
		_check(
			seen.size() == player.member_unit_ids.size()
				and total_members == player.member_unit_ids.size(),
			"自动编队覆盖全部玩家士兵"
		)
		var role_counts: Dictionary = {}
		for unit_id: String in player.member_unit_ids:
			var unit := _context.unit_manager.get_unit(unit_id)
			if unit == null:
				continue
			var role := SideScrollFormationModel.classify_unit(unit)
			role_counts[role] = int(role_counts.get(role, 0)) + 1
		for role_value: Variant in role_counts.keys():
			var role: int = int(role_value)
			_check(
				player_model.role_total(role) == int(role_counts[role]),
				"角色 %s 总人数与部队一致" % BattleFormationData.role_display_name(role)
			)

		# 未部署时不能开始战斗。
		var prebattle_start_button := _battle_scene.get_start_battle_button()
		_check(prebattle_start_button != null, "提供开始战斗按钮")
		if prebattle_start_button != null:
			prebattle_start_button.pressed.emit()
			await get_tree().process_frame
		_check(_battle_scene.is_prebattle(), "存在未部署编队时不能开始战斗")

		# 数字键选择 + 点击战场部署所有有成员的编队。
		var deploy_x: float = 520.0
		for formation: BattleFormationData in player_model.get_active_formations():
			if not formation.has_members():
				continue
			_battle_scene.select_slot(formation.slot_index)
			_check(
				_battle_scene.get_selected_slot() == formation.slot_index,
				"可以选择编队槽位 %d" % (formation.slot_index + 1)
			)
			_check(
				_battle_scene.try_deploy_selected_at(
					Vector2(deploy_x, SideScrollBattleScene.GROUND_Y)
				),
				"合法区域可以部署编队 %d" % (formation.slot_index + 1)
			)
			deploy_x += 260.0
		_check(
			player_model.all_member_formations_deployed(),
			"全部有成员的编队完成部署"
		)

	# 开始战斗：恢复正式战斗与玩家控制。
	var start_button := _battle_scene.get_start_battle_button()
	if start_button != null:
		start_button.pressed.emit()
	await get_tree().physics_frame
	_check(not _battle_scene.is_prebattle(), "点击开始后进入正式战斗")
	_check(
		not _battle_scene.get_camera_rig().is_free_mode(),
		"正式战斗镜头切回跟随"
	)

	var controlled_id: String = _battle_scene.get_controlled_unit_id()
	_check(not controlled_id.is_empty(), "正式战斗分配玩家控制单位")
	var controlled := _battle_scene.get_controller(controlled_id)
	if controlled != null:
		var position_before: Vector2 = controlled.get_position()
		_battle_scene.set_test_player_input(Vector2.RIGHT, true)
		for i: int in range(3):
			await get_tree().physics_frame
		_battle_scene.set_test_player_input(Vector2.ZERO, false)
		_check(
			controlled.get_position().x > position_before.x,
			"正式战斗中玩家角色可正常移动"
		)


func _find_party_by_name(party_name: String) -> PartyData:
	for party: PartyData in _context.party_manager.get_all_parties():
		if party.party_name == party_name:
			return party
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[side_scroll_battle] OK: %s" % message)
	else:
		_failed = true
		push_error("[side_scroll_battle] FAIL: %s" % message)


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
