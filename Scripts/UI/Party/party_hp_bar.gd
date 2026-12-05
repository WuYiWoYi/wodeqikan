class_name PartyHpBar
extends Control
## 部队列表项中的生命值血条。
##
## 只读取传入的当前/最大生命值，不修改 UnitData；填充比例与居中文本随数值变化。
## 使用固定高度与紧凑文字，避免缩略条目过高。

const BAR_HEIGHT: float = 16.0
const FONT_SIZE: int = 11

const BACKGROUND_COLOR: Color = Color(0.12, 0.13, 0.16, 0.95)
const BORDER_COLOR: Color = Color(0.42, 0.44, 0.48, 0.9)
const TEXT_COLOR: Color = Color(0.96, 0.96, 0.92)
const HEALTHY_COLOR: Color = Color(0.32, 0.62, 0.35)
const WOUNDED_COLOR: Color = Color(0.74, 0.55, 0.22)
const CRITICAL_COLOR: Color = Color(0.72, 0.26, 0.22)

var _current_hp: int = 0
var _max_hp: int = 1
var _label: Label = null


func _init() -> void:
	name = "MemberHpBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0.0, BAR_HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resized.connect(queue_redraw)
	_build_label()


func set_values(current_hp: int, max_hp: int) -> void:
	var resolved_max: int = maxi(1, max_hp)
	var resolved_current: int = clampi(current_hp, 0, resolved_max)
	if resolved_current == _current_hp and resolved_max == _max_hp:
		return
	_current_hp = resolved_current
	_max_hp = resolved_max
	if _label != null:
		_label.text = "%d/%d" % [_current_hp, _max_hp]
	queue_redraw()


func get_ratio() -> float:
	return clampf(float(_current_hp) / float(maxi(1, _max_hp)), 0.0, 1.0)


func get_text() -> String:
	return _label.text if _label != null else ""


func _build_label() -> void:
	_label = Label.new()
	_label.name = "MemberHp"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(FONT_SIZE))
	_label.add_theme_color_override("font_color", TEXT_COLOR)
	_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	_label.anchor_left = 0.0
	_label.anchor_top = 0.0
	_label.anchor_right = 1.0
	_label.anchor_bottom = 1.0
	_label.offset_left = 0.0
	_label.offset_top = 0.0
	_label.offset_right = 0.0
	_label.offset_bottom = 0.0
	add_child(_label)


func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	draw_rect(area, BACKGROUND_COLOR, true)
	var ratio: float = get_ratio()
	if ratio > 0.0:
		var fill_color: Color = HEALTHY_COLOR
		if ratio <= 0.25:
			fill_color = CRITICAL_COLOR
		elif ratio <= 0.5:
			fill_color = WOUNDED_COLOR
		draw_rect(
			Rect2(0.0, 0.0, size.x * ratio, size.y), fill_color, true
		)
	draw_rect(area, BORDER_COLOR, false, 1.0)
