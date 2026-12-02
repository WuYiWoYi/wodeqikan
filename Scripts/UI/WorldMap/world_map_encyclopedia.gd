class_name WorldMapEncyclopedia
extends Control
## 大地图百科覆盖层：一级分类（王国/家族/地点/人物）→ 条目列表 → 二级详情。
## 只读取 WorldContext 的政治、地点、部队与人物权威数据；不复制、不修改任何实体。
## 面板显隐由本组件负责，暂停原因由大地图覆盖层登记簿持有。

signal closed

const MapUiKitScript = preload("res://Scripts/UI/WorldMap/map_ui_kit.gd")
const TextureRegion = preload("res://Scripts/Core/World/texture_region_utils.gd")
const EncounterPortraitScript = preload(
	"res://Scripts/UI/WorldMap/encounter_portrait.gd"
)
const SettlementBuildingPreviewScript = preload(
	"res://Scripts/UI/WorldMap/settlement_building_preview.gd"
)

## 百科整体占视口宽高的比例；保留边距并由 MapUiKit 统一限制最小/最大尺寸。
const WINDOW_RATIO := Vector2(0.88, 0.88)
const MIN_WINDOW_SIZE := Vector2(1180.0, 720.0)
const MAX_WINDOW_SIZE := Vector2(1720.0, 980.0)
const ENTRY_LIST_WIDTH: float = 360.0
const FILTER_COLUMN_WIDTH: float = 148.0
const PEOPLE_PORTRAIT_SIZE := Vector2(56.0, 68.0)
const PEOPLE_DETAIL_PORTRAIT_SIZE := Vector2(132.0, 160.0)

const COLOR_SELECTED := Color(0.95, 0.78, 0.36)
const COLOR_MUTED := Color(1.0, 1.0, 1.0, 0.7)

var _context: WorldContext = null
var _dim: ColorRect = null
var _panel: PanelContainer = null
var _title: Label = null
var _subtitle: Label = null
var _back_button: Button = null
## 历史节点名：外层横向容器，保持既有测试与调用按 EncyclopediaList 查找内容。
var _list: HBoxContainer = null
var _filter_column: VBoxContainer = null
var _entry_scroll: ScrollContainer = null
var _entry_list: VBoxContainer = null
var _detail_scroll: ScrollContainer = null
var _detail_list: VBoxContainer = null
## 当前内容写入目标；列表页写左侧，详情页写右侧。
var _active_list: VBoxContainer = null

var _view: String = "home"
var _kingdom_id: String = ""
var _house_id: String = ""
var _settlement_id: String = ""
var _selected_person_id: String = ""
var _history: Array[Dictionary] = []
var _signature: String = ""
## 地点类型筛选状态；默认三类全部勾选。
var _location_filters: Dictionary = {
	"town": true,
	"castle": true,
	"village": true,
}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	MapUiKitScript.set_full_rect(self)
	_build()


func setup(context: WorldContext) -> void:
	_context = context


func get_panel() -> Control:
	return _panel


func is_open() -> bool:
	return _panel != null and _panel.visible


func open() -> void:
	if _panel == null or _context == null:
		return
	_view = "home"
	_kingdom_id = ""
	_house_id = ""
	_settlement_id = ""
	_selected_person_id = ""
	_history.clear()
	_signature = ""
	_location_filters = {"town": true, "castle": true, "village": true}
	_panel.visible = true
	_dim.visible = true
	_refresh(true)


func close() -> void:
	if not is_open():
		return
	_panel.visible = false
	_dim.visible = false
	closed.emit()


## 打开期间每帧调用；数据未变化时签名相同，不重建列表。
func refresh_if_needed() -> void:
	if is_open():
		_refresh(false)


func _build() -> void:
	_dim = ColorRect.new()
	_dim.name = "EncyclopediaDim"
	_dim.color = Color(0.0, 0.0, 0.0, 0.55)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = false
	MapUiKitScript.set_full_rect(_dim)
	add_child(_dim)

	_panel = PanelContainer.new()
	_panel.name = "EncyclopediaPanel"
	_panel.visible = false
	add_child(_panel)
	_apply_window_size()
	resized.connect(_apply_window_size)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	column.add_child(header)

	_title = MapUiKitScript.make_label("百科", 24)
	_title.name = "EncyclopediaTitle"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)

	var close_button := MapUiKitScript.make_button("关闭", "EncyclopediaCloseButton")
	close_button.pressed.connect(close)
	header.add_child(close_button)

	_subtitle = MapUiKitScript.make_label("", 14)
	_subtitle.name = "EncyclopediaSubtitle"
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_subtitle)

	_back_button = MapUiKitScript.make_button("返回", "EncyclopediaBackButton")
	_back_button.visible = false
	_back_button.pressed.connect(_on_back_pressed)
	column.add_child(_back_button)

	# 三栏容器：筛选（地点）| 条目列表 | 详情。
	_list = HBoxContainer.new()
	_list.name = "EncyclopediaList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 12)
	column.add_child(_list)

	_filter_column = VBoxContainer.new()
	_filter_column.name = "EncyclopediaFilterColumn"
	_filter_column.custom_minimum_size = Vector2(FILTER_COLUMN_WIDTH, 0.0)
	_filter_column.add_theme_constant_override("separation", 8)
	_filter_column.visible = false
	_list.add_child(_filter_column)

	_entry_scroll = ScrollContainer.new()
	_entry_scroll.name = "EncyclopediaEntryScroll"
	_entry_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entry_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_entry_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.add_child(_entry_scroll)

	_entry_list = VBoxContainer.new()
	_entry_list.name = "EncyclopediaEntryList"
	_entry_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entry_list.add_theme_constant_override("separation", 6)
	_entry_scroll.add_child(_entry_list)

	_detail_scroll = ScrollContainer.new()
	_detail_scroll.name = "EncyclopediaDetailScroll"
	_detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_scroll.visible = false
	_list.add_child(_detail_scroll)

	_detail_list = VBoxContainer.new()
	_detail_list.name = "EncyclopediaDetailList"
	_detail_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_list.add_theme_constant_override("separation", 6)
	_detail_scroll.add_child(_detail_list)

	_active_list = _entry_list


func _apply_window_size() -> void:
	if _panel == null:
		return
	var available := get_viewport_rect().size if is_inside_tree() else Vector2.ZERO
	var window_size := MapUiKitScript.fit_panel_size(
		available, WINDOW_RATIO, MIN_WINDOW_SIZE, MAX_WINDOW_SIZE
	)
	MapUiKitScript.center_panel(_panel, window_size)


func _on_back_pressed() -> void:
	if _history.is_empty():
		_view = "home"
		_kingdom_id = ""
		_house_id = ""
		_settlement_id = ""
	else:
		var previous: Dictionary = _history.pop_back()
		_view = str(previous.get("view", "home"))
		_kingdom_id = str(previous.get("kingdom_id", ""))
		_house_id = str(previous.get("house_id", ""))
		_settlement_id = str(previous.get("settlement_id", ""))
	_refresh(true)


func _navigate(
	view: String,
	kingdom_id: String = "",
	house_id: String = "",
	settlement_id: String = ""
) -> void:
	_history.append({
		"view": _view,
		"kingdom_id": _kingdom_id,
		"house_id": _house_id,
		"settlement_id": _settlement_id,
	})
	_view = view
	_kingdom_id = kingdom_id
	_house_id = house_id
	_settlement_id = settlement_id
	_refresh(true)


func _on_category_pressed(view: String) -> void:
	_navigate(view)


func _on_kingdom_pressed(kingdom_id: String) -> void:
	_navigate("kingdom", kingdom_id, "")


func _on_house_pressed(house_id: String) -> void:
	_navigate("house", "", house_id)


func _on_settlement_pressed(settlement_id: String) -> void:
	_navigate("settlement", "", "", settlement_id)


func _on_person_pressed(noble_id: String) -> void:
	if _selected_person_id == noble_id:
		return
	_selected_person_id = noble_id
	# 仅重建左右两栏，保留列表滚动位置。
	var scroll_value: int = _entry_scroll.scroll_vertical if _entry_scroll != null else 0
	_clear_children(_entry_list)
	_build_people_entries()
	if _entry_scroll != null:
		_entry_scroll.scroll_vertical = scroll_value
	var previous_target := _active_list
	_active_list = _detail_list
	_clear_children(_detail_list)
	_build_person_detail(noble_id)
	_active_list = previous_target


func _on_location_filter_toggled(pressed: bool, filter_key: String) -> void:
	_location_filters[filter_key] = pressed
	var scroll_value: int = _entry_scroll.scroll_vertical if _entry_scroll != null else 0
	_clear_children(_entry_list)
	_build_location_entries()
	if _entry_scroll != null:
		_entry_scroll.scroll_vertical = scroll_value


func _refresh(force: bool) -> void:
	if _context == null or _panel == null:
		return
	if not _panel.visible and not force:
		return
	var signature := _build_signature()
	if not force and signature == _signature:
		return
	_signature = signature
	_back_button.visible = not _history.is_empty()
	_clear_children(_filter_column)
	_clear_children(_entry_list)
	_clear_children(_detail_list)
	_configure_columns()
	match _view:
		"kingdom":
			_active_list = _entry_list
			_build_kingdom(_kingdom_id)
		"house":
			_active_list = _entry_list
			_build_house(_house_id)
		"settlement":
			_build_location_sidebar()
			_active_list = _detail_list
			_build_settlement(_settlement_id)
		"kingdoms":
			_active_list = _entry_list
			_build_kingdom_list()
		"houses":
			_active_list = _entry_list
			_build_house_list()
		"locations":
			_build_location_sidebar()
			_active_list = _detail_list
			_add_label("请选择左侧地点查看详细信息。", 14)
		"people":
			_build_people_view()
		_:
			_active_list = _entry_list
			_build_home()


## 按视图切换三栏可见性：地点/人物使用左列表 + 右详情，其余沿用单栏条目页。
func _configure_columns() -> void:
	var split_view: bool = _view in ["locations", "settlement", "people"]
	var show_filter: bool = _view in ["locations", "settlement"]
	_filter_column.visible = show_filter
	_detail_scroll.visible = split_view
	if split_view:
		_entry_scroll.custom_minimum_size = Vector2(ENTRY_LIST_WIDTH, 0.0)
		_entry_scroll.size_flags_horizontal = Control.SIZE_FILL
	else:
		_entry_scroll.custom_minimum_size = Vector2.ZERO
		_entry_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _clear_children(container: VBoxContainer) -> void:
	if container == null:
		return
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _build_signature() -> String:
	var parts: Array[String] = [
		_view, _kingdom_id, _house_id, _settlement_id,
	]
	for kingdom: KingdomData in _context.kingdom_manager.get_all_kingdoms():
		parts.append("kingdom:%s;%s;%s;%s;%s" % [
			kingdom.kingdom_id, kingdom.kingdom_name,
			kingdom.ruling_house_id, kingdom.king_noble_id,
			",".join(PackedStringArray(kingdom.enemy_kingdom_ids)),
		])
	for house: HouseData in _context.house_manager.get_all_houses():
		parts.append("house:%s;%s;%s;%s;%s" % [
			house.house_id, house.house_name,
			house.leader_noble_id, house.kingdom_id, house.banner_id,
		])
		for noble: NobleData in _context.house_manager.get_house_nobles(
			house.house_id, true
		):
			parts.append("noble:%s;%s;%s;%s;%s" % [
				noble.lord_id, noble.display_name, str(noble.alive),
				str(noble.rank), noble.party_id,
			])
		for settlement: SettlementData in _context.house_manager.get_house_settlements(
			house.house_id
		):
			parts.append("house_settlement:%s;%s" % [
				settlement.settlement_id, settlement.owner_house_id
			])
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		parts.append("settlement:%s;%s;%d;%s;%s;%d;%d;%d;%d" % [
			settlement.settlement_id, settlement.display_name,
			int(settlement.settlement_type), settlement.owner_house_id,
			settlement.family_id,
			settlement.population, settlement.prosperity,
			settlement.tax_income_per_day, settlement.fief_recruitment_stock,
		])
	for party: PartyData in _context.party_manager.get_all_parties():
		if party == null:
			continue
		parts.append("party:%s;%s;%d;%d;%d;%d" % [
			party.party_id, party.party_name,
			party.member_unit_ids.size(), party.prisoner_unit_ids.size(),
			int(party.movement_state), int(party.battle_state),
		])
	return "|".join(PackedStringArray(parts))


# ---------------------------------------------------------------------------
# 百科一级分类
# ---------------------------------------------------------------------------


func _build_home() -> void:
	_title.text = "百科"
	_subtitle.text = "选择王国、家族、地点或人物分类，再查看对应条目。"
	_add_label("一级分类", 18)
	_add_category_button(
		"王国（%d）" % _context.kingdom_manager.get_all_kingdoms().size(),
		"EncyclopediaCategory_Kingdoms",
		"kingdoms"
	)
	_add_category_button(
		"家族（%d）" % _context.house_manager.get_all_houses().size(),
		"EncyclopediaCategory_Houses",
		"houses"
	)
	_add_category_button(
		"地点（%d）" % _context.settlement_manager.get_all_settlements().size(),
		"EncyclopediaCategory_Locations",
		"locations"
	)
	_add_category_button(
		"人物（%d）" % _collect_people().size(),
		"EncyclopediaCategory_People",
		"people"
	)


func _add_category_button(
	text: String, node_name: String, view: String
) -> void:
	var button := MapUiKitScript.make_button(text, node_name)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0.0, 48.0)
	button.add_theme_font_size_override("font_size", 17)
	button.pressed.connect(_on_category_pressed.bind(view))
	_active_list.add_child(button)


func _build_kingdom_list() -> void:
	_title.text = "百科 · 王国"
	_subtitle.text = "一级分类：王国条目。点击王国查看详情。"
	var kingdoms := _context.kingdom_manager.get_all_kingdoms()
	if kingdoms.is_empty():
		_add_label("世界上尚未建立王国。", 14)
	for kingdom: KingdomData in kingdoms:
		var ruling := _context.kingdom_manager.get_ruling_house(kingdom.kingdom_id)
		var king := _context.kingdom_manager.get_king(kingdom.kingdom_id)
		var relation_text := _kingdom_relation(kingdom)
		var war_text := _war_text(kingdom)
		var fief_count: int = _context.kingdom_manager.get_kingdom_settlements(
			kingdom.kingdom_id
		).size()
		var text: String = "%s\n统治家族：%s · 国王：%s\n附庸家族：%d · 封地：%d · 对玩家：%s · %s" % [
			kingdom.kingdom_name,
			ruling.house_name if ruling != null else "无",
			king.display_name if king != null else "无",
			kingdom.vassal_house_ids.size(),
			fief_count,
			relation_text,
			war_text,
		]
		var button := MapUiKitScript.make_button(
			text, "EncyclopediaKingdom_%s" % kingdom.kingdom_id
		)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_apply_house_icon(button, ruling)
		button.pressed.connect(_on_kingdom_pressed.bind(kingdom.kingdom_id))
		_active_list.add_child(button)


func _build_house_list() -> void:
	_title.text = "百科 · 家族"
	_subtitle.text = "一级分类：家族条目。点击家族查看详情。"
	var houses: Array[HouseData] = _context.house_manager.get_all_houses()
	houses.sort_custom(func(a: HouseData, b: HouseData) -> bool:
		if a.house_name == b.house_name:
			return a.house_id < b.house_id
		return a.house_name < b.house_name
	)
	if houses.is_empty():
		_add_label("世界上尚未建立家族。", 14)
	for house: HouseData in houses:
		var kingdom := _context.kingdom_manager.get_kingdom_for_house(house.house_id)
		var suffix: String = (
			"所属王国：%s" % kingdom.kingdom_name if kingdom != null else "独立家族"
		)
		_add_house_row(
			house, "%s · 对玩家：%s" % [suffix, _house_relation(house.house_id)]
		)


# ---------------------------------------------------------------------------
# 百科-地点：筛选栏 + 条目列表 + 详情
# ---------------------------------------------------------------------------


func _build_location_sidebar() -> void:
	_title.text = "百科 · 地点"
	_subtitle.text = "地点条目：可按城镇、城堡、村庄筛选；点击地点查看详情。"
	_build_location_filter()
	_build_location_entries()


func _build_location_filter() -> void:
	var heading := MapUiKitScript.make_label("地点类型", 16)
	_filter_column.add_child(heading)
	_add_filter_checkbox("城镇", "town", "EncyclopediaFilterTown")
	_add_filter_checkbox("城堡", "castle", "EncyclopediaFilterCastle")
	_add_filter_checkbox("村庄", "village", "EncyclopediaFilterVillage")
	var hint := MapUiKitScript.make_label(
		"取消勾选后右侧列表实时更新。", 12
	)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", COLOR_MUTED)
	_filter_column.add_child(hint)


func _add_filter_checkbox(label_text: String, key: String, node_name: String) -> void:
	var checkbox := CheckBox.new()
	checkbox.name = node_name
	checkbox.text = label_text
	checkbox.button_pressed = bool(_location_filters.get(key, true))
	checkbox.focus_mode = Control.FOCUS_NONE
	checkbox.toggled.connect(
		func(pressed: bool) -> void: _on_location_filter_toggled(pressed, key)
	)
	_filter_column.add_child(checkbox)


func _build_location_entries() -> void:
	var settlements: Array[SettlementData] = (
		_context.settlement_manager.get_all_settlements()
	)
	settlements.sort_custom(func(a: SettlementData, b: SettlementData) -> bool:
		if a.display_name == b.display_name:
			return a.settlement_id < b.settlement_id
		return a.display_name < b.display_name
	)
	var shown: int = 0
	for settlement: SettlementData in settlements:
		if not _is_location_filter_enabled(settlement.settlement_type):
			continue
		shown += 1
		_add_location_row(settlement)
	if shown == 0:
		_add_label("没有符合筛选条件的地点。", 14)


func _is_location_filter_enabled(settlement_type: SettlementData.SettlementType) -> bool:
	match settlement_type:
		SettlementData.SettlementType.TOWN:
			return bool(_location_filters.get("town", true))
		SettlementData.SettlementType.CASTLE:
			return bool(_location_filters.get("castle", true))
		_:
			return bool(_location_filters.get("village", true))


func _add_location_row(settlement: SettlementData) -> void:
	var row := PanelContainer.new()
	row.name = "EncyclopediaSettlementRow_%s" % settlement.settlement_id
	if _view == "settlement" and settlement.settlement_id == _settlement_id:
		row.add_theme_stylebox_override("panel", _make_selected_style())
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	row.add_child(margin)

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	margin.add_child(line)

	var preview = SettlementBuildingPreviewScript.new()
	preview.setup(settlement, Vector2(52.0, 44.0))
	line.add_child(preview)

	var selected_marker: String = (
		"▶ " if _view == "settlement" and settlement.settlement_id == _settlement_id
		else ""
	)
	var label := MapUiKitScript.make_label(
		"%s%s\n%s · %s" % [
			selected_marker,
			settlement.display_name,
			MapUiKitScript.settlement_type_text(settlement.settlement_type),
			_settlement_owner_text(settlement),
		],
		14
	)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _view == "settlement" and settlement.settlement_id == _settlement_id:
		label.add_theme_color_override("font_color", COLOR_SELECTED)
	line.add_child(label)

	# 透明覆盖按钮把建筑美术、名称与空白区域统一为同一个点击目标。
	var overlay := Button.new()
	overlay.name = "EncyclopediaSettlement_%s" % settlement.settlement_id
	overlay.flat = true
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.pressed.connect(_on_settlement_pressed.bind(settlement.settlement_id))
	row.add_child(overlay)
	_entry_list.add_child(row)


# ---------------------------------------------------------------------------
# 百科-人物：列表 + 详情
# ---------------------------------------------------------------------------


func _build_people_view() -> void:
	_title.text = "百科 · 人物"
	_subtitle.text = "人物条目：收录当前世界的贵族与重要 NPC；点击列表查看详情。"
	_build_people_entries()
	_active_list = _detail_list
	_build_person_detail(_resolve_selected_person())


func _build_people_entries() -> void:
	var people: Array[NobleData] = _collect_people()
	for noble: NobleData in people:
		_add_person_row(noble)


func _collect_people() -> Array[NobleData]:
	var people: Array[NobleData] = []
	if _context == null or _context.noble_manager == null:
		return people
	for noble: NobleData in _context.noble_manager.get_all_nobles():
		if noble == null or noble.is_player_lord or not noble.alive:
			continue
		people.append(noble)
	people.sort_custom(_person_sort)
	return people


func _person_sort(a: NobleData, b: NobleData) -> bool:
	var priority_a: int = _person_priority(a)
	var priority_b: int = _person_priority(b)
	if priority_a != priority_b:
		return priority_a < priority_b
	if int(a.rank) != int(b.rank):
		return int(a.rank) > int(b.rank)
	if a.display_name == b.display_name:
		return a.lord_id < b.lord_id
	return a.display_name < b.display_name


func _person_priority(noble: NobleData) -> int:
	if noble.is_king:
		return 0
	if noble.is_house_leader:
		return 1
	return 2


func _resolve_selected_person() -> String:
	var people: Array[NobleData] = _collect_people()
	if people.is_empty():
		_selected_person_id = ""
		return ""
	for noble: NobleData in people:
		if noble.lord_id == _selected_person_id:
			return _selected_person_id
	_selected_person_id = people[0].lord_id
	return _selected_person_id


func _add_person_row(noble: NobleData) -> void:
	var row := PanelContainer.new()
	row.name = "EncyclopediaPersonRow_%s" % _safe_suffix(noble.lord_id)
	var selected: bool = noble.lord_id == _selected_person_id
	if selected:
		row.add_theme_stylebox_override("panel", _make_selected_style())
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	row.add_child(margin)

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	margin.add_child(line)

	var portrait: Control = _make_noble_portrait(noble, PEOPLE_PORTRAIT_SIZE)
	line.add_child(portrait)

	var text_column := VBoxContainer.new()
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.add_theme_constant_override("separation", 1)
	line.add_child(text_column)

	var house := _house_for_noble(noble)
	var kingdom := _kingdom_for_noble(noble)
	var name_label := MapUiKitScript.make_label(
		"%s%s（%s）" % [
			"▶ " if selected else "",
			noble.display_name,
			noble.get_rank_text(),
		],
		15
	)
	if selected:
		name_label.add_theme_color_override("font_color", COLOR_SELECTED)
	text_column.add_child(name_label)

	var house_label := MapUiKitScript.make_label(
		house.house_name if house != null else "无家族", 13
	)
	house_label.add_theme_color_override("font_color", COLOR_MUTED)
	text_column.add_child(house_label)

	var kingdom_label := MapUiKitScript.make_label(
		kingdom.kingdom_name if kingdom != null else "独立", 12
	)
	kingdom_label.add_theme_color_override("font_color", COLOR_MUTED)
	text_column.add_child(kingdom_label)

	var overlay := Button.new()
	overlay.name = "EncyclopediaPerson_%s" % noble.lord_id
	overlay.flat = true
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.pressed.connect(_on_person_pressed.bind(noble.lord_id))
	row.add_child(overlay)
	_entry_list.add_child(row)


func _build_person_detail(noble_id: String) -> void:
	var noble: NobleData = _context.noble_manager.get_noble(noble_id) \
		if not noble_id.is_empty() else null
	if noble == null:
		_title.text = "百科 · 人物"
		_add_label("请选择左侧人物查看详细信息。", 14)
		return
	_title.text = "百科 · 人物：%s" % noble.display_name
	_subtitle.text = "人物详情：身份、所属家族与王国、领地与部队。"
	var house := _house_for_noble(noble)
	var kingdom := _kingdom_for_noble(noble)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	_active_list.add_child(header)
	header.add_child(_make_noble_portrait(noble, PEOPLE_DETAIL_PORTRAIT_SIZE))

	var title_column := VBoxContainer.new()
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_column.add_theme_constant_override("separation", 4)
	header.add_child(title_column)

	var name_label := MapUiKitScript.make_label(noble.display_name, 24)
	name_label.name = "EncyclopediaPersonDetailName"
	title_column.add_child(name_label)
	title_column.add_child(MapUiKitScript.make_label(
		"%s · %s" % [
			noble.get_rank_text(),
			house.house_name if house != null else "无家族",
		],
		15
	))
	title_column.add_child(MapUiKitScript.make_label(
		"所属王国：%s" % (kingdom.kingdom_name if kingdom != null else "独立"),
		14
	))

	_add_label("基本信息", 18)
	_add_label("名称：%s" % noble.display_name, 14)
	_add_label("身份：贵族", 14)
	_add_label("爵位：%s" % noble.get_rank_text(), 14)
	_add_label("所属家族：%s" % (
		house.house_name if house != null else "无家族"
	), 14)
	_add_label("所属王国：%s" % (
		kingdom.kingdom_name if kingdom != null else "独立"
	), 14)
	_add_label("当前政治身份：%s" % _political_identity_text(noble), 14)

	_add_label("所属关系", 18)
	if house != null:
		_add_house_row(house, "所属家族")
	else:
		_add_label("无家族归属。", 13)
	if kingdom != null:
		_add_kingdom_row(kingdom, "所属王国")
	else:
		_add_label("不属于任何王国。", 13)

	_add_label("相关领地", 18)
	var settlements: Array[SettlementData] = _house_settlements(house)
	if settlements.is_empty():
		_add_label("家族暂无封地。", 13)
	else:
		# 领地所有权以家族为单位；这里只展示家族封地，不推断个人所有权。
		_add_label("以下为家族封地（所有权属于家族，不归个人）。", 12)
		for settlement: SettlementData in settlements:
			_add_label("· " + _settlement_text(settlement), 13)

	_add_label("部队", 18)
	var party := _party_for_noble(noble)
	if party == null:
		_add_label("当前没有关联部队。", 13)
	else:
		_add_label("部队名称：%s" % party.party_name, 14)
		_add_label("当前兵力：%d" % party.member_unit_ids.size(), 14)
		_add_label("部队状态：%s" % _party_status_text(party), 14)

	_add_label("扩展信息（预留）", 18)
	_add_label(
		"人物历史、关系、战斗能力、特征、任务与生平将在后续版本开放。",
		13
	)


# ---------------------------------------------------------------------------
# 百科二级详情
# ---------------------------------------------------------------------------


func _build_kingdom(kingdom_id: String) -> void:
	var kingdom := _context.kingdom_manager.get_kingdom(kingdom_id)
	if kingdom == null:
		_title.text = "百科 · 王国"
		_subtitle.text = "王国数据已失效。"
		return
	_title.text = "百科 · %s" % kingdom.kingdom_name
	_subtitle.text = "二级：王国详情。统治家族、附庸、封地与敌对势力。%s" \
		% _war_text(kingdom)
	var ruling := _context.kingdom_manager.get_ruling_house(kingdom_id)
	var king := _context.kingdom_manager.get_king(kingdom_id)
	if ruling != null:
		_add_label("统治家族", 18)
		_add_house_row(ruling, "国王：%s" % (king.display_name if king != null else "无"))
		var others: Array[NobleData] = []
		for noble: NobleData in _context.house_manager.get_house_nobles(
			ruling.house_id, true
		):
			if king == null or noble.lord_id != king.lord_id:
				others.append(noble)
		if not others.is_empty():
			_add_label("其他贵族", 15)
			for noble: NobleData in others:
				_add_label("· " + _noble_text(noble), 13)

	var vassals := _context.kingdom_manager.get_vassal_houses(kingdom_id)
	_add_label("附庸家族（%d）" % vassals.size(), 18)
	if vassals.is_empty():
		_add_label("无附庸家族。", 13)
	for house: HouseData in vassals:
		_add_house_row(
			house, "对玩家：%s" % _house_relation(house.house_id)
		)

	_add_label("封地（按家族分组）", 18)
	for house: HouseData in _context.kingdom_manager.get_all_houses_of_kingdom(kingdom_id):
		var settlements := _context.house_manager.get_house_settlements(house.house_id)
		_add_label("%s · %d 处" % [house.house_name, settlements.size()], 15)
		if settlements.is_empty():
			_add_label("  （暂无封地）", 13)
		for settlement: SettlementData in settlements:
			_add_label("  · " + _settlement_text(settlement), 13)

	_add_hostility_section(kingdom_id, "")


func _build_house(house_id: String) -> void:
	var house := _context.house_manager.get_house(house_id)
	if house == null:
		_title.text = "百科 · 家族"
		_subtitle.text = "家族数据已失效。"
		return
	var kingdom := _context.kingdom_manager.get_kingdom_for_house(house.house_id)
	_title.text = "百科 · %s" % house.house_name
	_subtitle.text = "二级：家族详情。%s" % (
		"所属王国：%s" % kingdom.kingdom_name if kingdom != null else "独立家族"
	)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.add_child(make_house_badge(house))
	var leader := _context.house_manager.get_house_leader(house.house_id)
	header.add_child(MapUiKitScript.make_label(
		"领袖：%s（%s）" % [
			leader.display_name if leader != null else "无",
			leader.get_rank_text() if leader != null else "—",
		],
		15
	))
	_active_list.add_child(header)

	var nobles := _context.house_manager.get_house_nobles(house.house_id, true)
	_add_label("贵族（%d）" % nobles.size(), 18)
	for noble: NobleData in nobles:
		_add_label("· " + _noble_text(noble), 13)

	var settlements := _context.house_manager.get_house_settlements(house.house_id)
	_add_label("封地（%d）" % settlements.size(), 18)
	if settlements.is_empty():
		_add_label("暂无封地。", 13)
	for settlement: SettlementData in settlements:
		_add_label("· " + _settlement_text(settlement), 13)

	_add_hostility_section("", house_id)


func _build_settlement(settlement_id: String) -> void:
	var settlement := _context.settlement_manager.get_settlement(settlement_id)
	if settlement == null:
		_title.text = "百科 · 地点"
		_subtitle.text = "地点数据已失效。"
		return
	_title.text = "百科 · %s" % settlement.display_name
	_subtitle.text = "二级：地点详情。%s" \
		% MapUiKitScript.settlement_type_text(settlement.settlement_type)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	_active_list.add_child(header)
	var preview = SettlementBuildingPreviewScript.new()
	preview.setup(settlement, Vector2(108.0, 92.0))
	header.add_child(preview)
	var header_column := VBoxContainer.new()
	header_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_column)
	header_column.add_child(MapUiKitScript.make_label(settlement.display_name, 22))
	header_column.add_child(MapUiKitScript.make_label(
		MapUiKitScript.settlement_type_text(settlement.settlement_type), 14
	))

	_add_label("类型：%s" % MapUiKitScript.settlement_type_text(
		settlement.settlement_type
	), 15)
	_add_label("所有者：%s" % _settlement_owner_text(
		settlement
	), 15)

	var owner_house := _context.house_manager.get_house(settlement.owner_house_id) \
		if not settlement.owner_house_id.is_empty() else null
	if owner_house != null:
		_add_label("所属家族", 18)
		_add_house_row(owner_house, "地点所有者")
		var kingdom := _context.kingdom_manager.get_kingdom_for_house(
			owner_house.house_id
		)
		if kingdom != null:
			_add_label("所属王国", 18)
			_add_kingdom_row(kingdom, "所属王国")

	_add_label("地点数据", 18)
	_add_label("人口：%d" % settlement.population, 14)
	_add_label("繁荣度：%d" % settlement.prosperity, 14)
	_add_label("预计每日税收：%d" % settlement.tax_income_per_day, 14)
	if settlement.settlement_type == SettlementData.SettlementType.VILLAGE:
		_add_label("采邑储备：%d / %d 组" % [
			settlement.fief_recruitment_stock,
			settlement.fief_recruitment_capacity,
		], 14)
	else:
		_add_label("采邑储备：不适用", 14)


## 王国或家族详情的统一敌对势力区块。kingdom_id 与 house_id 二选一。
func _add_hostility_section(kingdom_id: String, house_id: String) -> void:
	if _context.faction_manager == null:
		return
	_add_label("敌对势力", 18)
	var enemy_kingdoms: Array[KingdomData] = []
	var enemy_houses: Array[HouseData] = []
	if not kingdom_id.is_empty():
		enemy_kingdoms = _context.kingdom_manager.get_enemy_kingdoms(kingdom_id)
		enemy_houses = _context.faction_manager.get_hostile_independent_houses_for_kingdom(
			kingdom_id
		)
	else:
		enemy_kingdoms = _context.faction_manager.get_hostile_kingdoms_for_house(house_id)
		enemy_houses = _context.faction_manager.get_hostile_independent_houses_for_house(
			house_id
		)

	_add_label("敌对王国（%d）" % enemy_kingdoms.size(), 15)
	if enemy_kingdoms.is_empty():
		_add_label("没有敌对王国。", 13)
	for enemy: KingdomData in enemy_kingdoms:
		var button := MapUiKitScript.make_button(
			enemy.kingdom_name, "EncyclopediaEnemyKingdom_%s" % enemy.kingdom_id
		)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(
			_on_kingdom_pressed.bind(enemy.kingdom_id)
		)
		_active_list.add_child(button)

	_add_label("敌对独立家族（%d）" % enemy_houses.size(), 15)
	if enemy_houses.is_empty():
		_add_label("没有敌对独立家族。", 13)
	for house: HouseData in enemy_houses:
		_add_house_row(house, "敌对独立家族")


# ---------------------------------------------------------------------------
# 通用条目与小部件
# ---------------------------------------------------------------------------


func _add_label(text: String, font_size: int) -> Label:
	var label := MapUiKitScript.make_label(text, font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_active_list.add_child(label)
	return label


## 家族条目把徽章作为按钮内部图标：点击徽章、名称与空白区域都选中同一家族。
func _add_house_row(house: HouseData, suffix: String) -> void:
	if house == null:
		return
	var button := MapUiKitScript.make_button(
		"%s%s" % [house.house_name, "" if suffix.is_empty() else " · " + suffix],
		"EncyclopediaHouse_%s" % house.house_id
	)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_house_icon(button, house)
	button.pressed.connect(_on_house_pressed.bind(house.house_id))
	_active_list.add_child(button)


func _add_kingdom_row(kingdom: KingdomData, suffix: String) -> void:
	if kingdom == null:
		return
	var button := MapUiKitScript.make_button(
		"%s%s" % [
			kingdom.kingdom_name,
			"" if suffix.is_empty() else " · " + suffix,
		],
		"EncyclopediaKingdomLink_%s" % kingdom.kingdom_id
	)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var ruling := _context.kingdom_manager.get_ruling_house(kingdom.kingdom_id)
	_apply_house_icon(button, ruling)
	button.pressed.connect(_on_kingdom_pressed.bind(kingdom.kingdom_id))
	_active_list.add_child(button)


func _apply_house_icon(button: Button, house: HouseData) -> void:
	var texture := _house_icon_texture(house)
	if texture == null:
		return
	button.icon = texture
	button.expand_icon = false
	button.add_theme_constant_override("icon_max_width", 28)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _house_icon_texture(house: HouseData) -> Texture2D:
	if _context == null or _context.family_registry == null or house == null:
		return null
	var family := _context.family_registry.get_config(house.banner_id)
	if family == null or family.banner_texture_path.is_empty() \
			or not ResourceLoader.exists(family.banner_texture_path):
		return null
	return TextureRegion.get_square_icon_texture(
		load(family.banner_texture_path) as Texture2D, 28
	)


## 有家族旗帜时显示真实徽章；没有配置时使用统一占位徽章。
## 公开给大地图门面，供既有测试按家族数据直接验证。
func make_house_badge(house: HouseData) -> Control:
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(34.0, 34.0)
	var family := _context.family_registry.get_config(house.banner_id) \
		if _context != null and _context.family_registry != null \
		and house != null else null
	if family != null and not family.banner_texture_path.is_empty() \
			and ResourceLoader.exists(family.banner_texture_path):
		var texture_rect := TextureRect.new()
		texture_rect.texture = TextureRegion.get_trimmed_texture(
			load(family.banner_texture_path) as Texture2D
		)
		texture_rect.custom_minimum_size = Vector2(30.0, 30.0)
		texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		holder.add_child(texture_rect)
	else:
		var placeholder := PanelContainer.new()
		placeholder.name = "HouseBadgePlaceholder"
		placeholder.custom_minimum_size = Vector2(30.0, 30.0)
		var label := MapUiKitScript.make_label("徽", 14)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		placeholder.add_child(label)
		holder.add_child(placeholder)
	return holder


func _make_selected_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.24, 0.21, 0.14, 0.75)
	style.border_color = COLOR_SELECTED
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	return style


# ---------------------------------------------------------------------------
# 人物数据与肖像
# ---------------------------------------------------------------------------


func _make_noble_portrait(noble: NobleData, portrait_size: Vector2) -> Control:
	var portrait = EncounterPortraitScript.new()
	portrait.name = "EncyclopediaPortrait_%s" % _safe_suffix(
		noble.lord_id if noble != null else "unknown"
	)
	portrait.configure_preview(portrait_size)
	portrait.setup(_context.unit_manager if _context != null else null)
	portrait.show_leader(_noble_unit(noble))
	return portrait


## 优先读取贵族所属部队的领袖单位；缺失时按 UnitData.noble_id 回退查找。
func _noble_unit(noble: NobleData) -> UnitData:
	if noble == null or _context == null or _context.unit_manager == null:
		return null
	var party := _party_for_noble(noble)
	if party != null and not party.leader_unit_id.is_empty():
		var leader := _context.unit_manager.get_unit(party.leader_unit_id)
		if leader != null and leader.noble_id == noble.lord_id:
			return leader
	for unit: UnitData in _context.unit_manager.get_all_units():
		if unit != null and unit.noble_id == noble.lord_id:
			return unit
	return null


func _party_for_noble(noble: NobleData) -> PartyData:
	if noble == null or _context == null or _context.party_manager == null:
		return null
	if noble.party_id.is_empty():
		return null
	return _context.party_manager.get_party(noble.party_id)


func _house_for_noble(noble: NobleData) -> HouseData:
	if noble == null or _context == null or _context.house_manager == null:
		return null
	if noble.house_id.is_empty():
		return null
	return _context.house_manager.get_house(noble.house_id)


func _kingdom_for_noble(noble: NobleData) -> KingdomData:
	var house := _house_for_noble(noble)
	if house == null or _context == null or _context.kingdom_manager == null:
		return null
	return _context.kingdom_manager.get_kingdom_for_house(house.house_id)


func _house_settlements(house: HouseData) -> Array[SettlementData]:
	if house == null or _context == null or _context.house_manager == null:
		return []
	return _context.house_manager.get_house_settlements(house.house_id)


func _political_identity_text(noble: NobleData) -> String:
	if noble == null:
		return "无"
	var markers: Array[String] = []
	if noble.is_king:
		markers.append("国王")
	if noble.is_house_leader:
		markers.append("家族领袖")
	if markers.is_empty():
		markers.append("贵族封臣")
	var kingdom := _kingdom_for_noble(noble)
	var suffix: String = "" if kingdom == null else "（%s）" % kingdom.kingdom_name
	return "、".join(PackedStringArray(markers)) + suffix


func _party_status_text(party: PartyData) -> String:
	if party == null:
		return "暂无部队"
	if party.battle_state == PartyData.BattleState.IN_BATTLE:
		return "战斗中"
	match party.get_activity_state():
		PartyData.Activity.PATROL:
			return "巡逻"
		PartyData.Activity.TRAVEL:
			return "移动中"
		PartyData.Activity.PURSUIT:
			return "追击"
		PartyData.Activity.RESPOND_TO_BATTLE:
			return "支援战斗"
		PartyData.Activity.FOLLOWING:
			return "跟随"
		PartyData.Activity.RECRUITING:
			return "征召中"
		_:
			return "待命"


func _noble_text(noble: NobleData) -> String:
	var markers: Array[String] = []
	if noble.is_king:
		markers.append("国王")
	if noble.is_house_leader:
		markers.append("家族领袖")
	if not noble.alive:
		markers.append("已故")
	var marker_text: String = "" if markers.is_empty() \
		else "（%s）" % "、".join(PackedStringArray(markers))
	var party := _context.party_manager.get_party(noble.party_id) \
		if _context.party_manager != null else null
	var party_text: String = party.party_name if party != null else "无部队"
	return "%s%s · %s · %s" % [
		noble.display_name, marker_text, noble.get_rank_text(), party_text
	]


func _settlement_text(settlement: SettlementData) -> String:
	return "%s（%s）· 所有者：%s" % [
		settlement.display_name,
		MapUiKitScript.settlement_type_text(settlement.settlement_type),
		_settlement_owner_text(settlement),
	]


## 地点所有者显示名：只显示家族所有权；无家族归属时不推断个人或视觉家族。
func _settlement_owner_text(settlement: SettlementData) -> String:
	if settlement == null or settlement.owner_house_id.is_empty():
		return "无主"
	if _context.house_manager == null:
		return "无主"
	var house := _context.house_manager.get_house(settlement.owner_house_id)
	return house.house_name if house != null else "无主"


func _house_relation(house_id: String) -> String:
	if _context == null or _context.player_house_id.is_empty():
		return "中立"
	return _context.faction_manager.relation_text(
		_context.faction_manager.get_house_relation(_context.player_house_id, house_id)
	)


func _kingdom_relation(kingdom: KingdomData) -> String:
	if kingdom == null or kingdom.ruling_house_id.is_empty():
		return "中立"
	return _house_relation(kingdom.ruling_house_id)


func _war_text(kingdom: KingdomData) -> String:
	if kingdom == null:
		return "和平"
	var enemies := _context.kingdom_manager.get_enemy_kingdoms(kingdom.kingdom_id)
	if enemies.is_empty():
		return "和平"
	var names: Array[String] = []
	for enemy: KingdomData in enemies:
		names.append(enemy.kingdom_name)
	return "交战中：%s" % "、".join(PackedStringArray(names))


func _safe_suffix(value: String) -> String:
	var result: String = value
	for invalid: String in [":", "/", ".", "@", "%"]:
		result = result.replace(invalid, "_")
	return result
