extends Control
## 独立游戏设置界面（场景级）。
##
## 本次只建立入口、独立布局与返回大地图的流程；具体设置项后续补充。
## 界面打开期间通过 TimeManager 暂停世界，离开时释放该暂停原因。

const MapUiKitScript = preload("res://Scripts/UI/WorldMap/map_ui_kit.gd")

const PANEL_SIZE := Vector2(640.0, 420.0)


func _ready() -> void:
	theme = UiTheme.create()
	# 设置界面独立于大地图，必须保证世界时间不推进。
	TimeManager.push_pause(GameManager.PAUSE_REASON_UI_PANEL)
	_build()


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

	var hint := MapUiKitScript.make_label(
		"设置内容将在后续版本中补充。", 15
	)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate = Color(0.78, 0.78, 0.78)
	column.add_child(hint)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)

	var back_button := MapUiKitScript.make_button("返回大地图", "SettingsBackButton")
	back_button.custom_minimum_size = Vector2(200.0, 42.0)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_button.pressed.connect(_return_to_world_map)
	column.add_child(back_button)


func _return_to_world_map() -> void:
	SceneManager.change_scene(SceneManager.WORLD_MAP_SCENE)
