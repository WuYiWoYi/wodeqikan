class_name GarrisonManagementPanel
extends Control
## 城堡驻军管理覆盖层：左右双栏展示城堡驻军与玩家部队。
##
## 只读取 GarrisonManager 的真实 UnitData 列表并发起调动意图；
## 名单、人数、工资与转移结果全部来自数据层，UI 不复制士兵或自行计数。

signal closed
signal changed

const MapUiKitScript = preload("res://Scripts/UI/WorldMap/map_ui_kit.gd")
const PartyUnitThumbnailScript = preload(
	"res://Scripts/UI/Party/party_unit_thumbnail.gd"
)
const WINDOW_RATIO := Vector2(0.72, 0.70)
const MIN_WINDOW_SIZE := Vector2(920.0, 560.0)
const MAX_WINDOW_SIZE := Vector2(1280.0, 760.0)

var _context: WorldContext = null
var _settlement: SettlementData = null
var _window_panel: PanelContainer = null
var _title_label: Label = null
var _wage_label: Label = null
var _garrison_summary_label: Label = null
var _party_summary_label: Label = null
var _garrison_list: VBoxContainer = null
var _party_list: VBoxContainer = null
var _feedback_label: Label = null
var _to_party_button: Button = null
var _to_garrison_button: Button = null
var _selected_garrison: Dictionary = {}
var _selected_party: Dictionary = {}


func setup(context: WorldContext) -> void:
	_context = context
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	MapUiKitScript.set_full_rect(self)
	_build()


func open(settlement: SettlementData) -> bool:
	if _context == null or settlement == null:
		return false
	if settlement.settlement_type != SettlementData.SettlementType.CASTLE:
		return false
	if not _context.garrison_manager.can_manage_garrison(
		settlement, _context.player_house_id
	):
		return false
	_settlement = settlement
	_selected_garrison.clear()
	_selected_party.clear()
	_feedback_label.text = ""
	visible = true
	_refresh()
	return true


func close() -> void:
	if not visible:
		return
	visible = false
	_settlement = null
	_selected_garrison.clear()
	_selected_party.clear()
	closed.emit()


## 地点切换或外层关闭时清理显示状态，不广播 closed。
func reset() -> void:
	visible = false
	_settlement = null
	_selected_garrison.clear()
	_selected_party.clear()
	if _feedback_label != null:
		_feedback_label.text = ""


func get_settlement_id() -> String:
	return _settlement.settlement_id if _settlement != null else ""


func get_selected_garrison_ids() -> Array[String]:
	return _selected_keys(_selected_garrison)


func get_selected_party_ids() -> Array[String]:
	return _selected_keys(_selected_party)


# ---------------------------------------------------------------------------
# 构建
# ---------------------------------------------------------------------------


func _build() -> void:
	var dim := ColorRect.new()
	dim.name = "GarrisonDim"
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	MapUiKitScript.set_full_rect(dim)
	add_child(dim)

	_window_panel = PanelContainer.new()
	_window_panel.name = "GarrisonManagementPanel"
	_apply_window_size()
	resized.connect(_apply_window_size)
	add_child(_window_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	_window_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	_title_label = MapUiKitScript.make_label("城堡驻军管理", 22)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title_label)

	_wage_label = MapUiKitScript.make_label("", 14)
	_wage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_wage_label)
	column.add_child(HSeparator.new())

	var columns := HBoxContainer.new()
	columns.name = "GarrisonColumns"
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 16)
	column.add_child(columns)

	var left := _build_column(
		"城堡驻军", "GarrisonGarrisonList", true
	)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)

	var right := _build_column(
		"我的部队", "GarrisonPartyList", false
	)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)

	_feedback_label = MapUiKitScript.make_label("", 14)
	_feedback_label.name = "GarrisonFeedbackLabel"
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_label.modulate = Color(1.0, 0.86, 0.55)
	column.add_child(_feedback_label)

	var close_button := MapUiKitScript.make_button("关闭", "GarrisonCloseButton")
	close_button.custom_minimum_size = Vector2(0.0, 34.0)
	close_button.pressed.connect(close)
	column.add_child(close_button)


func _build_column(title: String, list_name: String, is_garrison: bool) -> Control:
	var panel := PanelContainer.new()
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	var header := MapUiKitScript.make_label(title, 18)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(header)

	var summary := MapUiKitScript.make_label("", 14)
	summary.name = "GarrisonSummaryLabel" if is_garrison \
		else "PartySummaryLabel"
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.modulate = Color(1.0, 1.0, 1.0, 0.8)
	if is_garrison:
		_garrison_summary_label = summary
	else:
		_party_summary_label = summary
	column.add_child(summary)

	var scroll := ScrollContainer.new()
	scroll.name = list_name
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	scroll.add_child(list)
	if is_garrison:
		_garrison_list = list
	else:
		_party_list = list

	var button := MapUiKitScript.make_button(
		"调入我的部队" if is_garrison else "存入城堡驻军",
		"GarrisonToPartyButton" if is_garrison else "GarrisonToGarrisonButton"
	)
	button.custom_minimum_size = Vector2(0.0, 36.0)
	if is_garrison:
		_to_party_button = button
		button.pressed.connect(_on_transfer_to_party)
	else:
		_to_garrison_button = button
		button.pressed.connect(_on_transfer_to_garrison)
	column.add_child(button)
	return panel


func _apply_window_size() -> void:
	if _window_panel == null:
		return
	var available := get_viewport_rect().size if is_inside_tree() else Vector2.ZERO
	var window_size := MapUiKitScript.fit_panel_size(
		available, WINDOW_RATIO, MIN_WINDOW_SIZE, MAX_WINDOW_SIZE
	)
	MapUiKitScript.center_panel(_window_panel, window_size)


# ---------------------------------------------------------------------------
# 刷新与调动
# ---------------------------------------------------------------------------


func _refresh() -> void:
	if _context == null or _settlement == null:
		return
	_title_label.text = "%s · 城堡驻军管理" % _settlement.display_name
	var garrison_units: Array[UnitData] = _context.garrison_manager.get_garrison_units(
		_settlement.settlement_id
	)
	var party := _context.get_player_party()
	var party_units: Array[UnitData] = []
	if party != null:
		party_units = _context.party_manager.get_units_of_party(party.party_id)

	_retain_selection(_selected_garrison, garrison_units)
	_retain_selection(_selected_party, party_units)

	_garrison_summary_label.text = _composition_text(garrison_units)
	_party_summary_label.text = _composition_text(party_units)
	_wage_label.text = "驻军每日工资：%d（由城堡所属家族成员分摊）" \
		% _context.garrison_manager.get_garrison_wage(
			_settlement.settlement_id
		)

	_rebuild_unit_list(_garrison_list, garrison_units, true, party)
	_rebuild_unit_list(_party_list, party_units, false, party)


func _rebuild_unit_list(
	list: VBoxContainer,
	units: Array[UnitData],
	is_garrison: bool,
	player_party: PartyData
) -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	if units.is_empty():
		var empty := MapUiKitScript.make_label("暂无士兵", 14)
		empty.modulate = Color(1.0, 1.0, 1.0, 0.6)
		list.add_child(empty)
		return
	for unit: UnitData in units:
		var row := HBoxContainer.new()
		row.name = "GarrisonUnitRow_%s_%s" % [
			"g" if is_garrison else "p", unit.unit_id
		]
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)
		list.add_child(row)

		# 士兵美术直接复用部队面板的 UnitVisual 缩略图，不新建重复资源。
		var thumbnail = PartyUnitThumbnailScript.new()
		thumbnail.name = "GarrisonUnitThumbnail_%s_%s" % [
			"g" if is_garrison else "p", unit.unit_id
		]
		thumbnail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		thumbnail.mouse_filter = Control.MOUSE_FILTER_STOP
		thumbnail.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		thumbnail.setup(unit, _equipment_configs_for(unit))
		row.add_child(thumbnail)

		var check := CheckBox.new()
		check.name = "GarrisonUnit_%s_%s" % [
			"g" if is_garrison else "p", unit.unit_id
		]
		var label: String = "%s · 等级 %d · HP %d/%d" % [
			unit.display_name, unit.level, unit.current_hp, unit.max_hp
		]
		var is_leader: bool = player_party != null \
			and unit.unit_id == player_party.leader_unit_id
		if is_leader:
			label += "（领袖）"
			check.disabled = true
		check.text = label
		check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		check.custom_minimum_size = Vector2(0.0, 28.0)
		var selected: Dictionary = _selected_garrison if is_garrison \
			else _selected_party
		check.button_pressed = selected.has(unit.unit_id)
		if is_garrison:
			check.toggled.connect(_on_garrison_toggled.bind(unit.unit_id))
		else:
			check.toggled.connect(_on_party_toggled.bind(unit.unit_id))
		row.add_child(check)
		# 缩略图原属于条目点击区域，点击缩略图仍切换同一士兵的勾选。
		thumbnail.gui_input.connect(
			_on_thumbnail_input.bind(check)
		)


func _on_thumbnail_input(event: InputEvent, check: CheckBox) -> void:
	if not event is InputEventMouseButton or check == null or check.disabled:
		return
	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	check.button_pressed = not check.button_pressed
	get_viewport().set_input_as_handled()


func _equipment_configs_for(unit: UnitData) -> Dictionary:
	var configs: Dictionary = {}
	if unit == null or _context == null or _context.unit_manager == null:
		return configs
	for slot_value: Variant in unit.equipment.keys():
		var equipment_id := str(unit.equipment.get(slot_value, ""))
		var equipment := _context.unit_manager.get_equipment_config(equipment_id)
		if equipment != null:
			configs[slot_value] = equipment
	return configs


## 左右总览只展示步兵/远程/骑兵三类汇总人数；分类只读 UnitConfig.unit_class。
func _composition_text(units: Array[UnitData]) -> String:
	var counts := _unit_class_counts(units)
	return "步兵 %d    远程 %d    骑兵 %d" % [
		int(counts.get("infantry", 0)),
		int(counts.get("ranged", 0)),
		int(counts.get("cavalry", 0)),
	]


func _unit_class_counts(units: Array[UnitData]) -> Dictionary:
	var counts: Dictionary = {
		"infantry": 0,
		"ranged": 0,
		"cavalry": 0,
	}
	for unit: UnitData in units:
		if unit == null:
			continue
		var key: String = "infantry"
		var config: UnitConfig = null
		if _context != null and _context.unit_manager != null:
			config = _context.unit_manager.get_unit_config(unit.config_id)
		if config != null:
			match config.unit_class:
				UnitConfig.UnitClass.RANGED:
					key = "ranged"
				UnitConfig.UnitClass.CAVALRY:
					key = "cavalry"
				_:
					key = "infantry"
		counts[key] = int(counts[key]) + 1
	return counts



func _retain_selection(selected: Dictionary, units: Array[UnitData]) -> void:
	var alive: Dictionary = {}
	for unit: UnitData in units:
		if unit != null:
			alive[unit.unit_id] = true
	for unit_id: String in selected.keys():
		if not alive.has(unit_id):
			selected.erase(unit_id)


func _on_garrison_toggled(pressed: bool, unit_id: String) -> void:
	if pressed:
		_selected_garrison[unit_id] = true
	else:
		_selected_garrison.erase(unit_id)


func _on_party_toggled(pressed: bool, unit_id: String) -> void:
	if pressed:
		_selected_party[unit_id] = true
	else:
		_selected_party.erase(unit_id)


func _on_transfer_to_party() -> void:
	if _context == null or _settlement == null:
		return
	var party := _context.get_player_party()
	if party == null:
		_feedback_label.text = "没有可用的玩家部队。"
		return
	var ids: Array[String] = _selected_keys(_selected_garrison)
	if ids.is_empty():
		_feedback_label.text = "请先在左侧选择要调入的驻军士兵。"
		return
	var result: Dictionary = _context.garrison_manager.transfer_to_party(
		_settlement.settlement_id, ids, party.party_id
	)
	_apply_transfer_result(result, "已调入 %d 名士兵。")


func _on_transfer_to_garrison() -> void:
	if _context == null or _settlement == null:
		return
	var party := _context.get_player_party()
	if party == null:
		_feedback_label.text = "没有可用的玩家部队。"
		return
	var ids: Array[String] = _selected_keys(_selected_party)
	if ids.is_empty():
		_feedback_label.text = "请先在右侧选择要存入的士兵。"
		return
	var result: Dictionary = _context.garrison_manager.transfer_from_party(
		_settlement.settlement_id, ids, party.party_id
	)
	_apply_transfer_result(result, "已存入 %d 名士兵。")


func _apply_transfer_result(result: Dictionary, success_text: String) -> void:
	if bool(result.get("success", false)):
		_feedback_label.text = success_text % int(result.get("transferred", 0))
		_selected_garrison.clear()
		_selected_party.clear()
		_refresh()
		changed.emit()
		return
	_feedback_label.text = str(result.get("error", "调动失败。"))


func _selected_keys(selected: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for unit_id_value: Variant in selected.keys():
		result.append(str(unit_id_value))
	result.sort()
	return result
