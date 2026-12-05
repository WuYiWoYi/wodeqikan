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
const CultureCatalogScript = preload("res://Scripts/Config/culture_catalog.gd")

## 百科整体占视口宽高的比例；保留边距并由 MapUiKit 统一限制最小/最大尺寸。
const WINDOW_RATIO := Vector2(0.88, 0.88)
const MIN_WINDOW_SIZE := Vector2(1180.0, 720.0)
const MAX_WINDOW_SIZE := Vector2(1720.0, 980.0)
const ENTRY_LIST_WIDTH: float = 360.0
const FILTER_COLUMN_WIDTH: float = 148.0
const PEOPLE_PORTRAIT_SIZE := Vector2(56.0, 68.0)
const PEOPLE_DETAIL_PORTRAIT_SIZE := Vector2(132.0, 160.0)
## 人物列表小头像整体上移 40 px，使 56×68 画框内完整显示人物。
const PEOPLE_LIST_PORTRAIT_OFFSET_Y: float = -40.0
## 人物详情半身像整体上移 80 px（原 20 px 基础上再上移 60 px）。
const PEOPLE_DETAIL_PORTRAIT_OFFSET_Y: float = -80.0
## 城镇商人沿用城镇场景的纯色罩袍外观，避免为头像单独修改场景角色。
const MERCHANT_TABARD_COLOR: String = "#b5892f"
## 无家族普通 NPC 使用村民通用旗帜，不读取家族或地点所有权推断旗帜。
const VILLAGER_BANNER_PATH: String = \
	"res://art/正式人物美术/村民相关美术/村民通用旗帜.png"
const UI_ICON_DIR: String = \
	"res://art/我的骑砍临时美术/正式美术_其他/UI美术/"
const RANK_KNIGHT_ICON_PATH: String = UI_ICON_DIR + "UI_骑士爵位.png"
const RANK_BARON_ICON_PATH: String = UI_ICON_DIR + "UI_男爵爵位.png"
const RANK_DUKE_ICON_PATH: String = UI_ICON_DIR + "UI_公爵爵位.png"
const NO_RANK_ICON_PATH: String = UI_ICON_DIR + "UI_无爵位.png"
const NO_FAMILY_TEXT: String = "无所属家族"
const NO_RANK_TEXT: String = "无爵位"
## 人物详情右侧身份信息图标统一 24×24，保证家族/文化/爵位垂直对齐。
const DETAIL_INFO_ICON_SIZE: float = 24.0
## 人物介绍预留区高度；当前为空，后续可直接填充长文本并自动换行。
const PERSON_INTRO_MIN_HEIGHT: float = 96.0
## 家族/文化/爵位三组之间的横向间距：在原有间距上再增加约 4 个半角空格。
## 使用容器间距而非文本空格，保证不同字体、字号与分辨率下仍然整齐。
const PERSON_IDENTITY_GROUP_GAP: int = 40
## 三组信息在极窄窗口下换行时的行距，不影响正常宽度下的单行显示。
const PERSON_IDENTITY_GROUP_ROW_GAP: int = 6

const COLOR_SELECTED := Color(0.95, 0.78, 0.36)
const COLOR_MUTED := Color(1.0, 1.0, 1.0, 0.7)
## 未发现人物遮罩：保留原始人物贴图与透明区域，仅把像素颜色压为黑色。
## 使用 modulate 而不是替换贴图/覆盖矩形，避免破坏人物贴图的 alpha。
const UNDISCOVERED_MASK_MODULATE := Color(0.0, 0.0, 0.0, 1.0)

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
## 人物类型筛选状态；默认全部勾选。统治者只归统治者，不重复归入贵族。
## 城镇要人只包含城镇商人与铁匠，不包含村庄头人或 NPC 贵族。
var _people_filters: Dictionary = {
	"ruler": true,
	"noble": true,
	"headman": true,
	"notable": true,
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
	_people_filters = {
		"ruler": true, "noble": true, "headman": true, "notable": true
	}
	_panel.visible = true
	_dim.visible = true
	_refresh(true)


func close() -> void:
	if not is_open():
		return
	_panel.visible = false
	_dim.visible = false
	closed.emit()


## ESC 导航：有浏览历史时优先返回上一级；已在主视图时关闭整个面板。
func handle_escape() -> void:
	if not is_open():
		return
	if _history.is_empty():
		close()
		return
	_on_back_pressed()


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


func _on_person_pressed(person_id: String) -> void:
	if _selected_person_id == person_id:
		return
	_selected_person_id = person_id
	# 仅重建左右两栏，保留列表滚动位置。
	var scroll_value: int = _entry_scroll.scroll_vertical if _entry_scroll != null else 0
	var previous_target := _active_list
	_active_list = _entry_list
	_clear_children(_entry_list)
	_build_people_entries()
	if _entry_scroll != null:
		_entry_scroll.scroll_vertical = scroll_value
	_active_list = _detail_list
	_clear_children(_detail_list)
	_build_person_detail(person_id)
	_active_list = previous_target
	# 本次选择已经即时渲染；同步签名，避免下一帧整页重建并释放控件引用。
	_signature = _build_signature()


func _on_location_filter_toggled(pressed: bool, filter_key: String) -> void:
	_location_filters[filter_key] = pressed
	var scroll_value: int = _entry_scroll.scroll_vertical if _entry_scroll != null else 0
	var previous_target := _active_list
	_active_list = _entry_list
	_clear_children(_entry_list)
	_build_location_entries()
	if _entry_scroll != null:
		_entry_scroll.scroll_vertical = scroll_value
	_active_list = previous_target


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
	var show_filter: bool = _view in ["locations", "settlement", "people"]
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
		_view, _kingdom_id, _house_id, _settlement_id, _selected_person_id,
		str(_people_filters.get("ruler", true)),
		str(_people_filters.get("noble", true)),
		str(_people_filters.get("headman", true)),
		str(_people_filters.get("notable", true)),
	]
	# 发现状态变化会改变人物详情解锁与列表分组，必须进入签名以触发重建。
	if _context.character_discovery_manager != null:
		parts.append("discovered:" + ",".join(PackedStringArray(
			_context.character_discovery_manager.get_discovered_ids()
		)))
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
			parts.append("noble:%s;%s;%s;%s;%s;%s;%d" % [
				noble.lord_id, noble.display_name, str(noble.alive),
				str(noble.rank), noble.party_id, noble.culture_id,
				_context.relationship_manager.get_relationship(noble.lord_id),
			])
		for settlement: SettlementData in _context.house_manager.get_house_settlements(
			house.house_id
		):
			parts.append("house_settlement:%s;%s" % [
				settlement.settlement_id, settlement.owner_house_id
			])
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		parts.append("settlement:%s;%s;%d;%s;%s;%s;%d;%.1f;%s;%d" % [
			settlement.settlement_id, settlement.display_name,
			int(settlement.settlement_type), settlement.owner_house_id,
			settlement.family_id, settlement.culture_id,
			settlement.households, settlement.prosperity,
			GoldUtils.format(settlement.tax_income_per_day),
			settlement.fief_recruitment_stock,
		])
		if settlement.village_elder != null:
			var elder := settlement.village_elder
			parts.append("elder:%s;%s;%s;%s;%s;%d" % [
				elder.elder_id, elder.display_name, elder.village_id,
				elder.culture_id, str(elder.alive),
				_context.relationship_manager.get_village_elder_relationship(
					elder.elder_id
				),
			])
		for notable: SettlementNotableData in [
			settlement.town_merchant, settlement.town_blacksmith
		]:
			if notable == null:
				continue
			parts.append("notable:%s;%s;%s;%s" % [
				notable.notable_id, notable.display_name,
				notable.culture_id, str(notable.alive),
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
	var grid := GridContainer.new()
	grid.name = "EncyclopediaCategoryGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_active_list.add_child(grid)
	_add_category_button(
		grid,
		"王国（%d）" % _context.kingdom_manager.get_all_kingdoms().size(),
		"EncyclopediaCategory_Kingdoms",
		"kingdoms",
		"kingdom"
	)
	_add_category_button(
		grid,
		"家族（%d）" % _context.house_manager.get_all_houses().size(),
		"EncyclopediaCategory_Houses",
		"houses",
		"house"
	)
	_add_category_button(
		grid,
		"地点（%d）" % _context.settlement_manager.get_all_settlements().size(),
		"EncyclopediaCategory_Locations",
		"locations",
		"location"
	)
	_add_category_button(
		grid,
		"人物（%d）" % _collect_person_entries().size(),
		"EncyclopediaCategory_People",
		"people",
		"people"
	)


func _add_category_button(
	grid: GridContainer,
	text: String,
	node_name: String,
	view: String,
	icon_kind: String
) -> void:
	var button := MapUiKitScript.make_button(text, node_name)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0.0, 92.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(18))
	button.icon = _make_category_icon(icon_kind)
	button.expand_icon = false
	button.add_theme_constant_override("icon_max_width", 64)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	button.pressed.connect(_on_category_pressed.bind(view))
	grid.add_child(button)


## 一级分类临时插图：优先复用人物剪影/家族徽章，其余绘制简单几何占位图。
## 所有图标都作为 Button.icon 显示，不形成独立点击区域，也不遮挡文字。
func _make_category_icon(kind: String) -> Texture2D:
	match kind:
		"people":
			var silhouette := _load_texture("res://art/我的骑砍临时美术/人影子.png")
			if silhouette != null:
				return silhouette
		"house", "kingdom":
			var house := _first_house()
			if house != null:
				var badge := _house_icon_texture(house)
				if badge != null:
					return badge
	return _make_geometric_category_icon(kind)


func _load_texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _first_house() -> HouseData:
	if _context == null or _context.house_manager == null:
		return null
	var houses: Array[HouseData] = _context.house_manager.get_all_houses()
	houses.sort_custom(func(a: HouseData, b: HouseData) -> bool:
		return a.house_id < b.house_id
	)
	return houses[0] if not houses.is_empty() else null


func _make_geometric_category_icon(kind: String) -> Texture2D:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	var gold := Color("#d8b566")
	var dark := Color("#6d5832")
	match kind:
		"kingdom":
			# 王冠：底座 + 三个尖角。
			image.fill_rect(Rect2i(12, 42, 40, 10), gold)
			_fill_icon_triangle(image, Vector2i(12, 42), Vector2i(20, 42), Vector2i(16, 20), gold)
			_fill_icon_triangle(image, Vector2i(26, 42), Vector2i(38, 42), Vector2i(32, 14), gold)
			_fill_icon_triangle(image, Vector2i(44, 42), Vector2i(52, 42), Vector2i(48, 20), gold)
			image.fill_rect(Rect2i(12, 50, 40, 3), dark)
		"house":
			# 盾徽：上宽下尖。
			image.fill_rect(Rect2i(16, 12, 32, 22), gold)
			_fill_icon_triangle(image, Vector2i(16, 34), Vector2i(48, 34), Vector2i(32, 54), gold)
			image.fill_rect(Rect2i(30, 16, 4, 28), dark)
			image.fill_rect(Rect2i(22, 24, 20, 4), dark)
		"location":
			# 城镇：主楼 + 两侧塔楼 + 屋顶。
			image.fill_rect(Rect2i(14, 30, 36, 22), gold)
			image.fill_rect(Rect2i(10, 22, 10, 30), gold)
			image.fill_rect(Rect2i(44, 22, 10, 30), gold)
			_fill_icon_triangle(image, Vector2i(8, 22), Vector2i(22, 22), Vector2i(15, 10), gold)
			_fill_icon_triangle(image, Vector2i(42, 22), Vector2i(56, 22), Vector2i(49, 10), gold)
			_fill_icon_triangle(image, Vector2i(14, 30), Vector2i(50, 30), Vector2i(32, 16), gold)
			image.fill_rect(Rect2i(28, 40, 8, 12), dark)
		_:
			# 人物：头 + 肩部剪影。
			_fill_icon_circle(image, Vector2i(32, 22), 10, gold)
			_fill_icon_triangle(image, Vector2i(14, 56), Vector2i(50, 56), Vector2i(32, 34), gold)
			image.fill_rect(Rect2i(18, 52, 28, 4), dark)
	return ImageTexture.create_from_image(image)


func _fill_icon_triangle(
	image: Image, a: Vector2i, b: Vector2i, c: Vector2i, color: Color
) -> void:
	var min_x: int = mini(a.x, mini(b.x, c.x))
	var max_x: int = maxi(a.x, maxi(b.x, c.x))
	var min_y: int = mini(a.y, mini(b.y, c.y))
	var max_y: int = maxi(a.y, maxi(b.y, c.y))
	for y: int in range(maxi(0, min_y), mini(image.get_height(), max_y + 1)):
		for x: int in range(maxi(0, min_x), mini(image.get_width(), max_x + 1)):
			var point := Vector2(float(x) + 0.5, float(y) + 0.5)
			if _point_in_triangle(point, Vector2(a), Vector2(b), Vector2(c)):
				image.set_pixel(x, y, color)


func _point_in_triangle(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var d1: float = _edge_sign(p, a, b)
	var d2: float = _edge_sign(p, b, c)
	var d3: float = _edge_sign(p, c, a)
	var has_negative: bool = d1 < 0.0 or d2 < 0.0 or d3 < 0.0
	var has_positive: bool = d1 > 0.0 or d2 > 0.0 or d3 > 0.0
	return not (has_negative and has_positive)


func _edge_sign(p: Vector2, a: Vector2, b: Vector2) -> float:
	return (p.x - b.x) * (a.y - b.y) - (a.x - b.x) * (p.y - b.y)


func _fill_icon_circle(
	image: Image, center: Vector2i, radius: int, color: Color
) -> void:
	for y: int in range(maxi(0, center.y - radius), mini(
		image.get_height(), center.y + radius + 1
	)):
		for x: int in range(maxi(0, center.x - radius), mini(
			image.get_width(), center.x + radius + 1
		)):
			var delta := Vector2(float(x - center.x), float(y - center.y))
			if delta.length_squared() <= float(radius * radius):
				image.set_pixel(x, y, color)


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
	_subtitle.text = "人物条目：可按统治者、贵族、头人、城镇要人筛选；点击列表查看详情。"
	_build_people_filter()
	_active_list = _entry_list
	_build_people_entries()
	_active_list = _detail_list
	_build_person_detail(_resolve_selected_person())


func _build_people_filter() -> void:
	var heading := MapUiKitScript.make_label("人物类型", 16)
	_filter_column.add_child(heading)
	_add_people_filter_checkbox("统治者", "ruler", "EncyclopediaFilterRuler")
	_add_people_filter_checkbox("贵族", "noble", "EncyclopediaFilterNoble")
	_add_people_filter_checkbox("头人", "headman", "EncyclopediaFilterHeadman")
	_add_people_filter_checkbox("城镇要人", "notable", "EncyclopediaFilterNotable")
	var hint := MapUiKitScript.make_label(
		"可同时勾选多个类别，取消勾选后列表实时更新。", 12
	)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", COLOR_MUTED)
	_filter_column.add_child(hint)


func _add_people_filter_checkbox(
	label_text: String, key: String, node_name: String
) -> void:
	var checkbox := CheckBox.new()
	checkbox.name = node_name
	checkbox.text = label_text
	checkbox.button_pressed = bool(_people_filters.get(key, true))
	checkbox.focus_mode = Control.FOCUS_NONE
	checkbox.toggled.connect(
		func(pressed: bool) -> void: _on_people_filter_toggled(pressed, key)
	)
	_filter_column.add_child(checkbox)


func _on_people_filter_toggled(pressed: bool, filter_key: String) -> void:
	_people_filters[filter_key] = pressed
	var scroll_value: int = _entry_scroll.scroll_vertical if _entry_scroll != null else 0
	var previous_target := _active_list
	_active_list = _entry_list
	_clear_children(_entry_list)
	_build_people_entries()
	if _entry_scroll != null:
		_entry_scroll.scroll_vertical = scroll_value
	var selected_id: String = _resolve_selected_person()
	_active_list = _detail_list
	_clear_children(_detail_list)
	_build_person_detail(selected_id)
	_active_list = previous_target
	# 筛选已经即时更新列表；同步签名，避免下一帧整页重建导致筛选项重建。
	_signature = _build_signature()


func _build_people_entries() -> void:
	var people: Array[Dictionary] = _collect_person_entries()
	if people.is_empty():
		_add_label("没有符合筛选条件的人物。", 14)
		return
	for entry: Dictionary in people:
		_add_person_row(entry)


## 统一人物条目：贵族与村庄头人都通过稳定 ID 映射为只读字典，不复制人物数据。
## 筛选只读取真实身份字段（is_king / 头人数据），不按姓名或显示文本判断。
func _collect_person_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if _context == null:
		return entries
	if _context.noble_manager != null:
		for noble: NobleData in _context.noble_manager.get_all_nobles():
			# 玩家贵族身份本人也收录；玩家本人始终视为已发现，不参与发现判定。
			if noble == null or not noble.alive:
				continue
			var category: String = "ruler" if noble.is_king else "noble"
			if not bool(_people_filters.get(category, true)):
				continue
			entries.append({
				"id": noble.lord_id,
				"kind": "noble",
				"noble": noble,
				"category": category,
				"priority": _person_priority(noble),
				"sort_rank": int(noble.rank),
				"name": noble.display_name,
				"discovered": _is_person_discovered(noble.lord_id),
			})
	if bool(_people_filters.get("headman", true)) and _context.settlement_manager != null:
		for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
			if settlement == null \
					or settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
				continue
			var elder := settlement.village_elder
			if elder == null or not elder.alive or elder.elder_id.is_empty():
				continue
			entries.append({
				"id": elder.elder_id,
				"kind": "headman",
				"elder": elder,
				"settlement": settlement,
				"category": "headman",
				"priority": 3,
				"sort_rank": 0,
				"name": elder.display_name,
				"discovered": _is_person_discovered(elder.elder_id),
			})
	if bool(_people_filters.get("notable", true)) and _context.settlement_manager != null:
		for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
			if settlement == null \
					or settlement.settlement_type != SettlementData.SettlementType.TOWN:
				continue
			for notable: SettlementNotableData in [
				settlement.town_merchant, settlement.town_blacksmith
			]:
				if notable == null or not notable.alive \
						or notable.notable_id.is_empty():
					continue
				entries.append({
					"id": notable.notable_id,
					"kind": "notable",
					"notable": notable,
					"settlement": settlement,
					"category": "notable",
					"priority": 4,
					"sort_rank": 0,
					"name": notable.display_name,
					"discovered": _is_person_discovered(notable.notable_id),
				})
	entries.sort_custom(_person_entry_sort)
	return entries


func _person_entry_sort(a: Dictionary, b: Dictionary) -> bool:
	# 唯一新增排序规则：已发现人物始终排在未发现人物之前；组内继续保持原规则。
	var discovered_a: bool = bool(a.get("discovered", false))
	var discovered_b: bool = bool(b.get("discovered", false))
	if discovered_a != discovered_b:
		return discovered_a
	var priority_a: int = int(a.get("priority", 9))
	var priority_b: int = int(b.get("priority", 9))
	if priority_a != priority_b:
		return priority_a < priority_b
	var rank_a: int = int(a.get("sort_rank", 0))
	var rank_b: int = int(b.get("sort_rank", 0))
	if rank_a != rank_b:
		return rank_a > rank_b
	var name_a: String = str(a.get("name", ""))
	var name_b: String = str(b.get("name", ""))
	if name_a == name_b:
		return str(a.get("id", "")) < str(b.get("id", ""))
	return name_a < name_b


func _person_priority(noble: NobleData) -> int:
	if noble.is_king:
		return 0
	if noble.is_house_leader:
		return 1
	return 2


func _resolve_selected_person() -> String:
	var people: Array[Dictionary] = _collect_person_entries()
	if people.is_empty():
		_selected_person_id = ""
		return ""
	for entry: Dictionary in people:
		if str(entry.get("id", "")) == _selected_person_id:
			return _selected_person_id
	_selected_person_id = str(people[0].get("id", ""))
	return _selected_person_id


## 发现状态只读查询；玩家本人由管理器直接视为已发现。
func _is_person_discovered(person_id: String) -> bool:
	if _context == null or _context.character_discovery_manager == null:
		return false
	return _context.character_discovery_manager.is_discovered(person_id)


## 未发现人物详情：保留带黑色遮罩的真实头像，但不输出姓名、身份、
## 家族、文化、爵位或关系等任何可辨认信息。
func _build_undiscovered_person_detail(person_id: String) -> void:
	_title.text = "百科 · 人物"
	_subtitle.text = "该人物的详细信息尚未解锁。"
	var holder := VBoxContainer.new()
	holder.name = "EncyclopediaPersonUndiscovered"
	holder.alignment = BoxContainer.ALIGNMENT_CENTER
	holder.add_theme_constant_override("separation", 12)
	var portrait_center := CenterContainer.new()
	portrait_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var portrait := _make_portrait_for_person_id(
		person_id, PEOPLE_DETAIL_PORTRAIT_SIZE, PEOPLE_DETAIL_PORTRAIT_OFFSET_Y
	)
	if portrait != null:
		portrait.modulate = UNDISCOVERED_MASK_MODULATE
		portrait_center.add_child(portrait)
	holder.add_child(portrait_center)
	var notice := MapUiKitScript.make_label("未发现", 22)
	notice.name = "EncyclopediaPersonUndiscoveredText"
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_child(notice)
	_active_list.add_child(holder)


func _add_person_row(entry: Dictionary) -> void:
	var person_id: String = str(entry.get("id", ""))
	var kind: String = str(entry.get("kind", ""))
	var selected: bool = person_id == _selected_person_id
	var row := PanelContainer.new()
	row.name = "EncyclopediaPersonRow_%s" % _safe_suffix(person_id)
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

	var portrait: Control
	var name_text: String
	var subtitle_text: String
	var detail_text: String
	if not bool(entry.get("discovered", false)):
		# 未发现人物仍使用其真实贴图，只在展示层叠加黑色遮罩；
		# 文本不渲染姓名、爵位、家族或所属地点。
		portrait = _make_entry_portrait(
			entry, PEOPLE_PORTRAIT_SIZE, PEOPLE_LIST_PORTRAIT_OFFSET_Y
		)
		portrait.modulate = UNDISCOVERED_MASK_MODULATE
		name_text = "%s？？？（未发现）" % ("▶ " if selected else "")
		subtitle_text = "未发现"
		detail_text = ""
	elif kind == "headman":
		var elder: VillageElderData = entry.get("elder") as VillageElderData
		var settlement: SettlementData = entry.get("settlement") as SettlementData
		portrait = _make_villager_portrait(
			elder.elder_id, PEOPLE_PORTRAIT_SIZE, PEOPLE_LIST_PORTRAIT_OFFSET_Y
		) if elder != null else _make_person_silhouette(person_id, PEOPLE_PORTRAIT_SIZE)
		name_text = "%s%s（村庄头人）" % [
			"▶ " if selected else "",
			elder.display_name if elder != null else "村庄头人",
		]
		var elder_house := _house_for_elder(elder)
		subtitle_text = elder_house.house_name if elder_house != null else "村庄人物"
		detail_text = "所属村庄：%s" % (
			settlement.display_name if settlement != null else "未知"
		)
	elif kind == "notable":
		var notable: SettlementNotableData = entry.get("notable") as SettlementNotableData
		var town: SettlementData = entry.get("settlement") as SettlementData
		portrait = _make_notable_portrait(
			notable, PEOPLE_PORTRAIT_SIZE, PEOPLE_LIST_PORTRAIT_OFFSET_Y
		)
		name_text = "%s%s（%s）" % [
			"▶ " if selected else "",
			notable.display_name,
			notable.get_role_text(),
		]
		subtitle_text = town.display_name if town != null else "城镇要人"
		detail_text = "所属城镇：%s" % (
			town.display_name if town != null else "未知"
		)
	else:
		var noble: NobleData = entry.get("noble") as NobleData
		portrait = _make_noble_portrait(
			noble, PEOPLE_PORTRAIT_SIZE, PEOPLE_LIST_PORTRAIT_OFFSET_Y
		)
		name_text = "%s%s（%s）" % [
			"▶ " if selected else "",
			noble.display_name,
			noble.get_rank_text(),
		]
		var house := _house_for_noble(noble)
		var kingdom := _kingdom_for_noble(noble)
		subtitle_text = house.house_name if house != null else "无家族"
		detail_text = kingdom.kingdom_name if kingdom != null else "独立"
	line.add_child(portrait)

	var text_column := VBoxContainer.new()
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.add_theme_constant_override("separation", 1)
	line.add_child(text_column)

	var name_label := MapUiKitScript.make_label(name_text, 15)
	if selected:
		name_label.add_theme_color_override("font_color", COLOR_SELECTED)
	text_column.add_child(name_label)

	var subtitle_label := MapUiKitScript.make_label(subtitle_text, 13)
	subtitle_label.add_theme_color_override("font_color", COLOR_MUTED)
	text_column.add_child(subtitle_label)

	var detail_label := MapUiKitScript.make_label(detail_text, 12)
	detail_label.add_theme_color_override("font_color", COLOR_MUTED)
	text_column.add_child(detail_label)

	var overlay := Button.new()
	overlay.name = "EncyclopediaPerson_%s" % person_id
	overlay.flat = true
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.pressed.connect(_on_person_pressed.bind(person_id))
	row.add_child(overlay)
	_entry_list.add_child(row)


func _build_person_detail(person_id: String) -> void:
	if person_id.is_empty():
		_title.text = "百科 · 人物"
		_add_label("请选择左侧人物查看详细信息。", 14)
		return
	# 人物迷雾：未发现人物只显示“未发现”，不渲染任何真实身份字段。
	if not _is_person_discovered(person_id):
		_build_undiscovered_person_detail(person_id)
		return
	var elder := _elder_for_id(person_id)
	if elder != null:
		_build_elder_detail(elder)
		return
	var notable := _notable_for_id(person_id)
	if notable != null:
		_build_notable_detail(notable)
		return
	var noble: NobleData = _context.noble_manager.get_noble(person_id) \
		if not person_id.is_empty() else null
	if noble == null:
		_title.text = "百科 · 人物"
		_add_label("请选择左侧人物查看详细信息。", 14)
		return
	_title.text = "百科 · 人物：%s" % noble.display_name
	_subtitle.text = "人物详情：身份、所属家族与王国、个人关系、领地与部队。"
	var house := _house_for_noble(noble)
	var kingdom := _kingdom_for_noble(noble)

	_add_person_detail_header(
		_make_noble_portrait(
			noble, PEOPLE_DETAIL_PORTRAIT_SIZE, PEOPLE_DETAIL_PORTRAIT_OFFSET_Y
		),
		noble.display_name,
		_noble_relation_text(noble, house, kingdom),
		_house_banner_texture(house),
		house.house_name if house != null else NO_FAMILY_TEXT,
		noble.culture_id,
		noble.get_rank_text(),
		_load_detail_icon(_noble_rank_icon_path(noble)),
		"贵族"
	)

	_add_label("个人关系", 18)
	_add_person_relation_section(noble.lord_id)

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
		"人物历史、战斗能力、特征、任务与生平将在后续版本开放。",
		13
	)


func _build_elder_detail(elder: VillageElderData) -> void:
	var settlement := _settlement_for_elder(elder)
	_title.text = "百科 · 人物：%s" % elder.display_name
	_subtitle.text = "人物详情：村庄头人的身份、所属村庄与个人关系。"
	var elder_culture: String = elder.culture_id
	if elder_culture.is_empty() and settlement != null:
		elder_culture = settlement.culture_id
	_add_person_detail_header(
		_make_villager_portrait(
			elder.elder_id,
			PEOPLE_DETAIL_PORTRAIT_SIZE,
			PEOPLE_DETAIL_PORTRAIT_OFFSET_Y
		),
		elder.display_name,
		_elder_relation_text(settlement),
		_villager_banner_texture(),
		NO_FAMILY_TEXT,
		elder_culture,
		NO_RANK_TEXT,
		_load_detail_icon(NO_RANK_ICON_PATH),
		"要人"
	)

	_add_label("个人关系", 18)
	_add_person_relation_section(elder.elder_id)

	_add_label("所属关系", 18)
	_add_settlement_relation_button(settlement, "村庄", "EncyclopediaHeadmanVillage")

	_add_label("扩展信息（预留）", 18)
	_add_label("头人历史、任务与社交玩法将在后续版本开放。", 13)


func _build_notable_detail(notable: SettlementNotableData) -> void:
	var settlement := _settlement_for_notable(notable)
	_title.text = "百科 · 人物：%s" % notable.display_name
	_subtitle.text = "人物详情：城镇要人的身份、所属城镇与文化。"
	var notable_culture: String = notable.culture_id
	if notable_culture.is_empty() and settlement != null:
		notable_culture = settlement.culture_id
	_add_person_detail_header(
		_make_notable_portrait(
			notable,
			PEOPLE_DETAIL_PORTRAIT_SIZE,
			PEOPLE_DETAIL_PORTRAIT_OFFSET_Y
		),
		notable.display_name,
		_notable_relation_text(notable, settlement),
		_villager_banner_texture(),
		NO_FAMILY_TEXT,
		notable_culture,
		NO_RANK_TEXT,
		_load_detail_icon(NO_RANK_ICON_PATH),
		"要人"
	)

	_add_label("所属关系", 18)
	_add_settlement_relation_button(settlement, "城镇", "EncyclopediaNotableTown")

	_add_label("扩展信息（预留）", 18)
	_add_label("城镇要人的交易与锻造玩法将在后续版本开放。", 13)


## 人物详情头图：左头像 + 右侧五行身份信息（姓名、所属关系、家族/文化/爵位、
## 人物类型、介绍预留区）。只读取现有数据，不复制或修改人物字段。
func _add_person_detail_header(
	portrait: Control,
	display_name: String,
	relation_text: String,
	family_texture: Texture2D,
	family_text: String,
	culture_id: String,
	rank_text: String,
	rank_texture: Texture2D,
	person_type_text: String
) -> void:
	var header := HBoxContainer.new()
	header.name = "EncyclopediaPersonDetailHeader"
	header.add_theme_constant_override("separation", 16)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_active_list.add_child(header)
	header.add_child(portrait)

	var info := VBoxContainer.new()
	info.name = "EncyclopediaPersonDetailInfo"
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 8)
	header.add_child(info)

	var name_label := MapUiKitScript.make_label(display_name, 26)
	name_label.name = "EncyclopediaPersonDetailName"
	info.add_child(name_label)

	var relation_label := MapUiKitScript.make_label(relation_text, 16)
	relation_label.name = "EncyclopediaPersonRelationText"
	info.add_child(relation_label)

	_add_person_identity_row(
		info, family_texture, family_text, culture_id, rank_text, rank_texture
	)

	var type_label := MapUiKitScript.make_label(
		"人物类型：%s" % person_type_text, 15
	)
	type_label.name = "EncyclopediaPersonType"
	info.add_child(type_label)

	var intro := MapUiKitScript.make_label("", 15)
	intro.name = "EncyclopediaPersonIntro"
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(0.0, PERSON_INTRO_MIN_HEIGHT)
	info.add_child(intro)


## 第三行：家族 / 文化 / 爵位三组信息同一行排列，由容器自适应名称长度。
## 三组之间使用固定容器间距，宽度不足时自动换行，避免内容溢出或被裁切。
func _add_person_identity_row(
	parent: VBoxContainer,
	family_texture: Texture2D,
	family_text: String,
	culture_id: String,
	rank_text: String,
	rank_texture: Texture2D
) -> void:
	var row := HFlowContainer.new()
	row.name = "EncyclopediaPersonIdentityRow"
	row.add_theme_constant_override("h_separation", PERSON_IDENTITY_GROUP_GAP)
	row.add_theme_constant_override("v_separation", PERSON_IDENTITY_GROUP_ROW_GAP)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)

	var culture := CultureCatalogScript.shared()
	var culture_texture: Texture2D = culture.get_ui_texture(culture_id)
	var culture_name: String = culture.get_short_name(culture_id)
	if culture_name.is_empty():
		culture_name = "未知文化"

	row.add_child(_make_identity_chip("家族：", family_texture, family_text))
	row.add_child(_make_identity_chip("文化：", culture_texture, culture_name))
	row.add_child(_make_identity_chip("爵位：", rank_texture, rank_text))


func _make_identity_chip(
	prefix: String, texture: Texture2D, value_text: String
) -> Control:
	var chip := HBoxContainer.new()
	chip.add_theme_constant_override("separation", 4)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(MapUiKitScript.make_label(prefix, 14))
	if texture != null:
		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.texture = TextureRegion.get_square_icon_texture(
			texture, int(DETAIL_INFO_ICON_SIZE)
		)
		icon.custom_minimum_size = Vector2(
			DETAIL_INFO_ICON_SIZE, DETAIL_INFO_ICON_SIZE
		)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(icon)
	chip.add_child(MapUiKitScript.make_label(value_text, 14))
	return chip


## 第二行所属关系：国王优先，其次王国封臣，再按独立家族领袖/成员判断。
func _noble_relation_text(
	noble: NobleData, house: HouseData, kingdom: KingdomData
) -> String:
	if noble.is_king:
		return "%s的国王" % kingdom.kingdom_name \
			if kingdom != null else "无王国归属"
	if kingdom != null:
		return "%s的封臣" % kingdom.kingdom_name
	if house == null:
		return NO_FAMILY_TEXT
	var is_leader: bool = noble.is_house_leader \
		or house.leader_noble_id == noble.lord_id
	# 运行时家族名通常已含“家族”后缀，避免显示为“XX家族家族的领袖”。
	var house_label: String = house.house_name
	if not house_label.ends_with("家族"):
		house_label += "家族"
	return "%s的%s" % [house_label, "领袖" if is_leader else "成员"]


## 村庄头人第二行：优先显示当前所属村庄；村庄数据缺失时不虚构地名。
func _elder_relation_text(settlement: SettlementData) -> String:
	if settlement != null and not settlement.display_name.strip_edges().is_empty():
		return "%s的头人" % settlement.display_name
	return "村庄头人"


## 城镇要人第二行：按真实职业显示“城镇名 + 商人/铁匠”；
## 城镇数据缺失时回退到职业称谓，不虚构地点名称。
func _notable_relation_text(
	notable: SettlementNotableData, settlement: SettlementData
) -> String:
	var role_text: String = "商人"
	if notable != null and not notable.is_merchant():
		role_text = "铁匠"
	if settlement != null and not settlement.display_name.strip_edges().is_empty():
		return "%s的%s" % [settlement.display_name, role_text]
	return "城镇" + role_text


## 非贵族要人的所属关系按钮：位置与样式沿用贵族“所属家族”按钮，
## 左侧旗帜读取定居点当前 owner family，点击目标仍是定居点百科词条。
func _add_settlement_relation_button(
	settlement: SettlementData, place_label: String, node_prefix: String
) -> void:
	if settlement == null:
		_add_label("所属%s数据缺失。" % place_label, 13)
		return
	var button := MapUiKitScript.make_button(
		"%s · 所属%s" % [settlement.display_name, place_label],
		"%s_%s" % [node_prefix, settlement.settlement_id]
	)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_settlement_owner_icon(button, settlement)
	button.pressed.connect(_on_settlement_pressed.bind(settlement.settlement_id))
	_active_list.add_child(button)


## 按钮旗帜数据源：只读取定居点的当前 owner_house_id，不缓存人物初始化时的旗帜。
## owner family 无效时使用村民通用旗帜；仍无资源则不添加图标。
func _apply_settlement_owner_icon(
	button: Button, settlement: SettlementData
) -> void:
	var texture := _settlement_owner_icon_texture(settlement)
	if texture == null:
		return
	button.icon = texture
	button.expand_icon = false
	button.add_theme_constant_override("icon_max_width", 28)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _settlement_owner_icon_texture(settlement: SettlementData) -> Texture2D:
	var house: HouseData = null
	if settlement != null and not settlement.owner_house_id.is_empty() \
			and _context != null and _context.house_manager != null:
		house = _context.house_manager.get_house(settlement.owner_house_id)
	var texture := _house_icon_texture(house)
	if texture != null:
		return texture
	var banner := _villager_banner_texture()
	if banner == null:
		return null
	return TextureRegion.get_square_icon_texture(banner, 28)


## 有家族时读取家族旗帜；无家族或配置缺失时使用村民通用旗帜。
func _house_banner_texture(house: HouseData) -> Texture2D:
	if house != null and _context != null and _context.family_registry != null:
		var family := _context.family_registry.get_config(house.banner_id)
		if family != null and not family.banner_texture_path.is_empty() \
				and ResourceLoader.exists(family.banner_texture_path):
			return load(family.banner_texture_path) as Texture2D
	return _villager_banner_texture()


func _villager_banner_texture() -> Texture2D:
	return _load_detail_icon(VILLAGER_BANNER_PATH)


func _load_detail_icon(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _noble_rank_icon_path(noble: NobleData) -> String:
	if noble == null:
		return NO_RANK_ICON_PATH
	match noble.rank:
		NobleData.Rank.DUKE:
			return RANK_DUKE_ICON_PATH
		NobleData.Rank.BARON:
			return RANK_BARON_ICON_PATH
		_:
			return RANK_KNIGHT_ICON_PATH


func _add_person_relation_section(person_id: String) -> void:
	if _context.relationship_manager == null:
		_add_label("关系数据不可用。", 13)
		return
	var value: int = _context.relationship_manager.get_person_relationship(person_id)
	var tier_key: String = RelationshipManager.tier_key(value)
	var label := _add_label(
		"与玩家的关系：%s%d（%s）" % [
			"+" if value >= 0 else "",
			value,
			RelationshipManager.tier_text(value),
		],
		14
	)
	label.name = "EncyclopediaPersonRelation"
	label.add_theme_color_override("font_color", _person_relation_color(tier_key))


func _person_relation_color(tier_key: String) -> Color:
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


## 按统一人物条目构建真实头像；条目自带的数据对象是唯一来源。
## 只在真实数据缺失时才回退到通用剪影，不按姓名或贴图路径推断。
func _make_entry_portrait(
	entry: Dictionary,
	portrait_size: Vector2,
	vertical_offset_y: float = 0.0
) -> Control:
	var person_id: String = str(entry.get("id", ""))
	match str(entry.get("kind", "")):
		"headman":
			var elder := entry.get("elder") as VillageElderData
			if elder != null:
				return _make_villager_portrait(
					elder.elder_id, portrait_size, vertical_offset_y
				)
		"notable":
			var notable := entry.get("notable") as SettlementNotableData
			if notable != null:
				return _make_notable_portrait(
					notable, portrait_size, vertical_offset_y
				)
		_:
			var noble := entry.get("noble") as NobleData
			if noble != null:
				return _make_noble_portrait(
					noble, portrait_size, vertical_offset_y
				)
	return _make_person_silhouette(person_id, portrait_size)


## 详情页按人物稳定 ID 解析真实头像，与列表条目使用同一套外观来源。
func _make_portrait_for_person_id(
	person_id: String,
	portrait_size: Vector2,
	vertical_offset_y: float = 0.0
) -> Control:
	if person_id.is_empty():
		return null
	var elder := _elder_for_id(person_id)
	if elder != null:
		return _make_villager_portrait(
			elder.elder_id, portrait_size, vertical_offset_y
		)
	var notable := _notable_for_id(person_id)
	if notable != null:
		return _make_notable_portrait(
			notable, portrait_size, vertical_offset_y
		)
	var noble: NobleData = null
	if _context != null and _context.noble_manager != null:
		noble = _context.noble_manager.get_noble(person_id)
	if noble != null:
		return _make_noble_portrait(
			noble, portrait_size, vertical_offset_y
		)
	return _make_person_silhouette(person_id, portrait_size)


func _make_person_silhouette(person_id: String, portrait_size: Vector2) -> Control:
	var portrait = EncounterPortraitScript.new()
	portrait.name = "EncyclopediaPortrait_%s" % _safe_suffix(person_id)
	portrait.configure_preview(portrait_size)
	portrait.clear()
	return portrait


## 真实村民外观：与村庄/城镇场景使用同一外观键（人物稳定 ID），
## 保证百科头像和场景内角色一致；仅展示，不写入存档。
func _make_villager_portrait(
	person_id: String,
	portrait_size: Vector2,
	vertical_offset_y: float = 0.0
) -> Control:
	var appearance := UnitAppearance.build_villager_appearance_for_key(
		_context.appearance_config if _context != null else null,
		person_id
	)
	return _make_appearance_portrait(
		person_id, portrait_size, appearance, vertical_offset_y
	)


## 城镇要人：商人保持场景中的纯色罩袍，铁匠使用其稳定 ID 的村民外观。
func _make_notable_portrait(
	notable: SettlementNotableData,
	portrait_size: Vector2,
	vertical_offset_y: float = 0.0
) -> Control:
	var person_id: String = notable.notable_id if notable != null else ""
	if notable == null or not notable.is_merchant():
		return _make_villager_portrait(
			person_id, portrait_size, vertical_offset_y
		)
	return _make_appearance_portrait(
		person_id,
		portrait_size,
		_flat_town_appearance(MERCHANT_TABARD_COLOR),
		vertical_offset_y
	)


func _make_appearance_portrait(
	person_id: String,
	portrait_size: Vector2,
	appearance: Dictionary,
	vertical_offset_y: float = 0.0
) -> Control:
	var portrait = EncounterPortraitScript.new()
	portrait.name = "EncyclopediaPortrait_%s" % _safe_suffix(person_id)
	portrait.configure_preview(
		portrait_size, 0.0, true, vertical_offset_y
	)
	portrait.setup(_context.unit_manager if _context != null else null)
	portrait.set_hide_weapon(true)
	portrait.set_hide_mount(true)
	var unit := UnitData.new()
	unit.unit_id = person_id
	unit.display_name = ""
	unit.faction_id = "FACTION_LOCAL"
	unit.appearance = appearance
	portrait.show_leader(unit)
	return portrait


func _flat_town_appearance(color_text: String) -> Dictionary:
	return {
		"version": 1,
		"family_id": "",
		"tabard_variant": "",
		"tabard_texture_path": "",
		"tabard_color": color_text,
		"helmet_texture_path": "",
		"plume_texture_path": "",
		"spear_texture_path": "",
	}


func _notable_for_id(notable_id: String) -> SettlementNotableData:
	if notable_id.is_empty() or _context == null \
			or _context.settlement_manager == null:
		return null
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		for notable: SettlementNotableData in [
			settlement.town_merchant, settlement.town_blacksmith
		]:
			if notable != null and notable.notable_id == notable_id:
				return notable
	return null


func _settlement_for_notable(notable: SettlementNotableData) -> SettlementData:
	if notable == null or _context == null or _context.settlement_manager == null:
		return null
	return _context.settlement_manager.get_settlement(notable.settlement_id)


func _elder_for_id(elder_id: String) -> VillageElderData:
	if _context == null or _context.settlement_manager == null:
		return null
	return _context.settlement_manager.get_village_elder(elder_id)


func _settlement_for_elder(elder: VillageElderData) -> SettlementData:
	if _context == null or _context.settlement_manager == null or elder == null:
		return null
	return _context.settlement_manager.get_settlement(elder.village_id)


func _house_for_elder(elder: VillageElderData) -> HouseData:
	if elder == null or elder.house_id.is_empty() or _context == null \
			or _context.house_manager == null:
		return null
	return _context.house_manager.get_house(elder.house_id)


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
	_add_culture_row("文化：", settlement.culture_id)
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
	# 人口/繁荣度统一使用图标 + 数值，与大地图地点面板共用同一资源与数据源。
	_add_icon_value_row(
		MapUiKitScript.ICON_POPULATION_PATH,
		"%d 户" % settlement.households,
		14,
		"EncyclopediaPopulationRow"
	)
	_add_icon_value_row(
		MapUiKitScript.ICON_PROSPERITY_PATH,
		"%.1f" % settlement.prosperity,
		14,
		"EncyclopediaProsperityRow"
	)
	_add_label("预计每日税收：%s" % GoldUtils.format(
		settlement.tax_income_per_day
	), 14)
	# 只有村庄拥有采邑储备；城镇/城堡不再显示无意义的“不适用”占位。
	if settlement.settlement_type == SettlementData.SettlementType.VILLAGE:
		_add_label("采邑储备：%d / %d 组" % [
			settlement.fief_recruitment_stock,
			settlement.fief_recruitment_capacity,
		], 14)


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


## 百科中的图标 + 数值行；不做单独的悬浮/ALT 说明（仅大地图地点面板提供）。
func _add_icon_value_row(
	icon_path: String, text: String, font_size: int, row_name: String = ""
) -> void:
	var row := MapUiKitScript.make_icon_value_row(
		icon_path, text, 20.0, font_size
	)
	if not row_name.is_empty():
		row.name = row_name
	_active_list.add_child(row)


## 文化图文行：文化 ID/短名缺失时整行隐藏，不显示空白占位。
## 只读取静态文化配置，不参与政治或玩法结算。
func _add_culture_row(prefix: String, culture_id: String) -> Control:
	if culture_id.strip_edges().is_empty():
		return null
	var catalog = CultureCatalogScript.shared()
	var short_name: String = catalog.get_short_name(culture_id)
	if short_name.is_empty():
		return null
	var row := HBoxContainer.new()
	row.name = "EncyclopediaCultureRow"
	row.add_theme_constant_override("separation", 4)
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(MapUiKitScript.make_label(prefix, 14))
	var texture: Texture2D = catalog.get_ui_texture(culture_id)
	if texture != null:
		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.texture = texture
		icon.custom_minimum_size = Vector2(22.0, 22.0)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
	row.add_child(MapUiKitScript.make_label(short_name, 14))
	_active_list.add_child(row)
	return row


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


func _make_noble_portrait(
	noble: NobleData,
	portrait_size: Vector2,
	vertical_offset_y: float = 0.0
) -> Control:
	var portrait = EncounterPortraitScript.new()
	portrait.name = "EncyclopediaPortrait_%s" % _safe_suffix(
		noble.lord_id if noble != null else "unknown"
	)
	# 百科人物统一半身像；贵族隐藏武器与马匹，只影响展示，不修改装备/骑乘数据。
	portrait.configure_preview(portrait_size, 0.0, true, vertical_offset_y)
	portrait.setup(_context.unit_manager if _context != null else null)
	portrait.set_hide_weapon(true)
	portrait.set_hide_mount(true)
	portrait.show_leader(_noble_unit(noble))
	return portrait


## 优先读取贵族所属部队的领袖单位；缺失时按 UnitData.noble_id 回退查找。
## 玩家本人不写入 noble_id，必须直接读取玩家部队当前实际使用的角色单位，
## 否则百科会把玩家头像回退成通用剪影。
func _noble_unit(noble: NobleData) -> UnitData:
	if noble == null or _context == null or _context.unit_manager == null:
		return null
	if noble.is_player_lord:
		var player_party := _context.get_player_party()
		if player_party != null and not player_party.leader_unit_id.is_empty():
			var player_leader := _context.unit_manager.get_unit(
				player_party.leader_unit_id
			)
			if player_leader != null:
				return player_leader
		if not _context.player_unit_id.is_empty():
			return _context.unit_manager.get_unit(_context.player_unit_id)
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
