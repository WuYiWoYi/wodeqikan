extends Node
## 阶段 6 大地图测试：时间 UI、人数图标、悬浮面板、追逐时禁止无关自动交互。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . res://Tests/SystemTests/world_map_milestone6_test.tscn

var _failed: bool = false
var _context: WorldContext = null
var _map: Node = null
var _player: PartyData = null
var _merchant: PartyData = null
var _ally: PartyData = null
var _village: SettlementData = null
var _castle: SettlementData = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[wm6] 测试失败")
		get_tree().quit(1)
	else:
		print("[wm6] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	TimeManager.world_elapsed_seconds = 0.0

	_context = WorldContext.new()
	_context.name = "WorldMapM6Context"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return
	WorldInitializer.spawn_transient_map_parties(_context, false)
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id

	_player = _context.get_player_party()
	_merchant = _find_party("河畔商队")
	_ally = _find_party(WorldInitializer.BARI_KNIGHT_PARTY_NAME)
	_village = _find_settlement("巴里")
	_castle = _find_settlement("灰石堡垒")
	_check(_player != null and _merchant != null and _ally != null, "找到测试部队")
	_check(_village != null and _castle != null, "找到测试地点")
	if _player == null or _merchant == null or _ally == null:
		return

	var packed := load("res://Scenes/WorldMap/world_map.tscn") as PackedScene
	_map = packed.instantiate()
	add_child(_map)
	await get_tree().process_frame
	await get_tree().process_frame

	_test_time_ui()
	_test_party_icon_counts()
	_test_settlement_name_tags()
	_test_hover_panel()
	_test_alt_input_switch()
	await _test_icon_count_updates()
	_test_chase_suppression()


func _test_time_ui() -> void:
	var label := _map.find_child("TopBar", true, false)
	_check(label != null, "大地图顶栏存在")
	var time_label := _map.find_child("WorldTimeLabel", true, false) as Label
	var period_label := _map.find_child("DayNightPeriodLabel", true, false) as Label
	_check(time_label != null, "顶栏显示日期")
	if time_label == null:
		return
	_check(not time_label.text.contains("世界时间"), "日期区域不再显示世界时间前缀")
	_check(time_label.text.contains("1103 年 1 月 1 日"), "新游戏日期 1103 年 1 月 1 日")
	_check(period_label != null and period_label.text == "深夜", "昼夜状态显示在贴图右侧")
	_check(not time_label.text.contains("00:00"), "大地图不显示小时和分钟")
	_check(time_label.text.contains("倍率：暂停"), "显示暂停倍率")


func _test_party_icon_counts() -> void:
	for party: PartyData in _context.party_manager.get_all_parties():
		var icon := _map.find_child("PartyIcon_%s" % party.party_id, true, false) as PartyIcon
		_check(icon != null, "部队存在图标: %s" % party.party_name)
		if icon == null:
			continue
		_check(icon.get_count_text() == str(party.member_unit_ids.size()),
			"图标只显示人数: %s" % party.party_name)
		_check(icon.find_child("NameLabel", true, false) == null,
			"图标不再显示部队名称: %s" % party.party_name)


func _test_settlement_name_tags() -> void:
	# 名称已从世界空间图标移出，改为固定屏幕 UI。
	var icon := _map.find_child(
		"SettlementIcon_%s" % _village.settlement_id, true, false
	) as SettlementIcon
	_check(icon != null and icon.find_child("NameLabel", true, false) == null,
		"地点图标不再携带随相机缩放的名称")
	var tag := _map.call(
		"get_settlement_name_tag", _village.settlement_id
	) as SettlementNameTag
	_check(tag != null, "固定屏幕层生成地点名称标签")
	if tag == null:
		return
	_check(tag.get_name_text() == "巴里", "地点名称标签显示巴里")
	_check(tag.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"地点名称标签不拦截地图点击")
	_check(tag.get_parent().name == "SettlementNameLayer",
		"地点名称位于独立屏幕 UI 层")
	# 世界层保留村庄原始美术，位置/缩放/点击区域不变。
	_check(
		icon != null and icon.position == _village.world_position,
		"村庄美术位于原世界坐标"
	)
	_check(
		icon != null and icon.scale == Vector2.ONE,
		"村庄美术保持原始缩放"
	)
	# 名称 UI 是固定尺寸的“徽章 + 名称”组合。
	_check(
		tag.size == Vector2(SettlementNameTag.TAG_WIDTH, SettlementNameTag.TAG_HEIGHT),
		"地点名称组合使用固定屏幕尺寸"
	)
	var badge := tag.get_badge()
	var name_label := tag.get_name_label()
	_check(
		badge != null and name_label != null
			and badge.get_index() < name_label.get_index(),
		"家族徽章位于名称左侧"
	)
	_check(
		tag.has_family_badge() == not _village.family_id.is_empty(),
		"有家族的村庄显示徽章"
	)
	if not _village.family_id.is_empty():
		_check(
			tag.get_badge_family_id() == _village.family_id,
			"徽章读取地点实际家族而不是名称"
		)

	# 马匹特产必须使用部件合成的整马图标，而不是单独的“马身体”贴图。
	var horse_village := _find_horse_specialty_village()
	_check(horse_village != null, "找到马匹特产村庄")
	if horse_village != null:
		var horse_tag := _map.call(
			"get_settlement_name_tag", horse_village.settlement_id
		) as SettlementNameTag
		var horse_icon: TextureRect = horse_tag.get_specialty_icon() \
			if horse_tag != null else null
		_check(
			horse_icon != null and horse_icon.texture != null,
			"马匹特产显示组合图标"
		)
		if horse_icon != null:
			var body_path: String = _context.market_manager.get_item_icon_path(
				horse_village.village_specialty_item_ids[0]
			)
			var body_texture: Texture2D = null
			if not body_path.is_empty() and ResourceLoader.exists(body_path):
				body_texture = load(body_path) as Texture2D
			_check(
				body_texture == null \
					or horse_icon.texture != body_texture,
				"马匹特产不再直接使用单独马身体贴图"
			)

	# 无家族地点不显示徽章（回退为纯名称）。
	var castle_tag := _map.call(
		"get_settlement_name_tag", _castle.settlement_id
	) as SettlementNameTag
	if castle_tag != null:
		_check(
			castle_tag.has_family_badge() == not _castle.family_id.is_empty(),
			"无家族地点隐藏家族徽章"
		)
	# 名称整体位于标记上方：标签底边不高于标记顶部。
	var marker_screen: Vector2 = (
		_map.get_viewport().get_canvas_transform() * _village.world_position
	)
	var marker_radius: float = SettlementIcon.get_name_anchor_radius(
		_village.settlement_type
	) * _map.camera.zoom.y
	_check(
		tag.position.y + tag.size.y <= marker_screen.y - marker_radius,
		"村庄名称显示在圆形标记正上方"
	)

	# 相机移动后名称仍然跟随建筑的世界坐标。
	# 暂停场景 _process，避免相机跟随玩家把测试位移立即覆盖。
	var position_before := tag.position
	_map.set_process(false)
	_map.camera.position += Vector2(120.0, 80.0)
	_map.camera.force_update_scroll()
	_map.call("_update_settlement_name_tags")
	_check(tag.position != position_before, "相机移动后地点名称跟随建筑")
	_map.set_process(true)

	# 家族骑士部队使用家族旗帜圆形标记。
	var knights := _find_party("巴里骑士")
	_check(knights != null, "找到巴里骑士部队")
	if knights != null:
		var party_icon := _map.find_child(
			"PartyIcon_%s" % knights.party_id, true, false
		) as PartyIcon
		_check(party_icon != null and party_icon.get_marker_radius() > 0.0,
			"家族部队使用圆形标记")
		_check(
			party_icon != null and party_icon.get_flag_texture_path().ends_with(
				"巴里旗帜16_16.png"
			),
			"家族部队标记使用家族旗帜"
		)


func _test_hover_panel() -> void:
	# 商队初始停留在地点上，阶段 13 会改为显示地点下方旗帜、隐藏圆形图标；
	# 悬浮信息测试先把商队移离建筑并放入玩家视野，避免被停留与观测规则过滤。
	_merchant.world_position = _player.world_position + Vector2(0.0, -80.0)
	_merchant.target_position = _merchant.world_position
	_merchant.movement_state = PartyData.MovementState.IDLE
	_map.call("_update_stationed_parties")
	_map.call("set_alt_detail_active", false)
	_map.call("apply_hover_for_test", _merchant.world_position)
	_check(_map.call("is_hover_panel_visible") == true, "悬浮部队图标显示信息面板")
	var text: String = str(_map.call("get_hover_panel_text"))
	_check(text.contains(_merchant.party_name), "悬浮面板默认显示部队名称")
	_check(text.contains("按住 ALT 查看详细信息"), "部队悬浮默认显示 ALT 操作说明")
	_check(not text.contains("民兵（3）"), "默认模式不显示兵种构成")
	_check(not text.contains("总人数"), "默认模式不显示总人数")

	# 按住左 Alt：鼠标不动也立即展开详细构成。
	_map.call("set_alt_detail_active", true)
	text = str(_map.call("get_hover_panel_text"))
	_check(
		not text.contains("按住 ALT 查看详细信息"),
		"ALT 部队提示隐藏操作说明"
	)
	_check(text.contains("总人数：%d" % _merchant.member_unit_ids.size()),
		"按住左 Alt 显示总人数")
	_check(text.contains("民兵（3）"), "详细模式合并显示民兵数量")
	_check(text.contains("职业步兵（2）"), "详细模式显示士兵类型")

	_map.call("apply_hover_for_test", _player.world_position)
	text = str(_map.call("get_hover_panel_text"))
	_check(
		text.contains(
			"骑马职业步兵（%d）" % WorldInitializer.PLAYER_MOUNTED_TRAINED_COUNT
		),
		"骑马与步兵分开统计"
	)
	_check(text.contains("玩家角色（1）"), "玩家角色单独显示")

	# 松开左 Alt：立即恢复简单模式，无需移动鼠标。
	_map.call("set_alt_detail_active", false)
	text = str(_map.call("get_hover_panel_text"))
	_check(text.contains(_player.party_name), "松开后仍显示部队名称")
	_check(not text.contains("总人数"), "松开后立即恢复简单模式")
	_check(not text.contains("玩家角色（1）"), "简单模式不再显示兵种构成")

	_map.call("clear_hover_for_test")
	_check(_map.call("is_hover_panel_visible") == false, "鼠标离开后悬浮面板关闭")


## 输入层只认左 Alt；右 Alt 不切换详细模式。
func _test_alt_input_switch() -> void:
	_map.call("set_alt_detail_active", false)

	var left_alt := InputEventKey.new()
	left_alt.keycode = KEY_ALT
	left_alt.physical_keycode = KEY_ALT
	left_alt.location = KEY_LOCATION_LEFT
	left_alt.pressed = true
	_map.call("_input", left_alt)
	_check(_map.call("is_alt_detail_active") == true, "按下左 Alt 进入详细模式")

	var right_alt := InputEventKey.new()
	right_alt.keycode = KEY_ALT
	right_alt.physical_keycode = KEY_ALT
	right_alt.location = KEY_LOCATION_RIGHT
	right_alt.pressed = true
	_map.call("_input", right_alt)
	_check(
		_map.call("is_alt_detail_active") == true,
		"按下右 Alt 不改变详细模式"
	)

	left_alt.pressed = false
	_map.call("_input", left_alt)
	_check(_map.call("is_alt_detail_active") == false, "松开左 Alt 退出详细模式")


func _test_icon_count_updates() -> void:
	var member_id: String = _ally.member_unit_ids[0]
	var before: int = _ally.member_unit_ids.size()
	_check(_context.party_manager.remove_member(_ally.party_id, member_id),
		"移除一名部队成员")
	await get_tree().process_frame
	var icon := _map.find_child(
		"PartyIcon_%s" % _ally.party_id, true, false
	) as PartyIcon
	_check(icon != null and icon.get_count_text() == str(before - 1),
		"人数变化后图标数字同步更新")


func _test_chase_suppression() -> void:
	if _village == null or _ally == null or _castle == null:
		return

	var settlement_panel := _map.find_child("SettlementPanel", true, false) as PanelContainer
	var party_panel := _map.find_child("PartyDialoguePanel", true, false) as PanelContainer
	_check(settlement_panel != null and party_panel != null, "地点与部队面板存在")
	if settlement_panel == null or party_panel == null:
		return

	# 把无关部队移远，确保测试的是“路过”而非目标已经到达。
	_merchant.world_position = Vector2(2600.0, 1800.0)
	_merchant.target_position = _merchant.world_position
	_merchant.movement_state = PartyData.MovementState.IDLE
	_ally.world_position = Vector2(2500.0, 1700.0)
	_ally.target_position = _ally.world_position
	_ally.movement_state = PartyData.MovementState.IDLE

	# 普通寻路经过村庄：逐帧更新不会按距离自动打开地点面板。
	_player.focus_party_id = ""
	_player.world_position = _village.world_position
	_player.movement_state = PartyData.MovementState.MOVING
	_player.target_position = _village.world_position + Vector2(600.0, 0.0)
	_map.call("_process", 0.016)
	_check(not settlement_panel.visible, "正常移动经过村庄不打开地点界面")
	_check(
		str(_map.call("get_pending_settlement_interaction_id")).is_empty(),
		"普通移动不创建待交互地点"
	)

	# 追逐部队时经过村庄同样不打断当前行动。
	_player.focus_party_id = _merchant.party_id
	_map.call("_process", 0.016)
	_check(not settlement_panel.visible, "追击中经过村庄不打开地点界面")
	_check(not party_panel.visible, "追击中不自动打开无关部队对话")

	# 远距离点击村庄：只设置移动目标，不打开面板、不压入 ui_panel。
	_player.focus_party_id = ""
	_player.world_position = _village.world_position + Vector2(-600.0, 0.0)
	_player.target_position = _player.world_position
	_player.movement_state = PartyData.MovementState.IDLE
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	_map.call("handle_left_click", _village.world_position)
	_check(
		_player.target_position == _village.world_position,
		"远距离点击村庄设置移动目标"
	)
	_check(
		_player.movement_state == PartyData.MovementState.MOVING,
		"远距离点击村庄后开始移动"
	)
	_check(not settlement_panel.visible, "远距离点击村庄不立即打开面板")
	_check(
		not TimeManager.has_pause_reason(GameManager.PAUSE_REASON_UI_PANEL),
		"移动途中不压入地点面板暂停"
	)
	_check(
		str(_map.call("get_pending_settlement_interaction_id"))
			== _village.settlement_id,
		"记录待交互村庄"
	)

	# 模拟真正到达：只有停止且位于交互半径内才消费 pending 并打开面板。
	_player.world_position = _village.world_position
	_player.target_position = _village.world_position
	_player.movement_state = PartyData.MovementState.IDLE
	_map.call("_check_pending_settlement_interaction")
	_check(settlement_panel.visible, "到达村庄后打开地点面板")
	_check(
		str(_map.call("get_pending_settlement_interaction_id")).is_empty(),
		"到达后消费待交互状态"
	)
	_check(
		TimeManager.has_pause_reason(GameManager.PAUSE_REASON_UI_PANEL),
		"到达后压入地点面板暂停"
	)
	if settlement_panel.visible:
		var enter_button := _map.find_child(
			"SettlementEnterButton", true, false
		) as Button
		_check(enter_button != null and enter_button.visible, "村庄面板提供进入村庄入口")
		_check(
			_village.scene_path == SceneManager.VILLAGE_SCENE,
			"村庄关联原有独立场景配置"
		)
		_check(
			_castle.scene_path == SceneManager.CASTLE_SCENE,
			"城堡关联独立城堡场景"
		)
		var leave_button := _map.find_child(
			"SettlementLeaveButton", true, false
		) as Button
		if leave_button != null:
			leave_button.pressed.emit()

	# 城堡同样必须先移动再打开，并提供独立城堡入口。
	_player.world_position = _castle.world_position + Vector2(-600.0, 0.0)
	_player.target_position = _player.world_position
	_player.movement_state = PartyData.MovementState.IDLE
	_map.call("handle_left_click", _castle.world_position)
	_check(
		_player.target_position == _castle.world_position
			and _player.movement_state == PartyData.MovementState.MOVING,
		"远距离点击城堡先移动"
	)
	_check(not settlement_panel.visible, "远距离点击城堡不立即打开面板")
	_player.world_position = _castle.world_position
	_player.target_position = _castle.world_position
	_player.movement_state = PartyData.MovementState.IDLE
	_map.call("_check_pending_settlement_interaction")
	_check(settlement_panel.visible, "到达城堡后打开地点面板")
	if settlement_panel.visible:
		var enter_button := _map.find_child(
			"SettlementEnterButton", true, false
		) as Button
		_check(enter_button != null and enter_button.visible,
			"城堡面板提供进入城堡入口")
		if enter_button != null:
			_check(enter_button.text == "进入城堡", "城堡入口文字正确")
		var leave_button := _map.find_child(
			"SettlementLeaveButton", true, false
		) as Button
		if leave_button != null:
			leave_button.pressed.emit()

	# 主动点击目标部队后仍保留原对话逻辑；普通路过不再自动弹窗。
	# 目标若为领主部队，会进入领主对话面板而不是普通部队面板。
	_player.focus_party_id = _ally.party_id
	_player.movement_state = PartyData.MovementState.IDLE
	_ally.world_position = _player.world_position
	_map.call("_check_party_interaction")
	var encounter_panel := _map.find_child(
		"EncounterDialoguePanel", true, false
	) as EncounterDialoguePanel
	var dialogue_opened: bool = party_panel.visible \
		or (encounter_panel != null and encounter_panel.visible)
	_check(dialogue_opened, "主动点击目标部队后打开对话")
	if party_panel.visible:
		var leave_button := _map.find_child(
			"PartyLeaveButton", true, false
		) as Button
		if leave_button != null:
			leave_button.pressed.emit()
	elif encounter_panel != null and encounter_panel.visible:
		encounter_panel.close()


func _find_label_with_prefix(root: Node, prefix: String) -> Label:
	for child: Node in root.find_children("*", "Label", true, false):
		var label := child as Label
		if label != null and label.text.begins_with(prefix):
			return label
	return null


func _find_party(party_name: String) -> PartyData:
	for party: PartyData in _context.party_manager.get_all_parties():
		if party.party_name == party_name:
			return party
	return null


func _find_horse_specialty_village() -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement == null \
				or settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
			continue
		for item_id: String in settlement.village_specialty_item_ids:
			if _context.market_manager.is_mount_item(item_id):
				return settlement
	return null


func _find_settlement(display_name: String) -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement.display_name == display_name:
			return settlement
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[wm6] OK: %s" % message)
	else:
		_failed = true
		push_error("[wm6] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	if is_instance_valid(_map):
		_map.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
