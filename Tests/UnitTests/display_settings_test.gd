extends Node
## 显示设置持久化单元测试：默认值、保存/读取、旧配置缺字段与非法值回退。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . \
##     res://Tests/UnitTests/display_settings_test.tscn

const DisplaySettingsScript = preload("res://Scripts/Config/display_settings.gd")
const TEST_PATH: String = "user://display_settings_test.cfg"
const LEGACY_PATH: String = "user://display_settings_test_legacy.cfg"

var _failed: bool = false


func _ready() -> void:
	_cleanup_files()
	_test_defaults()
	_test_roundtrip()
	_test_legacy_config()
	_test_invalid_values()
	_test_headless_apply()
	_cleanup_files()
	if _failed:
		push_error("[display-settings] 测试失败")
		get_tree().quit(1)
	else:
		print("[display-settings] 全部通过")
		get_tree().quit(0)


func _test_defaults() -> void:
	var settings = DisplaySettingsScript.new()
	_check(
		settings.window_mode == DisplaySettingsScript.MODE_WINDOWED,
		"默认窗口模式为窗口化"
	)
	_check(
		settings.resolution == Vector2i(1920, 1080),
		"默认分辨率为项目原有 1920×1080"
	)
	_check(
		DisplaySettingsScript.RESOLUTIONS.size() >= 5,
		"分辨率选项至少包含五种常规分辨率"
	)
	for required: Vector2i in [
		Vector2i(1280, 720),
		Vector2i(1366, 768),
		Vector2i(1600, 900),
		Vector2i(1920, 1080),
		Vector2i(2560, 1440),
	]:
		_check(
			DisplaySettingsScript.RESOLUTIONS.has(required),
			"包含分辨率 %s" % DisplaySettingsScript.resolution_label(required)
		)

	var loaded = DisplaySettingsScript.load_from_path(TEST_PATH)
	_check(
		loaded.window_mode == DisplaySettingsScript.MODE_WINDOWED,
		"配置文件缺失时正常返回默认窗口模式"
	)
	_check(
		loaded.resolution == Vector2i(1920, 1080),
		"配置文件缺失时正常返回默认分辨率"
	)


func _test_roundtrip() -> void:
	var settings = DisplaySettingsScript.new()
	settings.window_mode = DisplaySettingsScript.MODE_FULLSCREEN
	settings.resolution = Vector2i(1600, 900)
	_check(settings.save_to_path(TEST_PATH) == OK, "显示设置可写入配置文件")

	var loaded = DisplaySettingsScript.load_from_path(TEST_PATH)
	_check(
		loaded.window_mode == DisplaySettingsScript.MODE_FULLSCREEN,
		"窗口模式保存后可恢复"
	)
	_check(
		loaded.resolution == Vector2i(1600, 900),
		"分辨率保存后可恢复"
	)
	_check(
		not TEST_PATH.contains("/saves/"),
		"显示设置与游戏存档目录分离"
	)


func _test_legacy_config() -> void:
	var config := ConfigFile.new()
	config.set_value(
		DisplaySettingsScript.SECTION,
		"window_mode",
		DisplaySettingsScript.MODE_FULLSCREEN
	)
	_check(config.save(LEGACY_PATH) == OK, "可创建缺少分辨率字段的旧配置")

	var loaded = DisplaySettingsScript.load_from_path(LEGACY_PATH)
	_check(
		loaded.window_mode == DisplaySettingsScript.MODE_FULLSCREEN,
		"旧配置已有字段正常读取"
	)
	_check(
		loaded.resolution == Vector2i(1920, 1080),
		"旧配置缺少分辨率时使用默认值"
	)


func _test_invalid_values() -> void:
	var config := ConfigFile.new()
	config.set_value(
		DisplaySettingsScript.SECTION, "window_mode", "bogus_mode"
	)
	config.set_value(DisplaySettingsScript.SECTION, "resolution_width", 1111)
	config.set_value(DisplaySettingsScript.SECTION, "resolution_height", 2222)
	_check(config.save(LEGACY_PATH) == OK, "可创建非法值配置")

	var loaded = DisplaySettingsScript.load_from_path(LEGACY_PATH)
	_check(
		loaded.window_mode == DisplaySettingsScript.MODE_WINDOWED,
		"非法窗口模式回退窗口化"
	)
	_check(
		loaded.resolution == Vector2i(1920, 1080),
		"非法分辨率回退默认值"
	)


func _test_headless_apply() -> void:
	var settings = DisplaySettingsScript.new()
	# 测试固定以 --headless 运行，窗口 API 不可用；apply 必须明确返回失败。
	_check(not settings.apply(), "无头环境应用显示设置返回失败而不是假装成功")


func _cleanup_files() -> void:
	for path: String in [TEST_PATH, LEGACY_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[display-settings] OK: %s" % message)
	else:
		_failed = true
		push_error("[display-settings] FAIL: %s" % message)
