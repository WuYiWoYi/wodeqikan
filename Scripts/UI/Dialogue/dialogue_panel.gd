class_name DialoguePanel
extends PanelContainer
## 通用对话框：左侧人物半身像，右侧上方身份信息，下方对话文本与交互按钮。
##
## 只负责视觉布局、控件生成和基础输入（任意键继续），不读取世界数据、
## 不判断关系，也不执行任何业务逻辑。具体场景通过 setup() 提供人物与文本，
## 通过 apply_state() 刷新当前快照，并监听 choice_selected / continue_requested。
##
## 大地图遭遇对话、村庄头人对话与城镇要人对话共用本组件，避免各自重复
## 搭建头像、身份区和对话按钮区。不同场景只提供各自的数据与按钮动作。

signal choice_selected(choice_id: String)
signal continue_requested

const EncounterPortraitScript = preload(
	"res://Scripts/UI/WorldMap/encounter_portrait.gd"
)
const MapUiKitScript = preload("res://Scripts/UI/WorldMap/map_ui_kit.gd")

const DEFAULT_PANEL_WIDTH: float = 1240.0
const DEFAULT_PANEL_HEIGHT: float = 276.0
const DEFAULT_BOTTOM_MARGIN: float = 24.0
const DEFAULT_PORTRAIT_SIZE := Vector2(180.0, 220.0)
const NAME_FONT_SIZE: int = 24
const IDENTITY_FONT_SIZE: int = 15
const TEXT_FONT_SIZE: int = 17
const STATUS_FONT_SIZE: int = 13
const CONTINUE_FONT_SIZE: int = 14
const MUTED_COLOR := Color(0.72, 0.67, 0.55)
## 刚进入“任意键继续”时忽略极短时间内的输入，避免同一次点击被重复识别。
const CONTINUE_INPUT_ARM_FRAMES: int = 1

var _unit_manager: UnitManager = null
var _built: bool = false
var _config: Dictionary = {}
var _name_prefix: String = ""
var _choice_name_prefix: String = "DialogueChoice"

var _portrait: EncounterPortrait = null
var _name_label: Label = null
var _identity_label: Label = null
var _meta_box: VBoxContainer = null
var _text_label: Label = null
var _status_label: Label = null
var _choice_scroll: ScrollContainer = null
var _choice_box: VBoxContainer = null
var _continue_label: Label = null

var _awaiting_continue: bool = false
var _continue_armed_frame: int = 0


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_built()


## 初始化公共面板。config 在首次构建前提供；同一实例只构建一次。
## 支持的键：panel_width / panel_height / bottom_margin / portrait_size /
## portrait_name / portrait_zoom / show_portrait / name_prefix /
## choice_name_prefix / text_min_height。
func setup(unit_manager: UnitManager, config: Dictionary = {}) -> void:
	_unit_manager = unit_manager
	if not _built:
		_config = config.duplicate(true)
		_name_prefix = str(_config.get("name_prefix", ""))
		_choice_name_prefix = str(
			_config.get("choice_name_prefix", "DialogueChoice")
		)
		_build()
		_built = true
	if _portrait != null:
		_portrait.setup(_unit_manager)


func is_open() -> bool:
	return visible


func close() -> void:
	visible = false
	_awaiting_continue = false
	if _portrait != null:
		_portrait.clear()


## 刷新整个对话框。state 键：
## speaker_name / identity_text / meta_lines / text / status / choices /
## continue_hint / portrait_unit / portrait_offset_y。
## portrait_offset_y 只移动画框内的人物贴图，不改变画框尺寸与布局。
func apply_state(state: Dictionary) -> void:
	_ensure_built()
	if _name_label == null:
		return
	visible = true
	_name_label.text = str(state.get("speaker_name", ""))

	var identity_text: String = str(state.get("identity_text", ""))
	_identity_label.text = identity_text
	_identity_label.visible = not identity_text.is_empty()

	_rebuild_meta(state.get("meta_lines", []))
	_text_label.text = str(state.get("text", ""))

	var status_text: String = str(state.get("status", ""))
	_status_label.text = status_text
	_status_label.visible = not status_text.is_empty()

	var portrait_value: Variant = state.get("portrait_unit", null)
	_show_portrait(portrait_value as UnitData)
	if _portrait != null:
		_portrait.set_content_offset_y(
			float(state.get("portrait_offset_y", 0.0))
		)

	_rebuild_choices(state.get("choices", []))

	var hint: String = str(state.get("continue_hint", ""))
	_continue_label.text = hint
	_continue_label.visible = not hint.is_empty()
	_awaiting_continue = not hint.is_empty()
	if _awaiting_continue:
		_continue_armed_frame = (
			Engine.get_process_frames() + CONTINUE_INPUT_ARM_FRAMES
		)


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


func _ensure_built() -> void:
	if _built:
		return
	_build()
	_built = true


func _build() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_bottom_layout()
	add_theme_stylebox_override("panel", make_panel_style())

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

	_build_portrait(row)

	var column := VBoxContainer.new()
	column.name = "DialogueColumn"
	column.add_theme_constant_override("separation", 6)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)

	_name_label = MapUiKitScript.make_label("", NAME_FONT_SIZE)
	_name_label.name = "%sDialogueSpeakerLabel" % _name_prefix
	column.add_child(_name_label)

	_identity_label = MapUiKitScript.make_label("", IDENTITY_FONT_SIZE)
	_identity_label.name = "%sDialogueIdentityLabel" % _name_prefix
	_identity_label.add_theme_color_override("font_color", MUTED_COLOR)
	_identity_label.visible = false
	column.add_child(_identity_label)

	_meta_box = VBoxContainer.new()
	_meta_box.name = "%sDialogueMetaBox" % _name_prefix
	_meta_box.add_theme_constant_override("separation", 2)
	column.add_child(_meta_box)

	_build_dialogue_group(column)


func _build_portrait(row: HBoxContainer) -> void:
	var portrait_size: Vector2 = _config.get(
		"portrait_size", DEFAULT_PORTRAIT_SIZE
	)
	_portrait = EncounterPortraitScript.new()
	_portrait.name = str(_config.get("portrait_name", "DialoguePortrait"))
	_portrait.custom_minimum_size = portrait_size
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_portrait.setup(_unit_manager)
	# 定居点人物头像是展示图，不显示武器/马匹；遭遇对话保持原有完整预览。
	_portrait.set_hide_weapon(bool(_config.get("hide_weapon", false)))
	_portrait.set_hide_mount(bool(_config.get("hide_mount", false)))
	if bool(_config.get("half_body", false)):
		_portrait.configure_preview(portrait_size, 0.0, true)
	row.add_child(_portrait)
	if not bool(_config.get("show_portrait", true)):
		_portrait.visible = false
	var zoom: float = float(_config.get("portrait_zoom", 1.0))
	if not is_equal_approx(zoom, 1.0):
		_portrait.set_display_zoom(zoom)


## 对话文本与按钮共用一个内层边框容器，与村民部队对话保持同一视觉规范。
func _build_dialogue_group(column: VBoxContainer) -> void:
	var group := PanelContainer.new()
	group.name = "DialogueGroup"
	group.mouse_filter = Control.MOUSE_FILTER_PASS
	group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	group.size_flags_vertical = Control.SIZE_EXPAND_FILL
	group.add_theme_stylebox_override("panel", make_group_style())
	column.add_child(group)

	var group_margin := MarginContainer.new()
	group_margin.add_theme_constant_override("margin_left", 12)
	group_margin.add_theme_constant_override("margin_right", 12)
	group_margin.add_theme_constant_override("margin_top", 10)
	group_margin.add_theme_constant_override("margin_bottom", 10)
	group.add_child(group_margin)

	var group_box := VBoxContainer.new()
	group_box.name = "DialogueGroupBox"
	group_box.add_theme_constant_override("separation", 6)
	group_margin.add_child(group_box)

	_text_label = MapUiKitScript.make_label("", TEXT_FONT_SIZE)
	_text_label.name = "%sDialogueTextLabel" % _name_prefix
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.custom_minimum_size = Vector2(
		0.0, float(_config.get("text_min_height", 48.0))
	)
	group_box.add_child(_text_label)

	_status_label = MapUiKitScript.make_label("", STATUS_FONT_SIZE)
	_status_label.name = "%sDialogueStatusLabel" % _name_prefix
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.visible = false
	group_box.add_child(_status_label)

	_choice_scroll = ScrollContainer.new()
	_choice_scroll.name = "%sDialogueChoices" % _name_prefix
	_choice_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_choice_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_choice_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	group_box.add_child(_choice_scroll)

	_choice_box = VBoxContainer.new()
	_choice_box.name = "%sDialogueChoiceList" % _name_prefix
	_choice_box.add_theme_constant_override("separation", 6)
	_choice_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choice_scroll.add_child(_choice_box)

	_continue_label = MapUiKitScript.make_label("", CONTINUE_FONT_SIZE)
	_continue_label.name = "%sDialogueContinueHint" % _name_prefix
	_continue_label.add_theme_color_override("font_color", Color(0.86, 0.78, 0.58))
	_continue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_continue_label.visible = false
	group_box.add_child(_continue_label)


func _show_portrait(unit: UnitData) -> void:
	if _portrait == null:
		return
	if unit != null:
		_portrait.show_leader(unit)
	else:
		_portrait.clear()


func _rebuild_meta(raw_meta: Variant) -> void:
	for child: Node in _meta_box.get_children():
		_meta_box.remove_child(child)
		child.queue_free()
	if not raw_meta is Array:
		return
	for value: Variant in raw_meta:
		var meta: Dictionary = {}
		if value is Dictionary:
			meta = value
		elif value is String:
			meta = {"text": value}
		else:
			continue
		var label := MapUiKitScript.make_label(
			str(meta.get("text", "")), int(meta.get("size", 14))
		)
		var label_name: String = str(meta.get("name", ""))
		if not label_name.is_empty():
			label.name = label_name
		var color_value: Variant = meta.get("color", null)
		if color_value is Color:
			label.add_theme_color_override("font_color", color_value)
		var meta_text: String = str(meta.get("text", ""))
		label.visible = not meta_text.is_empty()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_meta_box.add_child(label)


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
		# 不满足当前条件的选项直接隐藏，由具体场景在业务层复核。
		if bool(choice.get("disabled", false)):
			continue
		var button := MapUiKitScript.make_button(
			str(choice.get("text", "")),
			"%s_%d" % [_choice_name_prefix, shown]
		)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0.0, 36.0)
		var choice_id: String = str(choice.get("id", str(index)))
		button.pressed.connect(_on_choice_pressed.bind(choice_id))
		_choice_box.add_child(button)
		shown += 1
	_choice_scroll.visible = shown > 0


func _on_choice_pressed(choice_id: String) -> void:
	_awaiting_continue = false
	choice_selected.emit(choice_id)


func _apply_bottom_layout() -> void:
	var panel_width: float = float(
		_config.get("panel_width", DEFAULT_PANEL_WIDTH)
	)
	var panel_height: float = float(
		_config.get("panel_height", DEFAULT_PANEL_HEIGHT)
	)
	var bottom_margin: float = float(
		_config.get("bottom_margin", DEFAULT_BOTTOM_MARGIN)
	)
	anchor_left = 0.5
	anchor_top = 1.0
	anchor_right = 0.5
	anchor_bottom = 1.0
	offset_left = -panel_width * 0.5
	offset_right = panel_width * 0.5
	offset_top = -bottom_margin - panel_height
	offset_bottom = -bottom_margin


## 外层面板统一底色、描边与圆角；各对话场景共用。
static func make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.07, 0.09, 0.92)
	style.border_color = Color(0.62, 0.56, 0.42, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(0.0)
	return style


## 对话文本 + 按钮的内层分组边框；各对话场景共用同一套间距与圆角。
static func make_group_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.08, 0.10, 0.38)
	style.border_color = Color(0.68, 0.62, 0.48, 0.60)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(0.0)
	return style
