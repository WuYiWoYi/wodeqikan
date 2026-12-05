extends Node
## 大地图建筑信息面板驻扎部队布局测试。
## 覆盖：单格缩小后 4 支部队同排、第 5 支自动换行、面板不超出 1280×720 屏幕。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . \
##     res://Tests/SystemTests/settlement_stationed_layout_test.tscn

const EXPECTED_ENTRY_SIZE := Vector2(80.0, 80.0)
const EXPECTED_PANEL_WIDTH := 400.0

var _failed: bool = false
var _context: WorldContext = null
var _map: Node = null
var _panel: PanelContainer = null
var _stationed_box: HFlowContainer = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[stationed-layout] 测试失败")
		get_tree().quit(1)
	else:
		print("[stationed-layout] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	# 以常见 1280×720 验收面板加宽后不超出屏幕。
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame

	TimeManager.start_session()
	TimeManager.clear_pauses()
	_context = WorldContext.new()
	_context.name = "StationedLayoutTestContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id

	var packed := load("res://Scenes/WorldMap/world_map.tscn") as PackedScene
	_map = packed.instantiate()
	add_child(_map)
	await get_tree().process_frame
	await get_tree().process_frame

	_panel = _map.find_child("SettlementPanel", true, false) as PanelContainer
	_stationed_box = _map.find_child(
		"SettlementStationedBox", true, false
	) as HFlowContainer
	_check(_panel != null and _stationed_box != null, "找到地点面板与驻扎部队容器")
	if _panel == null or _stationed_box == null:
		return

	var settlement: SettlementData = _context.settlement_manager.get_all_settlements()[0]
	_map.set("_player_party", _context.get_player_party())
	_map.call("_open_settlement", settlement)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_panel.visible, "地点面板已打开")
	_check(
		is_equal_approx(_panel.size.x, EXPECTED_PANEL_WIDTH),
		"地点面板宽度为 %.0f（实际 %.0f）" % [EXPECTED_PANEL_WIDTH, _panel.size.x]
	)
	var viewport_size: Vector2 = _map.get_viewport_rect().size
	var panel_rect: Rect2 = _panel.get_global_rect()
	print("[stationed-layout] panel rect=%s viewport=%s" % [panel_rect, viewport_size])
	_check(
		panel_rect.position.x >= 0.0
			and panel_rect.end.x <= viewport_size.x + 0.5
			and panel_rect.position.y >= 0.0
			and panel_rect.end.y <= viewport_size.y + 0.5,
		"加宽后的地点面板完整位于 1280×720 屏幕内"
	)
	var info_view := _map.find_child("SettlementInfoView", true, false) as Control
	_check(
		info_view != null
		and info_view.find_children(
			"*", "ScrollContainer", true, false
		).is_empty(),
		"地点信息视图不含任何滚动条"
	)
	_check(
		info_view != null
		and _panel.get_global_rect().encloses(info_view.get_global_rect()),
		"地点信息完整位于面板内，无裁切或溢出"
	)
	var world_log := _map.call("get_world_log_panel") as WorldLogPanel
	_check(
		world_log != null and not world_log.is_interaction_enabled(),
		"地点面板打开期间日志不响应鼠标交互"
	)

	await _check_entry_count(1)
	await _check_entry_count(3)
	await _check_entry_count(4)
	await _check_entry_count(5)
	await _check_entry_count(6)

	_panel.visible = false
	await get_tree().process_frame
	_check(
		world_log != null and world_log.is_interaction_enabled(),
		"关闭地点面板后日志恢复鼠标交互"
	)


func _check_entry_count(count: int) -> void:
	_populate_entries(count)
	await get_tree().process_frame
	await get_tree().process_frame
	var children: Array[Node] = _stationed_box.get_children()
	_check(children.size() == count, "%d 支部队生成 %d 个条目" % [count, count])
	if children.size() != count:
		return

	var rects: Array[Rect2] = []
	for child: Control in children:
		var rect: Rect2 = child.get_global_rect()
		rects.append(rect)
		_check(
			is_equal_approx(rect.size.x, EXPECTED_ENTRY_SIZE.x)
				and is_equal_approx(rect.size.y, EXPECTED_ENTRY_SIZE.y),
			"单支部队 UI 为 %.0f×%.0f" % [
				EXPECTED_ENTRY_SIZE.x, EXPECTED_ENTRY_SIZE.y
			]
		)

	var first_row: Array[Rect2] = []
	for rect: Rect2 in rects:
		if absf(rect.position.y - rects[0].position.y) <= 1.0:
			first_row.append(rect)
	var expected_first_row: int = mini(count, 4)
	_check(
		first_row.size() == expected_first_row,
		"%d 支部队第一行排列 %d 个（实际 %d）" % [
			count, expected_first_row, first_row.size()
		]
	)
	if count > 4:
		var second_row_count: int = 0
		for rect: Rect2 in rects:
			if rect.position.y > rects[0].position.y + 1.0:
				second_row_count += 1
		_check(
			second_row_count == count - 4,
			"第 5 支及后续部队自动换行（%d 个）" % second_row_count
		)

	# 同一行不得重叠，所有条目必须位于驻扎容器可用区域内。
	var sorted_row: Array[Rect2] = first_row.duplicate()
	sorted_row.sort_custom(func(a: Rect2, b: Rect2) -> bool:
		return a.position.x < b.position.x
	)
	for index: int in range(1, sorted_row.size()):
		_check(
			sorted_row[index - 1].end.x <= sorted_row[index].position.x + 0.5,
			"第一行部队条目之间不重叠（第 %d/%d 个）" % [index, sorted_row.size()]
		)
	var box_rect: Rect2 = _stationed_box.get_global_rect()
	for rect: Rect2 in rects:
		_check(
			rect.position.x >= box_rect.position.x - 0.5
				and rect.end.x <= box_rect.end.x + 0.5,
			"部队条目未超出驻扎容器"
		)

	var viewport_size: Vector2 = _map.get_viewport_rect().size
	var panel_rect: Rect2 = _panel.get_global_rect()
	_check(
		panel_rect.end.y <= viewport_size.y + 0.5,
		"%d 支部队时地点面板仍完整位于屏幕内" % count
	)
	var log_panel := _map.find_child("WorldLogPanel", true, false) as Control
	if log_panel != null and panel_rect.intersects(log_panel.get_global_rect()):
		# 面板不使用滚动条，内容多时允许与日志重叠；重叠时必须由面板
		# 绘制在日志之上，且日志暂不响应交互，避免遮挡面板操作。
		_check(
			_panel.get_index() > log_panel.get_index(),
			"%d 支部队时重叠区域由地点面板绘制在日志之上" % count
		)
		var world_log := log_panel as WorldLogPanel
		_check(
			world_log != null and not world_log.is_interaction_enabled(),
			"%d 支部队时日志不拦截地点面板交互" % count
		)


func _populate_entries(count: int) -> void:
	for child: Node in _stationed_box.get_children():
		_stationed_box.remove_child(child)
		child.queue_free()
	_stationed_box.visible = true
	for index: int in count:
		var entry := {
			"kind": "garrison",
			"party_id": "TEST_STATIONED_%d" % index,
			"settlement_id": "TEST_SETTLEMENT",
			"name": "测试部队 %d" % (index + 1),
			"count": 10 + index,
			"unit_id": "",
			"family_id": "",
			"house_id": "",
			"is_player": false,
			"is_villager": false,
			"composition": {},
		}
		var item: Control = _map.call("_make_stationed_entry", entry)
		_stationed_box.add_child(item)
	_map.call("_layout_settlement_panel")


func _cleanup() -> void:
	TimeManager.clear_pauses()
	GameManager.world_context = null
	if is_instance_valid(_map):
		_map.queue_free()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[stationed-layout] OK: %s" % message)
	else:
		_failed = true
		push_error("[stationed-layout] FAIL: %s" % message)
