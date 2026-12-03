extends Node
## 大地图观测范围测试：圆形范围可见性、淡入淡出状态、全图视野开关与 DEBUG 瞬移。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/world_map_observation_visibility_test.tscn

const MAP_SCENE_PATH: String = "res://Scenes/WorldMap/world_map.tscn"

var _failed: bool = false
var _context: WorldContext = null
var _map: Node = null
var _player: PartyData = null
var _near_party: PartyData = null
var _far_party: PartyData = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[observation] 测试失败")
		get_tree().quit(1)
	else:
		print("[observation] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)

	_context = WorldContext.new()
	_context.name = "ObservationVisibilityTestContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id
	_player = _context.get_player_party()
	_check(_player != null, "找到玩家部队")
	if _player == null:
		return
	_check(_find_two_npc_parties(), "找到两支部队用于可见性测试")
	if _near_party == null or _far_party == null:
		return

	var packed := load(MAP_SCENE_PATH) as PackedScene
	_map = packed.instantiate()
	add_child(_map)
	await get_tree().process_frame
	await get_tree().process_frame
	_map.call("set_battle_mouse_hover_for_test", false)

	var radius: float = float(_map.call("get_observation_radius"))
	_check(radius > 0.0, "观测半径配置有效")
	_check(
		_map.call("is_full_vision_enabled") == false,
		"全图视野默认关闭"
	)
	_check(
		_map.call("is_debug_teleport_enabled") == false,
		"DEBUG 瞬移默认关闭"
	)
	var debug_panel = _map.get("_debug_panel")
	_check(debug_panel != null, "DEBUG 面板已创建")
	_check(
		debug_panel != null and not debug_panel.is_expanded(),
		"DEBUG 面板默认折叠"
	)
	if debug_panel != null:
		_test_debug_panel_wiring(debug_panel)

	_prepare_npc(_near_party, _player.world_position + Vector2(radius - 40.0, 0.0))
	_prepare_npc(_far_party, _player.world_position + Vector2(radius + 40.0, 0.0))
	await _wait_frames(2)
	_map.call("_update_party_visibility", 1.0)

	_check(_icon(_near_party).visible, "观测范围内的 NPC 部队显示")
	_check(
		is_equal_approx(_map.call("get_party_visibility_alpha", _near_party.party_id), 1.0),
		"观测范围内 NPC 透明度为 1"
	)
	_check(not _icon(_far_party).visible, "观测范围外的 NPC 部队隐藏")
	_check(
		is_equal_approx(_map.call("get_party_visibility_alpha", _far_party.party_id), 0.0),
		"观测范围外 NPC 透明度为 0"
	)
	_check(_icon(_player).visible, "玩家部队始终显示")

	# 圆形边界：半径内 20 像素显示，半径外 20 像素隐藏。
	_prepare_npc(_far_party, _player.world_position + Vector2(radius - 20.0, 0.0))
	_map.call("_update_party_visibility", 1.0)
	_check(_icon(_far_party).visible, "圆形边界内侧的 NPC 显示")
	_prepare_npc(_far_party, _player.world_position + Vector2(radius + 20.0, 0.0))
	_map.call("_update_party_visibility", 1.0)
	_check(not _icon(_far_party).visible, "圆形边界外侧的 NPC 隐藏")

	# 淡入：离开后重新进入，透明度从 0 逐步增加；未完成时反向离开会立即回落。
	_prepare_npc(_far_party, _player.world_position + Vector2(radius - 50.0, 0.0))
	_map.call("_update_party_visibility", 0.1)
	var partial_alpha: float = float(
		_map.call("get_party_visibility_alpha", _far_party.party_id)
	)
	_check(
		partial_alpha > 0.0 and partial_alpha < 1.0,
		"进入观测范围时播放淡入动画"
	)
	_check(_icon(_far_party).visible, "淡入过程中图标已参与显示")
	_prepare_npc(_far_party, _player.world_position + Vector2(radius + 50.0, 0.0))
	_map.call("_update_party_visibility", 0.05)
	var reverse_alpha: float = float(
		_map.call("get_party_visibility_alpha", _far_party.party_id)
	)
	_check(
		reverse_alpha < partial_alpha,
		"淡入途中离开观测范围时反向切换为淡出"
	)

	# 全图视野：覆盖观测范围，关闭后恢复。
	_map.call("set_full_vision_enabled", true)
	_map.call("_update_party_visibility", 1.0)
	_check(_icon(_far_party).visible, "全图视野开启后显示范围外 NPC")
	_check(
		is_equal_approx(_map.call("get_party_visibility_alpha", _far_party.party_id), 1.0),
		"全图视野不改变透明度上限"
	)
	_map.call("set_full_vision_enabled", false)
	_map.call("_update_party_visibility", 1.0)
	_check(not _icon(_far_party).visible, "关闭全图视野后恢复观测范围判断")
	_check(
		_map.call("get_observation_radius") == radius,
		"全图视野不修改实际观测半径"
	)

	_test_teleport()
	_test_stationed_bar_visibility(radius)


## 面板折叠与两个勾选框都必须真正驱动 WorldMap 的运行时开关。
func _test_debug_panel_wiring(debug_panel: Node) -> void:
	var toggle := debug_panel.find_child(
		"DebugToggleButton", true, false
	) as Button
	_check(toggle != null, "DEBUG 折叠入口存在")
	if toggle != null:
		toggle.pressed.emit()
		_check(debug_panel.is_expanded(), "DEBUG 面板可以展开")
		toggle.pressed.emit()
		_check(not debug_panel.is_expanded(), "DEBUG 面板可以重新折叠")

	var full_vision_check := debug_panel.find_child(
		"DebugFullVisionCheck", true, false
	) as CheckBox
	_check(full_vision_check != null, "全图视野勾选框存在")
	if full_vision_check != null:
		full_vision_check.button_pressed = true
		_check(_map.call("is_full_vision_enabled"), "全图视野勾选后立即生效")
		full_vision_check.button_pressed = false
		_check(not _map.call("is_full_vision_enabled"), "取消全图视野后恢复范围判断")

	var teleport_check := debug_panel.find_child(
		"DebugTeleportCheck", true, false
	) as CheckBox
	_check(teleport_check != null, "瞬移勾选框存在")
	if teleport_check != null:
		teleport_check.button_pressed = true
		_check(_map.call("is_debug_teleport_enabled"), "瞬移勾选后立即生效")
		teleport_check.button_pressed = false
		_check(not _map.call("is_debug_teleport_enabled"), "取消瞬移后关闭功能")


func _test_teleport() -> void:
	_map.call("set_debug_teleport_enabled", true)
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)
	var speed_before: float = TimeManager.get_base_world_speed()
	var position_before: Vector2 = _player.world_position

	var lake_point := _lake_center()
	_check(
		lake_point != Vector2(-1000.0, -1000.0),
		"找到不可通行水域用于瞬移校验"
	)
	if lake_point != Vector2(-1000.0, -1000.0):
		_check(
			not bool(_map.call("debug_teleport_player", lake_point)),
			"不可通行区域拒绝瞬移"
		)
		_check(
			_player.world_position.distance_to(position_before) < 0.01,
			"非法瞬移不改变玩家位置"
		)

	var target := _find_passable_near(
		_player.world_position + Vector2(320.0, 160.0)
	)
	_check(
		bool(_map.call("debug_teleport_player", target)),
		"合法位置可以瞬移"
	)
	_check(
		_player.world_position.distance_to(target) < 0.01,
		"瞬移直接更新玩家世界坐标"
	)
	_check(
		_player.target_position.distance_to(target) < 0.01
			and _player.movement_state == PartyData.MovementState.IDLE,
		"瞬移不产生寻路或移动指令"
	)
	_check(
		is_equal_approx(TimeManager.get_base_world_speed(), speed_before),
		"瞬移不改变当前时间倍率"
	)

	# 瞬移后观测中心随之变化：原先在范围内的部队应变为范围外。
	var far_from_new_center := target + Vector2(
		float(_map.call("get_observation_radius")) + 80.0, 0.0
	)
	_prepare_npc(_near_party, far_from_new_center)
	_map.call("_update_party_visibility", 1.0)
	_check(
		not _icon(_near_party).visible,
		"瞬移后按新的玩家位置重新计算观测范围"
	)


## 建筑驻军标识必须复用玩家观测范围：视野内显示、视野外隐藏，
## DEBUG 全图视野覆盖，建筑本身始终显示。
func _test_stationed_bar_visibility(radius: float) -> void:
	if _context == null or _near_party == null:
		return
	var settlement: SettlementData = null
	for candidate: SettlementData in _context.settlement_manager.get_all_settlements():
		if candidate != null:
			settlement = candidate
			break
	if settlement == null:
		_check(false, "找到用于驻军视野测试的建筑")
		return

	# 让 NPC 停留在建筑上；玩家靠近建筑（视野内）。
	_prepare_npc(_near_party, settlement.world_position)
	_near_party.movement_state = PartyData.MovementState.IDLE
	_near_party.current_order = PartyData.OrderType.NONE
	_near_party.current_target_id = ""
	_near_party.focus_party_id = ""
	_near_party.ai_type = PartyData.PartyAIType.NONE
	_player.world_position = settlement.world_position + Vector2(radius - 100.0, 0.0)
	_player.target_position = _player.world_position
	_player.movement_state = PartyData.MovementState.IDLE
	_map.call("_update_stationed_parties")
	var bar := _map.call(
		"get_stationed_bar", settlement.settlement_id
	) as SettlementStationedBar
	_check(bar != null, "建筑拥有驻军标识条")
	if bar == null:
		return
	_check(
		bar.get_banner_party_ids().has(_near_party.party_id),
		"驻军标识包含停留部队"
	)
	_check(bar.visible, "建筑在视野内时显示驻军标识")
	var settlement_icon := _map.find_child(
		"SettlementIcon_%s" % settlement.settlement_id, true, false
	) as SettlementIcon
	_check(
		settlement_icon != null and settlement_icon.visible,
		"建筑本身在视野内正常显示"
	)

	# 玩家远离建筑（视野外）：驻军标识隐藏，建筑本身不受影响。
	_player.world_position = settlement.world_position + Vector2(radius + 100.0, 0.0)
	_player.target_position = _player.world_position
	_map.call("_update_stationed_parties")
	_check(not bar.visible, "建筑在视野外时隐藏驻军标识")
	_check(
		settlement_icon != null and settlement_icon.visible,
		"驻军标识隐藏不影响建筑本身显示"
	)

	# DEBUG 全图视野：驻军标识遵循同一覆盖规则；关闭后恢复。
	_map.call("set_full_vision_enabled", true)
	_map.call("_update_stationed_parties")
	_check(bar.visible, "全图视野开启时显示视野外建筑驻军标识")
	_map.call("set_full_vision_enabled", false)
	_map.call("_update_stationed_parties")
	_check(not bar.visible, "关闭全图视野后恢复驻军标识视野限制")

	# 回到视野内，确认移动后状态可恢复。
	_player.world_position = settlement.world_position + Vector2(radius - 100.0, 0.0)
	_player.target_position = _player.world_position
	_map.call("_update_stationed_parties")
	_check(bar.visible, "玩家重新进入视野后驻军标识恢复")


func _find_two_npc_parties() -> bool:
	var found: Array[PartyData] = []
	for party: PartyData in _context.party_manager.get_all_parties():
		if party == null or party.party_id == _context.player_party_id:
			continue
		found.append(party)
		if found.size() >= 2:
			break
	if found.size() < 2:
		return false
	_near_party = found[0]
	_far_party = found[1]
	return true


func _prepare_npc(party: PartyData, position: Vector2) -> void:
	party.ai_type = PartyData.PartyAIType.NONE
	party.attack_intent = false
	party.focus_party_id = ""
	party.world_position = position
	party.target_position = position
	# MOVING 避免被判定为停留在建筑上而走“基础不可见”分支。
	party.movement_state = PartyData.MovementState.MOVING


func _icon(party: PartyData) -> PartyIcon:
	if party == null:
		return null
	return _map.find_child(
		"PartyIcon_%s" % party.party_id, true, false
	) as PartyIcon


func _lake_center() -> Vector2:
	var points := _context.world_map_definition.get_world_lake()
	if points.is_empty() or _context.world_terrain == null:
		return Vector2(-1000.0, -1000.0)
	var total := Vector2.ZERO
	for point: Vector2 in points:
		total += point
	var center := total / float(points.size())
	if not _context.world_terrain.is_passable(center):
		return center
	var minimum := points[0]
	var maximum := points[0]
	for point: Vector2 in points:
		minimum.x = minf(minimum.x, point.x)
		minimum.y = minf(minimum.y, point.y)
		maximum.x = maxf(maximum.x, point.x)
		maximum.y = maxf(maximum.y, point.y)
	var y: float = minimum.y
	while y <= maximum.y:
		var x: float = minimum.x
		while x <= maximum.x:
			var candidate := Vector2(x, y)
			if not _context.world_terrain.is_passable(candidate):
				return candidate
			x += 20.0
		y += 20.0
	return Vector2(-1000.0, -1000.0)


func _find_passable_near(origin: Vector2) -> Vector2:
	if _context.world_terrain == null \
			or _context.world_terrain.is_passable(origin):
		return origin
	for radius: float in [40.0, 80.0, 120.0, 200.0, 320.0]:
		for index: int in range(16):
			var angle: float = TAU * float(index) / 16.0
			var candidate := origin + Vector2(cos(angle), sin(angle)) * radius
			if _context.world_terrain.is_passable(candidate):
				return candidate
	return _player.world_position


func _wait_frames(count: int) -> void:
	for _index: int in range(count):
		await get_tree().process_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[observation] OK: %s" % message)
	else:
		_failed = true
		push_error("[observation] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	if is_instance_valid(_map):
		_map.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
