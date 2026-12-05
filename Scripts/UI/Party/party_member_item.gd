class_name PartyMemberItem
extends Button
## 部队面板中的单条士兵/俘虏列表项。
##
## 只读取 UnitData / UnitConfig 的现成字段，不计算属性。
## 左侧复用 UnitVisual 生成头像缩略图；右侧三层：姓名-兵种、战斗经验称号、生命血条。
## 条目采用双列网格布局，宽度由部队面板统一分配。

const PartyUnitThumbnailScript = preload(
	"res://Scripts/UI/Party/party_unit_thumbnail.gd"
)
const PartyHpBarScript = preload("res://Scripts/UI/Party/party_hp_bar.gd")
const ITEM_HEIGHT: float = 68.0

var unit_id: String = ""
var is_prisoner: bool = false

var _unit: UnitData = null
var _name_label: Label = null
var _combat_exp_label: Label = null
var _hp_bar: PartyHpBar = null
var _thumbnail: Control = null
var _selected: bool = false


func setup(
	unit: UnitData,
	config: UnitConfig,
	equipment_configs: Dictionary = {},
	prisoner: bool = false
) -> void:
	unit_id = unit.unit_id
	is_prisoner = prisoner
	name = "MemberItem_%s" % unit.unit_id
	text = ""
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0.0, ITEM_HEIGHT)
	tooltip_text = "点击查看俘虏详情" if prisoner else "点击查看士兵详情"
	_build(unit, config, equipment_configs)
	set_selected(false)


func set_selected(value: bool) -> void:
	_selected = value
	button_pressed = value
	modulate = Color(0.72, 0.95, 0.72) if value else Color.WHITE


func is_selected() -> bool:
	return _selected


func get_thumbnail() -> Control:
	return _thumbnail


func get_hp_bar() -> PartyHpBar:
	return _hp_bar


## 生命值可能在治疗/读档修正后变化；列表未重建时也同步血条。
func _process(_delta: float) -> void:
	if _hp_bar == null or _unit == null:
		return
	_hp_bar.set_values(_unit.current_hp, _unit.max_hp)


func _build(
	unit: UnitData, config: UnitConfig, equipment_configs: Dictionary
) -> void:
	_unit = unit
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	_set_full_rect(margin)
	add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	# 头像缩略图：固定尺寸与裁切规则，右侧文本不会被挤压。
	_thumbnail = PartyUnitThumbnailScript.new()
	_thumbnail.name = "MemberThumbnail"
	_thumbnail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_thumbnail.setup(unit, equipment_configs)
	row.add_child(_thumbnail)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.add_theme_constant_override("separation", 2)
	row.add_child(column)

	# 第一行：普通士兵“姓名 - 兵种”；玩家角色只显示姓名。
	var display_name: String = (
		unit.display_name if not unit.display_name.is_empty() else "未命名士兵"
	)
	var name_text: String = display_name
	if not unit.is_player_character:
		var class_display: String = config.display_name if config != null else ""
		if not class_display.is_empty():
			name_text = "%s - %s" % [display_name, class_display]
	_name_label = _make_label(name_text, 15)
	_name_label.name = "MemberName"
	_name_label.clip_text = true
	column.add_child(_name_label)

	# 第二行：战斗经验称号（新兵 / 普通士兵 / 老兵 / 精锐 / 百战精锐）。
	_combat_exp_label = _make_label(
		CombatExperience.tier_name_for_level(unit.level), 12
	)
	_combat_exp_label.name = "MemberCombatExperience"
	_combat_exp_label.modulate = Color(0.82, 0.84, 0.9)
	column.add_child(_combat_exp_label)

	# 第三行：生命血条，数值居中显示在血条上。
	_hp_bar = PartyHpBarScript.new()
	_hp_bar.name = "MemberHpBar"
	_hp_bar.set_values(unit.current_hp, unit.max_hp)
	column.add_child(_hp_bar)


func _make_label(label_text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = label_text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(font_size))
	return label


func _set_full_rect(control: Control) -> void:
	control.anchor_left = 0.0
	control.anchor_top = 0.0
	control.anchor_right = 1.0
	control.anchor_bottom = 1.0
	control.offset_left = 0.0
	control.offset_top = 0.0
	control.offset_right = 0.0
	control.offset_bottom = 0.0
