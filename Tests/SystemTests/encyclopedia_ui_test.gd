extends Node
## 阶段 8 系统测试：百科一级分类、二级详情、敌对势力、动态数据、徽章占位与相机保持。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/encyclopedia_ui_test.tscn

const HOUSE_MOXIXI: String = "HOUSE_MOXIXI"
const HOUSE_BURKNANIA: String = "HOUSE_BURKNANIA"
const HOUSE_PLAYER: String = "HOUSE_PLAYER"
const KINGDOM_BURKNANIA: String = "KINGDOM_BURKNANIA"

var _failed: bool = false
var _context: WorldContext = null
var _map: Node2D = null
var _panel: PanelContainer = null
var _dim: ColorRect = null
var _title: Label = null
var _back_button: Button = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[encyclopedia] 测试失败")
		get_tree().quit(1)
	else:
		print("[encyclopedia] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)

	_context = WorldContext.new()
	_context.name = "EncyclopediaTestContext"
	add_child(_context)
	var catalog := IdentityCatalog.load_default()
	var commoner := catalog.get_identity("IDENTITY_DORAMAN_MERCENARY") \
		if catalog != null else null
	_check(commoner != null, "加载平民身份配置")
	_check(WorldInitializer.create_new_world(_context, commoner), "初始化世界")
	if not _context.is_valid_world():
		return
	# 测试夹具：平民开局不自动创建家族；手工注册一个独立玩家家族，
	# 用于验证百科的“独立家族”展示分支。
	_check(
		_context.house_manager.register_house(
			HOUSE_PLAYER,
			WorldInitializer.PLAYER_HOUSE_NAME,
			WorldInitializer.FAMILY_PLAYER_ID,
			true
		) != null,
		"注册独立玩家家族"
	)
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id
	# 平民身份本身没有贵族记录；补建玩家贵族身份，用于验证
	# “玩家始终已发现且详情显示当前角色贴图”的百科分支。
	if _context.noble_manager.get_player_noble() == null:
		var player_party_for_noble := _context.get_player_party()
		var player_noble_fixture := _context.noble_manager.create_noble(
			"玩家",
			WorldInitializer.PLAYER_FACTION_ID,
			player_party_for_noble.party_id if player_party_for_noble != null else "",
			HOUSE_PLAYER,
			NobleData.Rank.KNIGHT,
			true
		)
		if player_noble_fixture != null:
			_context.player_lord_id = player_noble_fixture.lord_id
			if player_party_for_noble != null:
				player_party_for_noble.leader_noble_id = player_noble_fixture.lord_id

	var packed := load("res://Scenes/WorldMap/world_map.tscn") as PackedScene
	_map = packed.instantiate() as Node2D
	add_child(_map)
	await get_tree().process_frame
	await get_tree().process_frame

	var encyclopedia_button := _map.find_child(
		"EncyclopediaButton", true, false
	) as Button
	_check(encyclopedia_button != null, "大地图顶栏存在百科入口")
	if encyclopedia_button == null:
		return

	_panel = _map.find_child("EncyclopediaPanel", true, false) as PanelContainer
	_dim = _map.find_child("EncyclopediaDim", true, false) as ColorRect
	_title = _map.find_child("EncyclopediaTitle", true, false) as Label
	_back_button = _map.find_child("EncyclopediaBackButton", true, false) as Button
	_check(_panel != null and _dim != null, "百科面板与遮罩已生成")
	if _panel == null or _dim == null:
		return

	var camera := _map.get_node("Camera2D") as Camera2D
	var camera_before := camera.position
	var scale_before := TimeManager.get_effective_world_scale()

	encyclopedia_button.pressed.emit()
	await get_tree().process_frame
	_check(_panel.visible and _dim.visible, "点击百科后打开面板")
	_check(
		is_zero_approx(TimeManager.get_effective_world_scale()),
		"百科打开时世界暂停"
	)

	# 一级：只显示王国、家族、地点三个分类，不显示任何具体王国详情。
	_check(_title.text == "百科", "一级标题为百科")
	_check(not _back_button.visible, "一级无返回按钮")
	var kingdoms_category := _find_button("EncyclopediaCategory_Kingdoms")
	var houses_category := _find_button("EncyclopediaCategory_Houses")
	var locations_category := _find_button("EncyclopediaCategory_Locations")
	_check(kingdoms_category != null, "一级显示王国分类")
	_check(houses_category != null, "一级显示家族分类")
	_check(locations_category != null, "一级显示地点分类")
	_check(
		kingdoms_category.text.contains("王国")
			and houses_category.text.contains("家族")
			and locations_category.text.contains("地点"),
		"一级分类文本来自数据"
	)
	var category_grid := _map.find_child(
		"EncyclopediaCategoryGrid", true, false
	) as GridContainer
	_check(category_grid != null and category_grid.columns == 2, "一级分类使用双列网格")
	var category_buttons: Array[Button] = [
		kingdoms_category, houses_category, locations_category,
		_find_button("EncyclopediaCategory_People"),
	]
	var icons_ok: bool = true
	var heights_ok: bool = true
	for button: Button in category_buttons:
		if button == null or button.icon == null:
			icons_ok = false
			continue
		if button.custom_minimum_size.y < 84.0:
			heights_ok = false
	_check(icons_ok, "一级分类包含不遮挡文字的按钮内部插图")
	_check(heights_ok, "一级分类按钮高度满足插图与文字排版")
	_check(not _list_has_text("统治家族"), "一级不混入王国详情")

	# 一级分类 → 条目列表。
	await _click("EncyclopediaCategory_Kingdoms")
	_check(_title.text.contains("王国"), "点击王国分类进入条目列表")
	_check(_back_button.visible, "条目列表显示返回按钮")
	var kingdom_button := _find_button("EncyclopediaKingdom_%s" % KINGDOM_BURKNANIA)
	_check(kingdom_button != null, "王国列表包含伯克纳王国")
	if kingdom_button != null:
		_check(kingdom_button.text.contains("伯克纳王国"), "王国名称来自数据")
		_check(kingdom_button.text.contains("伯克纳家族"), "统治家族来自数据")
		_check(
			kingdom_button.text.contains(WorldInitializer.BURKNANIA_KING_NAME),
			"国王来自数据"
		)
		_check(kingdom_button.text.contains("附庸家族：4"), "附庸数量来自数据")
		_check(kingdom_button.text.contains("封地：19"), "封地数量来自数据")
		_check(kingdom_button.text.contains("和平"), "初始和平状态来自数据")

	# 二级：王国详情。
	await _click("EncyclopediaKingdom_%s" % KINGDOM_BURKNANIA)
	_check(_title.text.contains("伯克纳王国"), "二级为王国详情")
	_check(_subtitle_text().contains("二级：王国详情"), "王国详情标注二级")

	# 新世界六方势力初始互不宣战：敌对区块显示空状态，不生成跳转按钮。
	_check(_list_has_text("敌对王国（0）"), "无战争时敌对王国为空")
	_check(_list_has_text("没有敌对王国。"), "无战争时显示空状态")
	_check(_list_has_text("敌对独立家族（0）"), "无敌对独立家族时显示空状态")
	_check(
		_find_button("EncyclopediaEnemyKingdom_KINGDOM_OLIN") == null,
		"无战争时不生成敌对王国按钮"
	)
	_back_button.pressed.emit()
	await get_tree().process_frame
	_check(_title.text.contains("王国") and _back_button.visible, "从王国详情返回王国列表")
	_back_button.pressed.emit()
	await get_tree().process_frame
	_check(_title.text == "百科" and not _back_button.visible, "从王国列表返回一级分类")

	# 家族分类 → 家族详情。
	await _click("EncyclopediaCategory_Houses")
	_check(_title.text.contains("家族"), "点击家族分类进入家族列表")
	_check(_find_button("EncyclopediaHouse_%s" % HOUSE_MOXIXI) != null, "家族列表包含墨西西家族")
	_check(
		_find_button("EncyclopediaHouse_%s" % HOUSE_PLAYER) != null,
		"家族列表包含独立玩家家族"
	)

	await _click("EncyclopediaHouse_%s" % HOUSE_MOXIXI)
	_check(_title.text.contains("墨西西家族"), "二级为家族详情")
	_check(_subtitle_text().contains("所属王国：洛里亚克王国"), "家族详情显示所属王国")
	_check(_list_has_text("墨西西里曼"), "家族详情列出贵族")
	_check(_list_has_text("墨西西"), "家族详情列出封地")
	_check(_list_has_text("敌对王国（0）"), "初始无敌对王国")
	_check(_list_has_text("没有敌对王国。"), "家族无敌对王国时显示空状态")
	_back_button.pressed.emit()
	await get_tree().process_frame

	# 独立玩家家族没有敌对王国，显示空状态。
	await _click("EncyclopediaHouse_%s" % HOUSE_PLAYER)
	_check(_subtitle_text().contains("独立家族"), "玩家家族显示为独立家族")
	_check(_list_has_text("敌对王国（0）"), "玩家家族无敌对王国")
	_check(_list_has_text("没有敌对王国。"), "无敌对王国显示空状态")
	_back_button.pressed.emit()
	await get_tree().process_frame
	_back_button.pressed.emit()
	await get_tree().process_frame
	_check(_title.text == "百科", "从家族列表返回一级分类")

	# 地点分类 → 地点详情。
	await _click("EncyclopediaCategory_Locations")
	_check(_title.text.contains("地点"), "点击地点分类进入地点列表")
	var town_id := _find_settlement_id("伯克纳尼亚")
	_check(not town_id.is_empty(), "找到伯克纳尼亚城镇")
	if not town_id.is_empty():
		var town_button := _find_button("EncyclopediaSettlement_%s" % town_id)
		_check(town_button != null, "地点列表包含伯克纳尼亚城镇")
		await _click("EncyclopediaSettlement_%s" % town_id)
		_check(_title.text.contains("伯克纳尼亚"), "二级为地点详情")
		_check(_list_has_text("类型：城镇"), "地点详情显示类型")
		_check(_list_has_text("所有者："), "地点详情显示所有者")
		_check(_list_has_text("户"), "地点详情以户数显示人口")
		var population_row := _map.find_child(
			"EncyclopediaPopulationRow", true, false
		) as Control
		var prosperity_row := _map.find_child(
			"EncyclopediaProsperityRow", true, false
		) as Control
		_check(population_row != null, "地点详情使用人口图文行")
		_check(prosperity_row != null, "地点详情使用繁荣度图文行")
		if population_row != null:
			var icon := population_row.find_child("Icon", true, false) \
				as TextureRect
			_check(icon != null and icon.texture != null,
				"人口行使用统一人口图标")
		if prosperity_row != null:
			var icon := prosperity_row.find_child("Icon", true, false) \
				as TextureRect
			_check(icon != null and icon.texture != null,
				"繁荣度行使用统一繁荣度图标")
		_back_button.pressed.emit()
		await get_tree().process_frame
		_back_button.pressed.emit()
		await get_tree().process_frame

	# 地点筛选与建筑美术：三栏布局、三个类型勾选框、按钮包含缩略图。
	await _click("EncyclopediaCategory_Locations")
	_check(_title.text.contains("地点"), "筛选测试回到地点列表")
	var town_filter := _map.find_child("EncyclopediaFilterTown", true, false) as CheckBox
	var castle_filter := _map.find_child(
		"EncyclopediaFilterCastle", true, false
	) as CheckBox
	var village_filter := _map.find_child(
		"EncyclopediaFilterVillage", true, false
	) as CheckBox
	_check(
		town_filter != null and castle_filter != null and village_filter != null,
		"地点列表存在城镇/城堡/村庄筛选项"
	)
	_check(
		town_filter.button_pressed and castle_filter.button_pressed
			and village_filter.button_pressed,
		"地点类型默认全部勾选"
	)
	var filter_column := _map.find_child(
		"EncyclopediaFilterColumn", true, false
	) as VBoxContainer
	var entry_scroll := _map.find_child(
		"EncyclopediaEntryScroll", true, false
	) as ScrollContainer
	var detail_scroll := _map.find_child(
		"EncyclopediaDetailScroll", true, false
	) as ScrollContainer
	_check(
		filter_column != null and filter_column.visible,
		"地点筛选栏位于左侧"
	)
	_check(
		entry_scroll != null and detail_scroll != null and detail_scroll.visible,
		"地点列表与右侧详情同时存在"
	)
	var settlement_row := _map.find_child(
		"EncyclopediaSettlementRow_%s" % town_id, true, false
	) as PanelContainer
	_check(
		settlement_row != null
			and settlement_row.find_child(
				"SettlementBuildingPreview", true, false
			) != null,
		"地点条目包含建筑美术"
	)
	if town_filter != null:
		town_filter.set_pressed_no_signal(false)
		town_filter.toggled.emit(false)
		await get_tree().process_frame
	_check(
		_find_button("EncyclopediaSettlement_%s" % town_id) == null,
		"取消城镇筛选后城镇从列表移除"
	)
	if castle_filter != null and village_filter != null:
		castle_filter.set_pressed_no_signal(false)
		castle_filter.toggled.emit(false)
		village_filter.set_pressed_no_signal(false)
		village_filter.toggled.emit(false)
		await get_tree().process_frame
	_check(_list_has_text("没有符合筛选条件的地点。"), "全部取消后显示空状态")
	if town_filter != null and castle_filter != null and village_filter != null:
		town_filter.set_pressed_no_signal(true)
		town_filter.toggled.emit(true)
		castle_filter.set_pressed_no_signal(true)
		castle_filter.toggled.emit(true)
		village_filter.set_pressed_no_signal(true)
		village_filter.toggled.emit(true)
		await get_tree().process_frame
	_check(
		_find_button("EncyclopediaSettlement_%s" % town_id) != null,
		"恢复筛选后地点重新出现"
	)

	# 王国与家族按钮的徽章属于按钮内部图标，整块按钮可点击。
	_back_button.pressed.emit()
	await get_tree().process_frame
	await _click("EncyclopediaCategory_Kingdoms")
	var kingdom_list_button := _find_button("EncyclopediaKingdom_%s" % KINGDOM_BURKNANIA)
	_check(
		kingdom_list_button != null and kingdom_list_button.icon != null,
		"王国按钮包含内部徽章图标"
	)
	_back_button.pressed.emit()
	await get_tree().process_frame
	await _click("EncyclopediaCategory_Houses")
	var house_button := _find_button("EncyclopediaHouse_%s" % HOUSE_MOXIXI)
	_check(
		house_button != null and house_button.icon != null,
		"家族按钮包含内部徽章图标"
	)
	_back_button.pressed.emit()
	await get_tree().process_frame
	_check(_title.text == "百科", "徽章检查后返回一级分类")

	# 人物板块：列表 + 详情，数据来自现有贵族/家族/王国/部队。
	await _click("EncyclopediaCategory_People")
	_check(_title.text.contains("人物"), "人物板块标题正确")
	var moxixi_leader := _context.house_manager.get_house_leader(HOUSE_MOXIXI)
	_check(moxixi_leader != null, "找到墨西西家族领袖")
	if moxixi_leader != null:
		var person_button := _find_button(
			"EncyclopediaPerson_%s" % moxixi_leader.lord_id
		)
		_check(person_button != null, "人物列表包含墨西西领袖")
		var person_row := _map.find_child(
			"EncyclopediaPersonRow_%s" % moxixi_leader.lord_id, true, false
		) as PanelContainer
		var person_portrait = person_row.find_child(
			"EncyclopediaPortrait_%s" % moxixi_leader.lord_id, true, false
		) if person_row != null else null
		_check(person_portrait != null, "人物条目保留头像占位")
		_check(
			person_portrait != null and person_portrait.has_leader_visual(),
			"未发现人物列表仍使用真实人物贴图"
		)
		_check(
			person_portrait != null
				and person_portrait.modulate.is_equal_approx(Color.BLACK),
			"未发现人物列表用黑色遮罩覆盖真实贴图"
		)
		_check(_node_has_text(person_row, "未发现"), "未发现人物列表显示占位文本")
		_check(
			not _node_has_text(person_row, moxixi_leader.display_name),
			"未发现人物列表不泄露姓名"
		)
		if person_button != null:
			# 人物迷雾：未发现时只显示“未发现”，不泄露姓名与身份。
			person_button.pressed.emit()
			await get_tree().process_frame
			_check(_detail_has_text("未发现"), "未发现人物详情显示未发现")
			var undiscovered_portrait := _detail_leader_portrait()
			_check(
				undiscovered_portrait != null,
				"未发现人物详情仍使用真实人物贴图"
			)
			_check(
				undiscovered_portrait != null
					and undiscovered_portrait.modulate.is_equal_approx(Color.BLACK),
				"未发现人物详情用黑色遮罩覆盖真实贴图"
			)
			_check(
				not _detail_has_text(moxixi_leader.display_name),
				"未发现人物详情不泄露姓名"
			)
			_check(
				not _detail_has_text("人物类型："),
				"未发现人物详情不泄露身份"
			)
			# 模拟首次对话：统一发现入口更新状态、写日志并广播 TIPS。
			var log_count_before: int = \
				_context.world_log_manager.get_entry_count()
			var banner = _map.call("get_important_event_banner")
			_check(
				_context.character_discovery_manager.discover_character(
					moxixi_leader.lord_id
				),
				"首次对话成功发现人物"
			)
			_check(
				_context.world_log_manager.get_entry_count()
					== log_count_before + 1,
				"首次发现写入一条人物日志"
			)
			_check(
				banner != null
					and banner.get_display_text() == "发现新人物！",
				"首次发现显示屏幕上方 TIPS"
			)
			_check(
				not _context.character_discovery_manager.discover_character(
					moxixi_leader.lord_id
				),
				"同一人物重复发现被幂等拦截"
			)
			_check(
				_context.world_log_manager.get_entry_count()
					== log_count_before + 1,
				"重复发现不重复写日志"
			)
			_map.call("_refresh_encyclopedia_if_needed")
			await get_tree().process_frame
			await get_tree().process_frame
			_check(
				_title.text.contains(moxixi_leader.display_name),
				"发现后右侧详情恢复真实姓名"
			)
			var discovered_row := _map.find_child(
				"EncyclopediaPersonRow_%s" % moxixi_leader.lord_id, true, false
			) as PanelContainer
			var discovered_portrait = discovered_row.find_child(
				"EncyclopediaPortrait_%s" % moxixi_leader.lord_id, true, false
			) if discovered_row != null else null
			_check(
				discovered_portrait != null
					and discovered_portrait.has_leader_visual(),
				"发现后列表恢复真实人物贴图"
			)
			_check(
				_node_has_text(discovered_row, moxixi_leader.display_name),
				"发现后列表恢复真实姓名"
			)
			_check(_list_has_text("墨西西家族"), "人物详情显示所属家族")
			_check(
				_list_has_text("洛里亚克王国的封臣"),
				"非国王贵族第二行显示所属王国封臣"
			)
			_check(_list_has_text("人物类型：贵族"), "贵族第四行显示人物类型")
			var identity_row := _map.find_child(
				"EncyclopediaPersonIdentityRow", true, false
			) as Container
			_check(
				identity_row != null and identity_row.get_child_count() == 3,
				"家族/文化/爵位在同一行显示"
			)
			_check(
				identity_row != null
					and identity_row.get_theme_constant("h_separation") >= 38,
				"家族/文化/爵位三组间距已增大"
			)
			_check(
				_map.find_child(
					"EncyclopediaPersonIntro", true, false
				) != null,
				"人物介绍区域已预留"
			)
			_check(
				not _list_has_text("名称：%s" % moxixi_leader.display_name),
				"旧基本信息不再重复姓名"
			)
			_check(
				not _list_has_text("所属王国："),
				"旧基本信息不再重复王国归属"
			)
			_check(_list_has_text("相关领地"), "人物详情显示相关领地区块")
			_check(_list_has_text("部队名称："), "人物详情显示所属部队")
			_check(
				_list_has_text("所有权属于家族"),
				"人物详情明确领地归家族所有"
			)
	# 玩家本人始终视为已发现：详情使用玩家部队当前角色贴图，且不叠加黑色遮罩。
	var player_noble: NobleData = _context.noble_manager.get_player_noble()
	_check(player_noble != null, "存在玩家贵族身份")
	if player_noble != null:
		var player_row := _map.find_child(
			"EncyclopediaPersonRow_%s" % player_noble.lord_id, true, false
		) as PanelContainer
		var player_row_portrait = player_row.find_child(
			"EncyclopediaPortrait_%s" % player_noble.lord_id, true, false
		) if player_row != null else null
		_check(
			player_row_portrait != null
				and player_row_portrait.has_leader_visual()
				and player_row_portrait.modulate.is_equal_approx(Color.WHITE),
			"玩家在人物列表始终显示真实贴图且无遮罩"
		)
		await _click("EncyclopediaPerson_%s" % player_noble.lord_id)
		_check(
			_list_has_text(player_noble.display_name),
			"玩家人物详情显示真实姓名"
		)
		var player_detail_portrait = _detail_leader_portrait()
		_check(
			player_detail_portrait != null,
			"玩家人物详情显示玩家当前角色贴图"
		)
		_check(
			player_detail_portrait != null
				and player_detail_portrait.modulate.is_equal_approx(Color.WHITE),
			"玩家人物详情不叠加黑色遮罩"
		)
	await _test_people_filters_and_relations()
	_test_relation_text_rules()
	_back_button.pressed.emit()
	await get_tree().process_frame
	_check(_title.text == "百科", "从人物板块返回一级分类")

	# 动态更新：贵族死亡后家族详情刷新。
	await _click("EncyclopediaCategory_Houses")
	await _click("EncyclopediaHouse_%s" % HOUSE_BURKNANIA)
	_check(_title.text.contains("伯克纳家族"), "进入统治家族详情")
	var lord := _context.house_manager.get_house_leader(HOUSE_BURKNANIA)
	_check(lord != null, "找到伯克纳家族领袖")
	if lord != null:
		_check(_context.noble_manager.kill_noble(lord.lord_id), "贵族死亡写入数据")
		await get_tree().process_frame
		await get_tree().process_frame
		_check(_list_has_text("已故"), "家族详情动态显示死亡状态")

	# 缺失旗帜使用占位徽章。
	var placeholder_house := _context.house_manager.register_house(
		"HOUSE_TEST_NO_BANNER", "无徽章测试家族", ""
	)
	if placeholder_house != null:
		var badge: Control = _map.call("_make_house_badge", placeholder_house)
		_check(
			badge != null and badge.find_child("HouseBadgePlaceholder", true, false) != null,
			"缺失家族旗帜时使用占位徽章"
		)

	_map.call("_on_close_encyclopedia_pressed")
	await get_tree().process_frame
	_check(not _panel.visible and not _dim.visible, "关闭百科后隐藏面板")
	_check(
		is_equal_approx(
			TimeManager.get_effective_world_scale(), scale_before
		),
		"关闭百科后恢复原世界速度"
	)
	await get_tree().process_frame
	_check(
		camera.position.distance_to(camera_before) <= 2.0,
		"打开/关闭百科不重置相机"
	)
	_check(_context.player_party_id == GameManager.player_party_id, "玩家部队未被百科改变")


## 人物筛选（统治者/贵族/头人可多选）与个人关系展示。
func _test_people_filters_and_relations() -> void:
	var ruler_filter := _map.find_child(
		"EncyclopediaFilterRuler", true, false
	) as CheckBox
	var noble_filter := _map.find_child(
		"EncyclopediaFilterNoble", true, false
	) as CheckBox
	var headman_filter := _map.find_child(
		"EncyclopediaFilterHeadman", true, false
	) as CheckBox
	_check(
		ruler_filter != null and noble_filter != null and headman_filter != null,
		"人物列表存在统治者/贵族/头人多选筛选项"
	)
	if ruler_filter == null or noble_filter == null or headman_filter == null:
		return
	_check(
		ruler_filter.button_pressed and noble_filter.button_pressed
			and headman_filter.button_pressed,
		"人物筛选默认全部勾选"
	)

	var ruler_id: String = _find_king_noble_id()
	var noble_id: String = _find_non_king_noble_id()
	var elders := _context.settlement_manager.get_all_village_elders()
	_check(not ruler_id.is_empty(), "找到用于筛选的统治者")
	_check(not noble_id.is_empty(), "找到用于筛选的普通贵族")
	_check(not elders.is_empty(), "世界存在村庄头人")
	if ruler_id.is_empty() or noble_id.is_empty() or elders.is_empty():
		return
	_check(
		_find_button("EncyclopediaPerson_%s" % ruler_id) != null,
		"默认人物列表包含统治者"
	)
	_check(
		_find_button("EncyclopediaPerson_%s" % noble_id) != null,
		"默认人物列表包含贵族"
	)
	_check(
		_find_button("EncyclopediaPerson_%s" % elders[0].elder_id) != null,
		"默认人物列表包含村庄头人"
	)

	# 统治者不重复归入贵族：取消统治者后，国王消失而普通贵族保留。
	ruler_filter.set_pressed_no_signal(false)
	ruler_filter.toggled.emit(false)
	await get_tree().process_frame
	_check(
		_find_button("EncyclopediaPerson_%s" % ruler_id) == null,
		"取消统治者筛选后国王从列表移除"
	)
	_check(
		_find_button("EncyclopediaPerson_%s" % noble_id) != null,
		"取消统治者筛选不误删普通贵族"
	)

	# 多选：同时保留头人，取消贵族只移除贵族。
	noble_filter.set_pressed_no_signal(false)
	noble_filter.toggled.emit(false)
	await get_tree().process_frame
	_check(
		_find_button("EncyclopediaPerson_%s" % noble_id) == null,
		"取消贵族筛选后普通贵族从列表移除"
	)
	_check(
		_find_button("EncyclopediaPerson_%s" % elders[0].elder_id) != null,
		"仍勾选头人时头人继续显示"
	)
	var headman_buttons := _map.find_children(
		"EncyclopediaPerson_ELDER_*", "Button", true, false
	)
	_check(
		headman_buttons.size() == elders.size(),
		"每个村庄头人只出现一次，且全部村庄头人可见"
	)

	# 头人身份状态变化后筛选立即反映，不需要重新打开百科。
	var state_elder: VillageElderData = elders[0]
	state_elder.alive = false
	_map.call("_refresh_encyclopedia_if_needed")
	await get_tree().process_frame
	_check(
		_find_button("EncyclopediaPerson_%s" % state_elder.elder_id) == null,
		"头人存活状态变化后从人物列表移除"
	)
	# 整页刷新会重建筛选栏，重新获取控件后再继续操作。
	ruler_filter = _people_filter("EncyclopediaFilterRuler")
	noble_filter = _people_filter("EncyclopediaFilterNoble")
	headman_filter = _people_filter("EncyclopediaFilterHeadman")
	state_elder.alive = true
	_map.call("_refresh_encyclopedia_if_needed")
	await get_tree().process_frame
	_check(
		_find_button("EncyclopediaPerson_%s" % state_elder.elder_id) != null,
		"头人状态恢复后重新出现在人物列表"
	)
	ruler_filter = _people_filter("EncyclopediaFilterRuler")
	noble_filter = _people_filter("EncyclopediaFilterNoble")
	headman_filter = _people_filter("EncyclopediaFilterHeadman")
	_check(
		ruler_filter != null and noble_filter != null and headman_filter != null,
		"刷新后人物筛选控件仍然存在"
	)
	if ruler_filter == null or noble_filter == null or headman_filter == null:
		return

	# 全部取消后显示空状态；城镇要人筛选也必须一并取消。
	var notable_filter := _people_filter("EncyclopediaFilterNotable")
	_check(notable_filter != null, "人物列表存在城镇要人筛选项")
	headman_filter.set_pressed_no_signal(false)
	headman_filter.toggled.emit(false)
	if notable_filter != null:
		notable_filter.set_pressed_no_signal(false)
		notable_filter.toggled.emit(false)
	await get_tree().process_frame
	_check(
		_list_has_text("没有符合筛选条件的人物。"),
		"全部人物类别取消后显示空状态"
	)
	ruler_filter = _people_filter("EncyclopediaFilterRuler")
	noble_filter = _people_filter("EncyclopediaFilterNoble")
	headman_filter = _people_filter("EncyclopediaFilterHeadman")
	notable_filter = _people_filter("EncyclopediaFilterNotable")
	if ruler_filter != null:
		ruler_filter.set_pressed_no_signal(true)
		ruler_filter.toggled.emit(true)
	if noble_filter != null:
		noble_filter.set_pressed_no_signal(true)
		noble_filter.toggled.emit(true)
	if headman_filter != null:
		headman_filter.set_pressed_no_signal(true)
		headman_filter.toggled.emit(true)
	if notable_filter != null:
		notable_filter.set_pressed_no_signal(true)
		notable_filter.toggled.emit(true)
	await get_tree().process_frame
	_check(
		_find_button("EncyclopediaPerson_%s" % ruler_id) != null
			and _find_button("EncyclopediaPerson_%s" % noble_id) != null
			and _find_button("EncyclopediaPerson_%s" % elders[0].elder_id) != null,
		"恢复勾选后三类人物全部重新出现"
	)

	# 贵族详情显示真实个人关系，并在数据变化后刷新。
	_check(
		_context.relationship_manager.set_relationship(noble_id, 41),
		"设置贵族个人关系用于百科展示"
	)
	_context.character_discovery_manager.discover_character(noble_id)
	_map.call("_refresh_encyclopedia_if_needed")
	await get_tree().process_frame
	await _click("EncyclopediaPerson_%s" % noble_id)
	_check(
		_title.text.contains(
			_context.noble_manager.get_noble(noble_id).display_name
		),
		"查看贵族个人关系详情"
	)
	_check(
		_person_relation_text() == "与玩家的关系：+41（非常友好）",
		"贵族详情使用个人关系数值"
	)

	# 头人详情显示自己的独立关系、所属村庄，并可跳转村庄。
	var elder: VillageElderData = elders[0]
	var elder_village: SettlementData = _context.settlement_manager.get_settlement(
		elder.village_id
	)
	_check(elder_village != null, "头人所属村庄存在")
	if elder_village == null:
		return
	_check(
		_context.relationship_manager.set_village_elder_relationship(
			elder.elder_id, -40
		),
		"设置头人个人关系用于百科展示"
	)
	_context.character_discovery_manager.discover_character(elder.elder_id)
	_map.call("_refresh_encyclopedia_if_needed")
	await get_tree().process_frame
	await _click("EncyclopediaPerson_%s" % elder.elder_id)
	_check(
		_title.text.contains(elder.display_name),
		"点击头人后右侧显示头人详情"
	)
	_check(_list_has_text("人物类型：要人"), "头人详情标明人物类型")
	_check(
		_person_identity_relation_text()
			== "%s的头人" % elder_village.display_name,
		"头人第二行显示所属村庄头人身份"
	)
	_check(
		_list_has_text("无所属家族"),
		"头人没有家族归属时第三行仍显示无所属家族"
	)
	_check(_list_has_text("无爵位"), "头人第三行显示无爵位")
	var village_entry := _find_button(
		"EncyclopediaHeadmanVillage_%s" % elder_village.settlement_id
	)
	_check(
		village_entry != null
			and village_entry.text.contains(elder_village.display_name)
			and village_entry.text.contains("所属村庄"),
		"头人详情保留所属村庄入口"
	)
	var encyclopedia_panel: Node = _map.get("_encyclopedia_panel")
	_check(
		village_entry != null and encyclopedia_panel != null
			and village_entry.icon == encyclopedia_panel.call(
				"_settlement_owner_icon_texture", elder_village
			),
		"头人所属村庄按钮使用当前 owner family 旗帜"
	)
	_check(
		_person_relation_text() == "与玩家的关系：-40（严重敌视）",
		"头人详情使用自己的个人关系数值"
	)
	var village_button := _find_button(
		"EncyclopediaHeadmanVillage_%s" % elder_village.settlement_id
	)
	_check(village_button != null, "头人详情提供所属村庄入口")
	if village_button != null:
		village_button.pressed.emit()
		await get_tree().process_frame
		_check(
			_title.text.contains(elder_village.display_name),
			"头人详情可跳转到所属村庄"
		)
		_back_button.pressed.emit()
		await get_tree().process_frame
		_check(_title.text.contains("人物"), "从村庄详情返回人物列表")

	# 城镇要人：第二行按真实职业显示所属城镇，所属关系按钮读取城镇 owner family 旗帜。
	var town: SettlementData = null
	for candidate: SettlementData in \
			_context.settlement_manager.get_all_settlements():
		if candidate != null \
				and candidate.settlement_type == SettlementData.SettlementType.TOWN \
				and candidate.town_merchant != null:
			town = candidate
			break
	_check(town != null, "世界存在城镇商人")
	if town != null:
		var merchant: SettlementNotableData = town.town_merchant
		_context.character_discovery_manager.discover_character(
			merchant.notable_id
		)
		await _click("EncyclopediaPerson_%s" % merchant.notable_id)
		_check(
			_person_identity_relation_text()
				== "%s的商人" % town.display_name,
			"商人第二行显示所属城镇商人身份"
		)
		var merchant_entry := _find_button(
			"EncyclopediaNotableTown_%s" % town.settlement_id
		)
		_check(
			merchant_entry != null
				and merchant_entry.text.contains(town.display_name)
				and merchant_entry.text.contains("所属城镇"),
			"商人详情提供所属城镇入口"
		)
		_check(
			merchant_entry != null and encyclopedia_panel != null
				and merchant_entry.icon == encyclopedia_panel.call(
					"_settlement_owner_icon_texture", town
				),
			"商人所属城镇按钮使用当前 owner family 旗帜"
		)
		if merchant_entry != null:
			merchant_entry.pressed.emit()
			await get_tree().process_frame
			_check(
				_title.text.contains(town.display_name),
				"城镇要人按钮跳转到所属城镇百科"
			)
			_back_button.pressed.emit()
			await get_tree().process_frame

		# 定居点所有权变化后，重新打开详情应显示新的 owner family 旗帜。
		var original_owner: String = town.owner_house_id
		town.owner_house_id = HOUSE_PLAYER \
			if original_owner != HOUSE_PLAYER else HOUSE_MOXIXI
		_map.call("_refresh_encyclopedia_if_needed")
		await get_tree().process_frame
		await _click("EncyclopediaPerson_%s" % merchant.notable_id)
		var updated_entry := _find_button(
			"EncyclopediaNotableTown_%s" % town.settlement_id
		)
		var flag_updated: bool = updated_entry != null \
			and encyclopedia_panel != null \
			and updated_entry.icon == encyclopedia_panel.call(
				"_settlement_owner_icon_texture", town
			)
		if merchant_entry != null and updated_entry != null:
			flag_updated = flag_updated and updated_entry.icon != merchant_entry.icon
		_check(flag_updated, "定居点所有者变化后所属地点旗帜更新")
		town.owner_house_id = original_owner
		_map.call("_refresh_encyclopedia_if_needed")
		await get_tree().process_frame

		if town.town_blacksmith != null:
			var blacksmith: SettlementNotableData = town.town_blacksmith
			_context.character_discovery_manager.discover_character(
				blacksmith.notable_id
			)
			await _click("EncyclopediaPerson_%s" % blacksmith.notable_id)
			_check(
				_person_identity_relation_text()
					== "%s的铁匠" % town.display_name,
				"铁匠第二行显示所属城镇铁匠身份"
			)
			_check(
				_find_button(
					"EncyclopediaNotableTown_%s" % town.settlement_id
				) != null,
				"铁匠详情提供所属城镇入口"
			)


## 第二行所属关系的五种分支：国王、封臣、独立家族领袖/成员、无所属家族。
## 直接传入最小数据对象，不写入世界数据。
func _test_relation_text_rules() -> void:
	var panel: Node = _map.get("_encyclopedia_panel")
	_check(panel != null, "百科人物面板可用于身份判断")
	if panel == null:
		return
	var noble := NobleData.new()
	noble.lord_id = "TEST_NOBLE"
	var house := HouseData.new()
	house.house_name = "测试家族"
	house.leader_noble_id = "OTHER_NOBLE"
	var kingdom := KingdomData.new()
	kingdom.kingdom_name = "测试王国"

	noble.is_king = true
	_check(
		panel.call("_noble_relation_text", noble, house, kingdom)
			== "测试王国的国王",
		"国王第二行显示 XXX的国王"
	)
	noble.is_king = false
	_check(
		panel.call("_noble_relation_text", noble, house, kingdom)
			== "测试王国的封臣",
		"非国王王国贵族第二行显示 XXX的封臣"
	)
	house.leader_noble_id = noble.lord_id
	_check(
		panel.call("_noble_relation_text", noble, house, null)
			== "测试家族的领袖",
		"独立家族领袖第二行显示 YYY家族的领袖"
	)
	noble.is_house_leader = true
	house.leader_noble_id = "OTHER_NOBLE"
	_check(
		panel.call("_noble_relation_text", noble, house, null)
			== "测试家族的领袖",
		"is_house_leader 标记同样识别家族领袖"
	)
	noble.is_house_leader = false
	_check(
		panel.call("_noble_relation_text", noble, house, null)
			== "测试家族的成员",
		"独立家族成员第二行显示 YYY家族的成员"
	)
	_check(
		panel.call("_noble_relation_text", noble, null, null)
			== "无所属家族",
		"无家族人物第二行显示无所属家族"
	)


func _person_relation_text() -> String:
	var label := _map.find_child(
		"EncyclopediaPersonRelation", true, false
	) as Label
	return label.text if label != null else ""


func _person_identity_relation_text() -> String:
	var label := _map.find_child(
		"EncyclopediaPersonRelationText", true, false
	) as Label
	return label.text if label != null else ""


func _find_king_noble_id() -> String:
	for kingdom: KingdomData in _context.kingdom_manager.get_all_kingdoms():
		if kingdom == null or kingdom.king_noble_id.is_empty():
			continue
		var noble := _context.noble_manager.get_noble(kingdom.king_noble_id)
		if noble != null and noble.alive:
			return noble.lord_id
	return ""


func _find_non_king_noble_id() -> String:
	for noble: NobleData in _context.noble_manager.get_all_nobles():
		if noble == null or not noble.alive or noble.is_player_lord or noble.is_king:
			continue
		return noble.lord_id
	return ""


func _people_filter(node_name: String) -> CheckBox:
	return _map.find_child(node_name, true, false) as CheckBox


func _find_button(node_name: String) -> Button:
	return _map.find_child(node_name, true, false) as Button


func _click(node_name: String) -> void:
	var button := _find_button(node_name)
	if button != null:
		button.pressed.emit()
	await get_tree().process_frame


func _subtitle_text() -> String:
	var subtitle := _map.find_child("EncyclopediaSubtitle", true, false) as Label
	return subtitle.text if subtitle != null else ""


func _list_has_text(needle: String) -> bool:
	var list := _map.find_child("EncyclopediaList", true, false)
	if list == null:
		return false
	for label: Node in list.find_children("*", "Label", true, false):
		if (label as Label).text.contains(needle):
			return true
	return false


func _node_has_text(root: Node, needle: String) -> bool:
	if root == null:
		return false
	for label: Node in root.find_children("*", "Label", true, false):
		if (label as Label).text.contains(needle):
			return true
	return false


func _detail_has_text(needle: String) -> bool:
	var detail := _map.find_child("EncyclopediaDetailList", true, false)
	if detail == null:
		return false
	for label: Node in detail.find_children("*", "Label", true, false):
		if (label as Label).text.contains(needle):
			return true
	return false


## 详情区中第一个已渲染真实角色贴图的头像控件。
func _detail_leader_portrait() -> Control:
	var detail := _map.find_child("EncyclopediaDetailList", true, false)
	if detail == null:
		return null
	for node: Node in detail.find_children("*", "Control", true, false):
		if node.has_method("has_leader_visual") \
				and bool(node.call("has_leader_visual")):
			return node as Control
	return null


func _find_settlement_id(display_name: String) -> String:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement.display_name == display_name:
			return settlement.settlement_id
	return ""


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[encyclopedia] OK: %s" % message)
	else:
		_failed = true
		push_error("[encyclopedia] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	if is_instance_valid(_map):
		_map.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
