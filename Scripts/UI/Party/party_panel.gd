class_name PartyPanel
extends Control
## 玩家部队管理面板（大地图）。
##
## 只读取 PartyManager / UnitManager 的权威数据；不提供招募、解雇、装备更换等写操作。
## 打开与关闭由 WorldMap 负责时间暂停原因栈；本面板只发出 closed 信号。

signal closed

const MapUiKitScript = preload("res://Scripts/UI/WorldMap/map_ui_kit.gd")
const WINDOW_RATIO := Vector2(0.84, 0.82)
const MIN_WINDOW_SIZE := Vector2(1280.0, 660.0)
const MAX_WINDOW_SIZE := Vector2(1640.0, 920.0)

## 士兵列表排序方式；二选一，不允许同时按经验与兵种等级组合排序。
## LEVEL 指 UnitConfig.tier（兵种等级），不是 UnitData.level（战斗经验等级）。
enum SortMode {
	EXPERIENCE,
	LEVEL,
}

var _context: WorldContext = null
var _window: PanelContainer = null
var _party: PartyData = null
var _selected_unit_id: String = ""
var _member_items: Dictionary = {}
## 当前部队携带的俘虏条目；与成员列表分开管理，但共用同一选中逻辑。
var _prisoner_items: Dictionary = {}

var _class_counts_label: Label = null
var _wage_label: Label = null
var _member_header: Label = null
var _prisoner_header: Label = null
var _member_list: GridContainer = null
var _prisoner_list: GridContainer = null
var _empty_label: Label = null
var _prisoner_empty_label: Label = null
var _detail_panel: UnitDetailPanel = null

## 排序只改变列表显示顺序，不写回 PartyData.member_unit_ids。
var _sort_mode: SortMode = SortMode.EXPERIENCE
var _sort_descending: bool = true
var _sort_option: OptionButton = null
var _sort_direction_button: Button = null


func setup(context: WorldContext) -> void:
	_context = context
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_full_rect(self)
	_build()


func open() -> void:
	visible = true
	refresh()


func close() -> void:
	visible = false
	closed.emit()


## 重新读取部队与单位数据。打开面板时调用一次，选中变化时只更新详情。
func refresh() -> void:
	if _context == null:
		return
	_party = _context.get_player_party()
	if _party == null:
		_show_party_missing()
		return

	var member_ids: Array[String] = _rebuild_member_list()
	var prisoner_ids: Array[String] = _rebuild_prisoner_list()
	var valid_ids: Array[String] = []
	valid_ids.append_array(member_ids)
	valid_ids.append_array(prisoner_ids)
	_class_counts_label.text = _class_counts_text(member_ids)
	_wage_label.text = "每日工资：%d" % _context.party_manager.get_total_wage(
		_party.party_id
	)
	_member_header.text = "士兵（%d）" % member_ids.size()
	_prisoner_header.text = "俘虏（%d）" % prisoner_ids.size()

	if valid_ids.is_empty():
		_selected_unit_id = ""
		_detail_panel.clear()
		return
	if not valid_ids.has(_selected_unit_id):
		_selected_unit_id = valid_ids[0]
	_apply_selection()


func get_selected_unit_id() -> String:
	return _selected_unit_id


func _apply_window_size() -> void:
	if _window == null:
		return
	var available := get_viewport_rect().size if is_inside_tree() else Vector2.ZERO
	var window_size := MapUiKitScript.fit_panel_size(
		available, WINDOW_RATIO, MIN_WINDOW_SIZE, MAX_WINDOW_SIZE
	)
	MapUiKitScript.center_panel(_window, window_size)


func _build() -> void:
	var dim := ColorRect.new()
	dim.name = "PartyPanelDim"
	dim.color = Color(0.0, 0.0, 0.0, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_set_full_rect(dim)
	add_child(dim)

	_window = PanelContainer.new()
	_window.name = "PartyPanelWindow"
	_apply_window_size()
	resized.connect(_apply_window_size)
	add_child(_window)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	_window.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	# 顶栏
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	column.add_child(header)

	var title := _make_label("部队", 24)
	title.name = "PartyPanelTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_button := Button.new()
	close_button.name = "PartyPanelCloseButton"
	close_button.text = "关闭"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(80.0, 32.0)
	close_button.pressed.connect(close)
	header.add_child(close_button)

	# 部队概况：兵种数量同一行，每日工资单独一行。
	var overview := VBoxContainer.new()
	overview.name = "PartyPanelOverview"
	overview.add_theme_constant_override("separation", 4)
	column.add_child(overview)

	_class_counts_label = _make_label("", 15)
	_class_counts_label.name = "PartyPanelClassCounts"
	_class_counts_label.clip_text = true
	overview.add_child(_class_counts_label)

	_wage_label = _make_label("", 15)
	_wage_label.name = "PartyPanelWageLabel"
	overview.add_child(_wage_label)

	column.add_child(HSeparator.new())

	# 左列表 + 右详情
	var content := HBoxContainer.new()
	content.name = "PartyPanelContent"
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	column.add_child(content)

	var list_column := VBoxContainer.new()
	list_column.custom_minimum_size = Vector2(560.0, 0.0)
	list_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(list_column)

	_member_header = _make_label("士兵（0）", 16)
	_member_header.name = "PartyPanelMemberHeader"
	list_column.add_child(_member_header)

	var sort_row := HBoxContainer.new()
	sort_row.name = "PartyMemberSortControls"
	sort_row.add_theme_constant_override("separation", 8)
	list_column.add_child(sort_row)

	sort_row.add_child(_make_label("排序方式：", 14))
	_sort_option = OptionButton.new()
	_sort_option.name = "PartySortModeOption"
	_sort_option.focus_mode = Control.FOCUS_NONE
	_sort_option.custom_minimum_size = Vector2(132.0, 32.0)
	_sort_option.add_item("按经验", int(SortMode.EXPERIENCE))
	_sort_option.add_item("按兵种等级", int(SortMode.LEVEL))
	_sort_option.select(int(_sort_mode))
	_sort_option.item_selected.connect(_on_sort_mode_selected)
	sort_row.add_child(_sort_option)

	_sort_direction_button = Button.new()
	_sort_direction_button.name = "PartySortDirectionButton"
	_sort_direction_button.focus_mode = Control.FOCUS_NONE
	_sort_direction_button.custom_minimum_size = Vector2(104.0, 32.0)
	_sort_direction_button.pressed.connect(_on_sort_direction_pressed)
	sort_row.add_child(_sort_direction_button)
	_update_sort_direction_text()

	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.size_flags_stretch_ratio = 2.2
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_column.add_child(list_scroll)

	# 士兵条目每行两个；条目宽度由网格自动均分。
	_member_list = GridContainer.new()
	_member_list.name = "PartyMemberList"
	_member_list.columns = 2
	_member_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_member_list.add_theme_constant_override("h_separation", 8)
	_member_list.add_theme_constant_override("v_separation", 8)
	list_scroll.add_child(_member_list)

	_empty_label = _make_label("部队中没有士兵", 14)
	_empty_label.name = "PartyMemberEmptyLabel"
	_empty_label.visible = false
	list_column.add_child(_empty_label)

	list_column.add_child(HSeparator.new())
	_prisoner_header = _make_label("俘虏（0）", 16)
	_prisoner_header.name = "PartyPanelPrisonerHeader"
	list_column.add_child(_prisoner_header)

	var prisoner_scroll := ScrollContainer.new()
	prisoner_scroll.name = "PartyPrisonerScroll"
	prisoner_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	prisoner_scroll.size_flags_stretch_ratio = 1.0
	prisoner_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_column.add_child(prisoner_scroll)

	# 俘虏列表与士兵列表保持同样的双列排列与间距。
	_prisoner_list = GridContainer.new()
	_prisoner_list.name = "PartyPrisonerList"
	_prisoner_list.columns = 2
	_prisoner_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_prisoner_list.add_theme_constant_override("h_separation", 8)
	_prisoner_list.add_theme_constant_override("v_separation", 8)
	prisoner_scroll.add_child(_prisoner_list)

	_prisoner_empty_label = _make_label("当前部队没有俘虏", 14)
	_prisoner_empty_label.name = "PartyPrisonerEmptyLabel"
	_prisoner_empty_label.visible = false
	_prisoner_empty_label.modulate = Color(0.78, 0.78, 0.78)
	list_column.add_child(_prisoner_empty_label)

	content.add_child(VSeparator.new())

	var detail_scroll := ScrollContainer.new()
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(detail_scroll)

	_detail_panel = UnitDetailPanel.new()
	_detail_panel.name = "UnitDetailPanel"
	_detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.add_child(_detail_panel)
	_detail_panel.setup(_context)
	_detail_panel.unit_changed.connect(_on_detail_unit_changed)


func _rebuild_member_list() -> Array[String]:
	var valid_ids: Array[String] = []
	for child: Node in _member_list.get_children():
		_member_list.remove_child(child)
		child.queue_free()
	_member_items.clear()

	if _party == null or _context == null:
		_empty_label.visible = true
		return valid_ids

	for unit_id: String in _ordered_member_ids():
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit == null:
			# 无效成员引用只在数据层报告；UI 跳过，避免崩溃。
			continue
		valid_ids.append(unit_id)
		var item := PartyMemberItem.new()
		item.setup(
			unit,
			_context.unit_manager.get_unit_config(unit.config_id),
			_equipment_configs_for(unit)
		)
		item.pressed.connect(_on_member_pressed.bind(unit_id))
		_member_list.add_child(item)
		_member_items[unit_id] = item

	_empty_label.visible = valid_ids.is_empty()
	if _member_header != null:
		_member_header.text = "士兵（%d）" % valid_ids.size()
	return valid_ids


## 生成士兵显示顺序：玩家角色永远固定在第一位，其余成员按当前规则排序。
## 相同数值使用原成员顺序与 unit_id 作为稳定次级排序，避免列表频繁跳动。
func _ordered_member_ids() -> Array[String]:
	var result: Array[String] = []
	if _party == null or _context == null:
		return result
	var player_ids: Array[String] = []
	var other_entries: Array[Dictionary] = []
	var seen: Dictionary = {}
	for index: int in range(_party.member_unit_ids.size()):
		var unit_id: String = _party.member_unit_ids[index]
		if unit_id.is_empty() or seen.has(unit_id):
			continue
		seen[unit_id] = true
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit == null:
			continue
		var entry := {
			"id": unit_id,
			"index": index,
			"metric": _sort_metric_for(unit),
		}
		if unit.is_player_character:
			player_ids.append(unit_id)
		else:
			other_entries.append(entry)
	player_ids.sort_custom(func(a: String, b: String) -> bool:
		var index_a: int = _party.member_unit_ids.find(a)
		var index_b: int = _party.member_unit_ids.find(b)
		if index_a == index_b:
			return a < b
		return index_a < index_b
	)
	other_entries.sort_custom(_member_sort_less)
	result.append_array(player_ids)
	for entry: Dictionary in other_entries:
		result.append(str(entry.get("id", "")))
	return result


func _sort_metric_for(unit: UnitData) -> int:
	if _sort_mode == SortMode.LEVEL:
		# 兵种等级来自静态配置，与 UnitData.level（战斗经验等级）无关。
		var config := _context.unit_manager.get_unit_config(unit.config_id)
		return config.tier if config != null else 0
	return unit.exp


func _class_counts_text(member_ids: Array[String]) -> String:
	var infantry: int = 0
	var ranged: int = 0
	var cavalry: int = 0
	for unit_id: String in member_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit == null:
			continue
		var config := _context.unit_manager.get_unit_config(unit.config_id)
		if config == null:
			continue
		match config.unit_class:
			UnitConfig.UnitClass.RANGED:
				ranged += 1
			UnitConfig.UnitClass.CAVALRY:
				cavalry += 1
			_:
				infantry += 1
	return "步兵：%d　　远程：%d　　骑兵：%d" % [infantry, ranged, cavalry]


func _member_sort_less(a: Dictionary, b: Dictionary) -> bool:
	var metric_a: int = int(a.get("metric", 0))
	var metric_b: int = int(b.get("metric", 0))
	if metric_a != metric_b:
		return metric_a > metric_b if _sort_descending else metric_a < metric_b
	var index_a: int = int(a.get("index", 0))
	var index_b: int = int(b.get("index", 0))
	if index_a != index_b:
		return index_a < index_b
	return str(a.get("id", "")) < str(b.get("id", ""))


func _on_sort_mode_selected(index: int) -> void:
	var selected: int = _sort_option.get_item_id(index) if _sort_option != null \
		else int(SortMode.EXPERIENCE)
	_sort_mode = SortMode.LEVEL if selected == int(SortMode.LEVEL) \
		else SortMode.EXPERIENCE
	_refresh_member_order()


func _on_sort_direction_pressed() -> void:
	_sort_descending = not _sort_descending
	_update_sort_direction_text()
	_refresh_member_order()


func _update_sort_direction_text() -> void:
	if _sort_direction_button == null:
		return
	_sort_direction_button.text = "降序 ↓" if _sort_descending else "升序 ↑"
	_sort_direction_button.tooltip_text = (
		"当前：降序（数值高在前）；点击切换为升序"
		if _sort_descending else
		"当前：升序（数值低在前）；点击切换为降序"
	)


## 只重建成员列表，保留当前选中士兵与滚动位置。
func _refresh_member_order() -> void:
	if _party == null:
		return
	var scroll_value: int = 0
	var list_scroll := _member_list.get_parent() as ScrollContainer \
		if _member_list != null else null
	if list_scroll != null:
		scroll_value = list_scroll.scroll_vertical
	var valid_ids: Array[String] = _rebuild_member_list()
	if valid_ids.is_empty():
		_selected_unit_id = ""
		_detail_panel.clear()
	else:
		if not valid_ids.has(_selected_unit_id):
			_selected_unit_id = valid_ids[0]
		_apply_selection()
	if list_scroll != null:
		list_scroll.scroll_vertical = scroll_value


func get_sort_mode() -> SortMode:
	return _sort_mode


func is_sort_descending() -> bool:
	return _sort_descending


func get_displayed_member_ids() -> Array[String]:
	return _ordered_member_ids()


## 只读取当前选中部队自己的俘虏列表，不混入其他部队或全局俘虏池。
func _rebuild_prisoner_list() -> Array[String]:
	var valid_ids: Array[String] = []
	for child: Node in _prisoner_list.get_children():
		_prisoner_list.remove_child(child)
		child.queue_free()
	_prisoner_items.clear()

	if _party == null or _context == null:
		_prisoner_empty_label.visible = true
		return valid_ids

	var seen: Dictionary = {}
	for unit_id: String in _party.prisoner_unit_ids:
		if seen.has(unit_id):
			continue
		seen[unit_id] = true
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit == null:
			continue
		valid_ids.append(unit_id)
		var item := PartyMemberItem.new()
		item.setup(
			unit,
			_context.unit_manager.get_unit_config(unit.config_id),
			_equipment_configs_for(unit),
			true
		)
		item.pressed.connect(_on_prisoner_pressed.bind(unit_id))
		_prisoner_list.add_child(item)
		_prisoner_items[unit_id] = item

	_prisoner_empty_label.visible = valid_ids.is_empty()
	if _prisoner_header != null:
		_prisoner_header.text = "俘虏（%d）" % valid_ids.size()
	return valid_ids


func _apply_selection() -> void:
	for unit_id: String in _member_items:
		var item := _member_items[unit_id] as PartyMemberItem
		if item != null:
			item.set_selected(unit_id == _selected_unit_id)
	for unit_id: String in _prisoner_items:
		var item := _prisoner_items[unit_id] as PartyMemberItem
		if item != null:
			item.set_selected(unit_id == _selected_unit_id)
	_detail_panel.show_unit(_selected_unit_id)


func _on_member_pressed(unit_id: String) -> void:
	if not _member_items.has(unit_id):
		return
	_selected_unit_id = unit_id
	_apply_selection()


func _on_prisoner_pressed(unit_id: String) -> void:
	if not _prisoner_items.has(unit_id):
		return
	_selected_unit_id = unit_id
	_apply_selection()


## 士兵的坐骑变化由 UnitManager 结算完成后通知；这里只刷新展示。
func _on_detail_unit_changed() -> void:
	if _party == null:
		return
	_refresh_member_order()


## 头像缩略图与详情预览共用同一装备视觉配置来源。
func _equipment_configs_for(unit: UnitData) -> Dictionary:
	var configs: Dictionary = {}
	if unit == null or _context == null:
		return configs
	for slot_key_value: Variant in unit.equipment.keys():
		var slot_key := str(slot_key_value)
		var equipment_id := str(unit.equipment.get(slot_key_value, ""))
		var equipment := _context.unit_manager.get_equipment_config(equipment_id)
		if equipment != null:
			configs[slot_key] = equipment
	return configs


func _show_party_missing() -> void:
	_class_counts_label.text = "未找到玩家部队"
	_wage_label.text = ""
	_rebuild_member_list()
	_rebuild_prisoner_list()
	_detail_panel.clear()


func _make_label(label_text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = label_text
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
