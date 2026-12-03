extends Node
## 王国系统测试：入口解锁/禁用、家族板块、政策启用与存档往返、
## 外交关系读取、关闭返回大地图。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/kingdom_system_test.tscn

const KINGDOM_BURKNANIA: String = WorldInitializer.KINGDOM_BURKNANIA_ID
const KINGDOM_FRANI: String = WorldInitializer.KINGDOM_FRANI_ID
const KINGDOM_VAILA: String = WorldInitializer.KINGDOM_VAILA_ID
const POLICY_CENTRALIZATION: String = "POLICY_CENTRALIZATION"
const POLICY_MILITARY_DRILL: String = "POLICY_MILITARY_DRILL"

var _failed: bool = false
var _context: WorldContext = null
var _map: Node = null
var _panel = null
var _house: HouseData = null
var _player_noble: NobleData = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[kingdom] 测试失败")
		get_tree().quit(1)
	else:
		print("[kingdom] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	TimeManager.world_elapsed_seconds = 0.0

	_context = WorldContext.new()
	_context.name = "KingdomSystemTestContext"
	add_child(_context)
	var catalog := IdentityCatalog.load_default()
	var commoner := catalog.get_identity("IDENTITY_DORAMAN_MERCENARY") \
		if catalog != null else null
	_check(commoner != null, "加载平民身份配置")
	_check(WorldInitializer.create_new_world(_context, commoner), "初始化世界")
	if not _context.is_valid_world():
		return

	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id
	GameManager.pending_settlement_latch_id = ""
	var packed := load("res://Scenes/WorldMap/world_map.tscn") as PackedScene
	_map = packed.instantiate()
	add_child(_map)
	await get_tree().process_frame
	await get_tree().process_frame

	await _test_entry_disabled_without_kingdom()
	_setup_player_house()
	await get_tree().process_frame
	await _test_entry_disabled_for_independent_house()

	_check(
		_context.kingdom_manager.add_vassal_house(
			KINGDOM_BURKNANIA, _house.house_id
		),
		"玩家家族加入伯克纳王国"
	)
	await get_tree().process_frame
	await _test_entry_enabled_and_open()
	await _test_family_tab()
	await _test_policy_tab()
	await _test_diplomacy_tab()
	await _test_close_and_camera()
	await _test_dynamic_entry_updates()
	await _test_establish_kingdom_unlocks_entry()
	_test_persistence_roundtrip()


func _setup_player_house() -> void:
	_house = _context.house_manager.register_house(
		WorldInitializer.HOUSE_PLAYER_ID,
		WorldInitializer.PLAYER_HOUSE_NAME,
		WorldInitializer.FAMILY_PLAYER_ID,
		true
	)
	_check(_house != null, "注册玩家家族")
	if _house == null:
		return
	_context.player_house_id = _house.house_id
	var player_party := _context.get_player_party()
	if player_party == null:
		return
	player_party.family_id = WorldInitializer.FAMILY_PLAYER_ID
	_player_noble = _context.noble_manager.create_noble(
		WorldInitializer.PLAYER_LORD_NAME,
		WorldInitializer.PLAYER_FACTION_ID,
		player_party.party_id,
		_house.house_id,
		NobleData.Rank.KNIGHT,
		true,
		true
	)
	if _player_noble != null:
		_context.player_lord_id = _player_noble.lord_id
		player_party.leader_noble_id = _player_noble.lord_id


func _test_entry_disabled_without_kingdom() -> void:
	var button := _find_button("KingdomButton")
	_check(button != null, "大地图顶栏存在王国入口")
	if button == null:
		return
	_check(button.disabled, "没有家族/王国时王国按钮禁用")
	button.pressed.emit()
	await get_tree().process_frame
	_panel = _map.call("get_kingdom_panel")
	_check(_panel != null and not _panel.visible, "禁用状态不能打开王国系统")


func _test_entry_disabled_for_independent_house() -> void:
	var button := _find_button("KingdomButton")
	_check(button != null and button.disabled, "独立家族不会解锁王国入口")
	_check(
		_context.get_player_kingdom() == null,
		"独立家族没有有效王国归属"
	)


func _test_entry_enabled_and_open() -> void:
	var button := _find_button("KingdomButton")
	_check(button != null and not button.disabled, "加入王国后按钮自动解锁")
	_check(
		_context.get_player_kingdom() != null,
		"玩家家族所属王国有效"
	)
	if button == null:
		return
	button.pressed.emit()
	await get_tree().process_frame
	_panel = _map.call("get_kingdom_panel")
	_check(_panel != null and _panel.visible, "点击王国按钮打开王国系统")
	_check(
		TimeManager.has_pause_reason(GameManager.PAUSE_REASON_UI_PANEL),
		"王国系统沿用 UI 面板暂停原因"
	)
	_check(
		_panel.get_kingdom_name() == "伯克纳王国",
		"顶部显示玩家所属王国名称"
	)
	_check(
		_panel.get_current_tab() == "family",
		"默认进入家族板块"
	)
	var info := _find_label("KingdomHeaderInfo")
	_check(
		info != null and info.text.contains("成员家族：6"),
		"顶部显示成员家族数量"
	)
	var window := _map.find_child(
		"KingdomPanelContainer", true, false
	) as Control
	_check(window != null, "王国系统使用独立覆盖层窗口")


func _test_family_tab() -> void:
	var entries: Array[Dictionary] = _panel.get_house_entries()
	_check(entries.size() == 6, "家族列表包含统治家族、附庸与玩家家族（6）")
	_check(_contains_house(entries, _house.house_id), "家族列表包含玩家家族")
	_check(
		_contains_house(entries, WorldInitializer.HOUSE_BURKNANIA_ID),
		"家族列表包含统治家族"
	)
	_check(
		_panel.get_selected_house_id() == _house.house_id,
		"默认优先选中玩家家族"
	)
	var player_detail: Dictionary = _panel.get_house_detail()
	_check(
		str(player_detail.get("name", "")) == WorldInitializer.PLAYER_HOUSE_NAME,
		"右侧显示玩家家族信息"
	)
	_check(
		str(player_detail.get("kingdom_name", "")) == "伯克纳王国",
		"家族详情显示所属王国"
	)
	_check(
		(player_detail.get("fiefs", []) as Array).is_empty(),
		"玩家家族没有封地时返回空列表"
	)
	_check(
		_find_label("KingdomFiefEmptyLabel") != null,
		"空封地显示明确空状态"
	)
	var player_troops: Array = player_detail.get("troops", []) as Array
	var player_party_entry_count: int = 0
	var summed_troops: int = 0
	for value: Variant in player_troops:
		var troop := value as Dictionary
		summed_troops += int(troop.get("member_count", 0))
		if bool(troop.get("is_player", false)) \
				and str(troop.get("party_id", "")) == _context.player_party_id:
			player_party_entry_count += 1
	_check(player_party_entry_count == 1, "玩家部队作为独立条目只出现一次")
	_check(
		int(player_detail.get("total_troops", 0)) \
			>= _context.get_player_party().member_unit_ids.size(),
		"家族总兵力包含玩家部队"
	)
	_check(
		int(player_detail.get("total_troops", 0)) == summed_troops,
		"家族总兵力等于各部队条目之和，不重复统计"
	)

	# 切换到统治家族：封地与兵力都来自实时数据。
	_panel.select_house(WorldInitializer.HOUSE_BURKNANIA_ID)
	await get_tree().process_frame
	var ruling_detail: Dictionary = _panel.get_house_detail()
	_check(
		str(ruling_detail.get("status_text", "")) == "统治家族",
		"统治家族政治身份正确"
	)
	var fiefs: Array = ruling_detail.get("fiefs", []) as Array
	_check(not fiefs.is_empty(), "统治家族封地来自真实所有权数据")
	var has_village: bool = false
	var has_town: bool = false
	var has_castle: bool = false
	for value: Variant in fiefs:
		var fief := value as Dictionary
		var type_text := str(fief.get("type_text", ""))
		has_village = has_village or type_text == "村庄"
		has_town = has_town or type_text == "城镇"
		has_castle = has_castle or type_text == "城堡"
		_check(
			not str(fief.get("owner_text", "")).is_empty(),
			"封地显示所属家族"
		)
		_check(
			not str(fief.get("status_text", "")).is_empty(),
			"封地显示当前状态"
		)
	_check(
		has_village and has_town and has_castle,
		"封地列表覆盖村庄、城镇与城堡"
	)
	var troops: Array = ruling_detail.get("troops", []) as Array
	_check(not troops.is_empty(), "家族兵力来自真实部队数据")
	_check(int(ruling_detail.get("total_troops", 0)) > 0, "家族总兵力大于 0")
	for value: Variant in troops:
		var troop := value as Dictionary
		_check(
			int(troop.get("member_count", 0)) > 0,
			"每支部队显示真实兵力"
		)
		_check(
			not str(troop.get("status_text", "")).is_empty(),
			"每支部队显示状态"
		)

	# 封地与部队行左侧都有独立图标；图标来自真实地点/单位/家族数据。
	var fief_rows: Array[Node] = _map.find_children(
		"KingdomFief_*", "PanelContainer", true, false
	)
	var troop_rows: Array[Node] = _map.find_children(
		"KingdomTroop_*", "PanelContainer", true, false
	)
	_check(
		fief_rows.size() == fiefs.size(),
		"每处封地生成一行带图标条目"
	)
	_check(
		troop_rows.size() == troops.size(),
		"每支部队生成一行带图标条目"
	)
	var fief_icons_ok: bool = true
	for row: Node in fief_rows:
		var line := row.get_child(0).get_child(0) as HBoxContainer
		if line == null or line.get_child_count() < 2:
			fief_icons_ok = false
	_check(fief_icons_ok, "封地建筑图标位于文本左侧")
	var troop_icons_ok: bool = true
	for row: Node in troop_rows:
		var line := row.get_child(0).get_child(0) as HBoxContainer
		if line == null or line.get_child_count() < 2:
			troop_icons_ok = false
	_check(troop_icons_ok, "部队头像/驻军旗帜图标位于文本左侧")

	# 左侧条目节点来自数据，可点击切换；旗帜是按钮内部图标而非独立点击对象。
	var ruling_button := _find_button(
		"KingdomHouseEntry_%s" % WorldInitializer.HOUSE_BURKNANIA_ID
	)
	_check(ruling_button != null, "家族列表条目按家族数据生成")
	_check(
		ruling_button != null and ruling_button.icon != null,
		"家族按钮内部包含旗帜贴图"
	)


func _test_policy_tab() -> void:
	_panel.set_tab("policy")
	await get_tree().process_frame
	var entries: Array[Dictionary] = _panel.get_policy_entries()
	_check(entries.size() == 3, "政策列表来自配置数据")
	var central := _policy_entry(entries, POLICY_CENTRALIZATION)
	var drill := _policy_entry(entries, POLICY_MILITARY_DRILL)
	_check(not central.is_empty(), "政策配置包含中央集权")
	_check(not drill.is_empty(), "政策配置包含军事操练")
	_check(bool(central.get("enabled", false)), "默认启用政策来自配置")
	_check(not bool(drill.get("enabled", false)), "未启用政策初始状态正确")
	_check(
		not str(central.get("description", "")).is_empty()
			and not str(central.get("effect_description", "")).is_empty(),
		"政策展示描述与效果文本"
	)
	_check(
		not str(central.get("icon_path", "")).is_empty(),
		"政策配置提供图标路径"
	)
	_check(
		_panel.get_selected_policy_id() == POLICY_CENTRALIZATION,
		"政策板块默认选中第一项"
	)
	_check(
		_find_button("KingdomPolicyEntry_%s" % POLICY_CENTRALIZATION) != null,
		"左侧生成政策列表按钮"
	)
	_check(
		_find_button("KingdomPolicyEntry_%s" % POLICY_MILITARY_DRILL) != null,
		"左侧列表包含全部政策"
	)
	_panel.select_policy(POLICY_MILITARY_DRILL)
	await get_tree().process_frame
	_check(
		_panel.get_selected_policy_id() == POLICY_MILITARY_DRILL,
		"点击政策切换右侧详情"
	)
	var detail_name := _find_label("KingdomPolicyDetailName")
	_check(
		detail_name != null and detail_name.text == "军事操练",
		"右侧显示选中政策名称"
	)
	_check(
		_find_label("KingdomPolicyListState_%s" % POLICY_MILITARY_DRILL) != null,
		"左侧政策按钮同步显示启用状态"
	)

	var toggle := _find_button(
		"KingdomPolicyToggle_%s" % POLICY_MILITARY_DRILL
	)
	_check(toggle != null and toggle.text == "启用", "未启用政策按钮显示启用")
	if toggle != null:
		toggle.pressed.emit()
	await get_tree().process_frame
	var kingdom := _context.kingdom_manager.get_kingdom(KINGDOM_BURKNANIA)
	_check(
		_context.kingdom_manager.is_policy_enabled(
			KINGDOM_BURKNANIA, POLICY_MILITARY_DRILL
		),
		"点击后政策启用"
	)
	_check(
		kingdom.policy_states.get(POLICY_MILITARY_DRILL) == true,
		"政策状态写入王国数据"
	)
	var state_label := _find_label(
		"KingdomPolicyState_%s" % POLICY_MILITARY_DRILL
	)
	_check(
		state_label != null and state_label.text == "已启用",
		"政策状态文本实时更新"
	)
	_check(
		_panel.get_selected_policy_id() == POLICY_MILITARY_DRILL,
		"切换政策状态不会重置当前选中政策"
	)
	var list_state := _find_label(
		"KingdomPolicyListState_%s" % POLICY_MILITARY_DRILL
	)
	_check(
		list_state != null and list_state.text == "已启用",
		"左侧列表政策状态同步更新"
	)

	var toggle_off := _find_button(
		"KingdomPolicyToggle_%s" % POLICY_MILITARY_DRILL
	)
	if toggle_off != null:
		toggle_off.pressed.emit()
	await get_tree().process_frame
	_check(
		not _context.kingdom_manager.is_policy_enabled(
			KINGDOM_BURKNANIA, POLICY_MILITARY_DRILL
		),
		"再次点击可禁用政策"
	)
	_check(
		kingdom.policy_states.get(POLICY_MILITARY_DRILL) == false,
		"禁用状态同样写入王国数据"
	)


func _test_diplomacy_tab() -> void:
	_panel.set_tab("diplomacy")
	await get_tree().process_frame
	var entries: Array[Dictionary] = _panel.get_diplomacy_entries()
	_check(entries.size() == 5, "外交列表展示其他 5 个有效王国")
	_check(
		not _contains_kingdom(entries, KINGDOM_BURKNANIA),
		"外交列表不展示玩家自己的王国"
	)
	for entry: Dictionary in entries:
		_check(
			str(entry.get("status_text", "")) == "和平",
			"初始外交关系为和平"
		)
		_check(
			not str(entry.get("ruling_house_name", "")).is_empty(),
			"外交条目显示统治家族"
		)

	_check(
		_find_button("KingdomDiplomacyEntry_%s" % KINGDOM_FRANI) != null,
		"外交左侧列表生成王国按钮"
	)
	_panel.select_kingdom(KINGDOM_FRANI)
	await get_tree().process_frame
	_check(
		_panel.get_selected_kingdom_id() == KINGDOM_FRANI,
		"点击王国切换外交详情"
	)
	var detail: Dictionary = _panel.get_diplomacy_detail()
	_check(
		str(detail.get("name", "")) == "弗拉尼王国",
		"右侧显示选中王国名称"
	)
	_check(
		str(detail.get("king_name", "无")) != "无",
		"右侧显示王国国王"
	)
	_check(
		(detail.get("house_names", []) as Array).size()
			== int(detail.get("house_count", 0)),
		"右侧成员家族列表与数量一致"
	)
	_check(
		str(detail.get("player_kingdom_name", "")) == "伯克纳王国",
		"外交详情左侧显示玩家所属王国"
	)
	_check(
		_map.find_child("KingdomDiplomacyPlayerKingdom", true, false) != null,
		"外交详情生成玩家王国旗帜区域"
	)
	_check(
		_map.find_child("KingdomDiplomacyTargetKingdom", true, false) != null,
		"外交详情生成目标王国旗帜区域"
	)
	_check(
		int(
			(detail.get("player_strength", {}) as Dictionary).get("troops", -1)
		) >= 0,
		"外交详情提供玩家王国总兵力"
	)
	_check(
		int(
			(detail.get("target_strength", {}) as Dictionary).get(
				"settlements", -1
			)
		) >= 0,
		"外交详情提供目标王国总封地"
	)
	_check(
		_map.find_child("KingdomStrengthBar_总兵力", true, false) != null,
		"外交详情生成总兵力对比条"
	)
	_check(
		_map.find_child("KingdomStrengthBar_总封地", true, false) != null,
		"外交详情生成总封地对比条"
	)

	_context.kingdom_manager.declare_war(KINGDOM_BURKNANIA, KINGDOM_FRANI)
	_panel.refresh(true)
	var frani_label := _find_label(
		"KingdomDiplomacyStatus_%s" % KINGDOM_FRANI
	)
	_check(
		frani_label != null and frani_label.text == "战争",
		"宣战后外交状态显示战争"
	)
	var detail_status := _find_label("KingdomDiplomacyDetailStatus")
	_check(
		detail_status != null and detail_status.text.contains("战争"),
		"右侧外交详情同步显示战争状态"
	)
	_check(
		_panel.get_selected_kingdom_id() == KINGDOM_FRANI,
		"外交状态变化不会重置当前选中王国"
	)
	_check(
		_context.kingdom_manager.get_diplomatic_status(
			KINGDOM_BURKNANIA, KINGDOM_FRANI
		) == KingdomManager.DiplomaticStatus.WAR,
		"外交状态来自统一关系接口"
	)

	_context.kingdom_manager.declare_alliance(
		KINGDOM_BURKNANIA, KINGDOM_VAILA
	)
	_panel.refresh(true)
	var vaila_label := _find_label(
		"KingdomDiplomacyStatus_%s" % KINGDOM_VAILA
	)
	_check(
		vaila_label != null and vaila_label.text == "结盟",
		"结盟后外交状态显示结盟"
	)
	_check(
		_context.kingdom_manager.are_allied(
			KINGDOM_BURKNANIA, KINGDOM_VAILA
		),
		"结盟关系对称保存"
	)


func _test_close_and_camera() -> void:
	var camera := _map.get_node("Camera2D") as Camera2D
	var camera_before := camera.position
	var elapsed_before := TimeManager.world_elapsed_seconds
	var close_button := _find_button("KingdomPanelCloseButton")
	_check(close_button != null, "王国系统有关闭按钮")
	if close_button != null:
		close_button.pressed.emit()
	await get_tree().process_frame
	_check(_panel != null and not _panel.visible, "关闭后返回大地图")
	_check(
		not TimeManager.has_pause_reason(GameManager.PAUSE_REASON_UI_PANEL),
		"关闭后解除 UI 暂停"
	)
	_check(
		camera.position == camera_before,
		"打开/关闭王国系统不改变镜头位置"
	)
	_check(
		is_equal_approx(TimeManager.world_elapsed_seconds, elapsed_before),
		"打开/关闭王国系统不推进世界时间"
	)


func _test_dynamic_entry_updates() -> void:
	var kingdom := _context.kingdom_manager.get_kingdom(KINGDOM_BURKNANIA)
	_check(kingdom != null, "读取玩家所属王国")
	if kingdom != null:
		kingdom.is_active = false
		await get_tree().process_frame
		var inactive_button := _find_button("KingdomButton")
		_check(
			inactive_button != null and inactive_button.disabled,
			"所属王国失效后入口禁用"
		)
		kingdom.is_active = true
		await get_tree().process_frame
		var active_button := _find_button("KingdomButton")
		_check(
			active_button != null and not active_button.disabled,
			"王国恢复有效后入口重新解锁"
		)

	_check(
		_context.kingdom_manager.remove_vassal_house(
			KINGDOM_BURKNANIA, _house.house_id
		),
		"玩家家族退出王国"
	)
	await get_tree().process_frame
	var button := _find_button("KingdomButton")
	_check(button != null and button.disabled, "退出王国后入口重新禁用")
	_check(
		_context.get_player_kingdom() == null,
		"退出王国后没有有效玩家王国"
	)


func _test_establish_kingdom_unlocks_entry() -> void:
	_player_noble.rank = NobleData.Rank.BARON
	var kingdom := _context.kingdom_manager.create_kingdom(
		"玩家王国", _house.house_id, _player_noble.lord_id
	)
	_check(kingdom != null, "玩家家族建立王国")
	if kingdom == null:
		return
	await get_tree().process_frame
	var button := _find_button("KingdomButton")
	_check(button != null and not button.disabled, "建立王国后入口解锁")
	_check(
		_context.get_player_kingdom() == kingdom,
		"入口判断复用实际王国数据"
	)
	button.pressed.emit()
	await get_tree().process_frame
	_check(_panel != null and _panel.visible, "建立王国后可打开王国系统")
	_check(_panel.get_kingdom_name() == "玩家王国", "顶部显示新建王国名称")
	_panel.set_tab("diplomacy")
	await get_tree().process_frame
	_check(
		not _contains_kingdom(_panel.get_diplomacy_entries(), kingdom.kingdom_id),
		"新建王国不会把自己列为外交对象"
	)
	_panel.close()
	await get_tree().process_frame


func _test_persistence_roundtrip() -> void:
	var kingdom := _context.kingdom_manager.get_kingdom(KINGDOM_BURKNANIA)
	_check(kingdom != null, "读取伯克纳王国")
	if kingdom == null:
		return
	_context.kingdom_manager.set_policy_enabled(
		KINGDOM_BURKNANIA, POLICY_CENTRALIZATION, false
	)
	var payload := kingdom.to_dict()
	_check(
		payload.get("policy_states", {}).has(POLICY_CENTRALIZATION),
		"政策状态进入王国序列化数据"
	)
	_check(
		payload.has("allied_kingdom_ids"),
		"结盟关系进入王国序列化数据"
	)
	var restored := KingdomData.from_dict(payload)
	_check(
		not restored.is_policy_enabled(POLICY_CENTRALIZATION, true),
		"读档后恢复政策启用状态"
	)
	_check(
		restored.is_allied_with(KINGDOM_VAILA),
		"读档后恢复结盟关系"
	)
	_check(
		restored.is_at_war_with(KINGDOM_FRANI),
		"读档后恢复战争关系"
	)

	# 旧存档没有政策/结盟字段：保持空表并回退到配置默认值。
	var legacy := KingdomData.from_dict({
		"kingdom_id": "KINGDOM_LEGACY",
		"kingdom_name": "旧王国",
		"ruling_house_id": "HOUSE_X",
	})
	_check(legacy.policy_states.is_empty(), "旧存档缺失政策字段时不伪造")
	_check(legacy.allied_kingdom_ids.is_empty(), "旧存档缺失结盟字段时不伪造")
	_check(
		legacy.is_policy_enabled(POLICY_CENTRALIZATION, true),
		"旧存档政策展示回退到配置默认值"
	)
	_check(
		_policy_config_count() >= 3,
		"世界已装配全部政策静态配置"
	)


func _policy_config_count() -> int:
	return _context.kingdom_manager.get_policy_configs().size()


func _contains_house(entries: Array[Dictionary], house_id: String) -> bool:
	for entry: Dictionary in entries:
		if str(entry.get("house_id", "")) == house_id:
			return true
	return false


func _contains_kingdom(entries: Array[Dictionary], kingdom_id: String) -> bool:
	for entry: Dictionary in entries:
		if str(entry.get("kingdom_id", "")) == kingdom_id:
			return true
	return false


func _policy_entry(entries: Array[Dictionary], policy_id: String) -> Dictionary:
	for entry: Dictionary in entries:
		if str(entry.get("policy_id", "")) == policy_id:
			return entry
	return {}


func _find_button(node_name: String) -> Button:
	return _map.find_child(node_name, true, false) as Button


func _find_label(node_name: String) -> Label:
	return _map.find_child(node_name, true, false) as Label


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[kingdom] OK: %s" % message)
	else:
		_failed = true
		push_error("[kingdom] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	if is_instance_valid(_map):
		_map.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
