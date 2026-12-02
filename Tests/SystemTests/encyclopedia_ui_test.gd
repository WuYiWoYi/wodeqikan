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
		_check(_list_has_text("人口："), "地点详情显示人口")
		_check(_list_has_text("繁荣度："), "地点详情显示繁荣度")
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
		_check(person_portrait != null, "人物条目包含角色美术")
		_check(
			person_portrait != null and person_portrait.has_leader_visual(),
			"人物美术绑定该 NPC 的真实领队单位"
		)
		if person_button != null:
			person_button.pressed.emit()
			await get_tree().process_frame
			_check(
				_title.text.contains(moxixi_leader.display_name),
				"点击人物后右侧详情更新"
			)
			_check(_list_has_text("所属家族：墨西西家族"), "人物详情显示所属家族")
			_check(_list_has_text("所属王国：洛里亚克王国"), "人物详情显示所属王国")
			_check(_list_has_text("相关领地"), "人物详情显示相关领地区块")
			_check(_list_has_text("部队名称："), "人物详情显示所属部队")
			_check(
				_list_has_text("所有权属于家族"),
				"人物详情明确领地归家族所有"
			)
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
