class_name SideScrollVillageScene
extends VillageScene
## 横板卷轴村庄场景（阶段 1）。
##
## 复用 VillageScene 的村庄数据、NPC/冒险者生成、对话、市场、日志与返回流程，
## 只替换场景表现与移动方式：
## - 玩家只使用 A / D 左右移动，脚底固定在横向地面；
## - 村庄头人与冒险者沿地面实际站位，仍使用原有鼠标点击与距离交互；
## - 长按 TAB 1 秒离开村庄，松开取消并显示进度。
##
## 不修改村庄经济、招募、NPC 数据或存档；旧村庄场景保持可用。

const SIDE_WORLD_SIZE := Vector2(3200.0, 1080.0)
## 所有村庄角色脚底所在的横向地面高度。
const GROUND_Y: float = 840.0
const PLAYER_START_X: float = 360.0
const WALK_MIN_X: float = 80.0
const WALK_MAX_X: float = 3120.0
## 村庄头人在横板村庄中的固定站位。
const SIDE_ELDER_X: float = 2400.0
const TAB_EXIT_HOLD_SECONDS: float = 1.0
const SIDE_CAMERA_FOLLOW_OFFSET := Vector2(0.0, -140.0)

var _tab_hold_time: float = 0.0
var _test_tab_hold: bool = false
var _tab_panel: PanelContainer = null
var _tab_progress: ProgressBar = null
var _tab_label: Label = null


func _ready() -> void:
	# 在父类构建玩家表现与摄像机之前确定横板出生点。
	_player_position = Vector2(PLAYER_START_X, GROUND_Y)
	super._ready()
	if _context == null or _player_unit == null:
		return
	_apply_side_scroll_layout()
	_build_tab_exit_ui()
	queue_redraw()


func _build_camera() -> void:
	_camera = Camera2D.new()
	_camera.name = "Camera2D"
	_camera.enabled = true
	add_child(_camera)
	_camera.make_current()

	_camera_rig = SceneCameraRig.new()
	_camera_rig.setup(
		_camera,
		Rect2(Vector2.ZERO, SIDE_WORLD_SIZE),
		SIDE_CAMERA_FOLLOW_OFFSET
	)
	_camera_rig.snap_to(_player_position)


## 把所有已有 NPC 表现放到横板地面上；不改变候选人数据本身。
func _apply_side_scroll_layout() -> void:
	_player_position = Vector2(
		clampf(_player_position.x, WALK_MIN_X, WALK_MAX_X), GROUND_Y
	)
	if is_instance_valid(_player_visual):
		_player_visual.position = _player_position

	if is_instance_valid(_npc_visual):
		_npc_visual.position = Vector2(SIDE_ELDER_X, GROUND_Y)
		_npc_visual.set_facing(-1.0)
	var elder_label := find_child(
		"VillageElderNameLabel", true, false
	) as Label
	if elder_label != null:
		elder_label.position = Vector2(SIDE_ELDER_X - 60.0, GROUND_Y - 78.0)

	if _settlement != null:
		for candidate: AdventurerCandidateData in _settlement.get_all_adventurer_candidates():
			if candidate == null:
				continue
			var npc_position := _side_npc_position(candidate)
			if candidate.is_noble:
				if is_instance_valid(_noble_visual):
					_noble_visual.position = npc_position
				if is_instance_valid(_noble_mount_visual):
					_noble_mount_visual.position = npc_position \
						+ AdventurerRecruitmentManager.NOBLE_MOUNT_VISUAL_OFFSET
				if _noble_label != null:
					_noble_label.position = npc_position + Vector2(-80.0, -82.0)
				continue
			var visual := _candidate_visuals.get(candidate.candidate_id) as UnitVisual
			if visual != null and is_instance_valid(visual):
				visual.position = npc_position
			var label := _candidate_labels.get(candidate.candidate_id) as Label
			if label != null:
				label.position = npc_position + Vector2(-70.0, -78.0)


## 候选人的 x 来自既有候选位置，只把 y 统一到地面并限制在可行走范围内。
func _side_npc_position(candidate: AdventurerCandidateData) -> Vector2:
	var x: float = candidate.world_position.x
	if x <= 0.0:
		x = SIDE_ELDER_X - 300.0
	return Vector2(clampf(x, WALK_MIN_X + 80.0, WALK_MAX_X - 80.0), GROUND_Y)


func _physics_process(delta: float) -> void:
	if _returning or _player_unit == null:
		return

	var camera_free: bool = _camera_rig != null and _camera_rig.is_free_mode()
	var blocked: bool = _dialogue_open or _is_market_open()
	var axis: float = 0.0
	if not camera_free and not blocked:
		axis = _read_side_input()

	_moving = not is_zero_approx(axis)
	if _moving:
		var speed: float = maxf(_player_unit.move_speed, 1.0) \
			* VILLAGE_MOVE_SPEED_MULTIPLIER
		_player_position.x = clampf(
			_player_position.x + axis * speed * delta, WALK_MIN_X, WALK_MAX_X
		)
		_player_position.y = GROUND_Y
		_facing = 1.0 if axis > 0.0 else -1.0
		if is_instance_valid(_player_visual):
			_player_visual.position = _player_position
			_player_visual.set_facing(_facing)

	if is_instance_valid(_player_visual):
		_player_visual.update_locomotion(delta, _moving)
	if is_instance_valid(_npc_visual):
		_npc_visual.update_locomotion(delta, false)
	for value: Variant in _candidate_visuals.values():
		var visual := value as UnitVisual
		if visual != null and is_instance_valid(visual):
			visual.update_locomotion(delta, false)
	if is_instance_valid(_noble_visual):
		_noble_visual.update_locomotion(delta, false)
	if is_instance_valid(_noble_mount_visual):
		_noble_mount_visual.update_locomotion(0.0, 0.0, 0.0, delta)
	if _camera_rig != null:
		_camera_rig.update(delta, _player_position, true, not blocked)

	_update_tab_exit(delta)
	_update_side_interaction_hint()


func _read_side_input() -> float:
	if _has_test_input:
		return clampf(_test_input.x, -1.0, 1.0)
	var axis: float = 0.0
	if Input.is_physical_key_pressed(KEY_A):
		axis -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		axis += 1.0
	return axis


## 长按 TAB 离开：持续满 1 秒触发返回；松开立即取消并清空进度。
func _update_tab_exit(delta: float) -> void:
	if _tab_panel == null:
		return
	var blocked: bool = _dialogue_open or _is_market_open()
	var holding: bool = not blocked and (
		_test_tab_hold or Input.is_physical_key_pressed(KEY_TAB)
	)
	if not holding:
		_tab_hold_time = 0.0
		_tab_panel.visible = false
		return

	_tab_hold_time = minf(
		TAB_EXIT_HOLD_SECONDS, _tab_hold_time + maxf(0.0, delta)
	)
	_tab_panel.visible = true
	if _tab_progress != null:
		_tab_progress.value = (
			_tab_hold_time / TAB_EXIT_HOLD_SECONDS * 100.0
		)
	if _tab_label != null:
		_tab_label.text = "按住 TAB 离开村庄：%.1f / %.1f 秒" % [
			_tab_hold_time, TAB_EXIT_HOLD_SECONDS
		]
	if _tab_hold_time >= TAB_EXIT_HOLD_SECONDS:
		_tab_hold_time = 0.0
		_tab_panel.visible = false
		_request_exit()


func _update_side_interaction_hint() -> void:
	if _status_label == null or _dialogue_open:
		return
	var near_candidate: bool = false
	if _settlement != null:
		for candidate: AdventurerCandidateData in _settlement.get_all_adventurer_candidates():
			if candidate == null:
				continue
			if _player_position.distance_to(_find_candidate_position(candidate)) \
					<= INTERACT_DISTANCE:
				near_candidate = true
				break
	if _player_position.distance_to(get_elder_position()) <= INTERACT_DISTANCE:
		_hint_label.text = "左键点击村庄头人交谈"
	elif near_candidate:
		_hint_label.text = "左键点击冒险者交谈"
	else:
		_hint_label.text = "A / D 移动　走近 NPC 后点击交谈　长按 TAB 离开村庄"


## 横板村庄中头人的真实站位；父类的点击/距离判定统一读取该接口。
func get_elder_position() -> Vector2:
	if is_instance_valid(_npc_visual):
		return _npc_visual.position
	return Vector2(SIDE_ELDER_X, GROUND_Y)


func set_player_position(value: Vector2) -> void:
	if is_instance_valid(_player_visual):
		super.set_player_position(
			Vector2(clampf(value.x, WALK_MIN_X, WALK_MAX_X), GROUND_Y)
		)
	else:
		_player_position = Vector2(
			clampf(value.x, WALK_MIN_X, WALK_MAX_X), GROUND_Y
		)


func _build_tab_exit_ui() -> void:
	if _ui_root == null:
		return
	_tab_panel = PanelContainer.new()
	_tab_panel.name = "VillageTabExitPanel"
	_tab_panel.visible = false
	_tab_panel.anchor_left = 0.5
	_tab_panel.anchor_right = 0.5
	_tab_panel.anchor_top = 1.0
	_tab_panel.anchor_bottom = 1.0
	_tab_panel.offset_left = -220.0
	_tab_panel.offset_right = 220.0
	_tab_panel.offset_top = -146.0
	_tab_panel.offset_bottom = -96.0
	_tab_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_tab_panel)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_tab_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)

	_tab_label = _make_label("按住 TAB 离开村庄", 14)
	_tab_label.name = "VillageTabExitLabel"
	_tab_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_tab_label)

	_tab_progress = ProgressBar.new()
	_tab_progress.name = "VillageTabExitProgress"
	_tab_progress.show_percentage = false
	_tab_progress.custom_minimum_size = Vector2(0.0, 12.0)
	_tab_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_tab_progress)


func _draw() -> void:
	# 横板村庄远景：天空、丘陵、地面、道路与房屋。第一阶段使用程序绘制占位美术。
	draw_rect(Rect2(Vector2.ZERO, SIDE_WORLD_SIZE), Color("#86a0ad"), true)
	var horizon: float = GROUND_Y - 220.0
	draw_rect(
		Rect2(0.0, horizon, SIDE_WORLD_SIZE.x, SIDE_WORLD_SIZE.y - horizon),
		Color("#6f8a5c"),
		true
	)
	for index: int in range(8):
		draw_circle(
			Vector2(float(index) * 480.0 - 80.0, horizon + 30.0),
			210.0,
			Color("#688058")
		)
	# 草地与道路。
	draw_rect(
		Rect2(0.0, GROUND_Y - 110.0, SIDE_WORLD_SIZE.x, 300.0),
		Color("#5f7848"),
		true
	)
	draw_rect(
		Rect2(0.0, GROUND_Y + 10.0, SIDE_WORLD_SIZE.x, 64.0),
		Color("#8a7550"),
		true
	)
	draw_line(
		Vector2(0.0, GROUND_Y + 12.0),
		Vector2(SIDE_WORLD_SIZE.x, GROUND_Y + 12.0),
		Color(0.0, 0.0, 0.0, 0.16),
		3.0
	)

	_draw_house(Vector2(620.0, GROUND_Y), Color("#c9b48a"), Color("#8a4a38"))
	_draw_house(Vector2(1180.0, GROUND_Y), Color("#c2ab7f"), Color("#7c4033"))
	_draw_house(Vector2(1900.0, GROUND_Y), Color("#bfa87e"), Color("#7f4736"))
	_draw_house(Vector2(2860.0, GROUND_Y), Color("#c9b48a"), Color("#7c4033"))

	_draw_fence(Vector2(140.0, GROUND_Y - 20.0), 14)
	_draw_fence(Vector2(2620.0, GROUND_Y - 20.0), 12)
	for tree_position: Vector2 in [
		Vector2(240.0, GROUND_Y - 30.0),
		Vector2(980.0, GROUND_Y - 30.0),
		Vector2(1720.0, GROUND_Y - 30.0),
		Vector2(2660.0, GROUND_Y - 30.0),
		Vector2(3080.0, GROUND_Y - 30.0),
	]:
		_draw_tree(tree_position)

	# 可行走范围提示（不是硬墙，仅帮助辨认场景边界）。
	draw_line(
		Vector2(WALK_MIN_X, GROUND_Y + 6.0),
		Vector2(WALK_MAX_X, GROUND_Y + 6.0),
		Color(1.0, 1.0, 1.0, 0.08),
		2.0
	)


# ---------------------------------------------------------------------------
# 测试接口
# ---------------------------------------------------------------------------


func set_test_tab_hold(active: bool) -> void:
	_test_tab_hold = active


func get_tab_hold_progress() -> float:
	return _tab_hold_time / TAB_EXIT_HOLD_SECONDS


func advance_tab_exit(delta: float) -> void:
	_update_tab_exit(delta)
