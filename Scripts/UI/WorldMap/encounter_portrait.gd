class_name EncounterPortrait
extends Control
## 遭遇对话中的 NPC 领袖头像/剪影。
##
## 复用战斗表现层的 UnitVisual，不复制角色美术系统。
## 没有有效领袖数据时绘制安全默认剪影，保证 UI 不报错。

const UnitVisualScript = preload("res://Scripts/Systems/Combat/unit_visual.gd")

const PORTRAIT_SIZE := Vector2(180.0, 220.0)
const PREVIEW_VIEWPORT_SIZE := Vector2i(180, 220)
const PREVIEW_SCALE: float = 1.45
const PREVIEW_FEET_POSITION := Vector2(90.0, 202.0)
## 半身像：放大角色并把脚底移到画框下方，让上半身成为主要展示内容。
## 仅影响百科人物头像，不改变遭遇对话等既有全身预览。
const HALF_BODY_ZOOM_MULTIPLIER: float = 1.9
const HALF_BODY_FEET_RATIO: float = 1.35

const FALLBACK_BACKGROUND: Color = Color(0.08, 0.09, 0.11, 0.85)
const FALLBACK_BORDER: Color = Color(0.62, 0.58, 0.48, 0.8)
const FALLBACK_BODY: Color = Color(0.24, 0.26, 0.30, 1.0)
const FALLBACK_HEAD: Color = Color(0.30, 0.32, 0.37, 1.0)

var _unit_manager: UnitManager = null
var _unit: UnitData = null
var _viewport_container: SubViewportContainer = null
var _viewport: SubViewport = null
var _visual: UnitVisual = null
## 当前预览画布尺寸；默认保持遭遇对话的 180×220。
var _portrait_size: Vector2 = PORTRAIT_SIZE
var _half_body: bool = false
## 调用方显式指定的缩放；<= 0 时按画布尺寸自动换算。
var _scale_override: float = 0.0
## 纯展示缩放：只放大角色在画框内的显示尺寸，不改变控件布局占用。
var _display_zoom: float = 1.0
## 纯展示垂直偏移：正数向下，负数向上；只移动画框内角色。
var _content_offset_y: float = 0.0
## 纯展示开关：只隐藏武器/马匹表现，不修改 UnitData 的装备或骑乘数据。
var _hide_weapon: bool = false
var _hide_mount: bool = false


func _init() -> void:
	name = "EncounterPortrait"
	custom_minimum_size = PORTRAIT_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_build_viewport()


func setup(unit_manager: UnitManager) -> void:
	_unit_manager = unit_manager


## 调整预览尺寸，供家族/百科等列表与详情复用同一角色美术。
## scale_override <= 0 时按高度与默认 180×220 的比例自动换算。
## half_body 为 true 时放大并下移脚底，只展示上半身；默认保持原有全身预览。
func configure_preview(
	portrait_size: Vector2,
	scale_override: float = 0.0,
	half_body: bool = false,
	vertical_offset_y: float = 0.0
) -> void:
	if portrait_size.x <= 0.0 or portrait_size.y <= 0.0:
		return
	_portrait_size = portrait_size
	_half_body = half_body
	_scale_override = scale_override
	_content_offset_y = vertical_offset_y
	custom_minimum_size = portrait_size
	clip_contents = true
	if _viewport_container != null:
		# 预览尺寸与 SubViewport 一致；关闭 stretch 后允许调整画布尺寸。
		_viewport_container.stretch = false
	if _viewport != null:
		_viewport.size = Vector2i(
			maxi(1, int(portrait_size.x)), maxi(1, int(portrait_size.y))
		)
	_apply_preview_transform()
	queue_redraw()


## 纯展示缩放：只放大/缩小画框内角色，保持控件尺寸与布局占用不变。
## 用于大地图遭遇对话领队头像等需要更显眼、但不改变对话框布局的场景。
func set_display_zoom(zoom: float) -> void:
	_display_zoom = maxf(zoom, 0.01)
	_apply_preview_transform()
	queue_redraw()


## 纯展示垂直偏移：只移动画框内角色，用于百科半身像整体上移。
func set_content_offset_y(offset_y: float) -> void:
	_content_offset_y = offset_y
	_apply_preview_transform()
	queue_redraw()


## 当前画框内角色的纯展示垂直偏移；正数向下，负数向上。
func get_content_offset_y() -> float:
	return _content_offset_y


## 当前预览是否使用半身像放大（只读，供 UI 测试断言展示状态）。
func is_half_body_preview() -> bool:
	return _half_body


func _apply_preview_transform() -> void:
	if _visual == null:
		return
	var factor: float = _scale_override
	if factor <= 0.0:
		factor = PREVIEW_SCALE * _portrait_size.y / PORTRAIT_SIZE.y
		if _half_body:
			factor *= HALF_BODY_ZOOM_MULTIPLIER
	factor *= _display_zoom
	_visual.scale = Vector2(factor, factor)
	var feet_ratio: float = HALF_BODY_FEET_RATIO if _half_body else 0.918
	_visual.position = Vector2(
		_portrait_size.x * 0.5,
		_portrait_size.y * feet_ratio + _content_offset_y
	)


## 显示领袖角色；无效单位（null / 已阵亡）自动回退到默认剪影。
func show_leader(unit: UnitData) -> void:
	_unit = unit if unit != null and unit.is_alive() else null
	if _viewport_container != null:
		_viewport_container.visible = _unit != null
	if _unit != null and _visual != null:
		_visual.setup(_unit, _visual_equipment_configs(_unit))
		_visual.set_facing(-1.0)
		_visual.reset_locomotion()
		# 百科贵族头像隐藏手持武器与马匹；只改变本次展示，不写回数据。
		_visual.set_weapon_visible(not _hide_weapon)
		_visual.set_mounted(_unit.is_mounted and not _hide_mount)
	queue_redraw()


## 纯展示开关：隐藏/显示武器。必须在 show_leader 之前或之后均可，
## 之后设置会立即作用于当前预览。
func set_hide_weapon(hide_weapon: bool) -> void:
	_hide_weapon = hide_weapon
	if _visual != null and _unit != null:
		_visual.set_weapon_visible(not _hide_weapon)


## 当前预览是否隐藏武器（只读，供 UI 测试断言展示状态）。
func is_weapon_hidden() -> bool:
	return _hide_weapon


## 纯展示开关：隐藏/显示马匹与骑乘姿态，不修改 UnitData.is_mounted。
func set_hide_mount(hide_mount: bool) -> void:
	_hide_mount = hide_mount
	if _visual != null and _unit != null:
		_visual.set_mounted(_unit.is_mounted and not _hide_mount)


## 当前预览是否隐藏马匹（只读，供 UI 测试断言展示状态）。
func is_mount_hidden() -> bool:
	return _hide_mount


func clear() -> void:
	show_leader(null)


func has_leader_visual() -> bool:
	return _unit != null


func get_leader_unit_id() -> String:
	return _unit.unit_id if _unit != null else ""


func _process(delta: float) -> void:
	if _visual == null or _unit == null or not is_visible_in_tree():
		return
	_visual.update_locomotion(delta, false)


func _draw() -> void:
	if _unit != null:
		return
	var area: Vector2 = size
	if area.x <= 0.0 or area.y <= 0.0:
		area = _portrait_size
	var center := Vector2(area.x * 0.5, area.y * 0.5)
	draw_rect(Rect2(Vector2.ZERO, area), FALLBACK_BACKGROUND, true)
	draw_rect(Rect2(Vector2.ZERO, area), FALLBACK_BORDER, false, 2.0)
	# 头肩剪影：不依赖任何角色资源，缺领袖数据时仍能保持对话式布局。
	var shoulder_y: float = area.y * 0.78
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(area.x * 0.18, shoulder_y),
			Vector2(area.x * 0.30, area.y * 0.56),
			Vector2(area.x * 0.70, area.y * 0.56),
			Vector2(area.x * 0.82, shoulder_y),
			Vector2(area.x * 0.82, area.y * 0.94),
			Vector2(area.x * 0.18, area.y * 0.94),
		]),
		FALLBACK_BODY
	)
	draw_circle(Vector2(center.x, area.y * 0.42), area.x * 0.16, FALLBACK_HEAD)
	draw_circle(
		Vector2(center.x, area.y * 0.42), area.x * 0.16, FALLBACK_BORDER, false, 2.0
	)


func _build_viewport() -> void:
	_viewport_container = SubViewportContainer.new()
	_viewport_container.name = "PortraitViewportContainer"
	_viewport_container.stretch = true
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport_container.visible = false
	_viewport_container.anchor_left = 0.0
	_viewport_container.anchor_top = 0.0
	_viewport_container.anchor_right = 1.0
	_viewport_container.anchor_bottom = 1.0
	_viewport_container.offset_left = 0.0
	_viewport_container.offset_top = 0.0
	_viewport_container.offset_right = 0.0
	_viewport_container.offset_bottom = 0.0
	add_child(_viewport_container)

	_viewport = SubViewport.new()
	_viewport.name = "PortraitViewport"
	_viewport.size = PREVIEW_VIEWPORT_SIZE
	_viewport.transparent_bg = true
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_viewport_container.add_child(_viewport)

	var preview_root := Node2D.new()
	preview_root.name = "PortraitRoot"
	_viewport.add_child(preview_root)

	_visual = UnitVisualScript.new()
	_visual.name = "PortraitUnitVisual"
	_visual.position = PREVIEW_FEET_POSITION
	_visual.scale = Vector2(PREVIEW_SCALE, PREVIEW_SCALE)
	preview_root.add_child(_visual)


func _visual_equipment_configs(unit: UnitData) -> Dictionary:
	var configs: Dictionary = {}
	if unit == null or _unit_manager == null:
		return configs
	for slot_key_value: Variant in unit.equipment.keys():
		var slot_key: String = str(slot_key_value)
		var equipment_id: String = str(unit.equipment.get(slot_key_value, ""))
		var equipment := _unit_manager.get_equipment_config(equipment_id)
		if equipment != null:
			configs[slot_key] = equipment
	return configs
