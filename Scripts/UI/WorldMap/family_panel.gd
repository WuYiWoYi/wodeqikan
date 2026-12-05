class_name FamilyPanel
extends Control
## 家族管理面板：只读展示玩家家族的贵族与封地。
##
## 数据全部在每次刷新时从 NobleManager / HouseManager / PartyManager /
## SettlementManager 实时读取，不在面板内保存成员或封地缓存。
## 打开/关闭的暂停原因由 WorldMap 统一管理；本面板只发出 closed 信号。

signal closed
signal settlement_selected(settlement_id: String)

const MapUiKitScript = preload("res://Scripts/UI/WorldMap/map_ui_kit.gd")
const EncounterPortraitScript = preload(
	"res://Scripts/UI/WorldMap/encounter_portrait.gd"
)
const SettlementBuildingPreviewScript = preload(
	"res://Scripts/UI/WorldMap/settlement_building_preview.gd"
)
const TextureRegion = preload("res://Scripts/Core/World/texture_region_utils.gd")
const WINDOW_RATIO := Vector2(0.80, 0.80)
const MIN_WINDOW_SIZE := Vector2(1000.0, 620.0)
const MAX_WINDOW_SIZE := Vector2(1560.0, 880.0)
const TAB_TROOPS: String = "troops"
const TAB_FIEFS: String = "fiefs"
const TAB_TREASURY: String = "treasury"
const BANNER_ICON_SIZE: int = 40

var _context: WorldContext = null
var _window_panel: PanelContainer = null
var _current_tab: String = TAB_TROOPS
var _signature: String = ""
var _troop_entries: Array[Dictionary] = []
var _fief_entries: Array[Dictionary] = []
var _treasury_entries: Array[Dictionary] = []
var _treasury_balance: float = 0.0

var _banner_icon: TextureRect = null
var _family_name_label: Label = null
var _troops_tab_button: Button = null
var _fiefs_tab_button: Button = null
var _treasury_tab_button: Button = null
var _content: VBoxContainer = null
var _empty_label: Label = null


func setup(context: WorldContext) -> void:
	_context = context
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_full_rect(self)
	_build()


func open() -> void:
	visible = true
	_current_tab = TAB_TROOPS
	refresh(true)


func close() -> void:
	visible = false
	closed.emit()


func get_treasury_balance() -> float:
	return _treasury_balance


func get_treasury_entries() -> Array[Dictionary]:
	return _treasury_entries.duplicate(true)


## 每帧调用安全；只有实时数据签名变化时才重建。
func refresh_if_needed() -> void:
	refresh(false)


func refresh(force: bool = false) -> void:
	if not visible and not force:
		return
	var troops: Array[Dictionary] = _collect_troops()
	var fiefs: Array[Dictionary] = _collect_fiefs()
	var treasury: Array[Dictionary] = _collect_treasury()
	var family_name: String = _resolve_family_name()
	var signature: String = _build_signature(
		family_name, troops, fiefs, treasury
	)
	if not force and signature == _signature:
		return
	_signature = signature
	_troop_entries = troops
	_fief_entries = fiefs
	_treasury_entries = treasury
	if _family_name_label != null:
		_family_name_label.text = family_name if not family_name.is_empty() else "暂无家族"
	_refresh_banner()
	_update_tab_buttons()
	_rebuild_content()


func get_family_name() -> String:
	return _family_name_label.text if _family_name_label != null else ""


func get_current_tab() -> String:
	return _current_tab


func set_tab(tab: String) -> void:
	if tab != TAB_TROOPS and tab != TAB_FIEFS and tab != TAB_TREASURY:
		return
	# 没有家族时不提供金库入口，避免展示伪造的空家族账户。
	if tab == TAB_TREASURY and _get_player_house() == null:
		return
	_current_tab = tab
	_update_tab_buttons()
	_rebuild_content()


func get_troop_entries() -> Array[Dictionary]:
	return _troop_entries.duplicate(true)


func get_fief_entries() -> Array[Dictionary]:
	return _fief_entries.duplicate(true)


# ---------------------------------------------------------------------------
# 实时数据收集
# ---------------------------------------------------------------------------


func _collect_troops() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var house := _get_player_house()
	if house == null or _context == null:
		return entries
	# 玩家贵族本身就是家族成员；不因 is_player_lord 过滤，与 NPC 共用真实部队。
	for noble: NobleData in _context.house_manager.get_house_nobles(
		house.house_id, true
	):
		if noble == null:
			continue
		entries.append(_build_troop_entry(noble))
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	return entries


func _build_troop_entry(noble: NobleData) -> Dictionary:
	var party := _context.party_manager.get_party(noble.party_id) \
		if not noble.party_id.is_empty() else null
	var unit := _find_noble_unit(noble, party)
	var captured: bool = _is_noble_captive(unit, party)
	var status_text: String = "正常"
	if not noble.alive:
		status_text = "已阵亡"
	elif captured:
		status_text = "被俘"
	elif party != null and party.battle_state == PartyData.BattleState.IN_BATTLE:
		status_text = "战斗中"

	var party_text: String = "暂无部队"
	if noble.alive and not captured and party != null:
		party_text = _build_party_text(noble, party)

	return {
		"noble_id": noble.lord_id,
		# 玩家姓名是独立显示字段；不对 NPC 名称做任何推断。
		"name": _context.get_player_name() if noble.is_player_lord \
			else noble.display_name,
		"rank_text": noble.get_rank_text(),
		"status": status_text,
		"party_text": party_text,
		"captured": captured,
		"alive": noble.alive,
		"is_player": noble.is_player_lord,
		"party_id": party.party_id if party != null else "",
		"member_count": party.member_unit_ids.size() if party != null else 0,
		# 人物美术与领队单位直接绑定；找不到单位时由肖像组件显示安全剪影。
		"unit_id": unit.unit_id if unit != null else "",
	}


## 优先返回当前在贵族所属部队中的单位；赎回后重建部队时不会被旧的
## 已出售/被俘单位记录误判。找不到匹配单位才回退到第一个同贵族 ID 单位。
func _find_noble_unit(noble: NobleData, party: PartyData) -> UnitData:
	if noble == null or _context == null:
		return null
	# 玩家角色由 is_player_character 标记，不保证回填 UnitData.noble_id；
	# 通过真实部队 leader_unit_id / 玩家角色入口取肖像，不使用姓名匹配。
	if noble.is_player_lord:
		if party != null and not party.leader_unit_id.is_empty():
			var leader := _context.unit_manager.get_unit(party.leader_unit_id)
			if leader != null:
				return leader
		return _context.get_player_unit()
	var fallback: UnitData = null
	for unit: UnitData in _context.unit_manager.get_all_units():
		if unit == null or unit.noble_id != noble.lord_id:
			continue
		if party != null and unit.current_party_id == party.party_id \
				and not unit.is_prisoner() and unit.sold_to_settlement_id.is_empty():
			return unit
		if fallback == null:
			fallback = unit
	return fallback


func _is_noble_captive(unit: UnitData, party: PartyData) -> bool:
	if unit == null:
		return false
	# 部队仍持有该贵族单位时，即使仓储里残留旧俘虏记录也以当前部队为准。
	if party != null and unit.current_party_id == party.party_id \
			and not unit.is_prisoner() and unit.sold_to_settlement_id.is_empty():
		return false
	return unit.is_prisoner() or not unit.sold_to_settlement_id.is_empty()


func _build_party_text(noble: NobleData, party: PartyData) -> String:
	var parts: Array[String] = [
		"成员 %d 人" % party.member_unit_ids.size(),
		_class_composition_text(party),
	]
	var settlement_name: String = _nearest_settlement_name(party.world_position)
	if not settlement_name.is_empty():
		parts.append("%s附近" % settlement_name)
	var activity: String = _activity_text(noble, party)
	if not activity.is_empty():
		parts.append(activity)
	return " · ".join(parts)


## 兵种构成只读 UnitConfig.unit_class，并以真实成员列表为唯一样本来源。
func _class_composition_text(party: PartyData) -> String:
	var counts: Dictionary = {"infantry": 0, "ranged": 0, "cavalry": 0}
	if _context != null and _context.unit_manager != null:
		for unit_id: String in party.member_unit_ids:
			var unit := _context.unit_manager.get_unit(unit_id)
			if unit == null:
				continue
			var key: String = "infantry"
			var config := _context.unit_manager.get_unit_config(unit.config_id)
			if config != null:
				match config.unit_class:
					UnitConfig.UnitClass.RANGED:
						key = "ranged"
					UnitConfig.UnitClass.CAVALRY:
						key = "cavalry"
			counts[key] = int(counts[key]) + 1
	return "步兵 %d · 远程 %d · 骑兵 %d" % [
		int(counts["infantry"]), int(counts["ranged"]), int(counts["cavalry"])
	]


func _activity_text(noble: NobleData, party: PartyData) -> String:
	if party.battle_state == PartyData.BattleState.IN_BATTLE:
		return "战斗中"
	if noble.current_state == "RECRUITING":
		return "征召中"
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


func _nearest_settlement_name(world_position: Vector2) -> String:
	var nearest: SettlementData = null
	var nearest_distance: float = INF
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement == null:
			continue
		var distance: float = world_position.distance_to(settlement.world_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = settlement
	return nearest.display_name if nearest != null else ""


func _collect_fiefs() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var house := _get_player_house()
	if house == null or _context == null:
		return entries

	var seen: Dictionary = {}
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement == null or seen.has(settlement.settlement_id):
			continue
		# 家族封地只认 owner_house_id；不从个人所有者或相邻关系推断。
		if settlement.owner_house_id != house.house_id:
			continue
		seen[settlement.settlement_id] = true
		entries.append(_build_fief_entry(settlement))

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = int(a.get("type_priority", 99))
		var pb: int = int(b.get("type_priority", 99))
		if pa != pb:
			return pa < pb
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	return entries


func _build_fief_entry(settlement: SettlementData) -> Dictionary:
	var type_text: String = ""
	var type_priority: int = 99
	match settlement.settlement_type:
		SettlementData.SettlementType.VILLAGE:
			type_text = "村庄"
			type_priority = 0
		SettlementData.SettlementType.TOWN:
			type_text = "城镇"
			type_priority = 1
		SettlementData.SettlementType.CASTLE:
			type_text = "城堡"
			type_priority = 2
		_:
			type_text = "地点"
	return {
		"settlement_id": settlement.settlement_id,
		"name": settlement.display_name,
		"type_text": type_text,
		"type_priority": type_priority,
		# 家族面板本身已表达归属，不再重复“管理者：XXX家族”。
		"detail": "%s · %d 户 · 繁荣 %.0f" % [
			type_text, settlement.households, settlement.prosperity
		],
		"households": settlement.households,
		"prosperity": settlement.prosperity,
	}


## 家族金库记录：按时间倒序返回，供面板分收入/支出展示。
func _collect_treasury() -> Array[Dictionary]:
	_treasury_balance = 0.0
	var house := _get_player_house()
	if house == null or _context == null:
		return []
	_treasury_balance = _context.family_economy_manager.get_house_treasury(
		house.house_id
	)
	var records: Array[Dictionary] = \
		_context.family_economy_manager.get_house_treasury_records(house.house_id)
	records.reverse()
	return records


## 家族旗帜：按 house.banner_id 读取真实资源；缺失时隐藏图标，不报错。
func _refresh_banner() -> void:
	if _banner_icon == null:
		return
	var texture: Texture2D = null
	var house := _get_player_house()
	if house != null and _context != null and _context.family_registry != null:
		var family := _context.family_registry.get_config(house.banner_id)
		if family != null and not family.banner_texture_path.is_empty() \
				and ResourceLoader.exists(family.banner_texture_path):
			var source := load(family.banner_texture_path) as Texture2D
			texture = TextureRegion.get_square_icon_texture(
				source, BANNER_ICON_SIZE
			)
	_banner_icon.texture = texture
	_banner_icon.visible = texture != null


func _resolve_family_name() -> String:
	var house := _get_player_house()
	return house.house_name if house != null else ""


func _get_player_house() -> HouseData:
	if _context == null:
		return null
	return _context.get_player_house()


func _build_signature(
	family_name: String,
	troops: Array[Dictionary],
	fiefs: Array[Dictionary],
	treasury: Array[Dictionary]
) -> String:
	var house := _get_player_house()
	var parts: Array[String] = [
		_current_tab,
		family_name,
		house.banner_id if house != null else "",
	]
	for entry: Dictionary in troops:
		parts.append("%s|%s|%s|%s|%s" % [
			str(entry.get("noble_id", "")),
			str(entry.get("name", "")),
			str(entry.get("status", "")),
			str(entry.get("party_text", "")),
			str(entry.get("unit_id", "")),
		])
	parts.append("--fiefs--")
	for entry: Dictionary in fiefs:
		parts.append("%s|%s|%s|%s|%s" % [
			str(entry.get("settlement_id", "")),
			str(entry.get("name", "")),
			str(entry.get("households", "")),
			str(entry.get("prosperity", "")),
			str(entry.get("type_text", "")),
		])
	parts.append("--treasury--")
	parts.append(GoldUtils.format(_treasury_balance))
	for record: Dictionary in treasury:
		parts.append("%s|%s|%s|%s" % [
			str(record.get("type", "")),
			str(record.get("amount", "")),
			str(record.get("reason", "")),
			str(record.get("day", "")),
		])
	return "||".join(parts)


# ---------------------------------------------------------------------------
# 界面
# ---------------------------------------------------------------------------


func _apply_window_size() -> void:
	if _window_panel == null:
		return
	var available := get_viewport_rect().size if is_inside_tree() else Vector2.ZERO
	var window_size := MapUiKitScript.fit_panel_size(
		available, WINDOW_RATIO, MIN_WINDOW_SIZE, MAX_WINDOW_SIZE
	)
	MapUiKitScript.center_panel(_window_panel, window_size)


func _build() -> void:
	var dim := ColorRect.new()
	dim.name = "FamilyPanelDim"
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_set_full_rect(dim)
	add_child(dim)

	_window_panel = PanelContainer.new()
	_window_panel.name = "FamilyPanelContainer"
	_apply_window_size()
	resized.connect(_apply_window_size)
	add_child(_window_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	_window_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	column.add_child(header)

	# 左上角家族旗帜：与家族 ID/banner_id 绑定，缺失资源时隐藏。
	_banner_icon = TextureRect.new()
	_banner_icon.name = "FamilyBannerIcon"
	_banner_icon.custom_minimum_size = Vector2(
		BANNER_ICON_SIZE, BANNER_ICON_SIZE
	)
	_banner_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_banner_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_banner_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_banner_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_banner_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_icon.visible = false
	header.add_child(_banner_icon)

	var title := Label.new()
	title.name = "FamilyPanelTitle"
	title.text = "家族"
	title.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(24))
	header.add_child(title)

	_family_name_label = Label.new()
	_family_name_label.name = "FamilyNameLabel"
	_family_name_label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(18))
	_family_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_family_name_label)

	var close_button := Button.new()
	close_button.name = "FamilyPanelCloseButton"
	close_button.text = "关闭"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(64.0, 30.0)
	close_button.pressed.connect(close)
	header.add_child(close_button)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	column.add_child(tabs)

	_troops_tab_button = Button.new()
	_troops_tab_button.name = "FamilyTabTroopsButton"
	_troops_tab_button.text = "部队"
	_troops_tab_button.toggle_mode = true
	_troops_tab_button.focus_mode = Control.FOCUS_NONE
	_troops_tab_button.custom_minimum_size = Vector2(110.0, 32.0)
	_troops_tab_button.pressed.connect(set_tab.bind(TAB_TROOPS))
	tabs.add_child(_troops_tab_button)

	_fiefs_tab_button = Button.new()
	_fiefs_tab_button.name = "FamilyTabFiefsButton"
	_fiefs_tab_button.text = "封地"
	_fiefs_tab_button.toggle_mode = true
	_fiefs_tab_button.focus_mode = Control.FOCUS_NONE
	_fiefs_tab_button.custom_minimum_size = Vector2(110.0, 32.0)
	_fiefs_tab_button.pressed.connect(set_tab.bind(TAB_FIEFS))
	tabs.add_child(_fiefs_tab_button)

	_treasury_tab_button = Button.new()
	_treasury_tab_button.name = "FamilyTabTreasuryButton"
	_treasury_tab_button.text = "金库"
	_treasury_tab_button.toggle_mode = true
	_treasury_tab_button.focus_mode = Control.FOCUS_NONE
	_treasury_tab_button.custom_minimum_size = Vector2(110.0, 32.0)
	_treasury_tab_button.pressed.connect(set_tab.bind(TAB_TREASURY))
	tabs.add_child(_treasury_tab_button)

	var body_panel := PanelContainer.new()
	body_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body_panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_panel.add_child(scroll)

	_content = VBoxContainer.new()
	_content.name = "FamilyPanelContent"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 6)
	scroll.add_child(_content)

	_update_tab_buttons()


func _update_tab_buttons() -> void:
	var has_house: bool = _get_player_house() != null
	if not has_house and _current_tab == TAB_TREASURY:
		_current_tab = TAB_TROOPS
	if _troops_tab_button != null:
		_troops_tab_button.button_pressed = _current_tab == TAB_TROOPS
	if _fiefs_tab_button != null:
		_fiefs_tab_button.button_pressed = _current_tab == TAB_FIEFS
	if _treasury_tab_button != null:
		_treasury_tab_button.disabled = not has_house
		_treasury_tab_button.tooltip_text = "" if has_house else "暂无家族"
		_treasury_tab_button.button_pressed = _current_tab == TAB_TREASURY


func _rebuild_content() -> void:
	if _content == null:
		return
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_empty_label = null

	if _get_player_house() == null:
		_add_empty_label("你还没有家族，暂无可管理的内容。")
		return

	if _current_tab == TAB_TROOPS:
		_rebuild_troops()
	elif _current_tab == TAB_FIEFS:
		_rebuild_fiefs()
	else:
		_rebuild_treasury()


func _rebuild_troops() -> void:
	_add_section_header("家族贵族（%d）" % _troop_entries.size())
	if _troop_entries.is_empty():
		_add_empty_label("家族暂无可管理的贵族。")
		return
	for entry: Dictionary in _troop_entries:
		_add_troop_entry(entry)


func _rebuild_fiefs() -> void:
	if _fief_entries.is_empty():
		_add_empty_label("家族暂无封地。")
		return
	var groups: Array[Dictionary] = [
		{"type_text": "村庄", "priority": 0},
		{"type_text": "城镇", "priority": 1},
		{"type_text": "城堡", "priority": 2},
	]
	for group: Dictionary in groups:
		var entries: Array[Dictionary] = []
		for entry: Dictionary in _fief_entries:
			if str(entry.get("type_text", "")) == str(group.get("type_text", "")):
				entries.append(entry)
		if entries.is_empty():
			continue
		_add_section_header("%s（%d）" % [
			str(group.get("type_text", "地点")), entries.size()
		])
		for entry: Dictionary in entries:
			_add_fief_entry(entry)


func _add_section_header(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(16))
	label.custom_minimum_size = Vector2(0.0, 30.0)
	_content.add_child(label)


func _add_empty_label(text: String) -> void:
	_empty_label = Label.new()
	_empty_label.name = "FamilyEmptyLabel"
	_empty_label.text = text
	_empty_label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(14))
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.modulate = Color(1.0, 1.0, 1.0, 0.7)
	_content.add_child(_empty_label)


func _add_troop_entry(entry: Dictionary) -> void:
	var row := PanelContainer.new()
	row.name = "FamilyTroopEntry_%s" % _safe_node_suffix(
		str(entry.get("noble_id", ""))
	)
	_content.add_child(row)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	row.add_child(margin)

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	margin.add_child(line)

	# 领队人物美术：来自该贵族的真实单位，不按姓名映射贴图。
	var portrait = EncounterPortraitScript.new()
	portrait.name = "FamilyTroopPortrait_%s" % _safe_node_suffix(
		str(entry.get("noble_id", ""))
	)
	portrait.configure_preview(Vector2(74.0, 92.0))
	portrait.setup(_context.unit_manager)
	var unit: UnitData = null
	var unit_id: String = str(entry.get("unit_id", ""))
	if not unit_id.is_empty() and _context.unit_manager != null:
		unit = _context.unit_manager.get_unit(unit_id)
	portrait.show_leader(unit)
	line.add_child(portrait)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 2)
	line.add_child(column)

	var name_label := Label.new()
	name_label.name = "FamilyTroopName_%s" % _safe_node_suffix(
		str(entry.get("noble_id", ""))
	)
	name_label.text = "%s（%s）" % [
		str(entry.get("name", "无名贵族")),
		str(entry.get("rank_text", "骑士")),
	]
	name_label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(16))
	column.add_child(name_label)

	var status_label := Label.new()
	status_label.name = "FamilyTroopStatus_%s" % _safe_node_suffix(
		str(entry.get("noble_id", ""))
	)
	status_label.text = "状态：%s" % str(entry.get("status", "正常"))
	status_label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(14))
	status_label.modulate = Color(0.95, 0.8, 0.55) \
		if bool(entry.get("captured", false)) else Color(1.0, 1.0, 1.0)
	column.add_child(status_label)

	var party_label := Label.new()
	party_label.name = "FamilyTroopParty_%s" % _safe_node_suffix(
		str(entry.get("noble_id", ""))
	)
	party_label.text = str(entry.get("party_text", "暂无部队"))
	party_label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(13))
	party_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	party_label.modulate = Color(1.0, 1.0, 1.0, 0.75)
	column.add_child(party_label)


func _add_fief_entry(entry: Dictionary) -> void:
	var settlement_id: String = str(entry.get("settlement_id", ""))
	var button := Button.new()
	button.name = "FamilyFiefEntry_%s" % _safe_node_suffix(settlement_id)
	button.text = ""
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0.0, 64.0)
	button.pressed.connect(func() -> void: settlement_selected.emit(settlement_id))
	_content.add_child(button)

	# 地点美术放在按钮内部左侧，与名称/信息同一行；子控件不拦截点击。
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	button.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	var settlement := _context.settlement_manager.get_settlement(settlement_id) \
		if _context != null else null
	var preview = SettlementBuildingPreviewScript.new()
	preview.name = "FamilyFiefArt_%s" % _safe_node_suffix(settlement_id)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.setup(settlement, Vector2(58.0, 50.0))
	row.add_child(preview)

	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)

	var name_label := Label.new()
	name_label.name = "FamilyFiefName_%s" % _safe_node_suffix(settlement_id)
	name_label.text = str(entry.get("name", "未命名封地"))
	name_label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(16))
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(name_label)

	# 人口/繁荣度与大地图、百科共用同一图标与排版，不重复造数据。
	var stats_row := HBoxContainer.new()
	stats_row.name = "FamilyFiefStats_%s" % _safe_node_suffix(settlement_id)
	stats_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_row.add_theme_constant_override("separation", 12)
	info.add_child(stats_row)
	stats_row.add_child(MapUiKitScript.make_icon_value_row(
		MapUiKitScript.ICON_POPULATION_PATH,
		"%d 户" % int(entry.get("households", 0)),
		16.0,
		13
	))
	stats_row.add_child(MapUiKitScript.make_icon_value_row(
		MapUiKitScript.ICON_PROSPERITY_PATH,
		"%.0f" % float(entry.get("prosperity", 0.0)),
		16.0,
		13
	))


## 金库页：余额图文行 + 收入/支出记录；不提供未接入的支出按钮。
func _rebuild_treasury() -> void:
	_add_section_header("家族金库")
	var balance_row := MapUiKitScript.make_icon_value_row(
		MapUiKitScript.ICON_GOLD_PATH,
		"当前金库余额：%s" % GoldUtils.format(_treasury_balance),
		24.0,
		16,
		"FamilyTreasuryBalanceLabel"
	)
	_content.add_child(balance_row)

	var incomes: Array[Dictionary] = []
	var expenses: Array[Dictionary] = []
	for record: Dictionary in _treasury_entries:
		if str(record.get("type", "")) == "expense":
			expenses.append(record)
		else:
			incomes.append(record)

	_add_section_header("收入记录（%d）" % incomes.size())
	if incomes.is_empty():
		_add_empty_label("暂无收入记录。")
	else:
		for record: Dictionary in incomes:
			_add_treasury_record(record, false)

	_add_section_header("支出记录（%d）" % expenses.size())
	if expenses.is_empty():
		_add_empty_label("暂无支出记录。")
	else:
		for record: Dictionary in expenses:
			_add_treasury_record(record, true)


func _add_treasury_record(record: Dictionary, is_expense: bool) -> void:
	var amount: float = float(record.get("amount", 0.0))
	var sign_text: String = "-" if is_expense else "+"
	var row := Label.new()
	row.name = "FamilyTreasuryRecord"
	row.text = "%s　%s　%s%s" % [
		str(record.get("date_text", "")),
		str(record.get("reason", "")),
		sign_text,
		GoldUtils.format(amount),
	]
	row.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(13))
	row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.modulate = Color(1.0, 0.62, 0.52) if is_expense \
		else Color(0.85, 0.95, 0.72)
	_content.add_child(row)


func _safe_node_suffix(value: String) -> String:
	var result: String = value
	for invalid: String in [":", "/", ".", "@", "%"]:
		result = result.replace(invalid, "_")
	return result


func _set_full_rect(control: Control) -> void:
	control.anchor_left = 0.0
	control.anchor_top = 0.0
	control.anchor_right = 1.0
	control.anchor_bottom = 1.0
	control.offset_left = 0.0
	control.offset_top = 0.0
	control.offset_right = 0.0
	control.offset_bottom = 0.0
