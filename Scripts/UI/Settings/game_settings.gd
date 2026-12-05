extends Control
## 独立游戏设置界面（场景级）。
##
## 显示设置立即作用于窗口，并保存到 user://display_settings.cfg；
## 与游戏存档分离。界面打开期间通过 TimeManager 暂停世界，离开时释放该暂停原因。

const MapUiKitScript = preload("res://Scripts/UI/WorldMap/map_ui_kit.gd")
const DisplaySettingsScript = preload("res://Scripts/Config/display_settings.gd")

const PANEL_SIZE := Vector2(640.0, 440.0)
const ROW_LABEL_WIDTH: float = 120.0
const CONTROL_WIDTH: float = 320.0


var _settings = null
var _window_mode_option: OptionButton = null
var _resolution_option: OptionButton = null
var _status_label: Label = null
var _apply_error: String = ""


func _ready() -> void:
	theme = UiTheme.create()
	# 设置界面独立于大地图，必须保证世界时间不推进。
	TimeManager.push_pause(GameManager.PAUSE_REASON_UI_PANEL)
	_settings = DisplaySettingsScript.load_default()
	# 打开界面时重新应用已保存的显示设置，保证界面选项与实际窗口一致。
	if not _settings.apply():
		_apply_error = "当前环境不支持修改窗口显示。"
	_build()
	_refresh_status()


func _exit_tree() -> void:
	TimeManager.pop_pause(GameManager.PAUSE_REASON_UI_PANEL)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if key_event.pressed and not key_event.echo \
			and key_event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_return_to_world_map()


func _build() -> void:
	var background := ColorRect.new()
	background.name = "SettingsBackground"
	background.color = Color(0.08, 0.09, 0.11, 1.0)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	MapUiKitScript.set_full_rect(background)
	add_child(background)

	var panel := PanelContainer.new()
	panel.name = "GameSettingsPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	MapUiKitScript.center_panel(panel, PANEL_SIZE)
	add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	var title := MapUiKitScript.make_label("游戏设置", 26)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	column.add_child(HSeparator.new())

	_window_mode_option = _make_option("GameSettingsWindowModeOption")
	_window_mode_option.add_item("窗口化", 0)
	_window_mode_option.add_item("全屏", 1)
	_window_mode_option.select(
		1 if _settings.window_mode == DisplaySettingsScript.MODE_FULLSCREEN else 0
	)
	_window_mode_option.item_selected.connect(_on_window_mode_selected)
	_add_setting_row(column, "窗口模式", _window_mode_option)

	_resolution_option = _make_option("GameSettingsResolutionOption")
	var selected_index: int = 0
	for index: int in DisplaySettingsScript.RESOLUTIONS.size():
		var value: Vector2i = DisplaySettingsScript.RESOLUTIONS[index]
		_resolution_option.add_item(
			DisplaySettingsScript.resolution_label(value), index
		)
		if value == _settings.resolution:
			selected_index = index
	_resolution_option.select(selected_index)
	_resolution_option.item_selected.connect(_on_resolution_selected)
	_add_setting_row(column, "屏幕分辨率", _resolution_option)

	_status_label = MapUiKitScript.make_label("", 14)
	_status_label.name = "GameSettingsStatusLabel"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.modulate = Color(0.78, 0.78, 0.78)
	column.add_child(_status_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)

	var back_button := MapUiKitScript.make_button("返回大地图", "SettingsBackButton")
	back_button.custom_minimum_size = Vector2(200.0, 42.0)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_button.pressed.connect(_return_to_world_map)
	column.add_child(back_button)


func _add_setting_row(
	parent: VBoxContainer, text: String, control: Control
) -> void:
	var row := HBoxContainer.new()
	row.name = "GameSettingsRow_%s" % control.name
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(row)

	var label := MapUiKitScript.make_label(text, 16)
	label.custom_minimum_size = Vector2(ROW_LABEL_WIDTH, 0.0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)

	control.custom_minimum_size = Vector2(CONTROL_WIDTH, 38.0)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)


func _make_option(node_name: String) -> OptionButton:
	var option := OptionButton.new()
	option.name = node_name
	option.focus_mode = Control.FOCUS_NONE
	option.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(17))
	option.add_theme_stylebox_override(
		"normal", _make_option_style(Color("#151c25"), Color("#39485a"), 1)
	)
	option.add_theme_stylebox_override(
		"hover", _make_option_style(Color("#1e2935"), Color("#e0b66a"), 1)
	)
	option.add_theme_stylebox_override(
		"pressed", _make_option_style(Color("#302714"), Color("#e0b66a"), 2)
	)
	option.add_theme_stylebox_override(
		"focus", _make_option_style(Color("#151c25"), Color("#39485a"), 1)
	)
	option.add_theme_color_override("font_color", Color("#e8eef4"))
	option.add_theme_color_override("font_hover_color", Color("#ffffff"))
	option.add_theme_color_override("font_pressed_color", Color("#e0b66a"))
	return option


func _make_option_style(bg: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(4)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


func _on_window_mode_selected(index: int) -> void:
	if _settings == null:
		return
	_settings.window_mode = (
		DisplaySettingsScript.MODE_FULLSCREEN if index == 1
		else DisplaySettingsScript.MODE_WINDOWED
	)
	_apply_and_save()


func _on_resolution_selected(index: int) -> void:
	if _settings == null:
		return
	if index < 0 or index >= DisplaySettingsScript.RESOLUTIONS.size():
		return
	_settings.resolution = DisplaySettingsScript.RESOLUTIONS[index]
	_apply_and_save()


func _apply_and_save() -> void:
	_apply_error = ""
	var save_error: Error = _settings.save()
	if save_error != OK:
		_apply_error = "设置保存失败（错误码 %s）。" % save_error
	if not _settings.apply():
		_apply_error = "当前环境不支持修改窗口显示。"
	_refresh_status()
	# 窗口模式切换后尺寸由系统在下一帧确定，延迟一次再显示实际值。
	call_deferred("_refresh_status")


func _refresh_status() -> void:
	if _status_label == null or _settings == null:
		return
	if not _apply_error.is_empty():
		_status_label.text = _apply_error
		return
	if DisplayServer.get_name() == "headless":
		_status_label.text = "已保存：%s · %s" % [
			_settings.get_mode_label(), _settings.get_resolution_label()
		]
		return
	var effective_mode: String = _settings.get_effective_mode()
	var effective_resolution: Vector2i = _settings.get_effective_resolution()
	_status_label.text = "当前窗口：%s · %s" % [
		_settings.get_mode_label(effective_mode),
		DisplaySettingsScript.resolution_label(effective_resolution),
	]
	if effective_mode == DisplaySettingsScript.MODE_FULLSCREEN \
			and effective_resolution != _settings.resolution:
		_status_label.text += "（当前显示器无法切换到所选分辨率）"


func _return_to_world_map() -> void:
	SceneManager.change_scene(SceneManager.WORLD_MAP_SCENE)
