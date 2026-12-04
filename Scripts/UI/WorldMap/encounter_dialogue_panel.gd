class_name EncounterDialoguePanel
extends PanelContainer
## 大地图通用部队交互对话面板。
##
## 只显示 EncounterDialogueController 提供的快照：
## 说话者、身份/兵力、文本、动态选项与“任意键继续”提示。
## 不判断关系、不修改世界数据、不启动战斗。

signal choice_selected(choice_id: String)
signal continue_requested

const MapUiKitScript = preload("res://Scripts/UI/WorldMap/map_ui_kit.gd")
const PANEL_WIDTH: float = 1040.0
const PANEL_HEIGHT: float = 380.0
const PANEL_BOTTOM_MARGIN: float = 40.0
const PORTRAIT_SIZE := Vector2(180.0, 220.0)
## 刚进入“任意键继续”时忽略极短时间内的输入，避免同一次点击被重复识别。
const CONTINUE_INPUT_ARM_FRAMES: int = 1

var _portrait: EncounterPortrait = null
var _name_label: Label = null
var _meta_label: Label = null
var _relation_label: Label = null
var _text_label: Label = null
var _status_label: Label = null
var _continue_label: Label = null
var _choice_scroll: ScrollContainer = null
var _choice_box: VBoxContainer = null
var _unit_manager: UnitManager = null
var _awaiting_continue: bool = false
var _continue_armed_frame: int = 0


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_bottom_layout()
	_build()


func setup(unit_manager: UnitManager) -> void:
	_unit_manager = unit_manager
	if _portrait != null:
		_portrait.setup(unit_manager)


func is_open() -> bool:
	return visible


func close() -> void:
	visible = false
	_awaiting_continue = false
	if _portrait != null:
		_portrait.clear()


## 显示一个对话节点。leader 为空时使用安全剪影。
func show_snapshot(snapshot: Dictionary, leader: UnitData) -> void:
	if _name_label == null:
		return
	visible = true
	_name_label.text = str(snapshot.get("speaker_name", ""))
	_meta_label.text = str(snapshot.get("meta_text", ""))
	var relation_text: String = str(snapshot.get("personal_relation_text", ""))
	_relation_label.text = relation_text
	_relation_label.visible = not relation_text.is_empty()
	if not relation_text.is_empty():
		_relation_label.add_theme_color_override(
			"font_color",
			_relation_color(str(snapshot.get("personal_relation_tier", "")))
		)
	_text_label.text = str(snapshot.get("text", ""))
	_status_label.text = str(snapshot.get("status", ""))
	if _portrait != null:
		if leader != null:
			_portrait.show_leader(leader)
		else:
			_portrait.clear()
	_rebuild_choices(snapshot.get("choices", []))
	var hint: String = str(snapshot.get("continue_hint", ""))
	_continue_label.text = hint
	_continue_label.visible = not hint.is_empty()
	_awaiting_continue = not hint.is_empty()
	if _awaiting_continue:
		_continue_armed_frame = Engine.get_process_frames() + CONTINUE_INPUT_ARM_FRAMES


func _input(event: InputEvent) -> void:
	if not visible or not _awaiting_continue:
		return
	if Engine.get_process_frames() < _continue_armed_frame:
		return
	var accepted: bool = false
	if event is InputEventKey:
		var key := event as InputEventKey
		accepted = key.pressed and not key.echo
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		accepted = mouse.pressed
	if not accepted:
		return
	_awaiting_continue = false
	get_viewport().set_input_as_handled()
	continue_requested.emit()


func _rebuild_choices(raw_choices: Variant) -> void:
	for child: Node in _choice_box.get_children():
		_choice_box.remove_child(child)
		child.queue_free()

	var choices: Array = raw_choices if raw_choices is Array else []
	var shown: int = 0
	for index: int in range(choices.size()):
		var value: Variant = choices[index]
		if not value is Dictionary:
			continue
		var choice: Dictionary = value
		# 不满足当前条件的选项直接隐藏，不显示灰色禁用按钮。
		# 点击路径仍由 EncounterDialogueController.choose() 复核条件。
		if bool(choice.get("disabled", false)):
			continue
		var button := MapUiKitScript.make_button(
			str(choice.get("text", "")), "DialogueChoiceButton_%d" % shown
		)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0.0, 34.0)
		var choice_id: String = str(choice.get("id", ""))
		button.pressed.connect(_on_choice_pressed.bind(choice_id))
		_choice_box.add_child(button)
		shown += 1
	_choice_scroll.visible = shown > 0


func _on_choice_pressed(choice_id: String) -> void:
	_awaiting_continue = false
	choice_selected.emit(choice_id)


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


func _apply_bottom_layout() -> void:
	anchor_left = 0.5
	anchor_top = 1.0
	anchor_right = 0.5
	anchor_bottom = 1.0
	offset_left = -PANEL_WIDTH * 0.5
	offset_right = PANEL_WIDTH * 0.5
	offset_top = -PANEL_BOTTOM_MARGIN - PANEL_HEIGHT
	offset_bottom = -PANEL_BOTTOM_MARGIN


func _build() -> void:
	var margin := MarginContainer.new()
	margin.name = "DialogueMargin"
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var row := HBoxContainer.new()
	row.name = "DialogueRow"
	row.add_theme_constant_override("separation", 20)
	margin.add_child(row)

	_portrait = EncounterPortrait.new()
	_portrait.name = "EncounterDialoguePortrait"
	_portrait.custom_minimum_size = PORTRAIT_SIZE
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_portrait)

	var column := VBoxContainer.new()
	column.name = "DialogueColumn"
	column.add_theme_constant_override("separation", 6)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)

	_name_label = MapUiKitScript.make_label("", 24)
	_name_label.name = "DialogueSpeakerLabel"
	column.add_child(_name_label)

	_meta_label = MapUiKitScript.make_label("", 15)
	_meta_label.name = "DialogueMetaLabel"
	column.add_child(_meta_label)

	_relation_label = MapUiKitScript.make_label("", 14)
	_relation_label.name = "DialogueRelationLabel"
	_relation_label.visible = false
	column.add_child(_relation_label)

	_text_label = MapUiKitScript.make_label("", 17)
	_text_label.name = "DialogueTextLabel"
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.custom_minimum_size = Vector2(0.0, 56.0)
	column.add_child(_text_label)

	_status_label = MapUiKitScript.make_label("", 13)
	_status_label.name = "DialogueStatusLabel"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(0.0, 22.0)
	column.add_child(_status_label)

	_choice_scroll = ScrollContainer.new()
	_choice_scroll.name = "DialogueChoices"
	_choice_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_choice_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_choice_scroll.custom_minimum_size = Vector2(0.0, 92.0)
	_choice_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_choice_scroll)

	_choice_box = VBoxContainer.new()
	_choice_box.name = "DialogueChoiceList"
	_choice_box.add_theme_constant_override("separation", 6)
	_choice_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choice_scroll.add_child(_choice_box)

	_continue_label = MapUiKitScript.make_label("", 14)
	_continue_label.name = "DialogueContinueHint"
	_continue_label.add_theme_color_override("font_color", Color(0.86, 0.78, 0.58))
	_continue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_continue_label.visible = false
	column.add_child(_continue_label)
