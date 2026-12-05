class_name WorldMapDebugPanel
extends Control
## 大地图右下角 DEBUG 面板。
##
## 只提供开发调试入口：全图视野与 Ctrl + 左键瞬移。
## 面板本身不读取世界数据、不结算规则；勾选状态由 WorldMap 持有，
## 状态只存在于当前运行期间，不写入存档。
## 默认折叠，折叠后仅保留一个小型入口按钮。

signal full_vision_toggled(enabled: bool)
signal teleport_toggled(enabled: bool)

const PANEL_WIDTH: float = 252.0
const MARGIN: float = 12.0
## 折叠/展开两种状态共用的根区域高度；内容按底部对齐。
const ROOT_HEIGHT: float = 300.0
const TOGGLE_MIN_SIZE := Vector2(92.0, 34.0)

var _panel: PanelContainer = null
var _full_vision_check: CheckBox = null
var _teleport_check: CheckBox = null
var _toggle_button: Button = null
var _expanded: bool = false


func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1.0
	anchor_top = 1.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = -PANEL_WIDTH - MARGIN
	offset_top = -ROOT_HEIGHT - MARGIN
	offset_right = -MARGIN
	offset_bottom = -MARGIN

	var box := VBoxContainer.new()
	box.name = "DebugBox"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_END
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build_panel(box)
	_build_toggle_button(box)
	_apply_expanded(false)


func set_full_vision_enabled(enabled: bool) -> void:
	if _full_vision_check == null:
		return
	_full_vision_check.set_pressed_no_signal(enabled)


func is_full_vision_enabled() -> bool:
	return _full_vision_check != null and _full_vision_check.button_pressed


func set_teleport_enabled(enabled: bool) -> void:
	if _teleport_check == null:
		return
	_teleport_check.set_pressed_no_signal(enabled)


func is_teleport_enabled() -> bool:
	return _teleport_check != null and _teleport_check.button_pressed


func is_expanded() -> bool:
	return _expanded


## 测试/调试入口：不依赖鼠标点击直接切换折叠状态。
func set_expanded(value: bool) -> void:
	_apply_expanded(value)


func _build_panel(box: VBoxContainer) -> void:
	_panel = PanelContainer.new()
	_panel.name = "DebugContent"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.name = "DebugColumn"
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)

	var title := Label.new()
	title.name = "DebugTitle"
	title.text = "DEBUG"
	title.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(16))
	column.add_child(title)

	var hint := Label.new()
	hint.name = "DebugHint"
	hint.text = "开发调试功能，不写入存档"
	hint.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(12))
	hint.add_theme_color_override("font_color", Color(0.72, 0.72, 0.72))
	column.add_child(hint)

	_full_vision_check = CheckBox.new()
	_full_vision_check.name = "DebugFullVisionCheck"
	_full_vision_check.text = "全图视野"
	_full_vision_check.focus_mode = Control.FOCUS_NONE
	_full_vision_check.button_pressed = false
	_full_vision_check.toggled.connect(_on_full_vision_toggled)
	column.add_child(_full_vision_check)

	_teleport_check = CheckBox.new()
	_teleport_check.name = "DebugTeleportCheck"
	_teleport_check.text = "允许 Ctrl + 左键瞬移"
	_teleport_check.focus_mode = Control.FOCUS_NONE
	_teleport_check.button_pressed = false
	_teleport_check.toggled.connect(_on_teleport_toggled)
	column.add_child(_teleport_check)


func _build_toggle_button(box: VBoxContainer) -> void:
	_toggle_button = Button.new()
	_toggle_button.name = "DebugToggleButton"
	_toggle_button.text = "DEBUG"
	_toggle_button.focus_mode = Control.FOCUS_NONE
	_toggle_button.custom_minimum_size = TOGGLE_MIN_SIZE
	_toggle_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_toggle_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_toggle_button.pressed.connect(_on_toggle_pressed)
	box.add_child(_toggle_button)


func _on_toggle_pressed() -> void:
	_apply_expanded(not _expanded)


func _apply_expanded(value: bool) -> void:
	_expanded = value
	if _panel != null:
		_panel.visible = value
	if _toggle_button != null:
		_toggle_button.text = "收起 DEBUG" if value else "DEBUG"


func _on_full_vision_toggled(enabled: bool) -> void:
	full_vision_toggled.emit(enabled)


func _on_teleport_toggled(enabled: bool) -> void:
	teleport_toggled.emit(enabled)
