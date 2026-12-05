class_name KingdomPanel
extends Control
## 王国系统覆盖层：家族 / 王国政策 / 外交三个板块。
##
## 所有内容在刷新时从 KingdomManager / HouseManager / NobleManager /
## PartyManager / SettlementManager 实时读取，面板不保存实体副本。
## 政策启用状态只通过 KingdomManager.set_policy_enabled() 写入。
## 面板显隐由本组件负责；暂停原因由大地图覆盖层登记簿持有。

signal closed

const MapUiKitScript = preload("res://Scripts/UI/WorldMap/map_ui_kit.gd")
const TextureRegion = preload("res://Scripts/Core/World/texture_region_utils.gd")
const SettlementBuildingPreviewScript = preload(
	"res://Scripts/UI/WorldMap/settlement_building_preview.gd"
)
const EncounterPortraitScript = preload(
	"res://Scripts/UI/WorldMap/encounter_portrait.gd"
)

## 系统窗口占视口宽高的比例；同时受最小/最大尺寸约束，避免小窗口溢出。
const WINDOW_RATIO := Vector2(0.86, 0.86)
const MIN_WINDOW_SIZE := Vector2(1180.0, 720.0)
const MAX_WINDOW_SIZE := Vector2(1680.0, 940.0)
const TAB_FAMILY: String = "family"
const TAB_POLICY: String = "policy"
const TAB_DIPLOMACY: String = "diplomacy"

const COLOR_PEACE := Color(0.86, 0.86, 0.86)
const COLOR_WAR := Color(0.92, 0.32, 0.26)
const COLOR_ALLIANCE := Color(0.38, 0.86, 0.48)
const COLOR_MUTED := Color(1.0, 1.0, 1.0, 0.7)
const COLOR_SELECTED := Color(0.95, 0.78, 0.36)
const COLOR_PLAYER_BAR := Color(0.36, 0.62, 0.92)
const COLOR_TARGET_BAR := Color(0.92, 0.48, 0.30)


## 以中线为基准的双向力量条：左侧向左展开，右侧向右展开。
## 长条只做表现，实际数值由同一行的文本提供。
class StrengthCompareBar:
	extends Control

	var left_ratio: float = 0.0
	var right_ratio: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0.0, 22.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_ratios(left_value: float, right_value: float) -> void:
		left_ratio = clampf(left_value, 0.0, 1.0)
		right_ratio = clampf(right_value, 0.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		var half_width: float = size.x * 0.5
		var inner_top: float = 4.0
		var inner_height: float = maxf(1.0, size.y - 8.0)
		draw_rect(
			Rect2(0.0, inner_top, size.x, inner_height),
			Color(1.0, 1.0, 1.0, 0.05)
		)
		var left_length: float = half_width * left_ratio
		var right_length: float = half_width * right_ratio
		if left_length > 0.0:
			draw_rect(
				Rect2(half_width - left_length, inner_top, left_length, inner_height),
				Color(0.36, 0.62, 0.92, 0.9)
			)
		if right_length > 0.0:
			draw_rect(
				Rect2(half_width, inner_top, right_length, inner_height),
				Color(0.92, 0.48, 0.30, 0.9)
			)
		draw_line(
			Vector2(half_width, 0.0),
			Vector2(half_width, size.y),
			Color(1.0, 1.0, 1.0, 0.35),
			1.0
		)

var _context: WorldContext = null
var _current_tab: String = TAB_FAMILY
var _selected_house_id: String = ""
var _selected_policy_id: String = ""
var _selected_kingdom_id: String = ""
var _signature: String = ""

var _house_entries: Array[Dictionary] = []
var _policy_entries: Array[Dictionary] = []
var _diplomacy_entries: Array[Dictionary] = []
var _detail: Dictionary = {}
var _diplomacy_detail: Dictionary = {}

var _window_panel: PanelContainer = null
var _title_label: Label = null
var _header_info_label: Label = null
var _header_badge_holder: CenterContainer = null
var _tab_buttons: Dictionary = {}
var _family_view: HBoxContainer = null
var _policy_view: HBoxContainer = null
var _diplomacy_view: HBoxContainer = null
var _house_list: VBoxContainer = null
var _detail_content: VBoxContainer = null
var _policy_list: VBoxContainer = null
var _policy_detail: VBoxContainer = null
var _diplomacy_list: VBoxContainer = null
var _diplomacy_detail_content: VBoxContainer = null


func setup(context: WorldContext) -> void:
	_context = context
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	MapUiKitScript.set_full_rect(self)
	_build()


func open() -> void:
	if _context == null or _context.get_player_kingdom() == null:
		return
	_current_tab = TAB_FAMILY
	_selected_house_id = ""
	_signature = ""
	visible = true
	refresh(true)


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func get_kingdom_name() -> String:
	return _title_label.text if _title_label != null else ""


func get_current_tab() -> String:
	return _current_tab


func set_tab(tab: String) -> void:
	if tab != TAB_FAMILY and tab != TAB_POLICY and tab != TAB_DIPLOMACY:
		return
	_current_tab = tab
	_update_tab_buttons()
	_apply_tab_visibility()


func get_selected_house_id() -> String:
	return _selected_house_id


func select_house(house_id: String) -> void:
	for entry: Dictionary in _house_entries:
		if str(entry.get("house_id", "")) == house_id:
			_selected_house_id = house_id
			refresh(true)
			return


func get_house_entries() -> Array[Dictionary]:
	return _house_entries.duplicate(true)


func get_house_detail() -> Dictionary:
	return _detail.duplicate(true)


func get_policy_entries() -> Array[Dictionary]:
	return _policy_entries.duplicate(true)


func get_selected_policy_id() -> String:
	return _selected_policy_id


## 选中政策后右侧详情刷新；选中项在状态切换后保持不变。
func select_policy(policy_id: String) -> void:
	for entry: Dictionary in _policy_entries:
		if str(entry.get("policy_id", "")) == policy_id:
			_selected_policy_id = policy_id
			refresh(true)
			return


func get_diplomacy_entries() -> Array[Dictionary]:
	return _diplomacy_entries.duplicate(true)


func get_selected_kingdom_id() -> String:
	return _selected_kingdom_id


func get_diplomacy_detail() -> Dictionary:
	return _diplomacy_detail.duplicate(true)


## 选中外交对象后右侧详情刷新；不改变双方外交关系。
func select_kingdom(kingdom_id: String) -> void:
	for entry: Dictionary in _diplomacy_entries:
		if str(entry.get("kingdom_id", "")) == kingdom_id:
			_selected_kingdom_id = kingdom_id
			refresh(true)
			return


## UI 只发起决策意图；启用状态由 KingdomManager 写入王国数据。
func set_policy_enabled(policy_id: String, enabled: bool) -> bool:
	if _context == null:
		return false
	var kingdom := _context.get_player_kingdom()
	if kingdom == null:
		return false
	if not _context.kingdom_manager.set_policy_enabled(
		kingdom.kingdom_id, policy_id, enabled
	):
		return false
	refresh(true)
	return true


## 每帧调用安全；数据签名未变化时不重建界面。
func refresh_if_needed() -> void:
	refresh(false)


func refresh(force: bool = false) -> void:
	if _context == null:
		return
	if not visible and not force:
		return
	var kingdom := _context.get_player_kingdom()
	if kingdom == null:
		# 玩家退出王国、王国灭亡或失去有效归属时不再展示失效数据。
		close()
		return

	_house_entries = _collect_house_entries(kingdom)
	_ensure_selection(kingdom)
	_detail = _collect_house_detail(_selected_house_id)
	_policy_entries = _collect_policy_entries(kingdom)
	_ensure_policy_selection()
	_diplomacy_entries = _collect_diplomacy_entries(kingdom)
	_ensure_diplomacy_selection()
	_diplomacy_detail = _collect_diplomacy_detail(
		kingdom, _selected_kingdom_id
	)

	# Color 不能直接 JSON 序列化：外交条目用稳定文本参与签名。
	var diplomacy_signature: Array[String] = []
	for entry: Dictionary in _diplomacy_entries:
		diplomacy_signature.append("%s|%s" % [
			str(entry.get("kingdom_id", "")),
			str(entry.get("status_text", "")),
		])
	var signature := JSON.stringify([
		kingdom.to_dict(),
		_current_tab,
		_selected_house_id,
		_selected_policy_id,
		_selected_kingdom_id,
		_house_entries,
		_detail,
		_policy_entries,
		_diplomacy_detail,
		diplomacy_signature,
	])
	if not force and signature == _signature:
		return
	_signature = signature

	_rebuild_header(kingdom)
	_update_tab_buttons()
	_rebuild_house_list()
	_rebuild_detail()
	_rebuild_policy()
	_rebuild_diplomacy()
	_apply_tab_visibility()


# ---------------------------------------------------------------------------
# 实时数据收集
# ---------------------------------------------------------------------------


func _collect_house_entries(kingdom: KingdomData) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var houses: Array[HouseData] = (
		_context.kingdom_manager.get_all_houses_of_kingdom(kingdom.kingdom_id)
	)
	houses.sort_custom(func(a: HouseData, b: HouseData) -> bool:
		if a.house_id == kingdom.ruling_house_id:
			return true
		if b.house_id == kingdom.ruling_house_id:
			return false
		return a.house_name < b.house_name
	)
	for house: HouseData in houses:
		var leader := _context.house_manager.get_house_leader(house.house_id)
		var is_ruling: bool = house.house_id == kingdom.ruling_house_id
		entries.append({
			"house_id": house.house_id,
			"name": house.house_name,
			"leader_name": leader.display_name if leader != null else "无领袖",
			"leader_rank": leader.get_rank_text() if leader != null else "",
			"status_text": "统治家族" if is_ruling else "附庸家族",
			"is_ruling": is_ruling,
			"is_player": house.is_player_house,
		})
	return entries


func _ensure_selection(kingdom: KingdomData) -> void:
	if _has_house_entry(_selected_house_id):
		return
	var player_house := _context.get_player_house()
	if player_house != null and _has_house_entry(player_house.house_id):
		_selected_house_id = player_house.house_id
		return
	if _has_house_entry(kingdom.ruling_house_id):
		_selected_house_id = kingdom.ruling_house_id
		return
	_selected_house_id = str(_house_entries[0].get("house_id", "")) \
		if not _house_entries.is_empty() else ""


func _has_house_entry(house_id: String) -> bool:
	if house_id.is_empty():
		return false
	for entry: Dictionary in _house_entries:
		if str(entry.get("house_id", "")) == house_id:
			return true
	return false


func _ensure_policy_selection() -> void:
	if _has_policy_entry(_selected_policy_id):
		return
	_selected_policy_id = str(_policy_entries[0].get("policy_id", "")) \
		if not _policy_entries.is_empty() else ""


func _has_policy_entry(policy_id: String) -> bool:
	if policy_id.is_empty():
		return false
	for entry: Dictionary in _policy_entries:
		if str(entry.get("policy_id", "")) == policy_id:
			return true
	return false


func _ensure_diplomacy_selection() -> void:
	if _has_diplomacy_entry(_selected_kingdom_id):
		return
	_selected_kingdom_id = str(_diplomacy_entries[0].get("kingdom_id", "")) \
		if not _diplomacy_entries.is_empty() else ""


func _has_diplomacy_entry(kingdom_id: String) -> bool:
	if kingdom_id.is_empty():
		return false
	for entry: Dictionary in _diplomacy_entries:
		if str(entry.get("kingdom_id", "")) == kingdom_id:
			return true
	return false


func _collect_house_detail(house_id: String) -> Dictionary:
	var house := _context.house_manager.get_house(house_id)
	if house == null:
		return {}
	var kingdom := _context.kingdom_manager.get_kingdom_for_house(house_id)
	var leader := _context.house_manager.get_house_leader(house_id)
	var nobles := _context.house_manager.get_house_nobles(house_id, true)
	var troops := _collect_house_troops(nobles, house_id)
	var total_troops: int = 0
	for troop: Dictionary in troops:
		total_troops += int(troop.get("member_count", 0))
	return {
		"house_id": house.house_id,
		"name": house.house_name,
		"leader_name": leader.display_name if leader != null else "无领袖",
		"leader_rank": leader.get_rank_text() if leader != null else "",
		"member_count": nobles.size(),
		"kingdom_name": kingdom.kingdom_name if kingdom != null else "独立家族",
		"status_text": (
			"统治家族"
			if kingdom != null and kingdom.ruling_house_id == house.house_id
			else ("附庸家族" if kingdom != null else "独立家族")
		),
		"fiefs": _collect_house_fiefs(house.house_id),
		"troops": troops,
		"total_troops": total_troops,
	}


func _collect_house_fiefs(house_id: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for settlement: SettlementData in _context.house_manager.get_house_settlements(
		house_id
	):
		var type_text := MapUiKitScript.settlement_type_text(
			settlement.settlement_type
		)
		var type_priority: int = 0
		match settlement.settlement_type:
			SettlementData.SettlementType.VILLAGE:
				type_priority = 1
			SettlementData.SettlementType.TOWN:
				type_priority = 2
			SettlementData.SettlementType.CASTLE:
				type_priority = 3
		var owner_house := _context.house_manager.get_house(
			settlement.owner_house_id
		)
		entries.append({
			"settlement_id": settlement.settlement_id,
			"name": settlement.display_name,
			"type_text": type_text,
			"type_priority": type_priority,
			"owner_text": owner_house.house_name if owner_house != null else "无主",
			"status_text": _settlement_status_text(settlement),
			"detail": "人口 %d · 繁荣 %.0f" % [
				settlement.households, settlement.prosperity
			],
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = int(a.get("type_priority", 99))
		var pb: int = int(b.get("type_priority", 99))
		if pa != pb:
			return pa < pb
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	return entries


func _settlement_status_text(settlement: SettlementData) -> String:
	if settlement.is_destroyed():
		return "已摧毁"
	if settlement.is_under_siege:
		return "被围困"
	return "正常"


func _collect_house_troops(
	nobles: Array[NobleData], house_id: String
) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	# 玩家贵族与 NPC 一样来自 HouseManager 的家族成员列表；这里不额外插入
	# UI 虚构条目，玩家部队是否出现完全由真实 family membership 决定。
	for noble: NobleData in nobles:
		if noble == null or noble.party_id.is_empty():
			continue
		var party := _context.party_manager.get_party(noble.party_id)
		if party == null:
			continue
		entries.append({
			"noble_id": noble.lord_id,
			"party_id": party.party_id,
			"leader_name": noble.display_name,
			"party_name": party.party_name if not party.party_name.is_empty() \
				else "无名部队",
			"member_count": party.member_unit_ids.size(),
			"status_text": _troop_status_text(noble, party),
			"is_player": noble.is_player_lord,
			"is_garrison": false,
			"unit_id": party.leader_unit_id,
			"house_id": house_id,
		})

	# 城堡驻军是建筑自身的守军，不与任何领主个人部队合并统计。
	if _context.garrison_manager != null:
		for settlement: SettlementData in _context.house_manager.get_house_settlements(
			house_id
		):
			if settlement == null \
					or settlement.settlement_type != SettlementData.SettlementType.CASTLE:
				continue
			var count: int = _context.garrison_manager.get_garrison_count(
				settlement.settlement_id
			)
			if count <= 0:
				continue
			entries.append({
				"noble_id": "garrison_%s" % settlement.settlement_id,
				"leader_name": settlement.display_name,
				"party_name": "%s驻军" % settlement.display_name,
				"member_count": count,
				"status_text": "驻守",
				"is_player": false,
				"is_garrison": true,
				"unit_id": "",
				"house_id": house_id,
				"settlement_id": settlement.settlement_id,
			})

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("leader_name", "")) < str(b.get("leader_name", ""))
	)
	return entries


func _troop_status_text(noble: NobleData, party: PartyData) -> String:
	if not noble.alive:
		return "已阵亡"
	if party.battle_state == PartyData.BattleState.IN_BATTLE:
		return "战斗中"
	if noble.current_state == "RECRUITING":
		return "征召中"
	return _party_activity_status_text(party)


func _party_activity_status_text(party: PartyData) -> String:
	match party.get_activity_state():
		PartyData.Activity.PATROL:
			return "巡逻"
		PartyData.Activity.TRAVEL:
			return "行军"
		PartyData.Activity.PURSUIT:
			return "追击"
		PartyData.Activity.RESPOND_TO_BATTLE:
			return "支援战斗"
		PartyData.Activity.FOLLOWING:
			return "跟随"
		PartyData.Activity.RECRUITING:
			return "征召中"
		_:
			return "驻守"


func _collect_policy_entries(kingdom: KingdomData) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for config: KingdomPolicyConfig in _context.kingdom_manager.get_policy_configs():
		entries.append({
			"policy_id": config.policy_id,
			"name": config.policy_name,
			"description": config.description,
			"effect_description": config.effect_description,
			"icon_path": config.icon_path,
			"effect_id": config.effect_id,
			"enabled": _context.kingdom_manager.is_policy_enabled(
				kingdom.kingdom_id, config.policy_id
			),
		})
	return entries


func _collect_diplomacy_entries(kingdom: KingdomData) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for other: KingdomData in _context.kingdom_manager.get_active_kingdoms():
		if other.kingdom_id == kingdom.kingdom_id:
			continue
		var ruling := _context.kingdom_manager.get_ruling_house(other.kingdom_id)
		var king := _context.kingdom_manager.get_king(other.kingdom_id)
		var status := _context.kingdom_manager.get_diplomatic_status(
			kingdom.kingdom_id, other.kingdom_id
		)
		var house_names: Array[String] = []
		for house: HouseData in _context.kingdom_manager.get_all_houses_of_kingdom(
			other.kingdom_id
		):
			house_names.append(house.house_name)
		house_names.sort()
		entries.append({
			"kingdom_id": other.kingdom_id,
			"name": other.kingdom_name,
			"ruling_house_id": ruling.house_id if ruling != null else "",
			"ruling_house_name": ruling.house_name if ruling != null else "无",
			"king_name": king.display_name if king != null else "无",
			"house_count": house_names.size(),
			"house_names": house_names,
			"status": int(status),
			"status_text": _context.diplomacy_manager.get_diplomacy_status_text(
				kingdom.kingdom_id, other.kingdom_id
			),
			"color": _diplomatic_color(status),
			"tribute": _context.diplomacy_manager.get_tribute_info(
				kingdom.kingdom_id, other.kingdom_id
			),
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	return entries


func _collect_diplomacy_detail(
	player_kingdom: KingdomData, kingdom_id: String
) -> Dictionary:
	for entry: Dictionary in _diplomacy_entries:
		if str(entry.get("kingdom_id", "")) != kingdom_id:
			continue
		var detail: Dictionary = entry.duplicate(true)
		var player_ruling := _context.kingdom_manager.get_ruling_house(
			player_kingdom.kingdom_id
		)
		var player_king := _context.kingdom_manager.get_king(
			player_kingdom.kingdom_id
		)
		var player_strength: Dictionary = (
			_context.diplomacy_manager.get_kingdom_strength(
				player_kingdom.kingdom_id
			)
		)
		var target_strength: Dictionary = (
			_context.diplomacy_manager.get_kingdom_strength(kingdom_id)
		)
		detail["player_kingdom_id"] = player_kingdom.kingdom_id
		detail["player_kingdom_name"] = player_kingdom.kingdom_name
		detail["player_ruling_house_id"] = (
			player_ruling.house_id if player_ruling != null else ""
		)
		detail["player_ruling_house_name"] = (
			player_ruling.house_name if player_ruling != null else "无"
		)
		detail["player_king_name"] = (
			player_king.display_name if player_king != null else "无"
		)
		detail["player_strength"] = player_strength
		detail["target_strength"] = target_strength
		detail["player_peace_index"] = (
			_context.diplomacy_manager.get_peace_index(
				player_kingdom.kingdom_id, kingdom_id
			)
		)
		detail["target_peace_index"] = (
			_context.diplomacy_manager.get_peace_index(
				kingdom_id, player_kingdom.kingdom_id
			)
		)
		detail["player_war_index"] = (
			_context.diplomacy_manager.get_war_index(
				player_kingdom.kingdom_id, kingdom_id
			)
		)
		detail["target_war_index"] = (
			_context.diplomacy_manager.get_war_index(
				kingdom_id, player_kingdom.kingdom_id
			)
		)
		return detail
	return {}


func _diplomatic_color(status: KingdomManager.DiplomaticStatus) -> Color:
	match status:
		KingdomManager.DiplomaticStatus.WAR:
			return COLOR_WAR
		KingdomManager.DiplomaticStatus.ALLIANCE:
			return COLOR_ALLIANCE
		_:
			return COLOR_PEACE


# ---------------------------------------------------------------------------
# 界面构建
# ---------------------------------------------------------------------------


## 按当前视口重新计算窗口尺寸；窗口变化时保持居中且不超出边距。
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
	dim.name = "KingdomPanelDim"
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	MapUiKitScript.set_full_rect(dim)
	add_child(dim)

	_window_panel = PanelContainer.new()
	_window_panel.name = "KingdomPanelContainer"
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

	_build_header(column)
	_build_tabs(column)
	_build_body(column)

	visible = false


func _build_header(column: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)

	_header_badge_holder = CenterContainer.new()
	_header_badge_holder.name = "KingdomHeaderBadge"
	_header_badge_holder.custom_minimum_size = Vector2(54.0, 54.0)
	header.add_child(_header_badge_holder)

	var title_column := VBoxContainer.new()
	title_column.add_theme_constant_override("separation", 2)
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_column)

	_title_label = MapUiKitScript.make_label("王国", 24)
	_title_label.name = "KingdomNameLabel"
	title_column.add_child(_title_label)

	_header_info_label = MapUiKitScript.make_label("", 14)
	_header_info_label.name = "KingdomHeaderInfo"
	_header_info_label.add_theme_color_override("font_color", COLOR_MUTED)
	_header_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_column.add_child(_header_info_label)

	var close_button := MapUiKitScript.make_button("关闭", "KingdomPanelCloseButton")
	close_button.pressed.connect(close)
	header.add_child(close_button)


func _build_tabs(column: VBoxContainer) -> void:
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	column.add_child(tabs)
	_add_tab_button(tabs, "家族", "KingdomTabFamilyButton", TAB_FAMILY)
	_add_tab_button(tabs, "王国政策", "KingdomTabPolicyButton", TAB_POLICY)
	_add_tab_button(tabs, "外交", "KingdomTabDiplomacyButton", TAB_DIPLOMACY)


func _add_tab_button(
	tabs: HBoxContainer, text: String, node_name: String, tab: String
) -> void:
	var button := MapUiKitScript.make_button(text, node_name)
	button.toggle_mode = true
	button.custom_minimum_size = Vector2(120.0, 34.0)
	button.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(16))
	button.pressed.connect(set_tab.bind(tab))
	tabs.add_child(button)
	_tab_buttons[tab] = button


func _build_body(column: VBoxContainer) -> void:
	var body_panel := PanelContainer.new()
	body_panel.name = "KingdomBody"
	body_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body_panel)

	var body_margin := MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 12)
	body_margin.add_theme_constant_override("margin_right", 12)
	body_margin.add_theme_constant_override("margin_top", 10)
	body_margin.add_theme_constant_override("margin_bottom", 10)
	body_panel.add_child(body_margin)

	var body_column := VBoxContainer.new()
	body_margin.add_child(body_column)

	_build_family_view(body_column)
	_build_policy_view(body_column)
	_build_diplomacy_view(body_column)


func _build_family_view(parent: VBoxContainer) -> void:
	_family_view = HBoxContainer.new()
	_family_view.name = "KingdomFamilyView"
	_family_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_family_view.add_theme_constant_override("separation", 12)
	parent.add_child(_family_view)

	var left_panel := PanelContainer.new()
	left_panel.name = "KingdomHouseListPanel"
	left_panel.custom_minimum_size = Vector2(330.0, 0.0)
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_family_view.add_child(left_panel)

	var left_margin := MarginContainer.new()
	left_margin.add_theme_constant_override("margin_left", 8)
	left_margin.add_theme_constant_override("margin_right", 8)
	left_margin.add_theme_constant_override("margin_top", 8)
	left_margin.add_theme_constant_override("margin_bottom", 8)
	left_panel.add_child(left_margin)

	var left_column := VBoxContainer.new()
	left_column.add_theme_constant_override("separation", 6)
	left_margin.add_child(left_column)

	var list_title := MapUiKitScript.make_label("成员家族", 16)
	list_title.add_theme_color_override("font_color", COLOR_MUTED)
	left_column.add_child(list_title)

	var left_scroll := ScrollContainer.new()
	left_scroll.name = "KingdomHouseScroll"
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_column.add_child(left_scroll)

	_house_list = VBoxContainer.new()
	_house_list.name = "KingdomHouseList"
	_house_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_house_list.add_theme_constant_override("separation", 6)
	left_scroll.add_child(_house_list)

	var right_panel := PanelContainer.new()
	right_panel.name = "KingdomHouseDetailPanel"
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_family_view.add_child(right_panel)

	var right_scroll := ScrollContainer.new()
	right_scroll.name = "KingdomHouseDetailScroll"
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_panel.add_child(right_scroll)

	_detail_content = VBoxContainer.new()
	_detail_content.name = "KingdomHouseDetail"
	_detail_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_content.add_theme_constant_override("separation", 6)
	right_scroll.add_child(_detail_content)


func _build_policy_view(parent: VBoxContainer) -> void:
	_policy_view = HBoxContainer.new()
	_policy_view.name = "KingdomPolicyView"
	_policy_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_policy_view.add_theme_constant_override("separation", 12)
	parent.add_child(_policy_view)

	var left_panel := PanelContainer.new()
	left_panel.name = "KingdomPolicyListPanel"
	left_panel.custom_minimum_size = Vector2(360.0, 0.0)
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_policy_view.add_child(left_panel)

	var left_margin := MarginContainer.new()
	left_margin.add_theme_constant_override("margin_left", 8)
	left_margin.add_theme_constant_override("margin_right", 8)
	left_margin.add_theme_constant_override("margin_top", 8)
	left_margin.add_theme_constant_override("margin_bottom", 8)
	left_panel.add_child(left_margin)

	var left_column := VBoxContainer.new()
	left_column.add_theme_constant_override("separation", 6)
	left_margin.add_child(left_column)

	var list_title := MapUiKitScript.make_label("王国政策", 16)
	list_title.add_theme_color_override("font_color", COLOR_MUTED)
	left_column.add_child(list_title)

	var left_scroll := ScrollContainer.new()
	left_scroll.name = "KingdomPolicyScroll"
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_column.add_child(left_scroll)

	_policy_list = VBoxContainer.new()
	_policy_list.name = "KingdomPolicyList"
	_policy_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_policy_list.add_theme_constant_override("separation", 6)
	left_scroll.add_child(_policy_list)

	var right_panel := PanelContainer.new()
	right_panel.name = "KingdomPolicyDetailPanel"
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_policy_view.add_child(right_panel)

	var right_scroll := ScrollContainer.new()
	right_scroll.name = "KingdomPolicyDetailScroll"
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_panel.add_child(right_scroll)

	_policy_detail = VBoxContainer.new()
	_policy_detail.name = "KingdomPolicyDetail"
	_policy_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_policy_detail.add_theme_constant_override("separation", 6)
	right_scroll.add_child(_policy_detail)


func _build_diplomacy_view(parent: VBoxContainer) -> void:
	_diplomacy_view = HBoxContainer.new()
	_diplomacy_view.name = "KingdomDiplomacyView"
	_diplomacy_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_diplomacy_view.add_theme_constant_override("separation", 12)
	parent.add_child(_diplomacy_view)

	var left_panel := PanelContainer.new()
	left_panel.name = "KingdomDiplomacyListPanel"
	left_panel.custom_minimum_size = Vector2(380.0, 0.0)
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_diplomacy_view.add_child(left_panel)

	var left_margin := MarginContainer.new()
	left_margin.add_theme_constant_override("margin_left", 8)
	left_margin.add_theme_constant_override("margin_right", 8)
	left_margin.add_theme_constant_override("margin_top", 8)
	left_margin.add_theme_constant_override("margin_bottom", 8)
	left_panel.add_child(left_margin)

	var left_column := VBoxContainer.new()
	left_column.add_theme_constant_override("separation", 6)
	left_margin.add_child(left_column)

	var list_title := MapUiKitScript.make_label("其他王国", 16)
	list_title.add_theme_color_override("font_color", COLOR_MUTED)
	left_column.add_child(list_title)

	var left_scroll := ScrollContainer.new()
	left_scroll.name = "KingdomDiplomacyScroll"
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_column.add_child(left_scroll)

	_diplomacy_list = VBoxContainer.new()
	_diplomacy_list.name = "KingdomDiplomacyList"
	_diplomacy_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diplomacy_list.add_theme_constant_override("separation", 6)
	left_scroll.add_child(_diplomacy_list)

	var right_panel := PanelContainer.new()
	right_panel.name = "KingdomDiplomacyDetailPanel"
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_diplomacy_view.add_child(right_panel)

	var right_scroll := ScrollContainer.new()
	right_scroll.name = "KingdomDiplomacyDetailScroll"
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_panel.add_child(right_scroll)

	_diplomacy_detail_content = VBoxContainer.new()
	_diplomacy_detail_content.name = "KingdomDiplomacyDetail"
	_diplomacy_detail_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diplomacy_detail_content.add_theme_constant_override("separation", 6)
	right_scroll.add_child(_diplomacy_detail_content)


# ---------------------------------------------------------------------------
# 各板块刷新
# ---------------------------------------------------------------------------


func _rebuild_header(kingdom: KingdomData) -> void:
	_title_label.text = kingdom.kingdom_name
	var ruling := _context.kingdom_manager.get_ruling_house(kingdom.kingdom_id)
	var king := _context.kingdom_manager.get_king(kingdom.kingdom_id)
	_header_info_label.text = "统治家族：%s · 国王：%s · 成员家族：%d" % [
		ruling.house_name if ruling != null else "无",
		king.display_name if king != null else "无",
		kingdom.get_all_house_ids().size(),
	]
	_clear_children(_header_badge_holder)
	_header_badge_holder.add_child(_make_house_badge(ruling, 46.0))


func _update_tab_buttons() -> void:
	for tab: String in _tab_buttons:
		var button := _tab_buttons[tab] as Button
		if button != null:
			button.button_pressed = tab == _current_tab


func _apply_tab_visibility() -> void:
	if _family_view != null:
		_family_view.visible = _current_tab == TAB_FAMILY
	if _policy_view != null:
		_policy_view.visible = _current_tab == TAB_POLICY
	if _diplomacy_view != null:
		_diplomacy_view.visible = _current_tab == TAB_DIPLOMACY


func _rebuild_house_list() -> void:
	_clear_children(_house_list)
	if _house_entries.is_empty():
		_add_empty_label(_house_list, "KingdomHouseEmptyLabel", "该王国暂无成员家族。")
		return
	for entry: Dictionary in _house_entries:
		var house_id := str(entry.get("house_id", ""))
		var house := _context.house_manager.get_house(house_id)
		var button := MapUiKitScript.make_button(
			"", "KingdomHouseEntry_%s" % _safe_suffix(house_id)
		)
		# 旗帜作为按钮图标：点击条目任意位置都命中同一个按钮。
		_apply_button_icon(button, _house_icon_texture(house), 34.0)
		var marker: String = "▶ " if house_id == _selected_house_id else ""
		button.text = "%s%s\n%s · %s" % [
			marker,
			str(entry.get("name", "无名家族")),
			str(entry.get("leader_name", "无领袖")),
			str(entry.get("status_text", "")),
		]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0.0, 54.0)
		button.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(14))
		if house_id == _selected_house_id:
			button.add_theme_color_override("font_color", COLOR_SELECTED)
		button.pressed.connect(select_house.bind(house_id))
		_house_list.add_child(button)


func _rebuild_detail() -> void:
	_clear_children(_detail_content)
	if _detail.is_empty():
		_add_empty_label(_detail_content, "KingdomDetailEmptyLabel", "请选择一个家族。")
		return

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	_detail_content.add_child(header)
	var house := _context.house_manager.get_house(str(_detail.get("house_id", "")))
	header.add_child(_make_house_badge(house, 54.0))
	var name_column := VBoxContainer.new()
	name_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_column)
	var name_label := MapUiKitScript.make_label(
		str(_detail.get("name", "家族")), 22
	)
	name_label.name = "KingdomDetailName"
	name_column.add_child(name_label)
	var status_label := MapUiKitScript.make_label(
		"%s · %s" % [
			str(_detail.get("status_text", "")),
			str(_detail.get("leader_rank", "骑士")),
		],
		14
	)
	status_label.add_theme_color_override("font_color", COLOR_SELECTED)
	name_column.add_child(status_label)

	_add_section_header(_detail_content, "基本信息")
	_add_info_line("家族名称：%s" % str(_detail.get("name", "")))
	_add_info_line("家族领袖：%s" % str(_detail.get("leader_name", "无领袖")))
	_add_info_line("家族成员：%d 人" % int(_detail.get("member_count", 0)))
	_add_info_line("所属王国：%s" % str(_detail.get("kingdom_name", "")))
	_add_info_line("政治身份：%s" % str(_detail.get("status_text", "")))

	var fiefs: Array = _detail.get("fiefs", []) as Array
	_add_section_header(_detail_content, "家族封地（%d）" % fiefs.size())
	if fiefs.is_empty():
		_add_empty_label(
			_detail_content, "KingdomFiefEmptyLabel", "该家族暂无封地。"
		)
	else:
		for value: Variant in fiefs:
			var fief := value as Dictionary
			_add_entry_row(
				_detail_content,
				"KingdomFief_%s" % _safe_suffix(
					str(fief.get("settlement_id", ""))
				),
				"%s（%s）" % [
					str(fief.get("name", "未命名领地")),
					str(fief.get("type_text", "地点")),
				],
				"所属：%s · 状态：%s · %s" % [
					str(fief.get("owner_text", "无主")),
					str(fief.get("status_text", "正常")),
					str(fief.get("detail", "")),
				],
				_make_fief_icon(str(fief.get("settlement_id", "")))
			)

	_add_section_header(
		_detail_content,
		"家族兵力（总兵力 %d · 部队 %d 支）" % [
			int(_detail.get("total_troops", 0)),
			(_detail.get("troops", []) as Array).size(),
		]
	)
	var troops: Array = _detail.get("troops", []) as Array
	if troops.is_empty():
		_add_empty_label(
			_detail_content, "KingdomTroopEmptyLabel", "该家族暂无可用部队。"
		)
	else:
		for value: Variant in troops:
			var troop := value as Dictionary
			_add_entry_row(
				_detail_content,
				"KingdomTroop_%s" % _safe_suffix(
					str(troop.get("noble_id", ""))
				),
				"%s · %s" % [
					str(troop.get("party_name", "无名部队")),
					str(troop.get("leader_name", "无领袖")),
				],
				"兵力：%d · 状态：%s%s" % [
					int(troop.get("member_count", 0)),
					str(troop.get("status_text", "驻守")),
					" · 玩家部队" if bool(troop.get("is_player", false)) else "",
				],
				_make_troop_icon(troop)
			)

	_add_section_header(_detail_content, "综合信息")
	_add_info_line(
		"家族财富、声望、领地收入与历史统计将在后续版本接入。"
	)


func _rebuild_policy() -> void:
	_clear_children(_policy_list)
	if _policy_entries.is_empty():
		_add_empty_label(
			_policy_list, "KingdomPolicyEmptyLabel", "王国暂无可用政策。"
		)
		_rebuild_policy_detail()
		return
	for entry: Dictionary in _policy_entries:
		_policy_list.add_child(_make_policy_row(entry))
	_rebuild_policy_detail()


func _make_policy_row(entry: Dictionary) -> Control:
	var policy_id := str(entry.get("policy_id", ""))
	var enabled: bool = bool(entry.get("enabled", false))
	var selected: bool = policy_id == _selected_policy_id
	var row := PanelContainer.new()
	row.name = "KingdomPolicyRow_%s" % _safe_suffix(policy_id)
	if selected:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.95, 0.78, 0.36, 0.16)
		style.corner_radius_top_left = 3
		style.corner_radius_top_right = 3
		style.corner_radius_bottom_left = 3
		style.corner_radius_bottom_right = 3
		row.add_theme_stylebox_override("panel", style)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	row.add_child(margin)

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	margin.add_child(line)
	line.add_child(_make_policy_icon(str(entry.get("icon_path", "")), 34.0))

	var text_column := VBoxContainer.new()
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.add_theme_constant_override("separation", 2)
	line.add_child(text_column)

	var name_label := MapUiKitScript.make_label(
		"%s%s" % ["▶ " if selected else "", str(entry.get("name", ""))], 16
	)
	if selected:
		name_label.add_theme_color_override("font_color", COLOR_SELECTED)
	text_column.add_child(name_label)

	var state_label := MapUiKitScript.make_label(
		"已启用" if enabled else "未启用", 13
	)
	state_label.name = "KingdomPolicyListState_%s" % _safe_suffix(policy_id)
	state_label.add_theme_color_override(
		"font_color", COLOR_ALLIANCE if enabled else COLOR_MUTED
	)
	text_column.add_child(state_label)

	# 透明按钮铺满整行：名称、图标与空白区域都可点击。
	var overlay := Button.new()
	overlay.name = "KingdomPolicyEntry_%s" % _safe_suffix(policy_id)
	overlay.flat = true
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.pressed.connect(select_policy.bind(policy_id))
	row.add_child(overlay)
	return row


func _rebuild_policy_detail() -> void:
	_clear_children(_policy_detail)
	var entry := _find_policy_entry(_selected_policy_id)
	if entry.is_empty():
		_add_empty_label(
			_policy_detail, "KingdomPolicyDetailEmptyLabel", "请选择一项政策。"
		)
		return

	var policy_id := str(entry.get("policy_id", ""))
	var enabled: bool = bool(entry.get("enabled", false))
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	_policy_detail.add_child(header)
	header.add_child(_make_policy_icon(str(entry.get("icon_path", "")), 64.0))

	var title_column := VBoxContainer.new()
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_column.add_theme_constant_override("separation", 4)
	header.add_child(title_column)

	var name_label := MapUiKitScript.make_label(str(entry.get("name", "")), 24)
	name_label.name = "KingdomPolicyDetailName"
	title_column.add_child(name_label)

	var state_label := MapUiKitScript.make_label(
		"已启用" if enabled else "未启用", 15
	)
	state_label.name = "KingdomPolicyState_%s" % _safe_suffix(policy_id)
	state_label.add_theme_color_override(
		"font_color", COLOR_ALLIANCE if enabled else COLOR_MUTED
	)
	title_column.add_child(state_label)

	_add_section_header(_policy_detail, "政策说明")
	_add_wrapped_line(
		_policy_detail, str(entry.get("description", "")), 14, Color.WHITE
	)
	_add_section_header(_policy_detail, "政策效果")
	_add_wrapped_line(
		_policy_detail,
		str(entry.get("effect_description", "")),
		14,
		COLOR_SELECTED
	)
	_add_section_header(_policy_detail, "当前状态")
	_add_wrapped_line(
		_policy_detail,
		"该政策当前%s。" % ("已生效" if enabled else "未生效"),
		14,
		COLOR_MUTED
	)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 10)
	_policy_detail.add_child(action_row)
	var toggle := MapUiKitScript.make_button(
		"禁用" if enabled else "启用",
		"KingdomPolicyToggle_%s" % _safe_suffix(policy_id)
	)
	toggle.custom_minimum_size = Vector2(150.0, 38.0)
	toggle.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(15))
	toggle.pressed.connect(
		func() -> void: set_policy_enabled(policy_id, not enabled)
	)
	action_row.add_child(toggle)

	_add_wrapped_line(
		_policy_detail,
		"政策效果将在后续系统接入；此处只切换启用状态。",
		13,
		COLOR_MUTED
	)


func _find_policy_entry(policy_id: String) -> Dictionary:
	for entry: Dictionary in _policy_entries:
		if str(entry.get("policy_id", "")) == policy_id:
			return entry
	return {}


func _rebuild_diplomacy() -> void:
	_clear_children(_diplomacy_list)
	if _diplomacy_entries.is_empty():
		_add_empty_label(
			_diplomacy_list, "KingdomDiplomacyEmptyLabel", "大陆上没有其他王国。"
		)
		_rebuild_diplomacy_detail()
		return
	for entry: Dictionary in _diplomacy_entries:
		_diplomacy_list.add_child(_make_diplomacy_row(entry))
	_rebuild_diplomacy_detail()


func _make_diplomacy_row(entry: Dictionary) -> Control:
	var kingdom_id := str(entry.get("kingdom_id", ""))
	var selected: bool = kingdom_id == _selected_kingdom_id
	var row := PanelContainer.new()
	row.name = "KingdomDiplomacyRow_%s" % _safe_suffix(kingdom_id)
	if selected:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.95, 0.78, 0.36, 0.16)
		style.corner_radius_top_left = 3
		style.corner_radius_top_right = 3
		style.corner_radius_bottom_left = 3
		style.corner_radius_bottom_right = 3
		row.add_theme_stylebox_override("panel", style)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	row.add_child(margin)

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	margin.add_child(line)

	var house := _context.house_manager.get_house(
		str(entry.get("ruling_house_id", ""))
	)
	line.add_child(_make_house_badge(house, 34.0))

	var text_column := VBoxContainer.new()
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.add_theme_constant_override("separation", 2)
	line.add_child(text_column)

	var name_label := MapUiKitScript.make_label(
		"%s%s" % ["▶ " if selected else "", str(entry.get("name", ""))], 16
	)
	if selected:
		name_label.add_theme_color_override("font_color", COLOR_SELECTED)
	text_column.add_child(name_label)
	var ruling_label := MapUiKitScript.make_label(
		"统治家族：%s" % str(entry.get("ruling_house_name", "无")), 12
	)
	ruling_label.add_theme_color_override("font_color", COLOR_MUTED)
	text_column.add_child(ruling_label)

	var status_label := MapUiKitScript.make_label(
		str(entry.get("status_text", "和平")), 14
	)
	status_label.name = "KingdomDiplomacyStatus_%s" % _safe_suffix(kingdom_id)
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var color_value: Variant = entry.get("color", COLOR_PEACE)
	status_label.add_theme_color_override(
		"font_color", color_value if color_value is Color else COLOR_PEACE
	)
	line.add_child(status_label)

	# 整行统一点击：旗帜、名称、状态与空白区域都触发同一选中操作。
	var overlay := Button.new()
	overlay.name = "KingdomDiplomacyEntry_%s" % _safe_suffix(kingdom_id)
	overlay.flat = true
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.pressed.connect(select_kingdom.bind(kingdom_id))
	row.add_child(overlay)
	return row


func _rebuild_diplomacy_detail() -> void:
	_clear_children(_diplomacy_detail_content)
	if _diplomacy_detail.is_empty():
		_add_empty_label(
			_diplomacy_detail_content,
			"KingdomDiplomacyDetailEmptyLabel",
			"请选择一个王国。"
		)
		return

	var comparison := HBoxContainer.new()
	comparison.name = "KingdomDiplomacyComparison"
	comparison.add_theme_constant_override("separation", 10)
	_diplomacy_detail_content.add_child(comparison)

	var player_column := _make_diplomacy_kingdom_column(
		"KingdomDiplomacyPlayerKingdom",
		str(_diplomacy_detail.get("player_kingdom_name", "玩家王国")),
		str(_diplomacy_detail.get("player_ruling_house_id", "")),
		str(_diplomacy_detail.get("player_king_name", "无")),
		"玩家所属王国",
		COLOR_SELECTED
	)
	comparison.add_child(player_column)

	var vs_label := MapUiKitScript.make_label("VS", 18)
	vs_label.add_theme_color_override("font_color", COLOR_MUTED)
	vs_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	comparison.add_child(vs_label)

	var target_column := _make_diplomacy_kingdom_column(
		"KingdomDiplomacyTargetKingdom",
		str(_diplomacy_detail.get("name", "")),
		str(_diplomacy_detail.get("ruling_house_id", "")),
		str(_diplomacy_detail.get("king_name", "无")),
		"目标王国",
		COLOR_SELECTED
	)
	comparison.add_child(target_column)

	_add_section_header(_diplomacy_detail_content, "力量对比")
	var player_strength: Dictionary = (
		_diplomacy_detail.get("player_strength", {}) as Dictionary
	)
	var target_strength: Dictionary = (
		_diplomacy_detail.get("target_strength", {}) as Dictionary
	)
	_add_strength_compare_row(
		"总兵力",
		int(player_strength.get("troops", 0)),
		int(target_strength.get("troops", 0))
	)
	_add_strength_compare_row(
		"总封地",
		int(player_strength.get("settlements", 0)),
		int(target_strength.get("settlements", 0))
	)
	_add_info_line_to(
		_diplomacy_detail_content,
		"封地构成：玩家王国 村庄 %d / 城镇 %d / 城堡 %d；目标王国 村庄 %d / 城镇 %d / 城堡 %d" % [
			int(player_strength.get("villages", 0)),
			int(player_strength.get("towns", 0)),
			int(player_strength.get("castles", 0)),
			int(target_strength.get("villages", 0)),
			int(target_strength.get("towns", 0)),
			int(target_strength.get("castles", 0)),
		]
	)

	_add_section_header(_diplomacy_detail_content, "当前外交状态")
	var status_label := MapUiKitScript.make_label(
		"外交关系：%s" % str(_diplomacy_detail.get("status_text", "和平")), 16
	)
	status_label.name = "KingdomDiplomacyDetailStatus"
	var color_value: Variant = _diplomacy_detail.get("color", COLOR_PEACE)
	status_label.add_theme_color_override(
		"font_color", color_value if color_value is Color else COLOR_PEACE
	)
	_diplomacy_detail_content.add_child(status_label)

	_add_info_line_to(
		_diplomacy_detail_content,
		"和平指数：玩家王国 %d · 目标王国 %d" % [
			int(_diplomacy_detail.get("player_peace_index", 100)),
			int(_diplomacy_detail.get("target_peace_index", 100)),
		]
	)
	_add_info_line_to(
		_diplomacy_detail_content,
		"战争指数：玩家王国 %d · 目标王国 %d" % [
			int(round(float(_diplomacy_detail.get("player_war_index", 0.0)))),
			int(round(float(_diplomacy_detail.get("target_war_index", 0.0)))),
		]
	)
	var tribute: Dictionary = (
		_diplomacy_detail.get("tribute", {}) as Dictionary
	)
	if not tribute.is_empty():
		_add_section_header(_diplomacy_detail_content, "贡金协议")
		_add_info_line_to(
			_diplomacy_detail_content,
			"支付方：%s" % str(tribute.get("payer_name", "无"))
		)
		_add_info_line_to(
			_diplomacy_detail_content,
			"接收方：%s" % str(tribute.get("receiver_name", "无"))
		)
		_add_info_line_to(
			_diplomacy_detail_content,
			"每日贡金：%d 金币" % int(tribute.get("daily_amount", 0))
		)
		_add_info_line_to(
			_diplomacy_detail_content,
			"剩余协议天数：%d 日" % int(tribute.get("remaining_days", 0))
		)

	_add_section_header(_diplomacy_detail_content, "目标王国信息")
	_add_info_line_to(
		_diplomacy_detail_content,
		"统治家族：%s" % str(_diplomacy_detail.get("ruling_house_name", "无"))
	)
	_add_info_line_to(
		_diplomacy_detail_content,
		"成员家族：%d" % int(_diplomacy_detail.get("house_count", 0))
	)

	var house_names: Array = _diplomacy_detail.get("house_names", []) as Array
	_add_section_header(_diplomacy_detail_content, "成员家族（%d）" % house_names.size())
	if house_names.is_empty():
		_add_empty_label(
			_diplomacy_detail_content,
			"KingdomDiplomacyHouseEmptyLabel",
			"该王国暂无成员家族。"
		)
	else:
		for value: Variant in house_names:
			_add_info_line_to(_diplomacy_detail_content, str(value))

	_add_section_header(_diplomacy_detail_content, "外交操作（预留）")
	_add_wrapped_line(
		_diplomacy_detail_content,
		"宣战、和平谈判与结盟等操作将在后续版本开放；当前由外交模拟自动处理。",
		13,
		COLOR_MUTED
	)


func _make_diplomacy_kingdom_column(
	node_name: String,
	kingdom_name: String,
	ruling_house_id: String,
	king_name: String,
	role_text: String,
	name_color: Color
) -> Control:
	var column := VBoxContainer.new()
	column.name = node_name
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 4)
	var badge_holder := CenterContainer.new()
	badge_holder.custom_minimum_size = Vector2(0.0, 58.0)
	var house := _context.house_manager.get_house(ruling_house_id)
	badge_holder.add_child(_make_house_badge(house, 54.0))
	column.add_child(badge_holder)
	var name_label := MapUiKitScript.make_label(kingdom_name, 20)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_color_override("font_color", name_color)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(name_label)
	var role_label := MapUiKitScript.make_label(role_text, 12)
	role_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	role_label.add_theme_color_override("font_color", COLOR_MUTED)
	column.add_child(role_label)
	var king_label := MapUiKitScript.make_label("国王：%s" % king_name, 13)
	king_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	king_label.add_theme_color_override("font_color", COLOR_MUTED)
	column.add_child(king_label)
	return column


func _add_strength_compare_row(
	title: String,
	player_value: int,
	target_value: int
) -> void:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 2)
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diplomacy_detail_content.add_child(block)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	block.add_child(header)
	var title_label := MapUiKitScript.make_label(title, 14)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)
	var total_label := MapUiKitScript.make_label(
		"合计 %d" % (player_value + target_value), 12
	)
	total_label.add_theme_color_override("font_color", COLOR_MUTED)
	header.add_child(total_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	block.add_child(row)
	var left_label := MapUiKitScript.make_label("%d" % player_value, 16)
	left_label.custom_minimum_size = Vector2(110.0, 0.0)
	left_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	left_label.add_theme_color_override("font_color", COLOR_PLAYER_BAR)
	row.add_child(left_label)

	var max_value: int = maxi(player_value, target_value)
	var left_ratio: float = 0.0
	var right_ratio: float = 0.0
	if max_value > 0:
		left_ratio = float(player_value) / float(max_value)
		right_ratio = float(target_value) / float(max_value)
	var bar := StrengthCompareBar.new()
	bar.name = "KingdomStrengthBar_%s" % _safe_suffix(title)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.set_ratios(left_ratio, right_ratio)
	row.add_child(bar)

	var right_label := MapUiKitScript.make_label("%d" % target_value, 16)
	right_label.custom_minimum_size = Vector2(110.0, 0.0)
	right_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	right_label.add_theme_color_override("font_color", COLOR_TARGET_BAR)
	row.add_child(right_label)


# ---------------------------------------------------------------------------
# 小部件
# ---------------------------------------------------------------------------


## 家族旗帜贴图；按钮图标与详情徽章共用，不改变原始美术资源。
func _house_icon_texture(house: HouseData) -> Texture2D:
	if _context == null or _context.family_registry == null or house == null:
		return null
	var family: FamilyConfig = _context.family_registry.get_config(house.banner_id)
	if family == null or family.banner_texture_path.is_empty() \
			or not ResourceLoader.exists(family.banner_texture_path):
		return null
	return TextureRegion.get_square_icon_texture(
		load(family.banner_texture_path) as Texture2D, 32
	)


## 把贴图作为按钮内部图标，保留等比缩放并使整块按钮成为点击区域。
func _apply_button_icon(
	button: Button, texture: Texture2D, max_width: float
) -> void:
	if button == null:
		return
	button.icon = texture
	button.expand_icon = false
	button.add_theme_constant_override("icon_max_width", int(max_width))
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _make_house_badge(house: HouseData, badge_size: float) -> Control:
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(badge_size, badge_size)
	var family: FamilyConfig = null
	if _context != null and _context.family_registry != null and house != null:
		family = _context.family_registry.get_config(house.banner_id)
	if family != null and not family.banner_texture_path.is_empty() \
			and ResourceLoader.exists(family.banner_texture_path):
		var texture_rect := TextureRect.new()
		texture_rect.texture = TextureRegion.get_trimmed_texture(
			load(family.banner_texture_path) as Texture2D
		)
		texture_rect.custom_minimum_size = Vector2(
			badge_size * 0.86, badge_size * 0.86
		)
		texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		holder.add_child(texture_rect)
	else:
		var placeholder := PanelContainer.new()
		placeholder.name = "KingdomBadgePlaceholder"
		placeholder.custom_minimum_size = Vector2(
			badge_size * 0.86, badge_size * 0.86
		)
		var label := MapUiKitScript.make_label("徽", 14)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		placeholder.add_child(label)
		holder.add_child(placeholder)
	return holder


func _make_policy_icon(path: String, icon_size: float = 44.0) -> Control:
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(icon_size, icon_size)
	var inner_size: Vector2 = Vector2(icon_size - 4.0, icon_size - 4.0)
	if not path.is_empty() and ResourceLoader.exists(path):
		var texture_rect := TextureRect.new()
		texture_rect.texture = TextureRegion.get_square_icon_texture(
			load(path) as Texture2D, int(inner_size.x)
		)
		texture_rect.custom_minimum_size = inner_size
		texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		holder.add_child(texture_rect)
	else:
		var placeholder := PanelContainer.new()
		placeholder.custom_minimum_size = inner_size
		var label := MapUiKitScript.make_label("政", 18)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		placeholder.add_child(label)
		holder.add_child(placeholder)
	return holder


func _add_section_header(parent: VBoxContainer, text: String) -> void:
	var label := MapUiKitScript.make_label(text, 16)
	label.add_theme_color_override("font_color", COLOR_SELECTED)
	parent.add_child(label)


func _add_info_line(text: String) -> void:
	_add_info_line_to(_detail_content, text)


func _add_info_line_to(parent: VBoxContainer, text: String) -> void:
	var label := MapUiKitScript.make_label(text, 14)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)


func _add_wrapped_line(
	parent: VBoxContainer, text: String, font_size: int, color: Color
) -> void:
	var label := MapUiKitScript.make_label(text, font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)


func _add_entry_row(
	parent: VBoxContainer,
	node_name: String,
	title: String,
	detail: String,
	icon: Control = null
) -> void:
	var row := PanelContainer.new()
	row.name = node_name
	parent.add_child(row)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 5)
	row.add_child(margin)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	margin.add_child(line)
	if icon != null:
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(icon)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 1)
	line.add_child(column)
	var title_label := MapUiKitScript.make_label(title, 14)
	column.add_child(title_label)
	var detail_label := MapUiKitScript.make_label(detail, 13)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_label.add_theme_color_override("font_color", COLOR_MUTED)
	column.add_child(detail_label)


## 家族封地图标：直接读取 SettlementData 类型，复用大地图程序化建筑美术。
func _make_fief_icon(settlement_id: String) -> Control:
	if _context == null or _context.settlement_manager == null:
		return null
	var settlement := _context.settlement_manager.get_settlement(settlement_id)
	if settlement == null:
		return null
	var preview = SettlementBuildingPreviewScript.new()
	preview.name = "KingdomFiefIcon_%s" % _safe_suffix(settlement_id)
	preview.setup(settlement, Vector2(44.0, 38.0))
	return preview


## 家族兵力图标：领主/玩家使用真实领袖肖像；城堡驻军暂时使用家族旗帜。
func _make_troop_icon(troop: Dictionary) -> Control:
	if bool(troop.get("is_garrison", false)):
		var garrison_house := _context.house_manager.get_house(
			str(troop.get("house_id", ""))
		) if _context != null and _context.house_manager != null else null
		return _make_house_badge(garrison_house, 40.0)
	var unit_id: String = str(troop.get("unit_id", ""))
	if _context != null and _context.unit_manager != null and not unit_id.is_empty():
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit != null and unit.is_alive():
			var holder := CenterContainer.new()
			holder.custom_minimum_size = Vector2(42.0, 42.0)
			var portrait = EncounterPortraitScript.new()
			portrait.name = "KingdomTroopPortrait_%s" % _safe_suffix(unit_id)
			portrait.configure_preview(Vector2(40.0, 42.0))
			portrait.setup(_context.unit_manager)
			portrait.show_leader(unit)
			holder.add_child(portrait)
			return holder
	# 找不到领袖单位时回退到所属家族旗帜，不按名称生成个人标识。
	var fallback_house := _context.house_manager.get_house(
		str(troop.get("house_id", ""))
	) if _context != null and _context.house_manager != null else null
	return _make_house_badge(fallback_house, 40.0)


func _add_empty_label(parent: VBoxContainer, node_name: String, text: String) -> void:
	var label := MapUiKitScript.make_label(text, 14)
	label.name = node_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", COLOR_MUTED)
	parent.add_child(label)


func _clear_children(container: Node) -> void:
	if container == null:
		return
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _safe_suffix(value: String) -> String:
	var result: String = value
	for invalid: String in [":", "/", ".", "@", "%"]:
		result = result.replace(invalid, "_")
	return result
