extends Node
## 场景加载与切换（Autoload：SceneManager）。
##
## 只负责切换表现场景，不持有世界数据。
## 世界数据的生命周期由 GameManager / WorldContext 管理。

signal scene_change_requested(scene_path: String)
signal scene_changed(scene_path: String)

const MAIN_MENU_SCENE: String = "res://Scenes/MainMenu/main_menu.tscn"
## 新游戏身份选择的独立全屏场景。
const IDENTITY_SELECT_SCENE: String = "res://Scenes/Identity/identity_select.tscn"
const WORLD_MAP_SCENE: String = "res://Scenes/WorldMap/world_map.tscn"
## 大地图设置弹窗进入的独立游戏设置界面。
const GAME_SETTINGS_SCENE: String = "res://Scenes/Settings/game_settings.tscn"
## 旧战斗场景保留，供旧流程与回归测试使用。
const BATTLE_SCENE: String = "res://Scenes/Battle/battle.tscn"
## 普通村庄入口（原有村庄场景）。
const VILLAGE_SCENE: String = "res://Scenes/Village/village.tscn"
## 普通战斗入口：旧战场表现 + 战前编队系统。
const FORMATION_BATTLE_SCENE: String = "res://Scenes/Battle/formation_battle.tscn"
## 横板卷轴场景保留，但不再作为默认入口。
const SIDE_SCROLL_BATTLE_SCENE: String = "res://Scenes/Battle/side_scroll_battle.tscn"
const SIDE_SCROLL_VILLAGE_SCENE: String = "res://Scenes/Village/side_scroll_village.tscn"
const TOWN_SCENE: String = "res://Scenes/Town/town.tscn"
const CASTLE_SCENE: String = "res://Scenes/Castle/castle.tscn"

var current_scene_path: String = ""


func change_scene(scene_path: String) -> Error:
	if not ResourceLoader.exists(scene_path):
		push_error("场景不存在: %s" % scene_path)
		return ERR_FILE_NOT_FOUND

	if scene_path == current_scene_path and get_tree().current_scene != null:
		return OK

	scene_change_requested.emit(scene_path)
	var error: Error = get_tree().change_scene_to_file(scene_path)
	if error != OK:
		push_error("场景切换失败: %s（错误码 %s）" % [scene_path, error])
		return error

	current_scene_path = scene_path
	scene_changed.emit(scene_path)
	return OK


func reload_current_scene() -> Error:
	if current_scene_path.is_empty():
		return ERR_UNCONFIGURED
	return change_scene(current_scene_path)
