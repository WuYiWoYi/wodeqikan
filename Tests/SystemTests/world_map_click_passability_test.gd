extends Node
## 大地图点击通行性测试：点击湖泊/边界外不产生移动反馈，
## 不替换已有合法目标；点击合法区域仍正常移动。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/world_map_click_passability_test.tscn

var _failed: bool = false
var _context: WorldContext = null
var _map: Node = null
var _player: PartyData = null
var _guide = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[clickpass] 测试失败")
		get_tree().quit(1)
	else:
		print("[clickpass] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)

	_context = WorldContext.new()
	_context.name = "ClickPassabilityTestContext"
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

	var packed := load("res://Scenes/WorldMap/world_map.tscn") as PackedScene
	_map = packed.instantiate()
	add_child(_map)
	await get_tree().process_frame
	await get_tree().process_frame
	_guide = _map.get("_move_target_guide")

	var terrain := _context.world_terrain
	_check(terrain != null, "世界已绑定地形")
	if terrain == null:
		return

	var lake_point := _lake_center()
	_check(not terrain.is_passable(lake_point), "湖心为不可通行区域")
	var outside_point := Vector2(20.0, 20.0)
	_check(not terrain.is_passable(outside_point), "边界外为不可通行区域")

	# 先下达一个合法移动目标。
	var legal_a := _find_passable_near(_player.world_position + Vector2(160.0, 0.0))
	_check(
		bool(_map.call("request_player_move", legal_a)),
		"合法区域可以下达移动指令"
	)
	await get_tree().process_frame
	var target_before: Vector2 = _player.target_position
	var order_before: int = int(_player.current_order)
	_check(
		_guide != null and _guide.is_active()
			and _guide.get_target_position().distance_to(target_before) < 1.0,
		"合法移动显示目标标记"
	)

	# 点击湖泊：不生成新目标、不改变已有目标或标记。
	_check(
		not bool(_map.call("request_player_move", lake_point)),
		"点击湖泊返回失败且不产生移动反馈"
	)
	await get_tree().process_frame
	_check(_player.target_position == target_before, "点击湖泊保留原移动目标")
	_check(int(_player.current_order) == order_before, "点击湖泊不改变移动指令")
	_check(
		_guide != null and _guide.is_active()
			and _guide.get_target_position().distance_to(target_before) < 1.0,
		"点击湖泊不替换目标标记"
	)
	_map.call("handle_left_click", lake_point)
	await get_tree().process_frame
	_check(_player.target_position == target_before, "地图点击湖泊仍保留原目标")
	_check(
		_guide != null
			and _guide.get_target_position().distance_to(target_before) < 1.0,
		"地图点击湖泊不产生新的路线反馈"
	)

	# 边界外点击同样被拦截。
	_check(
		not bool(_map.call("request_player_move", outside_point)),
		"点击边界外不产生移动反馈"
	)
	_check(_player.target_position == target_before, "点击边界外保留原移动目标")

	# 合法区域仍正常替换目标。
	var legal_b := _find_passable_near(_player.world_position + Vector2(0.0, 160.0))
	_check(
		bool(_map.call("request_player_move", legal_b)),
		"再次点击合法区域仍可移动"
	)
	_check(
		_player.target_position.distance_to(legal_b) < 1.0,
		"合法点击正常更新移动目标"
	)


func _lake_center() -> Vector2:
	var points := _context.world_map_definition.get_world_lake()
	if points.is_empty():
		return Vector2(-1000.0, -1000.0)
	var total := Vector2.ZERO
	for point: Vector2 in points:
		total += point
	var center := total / float(points.size())
	if not _context.world_terrain.is_passable(center):
		return center
	# 兜底：在湖泊包围盒内采样一个不可通行点。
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
	return center


func _find_passable_near(origin: Vector2) -> Vector2:
	if _context.world_terrain.is_passable(origin):
		return origin
	for radius: float in [40.0, 80.0, 120.0, 200.0, 320.0]:
		for index: int in range(16):
			var angle: float = TAU * float(index) / 16.0
			var candidate := origin + Vector2(cos(angle), sin(angle)) * radius
			if _context.world_terrain.is_passable(candidate):
				return candidate
	return _player.world_position


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[clickpass] OK: %s" % message)
	else:
		_failed = true
		push_error("[clickpass] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	if is_instance_valid(_map):
		_map.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
