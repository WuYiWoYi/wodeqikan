class_name CultureDefinition
extends Resource
## 新游戏文化静态配置（Data/Cultures/*.tres）。
##
## 只描述文化的展示、UI 与姓名池配置。天赋当前仅用于界面展示，
## 不写入任何运行时系统；运行时实体只持久化 culture_id，不保存本资源副本。

@export_category("Culture")
## 唯一文化标识，身份配置通过 culture_id 关联。
@export var culture_id: String = ""
## 文化选项与路线预览中的完整名称，例如“多拉曼人”。
@export var display_name: String = ""
## 短名称，用于“多拉曼文化的城镇”和百科图文展示；留空时回退为
## display_name 去掉末尾“人”。
@export var short_name: String = ""
## 文化 UI 贴图路径（百科与定居点图文混排使用）。
@export_file("*.png") var ui_texture_path: String = ""

@export_category("Names")
## 该文化 NPC 的姓名池。仅用于村庄头人、城镇商人与铁匠的首次命名；
## 姓名写入人物数据后不再重新随机。
@export var name_pool: PackedStringArray = PackedStringArray()

@export_category("Description")
## 文化选择界面左侧展示的背景介绍。
@export_multiline var description: String = ""
## 文化天赋预览行；未确定的条目使用“待设定”占位，不自行补充数值。
@export var talent_lines: PackedStringArray = PackedStringArray()

@export_category("Ordering")
## 文化选择界面的显示顺序，升序。
@export var sort_order: int = 0
## 关闭后不会出现在文化选择界面，但仍保留配置。
@export var enabled: bool = true


func validate() -> bool:
	return not culture_id.strip_edges().is_empty() \
		and not display_name.strip_edges().is_empty()


## 展示用短名称：优先使用显式配置，否则去掉完整的“人”后缀。
func get_short_name() -> String:
	var configured: String = short_name.strip_edges()
	if not configured.is_empty():
		return configured
	var full: String = display_name.strip_edges()
	if full.length() > 1 and full.ends_with("人"):
		return full.substr(0, full.length() - 1)
	return full
