class_name EncounterDialoguePanel
extends "res://Scripts/UI/Dialogue/dialogue_panel.gd"
## 大地图通用部队交互对话面板。
##
## 只显示 EncounterDialogueController 提供的快照：
## 说话者、身份/兵力、文本、动态选项与“任意键继续”提示。
## 不判断关系、不修改世界数据、不启动战斗。
##
## 视觉布局继承 DialoguePanel（左侧头像、上方身份、下方对话与按钮分组），
## 本类只负责把快照映射为公共面板状态。

const PANEL_WIDTH: float = 1040.0
const PANEL_HEIGHT: float = 380.0
const PANEL_BOTTOM_MARGIN: float = 40.0
const PORTRAIT_SIZE := Vector2(180.0, 220.0)
## 对话头像与小地图 NPC 对话共用半身像比例；只移动画框内角色，
## 不改变左侧布局占用与对话框尺寸。
const PORTRAIT_CONTENT_OFFSET_Y: float = -100.0


func setup(unit_manager: UnitManager, _ignored_config: Dictionary = {}) -> void:
	super.setup(unit_manager, {
		"panel_width": PANEL_WIDTH,
		"panel_height": PANEL_HEIGHT,
		"bottom_margin": PANEL_BOTTOM_MARGIN,
		"portrait_name": "EncounterDialoguePortrait",
		"portrait_size": PORTRAIT_SIZE,
		# 与小地图 NPC 对话相同的半身像放大；头像内隐藏武器/马匹。
		"half_body": true,
		"hide_weapon": true,
		"hide_mount": true,
		"name_prefix": "",
		"choice_name_prefix": "DialogueChoiceButton",
		"text_min_height": 56.0,
	})


## 显示一个对话节点。leader 为空时使用安全剪影。
func show_snapshot(snapshot: Dictionary, leader: UnitData) -> void:
	var meta_lines: Array = []
	var meta_text: String = str(snapshot.get("meta_text", ""))
	if not meta_text.is_empty():
		meta_lines.append({
			"text": meta_text,
			"size": 15,
			"name": "DialogueMetaLabel",
		})
	var relation_text: String = str(snapshot.get("personal_relation_text", ""))
	if not relation_text.is_empty():
		meta_lines.append({
			"text": relation_text,
			"size": 14,
			"name": "DialogueRelationLabel",
			"color": _relation_color(
				str(snapshot.get("personal_relation_tier", ""))
			),
		})

	apply_state({
		"speaker_name": str(snapshot.get("speaker_name", "")),
		"identity_text": "",
		"meta_lines": meta_lines,
		"text": str(snapshot.get("text", "")),
		"status": str(snapshot.get("status", "")),
		"choices": snapshot.get("choices", []),
		"continue_hint": str(snapshot.get("continue_hint", "")),
		"portrait_unit": leader,
		"portrait_offset_y": PORTRAIT_CONTENT_OFFSET_Y,
	})


## 关系层级只影响显示颜色；数值与分级文本来自 RelationshipManager。
func _relation_color(tier_key: String) -> Color:
	match tier_key:
		"SEVERE_HOSTILE":
			return Color("#e05a5a")
		"UNFRIENDLY":
			return Color("#e8a06a")
		"FRIENDLY":
			return Color("#6fd08a")
		"VERY_FRIENDLY":
			return Color("#9be8a8")
		_:
			return Color("#f3ead6")
