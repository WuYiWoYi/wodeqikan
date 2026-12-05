class_name CultureCatalog
extends RefCounted
## 文化静态配置只读目录（Data/Cultures/*.tres）。
##
## 文化展示名称、短名称、UI 贴图与姓名池都由同一份 CultureDefinition 提供，
## 运行时实体只保存 culture_id；本类不保存任何世界状态，也不进入存档。
## 只应由展示/命名逻辑读取，不能作为政治、外交或天赋结算依据。

const CONFIG_DIR: String = "res://Data/Cultures"

static var _shared: CultureCatalog = null
var _cultures: Dictionary = {}


## 进程内共享实例；文化配置是只读静态资源，加载一次即可。
static func shared() -> CultureCatalog:
	if _shared == null:
		_shared = CultureCatalog.new()
		_shared._load_all()
	return _shared


## 测试/工具可显式重建目录缓存；正常游戏流程不需要调用。
static func reset_cache() -> void:
	_shared = null


func get_culture(culture_id: String) -> CultureDefinition:
	if culture_id.is_empty():
		return null
	return _cultures.get(culture_id) as CultureDefinition


func has_culture(culture_id: String) -> bool:
	return _cultures.has(culture_id)


func get_all_cultures() -> Array[CultureDefinition]:
	var result: Array[CultureDefinition] = []
	for value: Variant in _cultures.values():
		var culture := value as CultureDefinition
		if culture != null:
			result.append(culture)
	return result


## 展示短名称；未配置或 ID 为空时返回空字符串，调用方据此隐藏整行。
func get_short_name(culture_id: String) -> String:
	var culture := get_culture(culture_id)
	return culture.get_short_name() if culture != null else ""


func get_display_name(culture_id: String) -> String:
	var culture := get_culture(culture_id)
	return culture.display_name if culture != null else ""


func get_ui_texture_path(culture_id: String) -> String:
	var culture := get_culture(culture_id)
	return culture.ui_texture_path if culture != null else ""


## 缺失或未配置贴图时返回 null，图文展示不显示空白占位。
func get_ui_texture(culture_id: String) -> Texture2D:
	var path: String = get_ui_texture_path(culture_id)
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func get_name_pool(culture_id: String) -> PackedStringArray:
	var culture := get_culture(culture_id)
	return culture.name_pool if culture != null else PackedStringArray()


func _load_all() -> void:
	_cultures.clear()
	var dir: DirAccess = DirAccess.open(CONFIG_DIR)
	if dir == null:
		push_error("文化配置目录不存在: %s" % CONFIG_DIR)
		return
	var file_names: Array[String] = []
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.ends_with(".tres"):
			file_names.append(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()
	file_names.sort()
	for name: String in file_names:
		var path: String = CONFIG_DIR.path_join(name)
		var config := load(path) as CultureDefinition
		if config == null or not config.validate():
			push_error("文化配置无效: %s" % path)
			continue
		if _cultures.has(config.culture_id):
			push_error("文化 ID 重复: %s" % config.culture_id)
			continue
		_cultures[config.culture_id] = config
