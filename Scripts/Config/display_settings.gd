class_name DisplaySettings
extends RefCounted
## 显示设置（窗口模式与窗口分辨率）的读取、保存与应用。
##
## 设置保存在 user:// 下的独立配置文件，与游戏存档分离；只影响窗口本身，
## 不修改项目内部逻辑分辨率、世界坐标或任何游戏参数。
## 旧配置缺少字段或包含无效值时回退默认值，不阻断启动。

const CONFIG_PATH: String = "user://display_settings.cfg"
const SECTION: String = "display"

const MODE_WINDOWED: String = "windowed"
const MODE_FULLSCREEN: String = "fullscreen"

## 项目原有默认分辨率；无历史配置时优先使用。
const DEFAULT_RESOLUTION := Vector2i(1920, 1080)

## 设置界面提供的常规分辨率；顺序即界面显示顺序。
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

var window_mode: String = MODE_WINDOWED
var resolution: Vector2i = DEFAULT_RESOLUTION


## 读取默认配置文件；文件不存在或损坏时返回可用默认值。
static func load_default() -> DisplaySettings:
	return load_from_path(CONFIG_PATH)


## 从指定路径读取；缺失字段使用默认值，非法值回退默认值。
static func load_from_path(path: String) -> DisplaySettings:
	var settings := DisplaySettings.new()
	if not FileAccess.file_exists(path):
		settings.resolution = _default_resolution_for_screen()
		return settings

	var config := ConfigFile.new()
	var error: Error = config.load(path)
	if error != OK:
		push_warning("显示设置读取失败，使用默认值: %s（错误码 %s）" % [path, error])
		settings.resolution = _default_resolution_for_screen()
		return settings

	var saved_mode: String = str(
		config.get_value(SECTION, "window_mode", MODE_WINDOWED)
	)
	if saved_mode == MODE_FULLSCREEN or saved_mode == MODE_WINDOWED:
		settings.window_mode = saved_mode

	var width: int = int(config.get_value(SECTION, "resolution_width", 0))
	var height: int = int(config.get_value(SECTION, "resolution_height", 0))
	var saved_resolution := Vector2i(width, height)
	if RESOLUTIONS.has(saved_resolution):
		settings.resolution = saved_resolution
	return settings


## 保存到默认配置文件。
func save() -> Error:
	return save_to_path(CONFIG_PATH)


func save_to_path(path: String) -> Error:
	var config := ConfigFile.new()
	config.set_value(SECTION, "window_mode", window_mode)
	config.set_value(SECTION, "resolution_width", resolution.x)
	config.set_value(SECTION, "resolution_height", resolution.y)
	return config.save(path)


## 立即应用到当前窗口。无头环境没有可操作窗口，返回 false 由界面提示。
func apply() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if window_mode == MODE_FULLSCREEN:
		_apply_fullscreen()
	else:
		_apply_windowed()
	return true


## 当前窗口的实际模式；读取失败时使用已保存的模式。
func get_effective_mode() -> String:
	if DisplayServer.get_name() == "headless":
		return window_mode
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN \
			or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		return MODE_FULLSCREEN
	return MODE_WINDOWED


## 当前窗口的实际像素尺寸；无头环境返回已保存的分辨率。
func get_effective_resolution() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return resolution
	return DisplayServer.window_get_size()


func get_mode_label(mode: String = "") -> String:
	var target: String = window_mode if mode.is_empty() else mode
	return "全屏" if target == MODE_FULLSCREEN else "窗口化"


func get_resolution_label() -> String:
	return "%d × %d" % [resolution.x, resolution.y]


## 分辨率在设置选项中的索引；不在列表内时返回 -1。
func get_resolution_index() -> int:
	return RESOLUTIONS.find(resolution)


static func resolution_label(value: Vector2i) -> String:
	return "%d × %d" % [value.x, value.y]


## 首次启动的默认分辨率：桌面足够大时沿用项目原分辨率，
## 否则取能完整放入桌面的最大常规分辨率。
static func _default_resolution_for_screen() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return DEFAULT_RESOLUTION
	var screen_size: Vector2i = DisplayServer.screen_get_size(
		DisplayServer.window_get_current_screen()
	)
	if screen_size.x <= 0 or screen_size.y <= 0:
		return DEFAULT_RESOLUTION
	if screen_size.x >= DEFAULT_RESOLUTION.x \
			and screen_size.y >= DEFAULT_RESOLUTION.y:
		return DEFAULT_RESOLUTION
	var best := RESOLUTIONS[0]
	for candidate: Vector2i in RESOLUTIONS:
		if candidate.x <= screen_size.x and candidate.y <= screen_size.y:
			best = candidate
	return best


func _apply_windowed() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(resolution)
	_center_window()


## 全屏使用 Godot 的独占全屏；平台不支持时退回无边框全屏。
## Godot 4 的独占全屏在桌面端使用显示器原生分辨率，window_set_size 不能切换
## 显示模式；仍尝试设置尺寸，若实际尺寸与所选不一致，由界面如实提示。
func _apply_fullscreen() -> void:
	var fullscreen_mode: DisplayServer.WindowMode = (
		DisplayServer.WINDOW_MODE_FULLSCREEN
		if OS.has_feature("web")
		else DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	)
	if DisplayServer.window_get_mode() != fullscreen_mode:
		DisplayServer.window_set_mode(fullscreen_mode)
	DisplayServer.window_set_size(resolution)


func _center_window() -> void:
	var screen: int = DisplayServer.window_get_current_screen()
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
	var offset := Vector2i(
		maxi(0, int((usable.size.x - resolution.x) * 0.5)),
		maxi(0, int((usable.size.y - resolution.y) * 0.5))
	)
	DisplayServer.window_set_position(usable.position + offset)
