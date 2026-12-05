class_name WorldMapSettingsPanel
extends Control
## 大地图设置弹窗：只负责显隐与选项入口，不直接保存、退出或切换场景。
##
## 与存档覆盖层一致：面板显隐与暂停由大地图统一登记；
## 各选项通过信号交给 WorldMap 处理，避免 UI 承担规则与流程。

signal closed
signal game_settings_requested
signal save_requested
signal save_and_return_to_menu_requested
signal save_and_quit_requested
signal quit_without_save_requested
signal return_to_game_requested

const MapUiKitScript = preload("res://Scripts/UI/WorldMap/map_ui_kit.gd")
const PANEL_SIZE := Vector2(360.0, 470.0)
const BUTTON_SIZE := Vector2(260.0, 42.0)

var _dim: ColorRect = null
var _panel: PanelContainer = null
var _confirm_panel: PanelContainer = null
var _status_label: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	MapUiKitScript.set_full_rect(self)
	_build()


func get_panel() -> Control:
	return _panel


func is_open() -> bool:
	return _panel != null and _panel.visible


func is_confirm_open() -> bool:
	return _confirm_panel != null and _confirm_panel.visible


## ESC 在有二次确认时只关闭确认，不连带关闭整个设置弹窗。
func cancel_confirm() -> void:
	if _confirm_panel != null:
		_confirm_panel.visible = false


func open() -> void:
	if _panel == null:
		return
	_dim.visible = true
	_panel.visible = true
	_confirm_panel.visible = false
	_status_label.text = ""


func close() -> void:
	if not is_open():
		return
	_confirm_panel.visible = false
	_panel.visible = false
	_dim.visible = false
	closed.emit()


func show_status(text: String) -> void:
	if _status_label != null:
		_status_label.text = text


func _build() -> void:
	_dim = ColorRect.new()
	_dim.name = "SettingsDim"
	_dim.color = Color(0.0, 0.0, 0.0, 0.45)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = false
	MapUiKitScript.set_full_rect(_dim)
	add_child(_dim)

	_panel = PanelContainer.new()
	_panel.name = "SettingsPanel"
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	MapUiKitScript.center_panel(_panel, PANEL_SIZE)
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var title := MapUiKitScript.make_label("设置", 22)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	_add_option(column, "游戏设置", "SettingsGameSettingsButton", _on_game_settings_pressed)
	_add_option(column, "保存", "SettingsSaveButton", _on_save_pressed)
	_add_option(
		column,
		"保存并且退回主菜单",
		"SettingsSaveMenuButton",
		_on_save_and_return_to_menu_pressed
	)
	_add_option(
		column, "保存并且退出", "SettingsSaveQuitButton", _on_save_and_quit_pressed
	)
	_add_option(
		column, "不保存并且退出", "SettingsQuitButton", _on_quit_without_save_pressed
	)
	_add_option(
		column, "返回游戏", "SettingsReturnGameButton", _on_return_to_game_pressed
	)

	_status_label = MapUiKitScript.make_label("", 13)
	_status_label.name = "SettingsStatusLabel"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(0.0, 24.0)
	column.add_child(_status_label)

	_build_confirm_dialog()


func _add_option(
	parent: VBoxContainer,
	text: String,
	node_name: String,
	callback: Callable
) -> void:
	var button := MapUiKitScript.make_button(text, node_name)
	button.custom_minimum_size = BUTTON_SIZE
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(callback)
	parent.add_child(button)


## 不保存退出需要二次确认，避免误触丢失未保存进度。
func _build_confirm_dialog() -> void:
	_confirm_panel = PanelContainer.new()
	_confirm_panel.name = "SettingsQuitConfirmPanel"
	_confirm_panel.visible = false
	_confirm_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	MapUiKitScript.center_panel(_confirm_panel, Vector2(360.0, 180.0))
	add_child(_confirm_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	_confirm_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	var message := MapUiKitScript.make_label(
		"当前未保存的进度将丢失，确定退出游戏？", 16
	)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(message)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)

	var confirm := MapUiKitScript.make_button("确定退出", "SettingsConfirmQuitButton")
	confirm.custom_minimum_size = Vector2(120.0, 36.0)
	confirm.pressed.connect(func() -> void:
		quit_without_save_requested.emit()
	)
	buttons.add_child(confirm)

	var cancel := MapUiKitScript.make_button("取消", "SettingsCancelQuitButton")
	cancel.custom_minimum_size = Vector2(120.0, 36.0)
	cancel.pressed.connect(_on_cancel_quit_pressed)
	buttons.add_child(cancel)


func _on_game_settings_pressed() -> void:
	game_settings_requested.emit()


func _on_save_pressed() -> void:
	save_requested.emit()


func _on_save_and_return_to_menu_pressed() -> void:
	save_and_return_to_menu_requested.emit()


func _on_save_and_quit_pressed() -> void:
	save_and_quit_requested.emit()


func _on_return_to_game_pressed() -> void:
	return_to_game_requested.emit()


func _on_quit_without_save_pressed() -> void:
	_confirm_panel.visible = true


func _on_cancel_quit_pressed() -> void:
	_confirm_panel.visible = false
