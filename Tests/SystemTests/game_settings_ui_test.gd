extends Node
## 游戏设置界面布局测试：窗口模式/分辨率控件存在、选项完整、1280×720 不越界。
## 不触发保存与窗口切换，避免污染本机显示设置。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . \
##     res://Tests/SystemTests/game_settings_ui_test.tscn

const DisplaySettingsScript = preload("res://Scripts/Config/display_settings.gd")

var _failed: bool = false
var _screen: Control = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[game-settings-ui] 测试失败")
		get_tree().quit(1)
	else:
		print("[game-settings-ui] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame

	TimeManager.start_session()
	TimeManager.clear_pauses()
	var packed := load("res://Scenes/Settings/game_settings.tscn") as PackedScene
	_check(packed != null, "游戏设置场景可加载")
	if packed == null:
		return
	_screen = packed.instantiate() as Control
	add_child(_screen)
	await get_tree().process_frame
	await get_tree().process_frame

	var panel := _screen.find_child("GameSettingsPanel", true, false) as PanelContainer
	var mode_option := _screen.find_child(
		"GameSettingsWindowModeOption", true, false
	) as OptionButton
	var resolution_option := _screen.find_child(
		"GameSettingsResolutionOption", true, false
	) as OptionButton
	var status := _screen.find_child(
		"GameSettingsStatusLabel", true, false
	) as Label
	_check(
		panel != null and mode_option != null
			and resolution_option != null and status != null,
		"窗口模式、分辨率与状态提示控件存在"
	)
	if panel == null or mode_option == null \
			or resolution_option == null or status == null:
		return

	_check(mode_option.item_count == 2, "窗口模式提供两个选项")
	_check(
		mode_option.get_item_text(0) == "窗口化"
			and mode_option.get_item_text(1) == "全屏",
		"窗口模式选项为窗口化/全屏"
	)
	_check(
		mode_option.selected == 0 or mode_option.selected == 1,
		"窗口模式当前选择有效"
	)
	_check(
		resolution_option.item_count == DisplaySettingsScript.RESOLUTIONS.size(),
		"分辨率选项数量与配置一致"
	)
	for index: int in DisplaySettingsScript.RESOLUTIONS.size():
		var expected: String = DisplaySettingsScript.resolution_label(
			DisplaySettingsScript.RESOLUTIONS[index]
		)
		_check(
			resolution_option.get_item_text(index) == expected,
			"分辨率选项第 %d 项为 %s" % [index + 1, expected]
		)
	_check(
		resolution_option.selected >= 0
			and resolution_option.selected < resolution_option.item_count,
		"分辨率当前选择有效"
	)
	_check(not status.text.is_empty(), "显示当前窗口状态提示")

	var viewport_size: Vector2 = _screen.get_viewport_rect().size
	var panel_rect: Rect2 = panel.get_global_rect()
	_check(
		panel_rect.position.x >= 0.0
			and panel_rect.end.x <= viewport_size.x + 0.5
			and panel_rect.position.y >= 0.0
			and panel_rect.end.y <= viewport_size.y + 0.5,
		"设置面板完整位于 1280×720 屏幕内"
	)
	_check(
		is_equal_approx(panel_rect.get_center().x, viewport_size.x * 0.5),
		"设置面板水平居中"
	)


func _cleanup() -> void:
	TimeManager.clear_pauses()
	if is_instance_valid(_screen):
		_screen.queue_free()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[game-settings-ui] OK: %s" % message)
	else:
		_failed = true
		push_error("[game-settings-ui] FAIL: %s" % message)
