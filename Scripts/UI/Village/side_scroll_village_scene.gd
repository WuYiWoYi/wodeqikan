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
const SIDE_CAMERA_FOLLOW_OFFSET := Vector2(0.0, -140.0)


func _ready() -> void:
	# 在父类构建玩家表现与摄像机之前确定横板出生点。
	_player_position = Vector2(PLAYER_START_X, GROUND_Y)
	super._ready()
	if _context == null or _player_unit == null:
		return
	_apply_side_scroll_layout()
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