extends Node
## 横板战斗 AI 测试（阶段 4）：左右推进、避免友方重叠、近战接敌、
## 远程站定与箭矢方向、骑兵移动。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . res://Tests/SystemTests/side_scroll_battle_ai_test.tscn

var _failed: bool = false
var _context: WorldContext = null
var _battle_scene: SideScrollBattleScene = null
var _session: BattleSession = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[side_scroll_ai] 测试失败")
		get_tree().quit(1)
	else:
		print("[side_scroll_ai] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)

	_context = WorldContext.new()
	_context.name = "SideScrollAiTestContext"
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

	# 按固定横向位置部署玩家全部有成员编队。
	var model := _battle_scene.get_player_formation_model()
	_check(model != null, "生成玩家编队模型")
	if model == null:
		return
	var deploy_x: float = 480.0
	for formation: BattleFormationData in model.get_active_formations():
		if not formation.has_members():
			continue
		_battle_scene.select_slot(formation.slot_index)
		_check(
			_battle_scene.try_deploy_selected_at(
				Vector2(deploy_x, SideScrollBattleScene.GROUND_Y)
			),
			"部署玩家编队 %d" % (formation.slot_index + 1)
		)
		deploy_x += 260.0
	_check(model.all_member_formations_deployed(), "玩家编队全部部署")
	_check(_battle_scene.start_battle_phase(), "开始正式战斗")

	# 记录开局位置。
	var ally_positions: Dictionary = {}
	var enemy_positions: Dictionary = {}
	for unit_id: String in _session.get_side_unit_ids(0):
		ally_positions[unit_id] = _session.get_unit_state(unit_id).battle_position
	for unit_id: String in _session.get_side_unit_ids(1):
		enemy_positions[unit_id] = _session.get_unit_state(unit_id).battle_position

	# 左右推进：友方向右、敌方向左。
	for _frame: int in range(90):
		await get_tree().physics_frame

	var ally_advanced: bool = false
	for unit_id: String in ally_positions.keys():
		var controller := _battle_scene.get_controller(unit_id)
		if controller != null and controller.is_alive() \
				and controller.get_position().x > (ally_positions[unit_id] as Vector2).x + 5.0:
			ally_advanced = true
			break
	var enemy_advanced: bool = false
	for unit_id: String in enemy_positions.keys():
		var controller := _battle_scene.get_controller(unit_id)
		if controller != null and controller.is_alive() \
				and controller.get_position().x < (enemy_positions[unit_id] as Vector2).x - 5.0:
			enemy_advanced = true
			break
	_check(ally_advanced, "友方 AI 向右侧敌方推进")
	_check(enemy_advanced, "敌方 AI 向左侧友方推进")

	# 友方之间保持最小间距，避免叠在同一点。
	var overlap_found: bool = false
	var ally_ids: Array[String] = _session.get_side_unit_ids(0)
	for i: int in range(ally_ids.size()):
		var a := _battle_scene.get_controller(ally_ids[i])
		if a == null or not a.is_alive():
			continue
		for j: int in range(i + 1, ally_ids.size()):
			var b := _battle_scene.get_controller(ally_ids[j])
			if b == null or not b.is_alive():
				continue
			if a.get_position().distance_to(b.get_position()) < 18.0:
				overlap_found = true
				break
		if overlap_found:
			break
	_check(not overlap_found, "友方单位之间没有严重重叠")

	# 骑兵：骑乘单位具备独立移动速度并能向敌方推进。
	# 手动 tick 隔离其他单位，避免骑兵被玩家控制或近身交战影响位移断言。
	var cavalry := _find_player_controller(
		func(controller: UnitController) -> bool:
			return controller.unit_data != null and controller.unit_data.is_mounted
	)
	_check(cavalry != null, "存在友方骑兵")
	if cavalry != null:
		_check(
			cavalry.get_battle_move_speed() > cavalry.unit_data.move_speed * 0.6,
			"骑兵使用骑乘战斗移动速度"
		)
		var cavalry_bait := _find_side_controller(
			1,
			func(controller: UnitController) -> bool:
				return controller.is_alive()
		)
		if cavalry_bait != null:
			_battle_scene.set_physics_process(false)
			cavalry.set_player_controlled(false)
			cavalry_bait.state.battle_position = (
				cavalry.get_position() + Vector2(600.0, 0.0)
			)
			var cavalry_enemies: Array[UnitController] = [cavalry_bait]
			var cavalry_x: float = cavalry.get_position().x
			for _tick: int in range(30):
				cavalry.tick(1.0 / 60.0, cavalry_enemies)
			_check(
				cavalry.get_position().x > cavalry_x + 5.0,
				"骑兵向敌方推进"
			)
			_battle_scene.set_physics_process(true)

	# 近战：把一名友方步兵放到敌人身边，确认接敌并造成伤害。
	var melee := _find_player_controller(
		func(controller: UnitController) -> bool:
			return (
				not controller.is_ranged_unit()
				and (controller.unit_data == null or not controller.unit_data.is_mounted)
			)
	)
	var melee_target := _nearest_enemy(melee)
	_check(melee != null and melee_target != null, "存在近战友方与敌方目标")
	if melee != null and melee_target != null:
		# 把单个敌人移到友方队列旁，避免测试单位被敌方整队围住连续僵直。
		melee_target.state.battle_position = (
			melee.get_position() + Vector2(70.0, 0.0)
		)
		var hp_before: int = melee_target.state.battle_hp
		for _frame: int in range(75):
			await get_tree().physics_frame
		_check(
			melee_target.state.battle_hp < hp_before,
			"近战单位接敌后造成伤害"
		)

	# 远程：让一名友方弓箭手面对贴脸敌人，确认后撤、射击且箭矢朝右。
	# 暂停场景后手动 tick，隔离其他单位移动与伤害；
	# 先空转足够时间消耗此前可能的射击冷却，避免 3 秒冷却干扰断言。
	var archer := _find_player_controller(
		func(controller: UnitController) -> bool:
			return controller.is_ranged_unit()
	)
	var archer_bait := _find_side_controller(
		1,
		func(controller: UnitController) -> bool:
			return controller.is_alive()
	)
	_check(archer != null and archer_bait != null, "存在友方远程单位与敌方目标")
	if archer != null and archer_bait != null:
		_battle_scene.set_physics_process(false)
		archer.set_player_controlled(false)
		var no_enemies: Array[UnitController] = []
		for _tick: int in range(220):
			archer.tick(1.0 / 60.0, no_enemies)
		var manager: Variant = _battle_scene.get_projectile_manager()
		if manager != null:
			manager.clear()
		archer_bait.state.battle_position = archer.get_position() + Vector2(60.0, 0.0)
		var distance_before: float = archer.get_position().distance_to(
			archer_bait.get_position()
		)
		var enemies_of_archer: Array[UnitController] = [archer_bait]
		var saw_arrow: bool = false
		var rightward_arrow: bool = false
		for _tick: int in range(40):
			archer.tick(1.0 / 60.0, enemies_of_archer)
			for arrow_value: Variant in _get_arrows():
				var arrow := arrow_value as ArrowProjectile
				if arrow == null:
					continue
				saw_arrow = true
				if arrow.get_target_ground().x \
						> arrow.get_ground_position().x + 10.0:
					rightward_arrow = true
		var distance_after: float = archer.get_position().distance_to(
			archer_bait.get_position()
		)
		_check(saw_arrow, "远程单位在射程内发射箭矢")
		_check(rightward_arrow, "友方箭矢朝右侧敌人飞行")
		_check(
			distance_after > distance_before + 5.0,
			"远程单位与贴脸敌人保持距离"
		)
		_battle_scene.set_physics_process(true)


func _find_player_controller(
	predicate: Callable
) -> UnitController:
	for unit_id: String in _session.get_side_unit_ids(0):
		var controller := _battle_scene.get_controller(unit_id)
		if controller != null and controller.is_alive() and bool(predicate.call(controller)):
			return controller
	return null


func _find_side_controller(
	side_index: int, predicate: Callable
) -> UnitController:
	for unit_id: String in _session.get_side_unit_ids(side_index):
		var controller := _battle_scene.get_controller(unit_id)
		if controller != null and controller.is_alive() and bool(predicate.call(controller)):
			return controller
	return null


func _nearest_enemy(controller: UnitController) -> UnitController:
	if controller == null:
		return null
	var best: UnitController = null
	var best_distance: float = INF
	for unit_id: String in _session.get_side_unit_ids(1):
		var enemy := _battle_scene.get_controller(unit_id)
		if enemy == null or not enemy.is_alive():
			continue
		var distance: float = controller.get_position().distance_to(
			enemy.get_position()
		)
		if distance < best_distance:
			best_distance = distance
			best = enemy
	return best


func _active_arrow_count() -> int:
	var manager: Variant = _battle_scene.get_projectile_manager()
	if manager == null:
		return 0
	return int(manager.get_active_count())


func _get_arrows() -> Array:
	var manager: Variant = _battle_scene.get_projectile_manager()
	if manager == null:
		return []
	return manager.get_arrows()


func _find_party_by_name(party_name: String) -> PartyData:
	for party: PartyData in _context.party_manager.get_all_parties():
		if party.party_name == party_name:
			return party
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[side_scroll_ai] OK: %s" % message)
	else:
		_failed = true
		push_error("[side_scroll_ai] FAIL: %s" % message)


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
