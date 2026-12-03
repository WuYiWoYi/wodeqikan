extends Node
## 角色整体深度排序测试：
## 步兵/步兵、骑兵/骑兵、步兵/骑兵与密集人群；移动、转向、攻击、倒地时，
## 每个角色的全部非影子部件都保持整体遮挡；影子独立于角色整体排序。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/character_depth_sort_test.tscn

const MILITIA_PATH: String = "res://Data/Units/infantry_militia.tres"
const CharacterDepthSortScript = preload(
	"res://Scripts/Systems/Combat/character_depth_sort.gd"
)

var _failed: bool = false
var _units: UnitManager = null
var _config: UnitConfig = null
var _root: Node2D = null
var _shadow_layer: Node2D = null
var _sequence: int = 0


func _ready() -> void:
	_run()
	_cleanup()
	if _failed:
		push_error("[depth_sort] 测试失败")
		get_tree().quit(1)
	else:
		print("[depth_sort] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	_config = load(MILITIA_PATH) as UnitConfig
	_units = UnitManager.new()
	_units.setup(IdGenerator.new())
	_check(_config != null, "加载士兵配置")
	if _config == null:
		return

	_root = Node2D.new()
	_root.name = "SortRoot"
	add_child(_root)
	_shadow_layer = Node2D.new()
	_shadow_layer.name = "Shadows"
	_shadow_layer.z_index = CharacterDepthSortScript.SHADOW_LAYER_Z
	add_child(_shadow_layer)

	_check(CharacterDepthSortScript.PART_SPAN < CharacterDepthSortScript.BAND_STRIDE,
		"非影子层级跨度小于角色波段间隔")
	_test_pair_combinations()
	_test_dense_crowd()
	_test_shadow_separation()


# ---------------------------------------------------------------------------
# 两两组合：步兵/步兵、骑兵/骑兵、步兵/骑兵
# ---------------------------------------------------------------------------


func _test_pair_combinations() -> void:
	var cases: Array[Dictionary] = [
		{"label": "步兵/步兵", "a_mounted": false, "b_mounted": false},
		{"label": "骑兵/骑兵", "a_mounted": true, "b_mounted": true},
		{"label": "步兵/骑兵", "a_mounted": false, "b_mounted": true},
	]
	for case: Dictionary in cases:
		var rear := _make_visual(
			Vector2(300.0, 500.0), bool(case["a_mounted"]), "Rear"
		)
		var front := _make_visual(
			Vector2(300.0, 540.0), bool(case["b_mounted"]), "Front"
		)
		var visuals: Array[UnitVisual] = [rear, front]
		CharacterDepthSortScript.apply_to_visuals(visuals)
		_check(
			_all_parts_above(front, rear),
			"%s：前排角色全部非影子部件整体高于后排" % case["label"]
		)
		_check(
			front.z_index - rear.z_index == CharacterDepthSortScript.BAND_STRIDE,
			"%s：两个角色各占一个完整波段" % case["label"]
		)

		# 移动：前后互换后整体遮挡同步反转。
		rear.position = Vector2(300.0, 560.0)
		front.position = Vector2(300.0, 500.0)
		CharacterDepthSortScript.apply_to_visuals(visuals)
		_check(
			_all_parts_above(rear, front),
			"%s：移动互换后整体遮挡同步反转" % case["label"]
		)

		# 转向：镜像不改变角色整体层级，也不让部件脱离角色。
		rear.set_facing(-1.0)
		front.set_facing(1.0)
		CharacterDepthSortScript.apply_to_visuals(visuals)
		_check(
			_all_parts_above(rear, front),
			"%s：转向后整体遮挡关系不变" % case["label"]
		)

		# 攻击：武器动画不改变角色整体层级。
		front.play_attack_animation(Vector2.RIGHT)
		front.advance_animation(0.3)
		CharacterDepthSortScript.apply_to_visuals(visuals)
		_check(
			_all_parts_above(rear, front),
			"%s：攻击动画中整体遮挡关系不变" % case["label"]
		)

		# 倒地：尸体的全部非影子部件仍作为一个整体参与排序。
		front.play_death_fall(0.2)
		front.advance_death_animation(0.3)
		CharacterDepthSortScript.apply_to_visuals(visuals)
		_check(
			_all_parts_above(rear, front),
			"%s：倒地后整体遮挡关系不变" % case["label"]
		)
		_check(
			front.position == Vector2(300.0, 500.0),
			"%s：倒地不改变角色排序基准位置" % case["label"]
		)
		_destroy_visual(rear)
		_destroy_visual(front)


# ---------------------------------------------------------------------------
# 密集人群
# ---------------------------------------------------------------------------


func _test_dense_crowd() -> void:
	var visuals: Array[UnitVisual] = []
	for index: int in range(20):
		visuals.append(_make_visual(
			Vector2(500.0 + float(index % 4) * 26.0, 400.0 + float(index) * 4.0),
			index % 2 == 1,
			"Crowd_%02d" % index
		))
	CharacterDepthSortScript.apply_to_visuals(visuals)
	visuals.sort_custom(_sort_before)
	var bands_unique: bool = true
	for index: int in range(1, visuals.size()):
		if visuals[index].z_index - visuals[index - 1].z_index \
				!= CharacterDepthSortScript.BAND_STRIDE:
			bands_unique = false
	_check(bands_unique, "密集人群每个角色拥有独立波段")
	var ordering_ok: bool = true
	for above_index: int in range(visuals.size()):
		for below_index: int in range(above_index):
			if not _all_parts_above(
				visuals[above_index], visuals[below_index]
			):
				ordering_ok = false
	_check(ordering_ok, "密集人群任意前后角色都不发生部件穿插")
	for visual: UnitVisual in visuals:
		_destroy_visual(visual)


# ---------------------------------------------------------------------------
# 影子
# ---------------------------------------------------------------------------


func _test_shadow_separation() -> void:
	var rear := _make_visual(Vector2(800.0, 500.0), false, "ShadowRear")
	var front := _make_visual(Vector2(800.0, 540.0), true, "ShadowFront")
	var visuals: Array[UnitVisual] = [rear, front]
	CharacterDepthSortScript.apply_to_visuals(visuals)
	var shadows_ok: bool = true
	var inside_ok: bool = true
	for visual: UnitVisual in visuals:
		if visual.get_detached_shadow_count() <= 0:
			shadows_ok = false
		for part_name_value: Variant in visual.get_parts().keys():
			var part_name: String = str(part_name_value)
			if part_name == "FootShadow" or part_name == "MountShadow":
				continue
			var part: Sprite2D = visual.get_part(part_name)
			if part == null or not visual.is_ancestor_of(part):
				inside_ok = false
	_check(shadows_ok, "影子移出角色整体排序单元")
	_check(inside_ok, "非影子部件仍全部属于角色整体")
	var foot_shadow: Sprite2D = front.get_part("FootShadow")
	if foot_shadow != null:
		var shadow_z: int = _canvas_z(foot_shadow, _shadow_layer)
		var min_character_z: int = _min_character_part_z(front)
		_check(shadow_z < min_character_z,
			"影子层级低于所有角色非影子部件（%d < %d）"
				% [shadow_z, min_character_z])
	_destroy_visual(rear)
	_destroy_visual(front)


# ---------------------------------------------------------------------------
# 工具
# ---------------------------------------------------------------------------


func _make_visual(
	position: Vector2, mounted: bool, name_prefix: String
) -> UnitVisual:
	var unit: UnitData = _units.create_unit(_config, "FACTION_ENEMY")
	unit.is_mounted = mounted
	_sequence += 1
	var visual := UnitVisual.new()
	visual.name = "%s_%02d" % [name_prefix, _sequence]
	visual.position = position
	_root.add_child(visual)
	visual.setup(unit, {})
	var anchor := Node2D.new()
	anchor.name = "Anchor_%s" % visual.name
	anchor.position = position
	anchor.scale.x = visual.get_facing()
	_shadow_layer.add_child(anchor)
	visual.set_shadow_layer(anchor)
	return visual


func _destroy_visual(visual: UnitVisual) -> void:
	if visual == null:
		return
	var anchor: Node2D = visual.get_shadow_layer() as Node2D
	if anchor != null and is_instance_valid(anchor):
		anchor.queue_free()
	visual.queue_free()


func _sort_before(a: UnitVisual, b: UnitVisual) -> bool:
	if not is_equal_approx(a.position.y, b.position.y):
		return a.position.y < b.position.y
	return String(a.name) < String(b.name)


func _all_parts_above(above: UnitVisual, below: UnitVisual) -> bool:
	for above_part_value: Variant in above.get_parts().keys():
		var above_part: String = str(above_part_value)
		if above_part == "FootShadow" or above_part == "MountShadow":
			continue
		for below_part_value: Variant in below.get_parts().keys():
			var below_part: String = str(below_part_value)
			if below_part == "FootShadow" or below_part == "MountShadow":
				continue
			if above.z_index + above.get_part_effective_z(above_part) \
					<= below.z_index + below.get_part_effective_z(below_part):
				return false
	return true


func _min_character_part_z(visual: UnitVisual) -> int:
	var minimum: int = 99999
	for part_name_value: Variant in visual.get_parts().keys():
		var part_name: String = str(part_name_value)
		if part_name == "FootShadow" or part_name == "MountShadow":
			continue
		minimum = mini(
			minimum, visual.z_index + visual.get_part_effective_z(part_name)
		)
	return minimum


func _canvas_z(node: CanvasItem, stop_at: Node) -> int:
	var total: int = node.z_index
	var ancestor: Node = node.get_parent()
	while ancestor != null:
		if ancestor is CanvasItem:
			total += (ancestor as CanvasItem).z_index
		if ancestor == stop_at:
			break
		ancestor = ancestor.get_parent()
	return total


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[depth_sort] OK: %s" % message)
	else:
		_failed = true
		push_error("[depth_sort] FAIL: %s" % message)


func _cleanup() -> void:
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
	if _shadow_layer != null and is_instance_valid(_shadow_layer):
		_shadow_layer.queue_free()
