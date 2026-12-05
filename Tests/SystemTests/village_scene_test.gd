extends Node
## 村庄场景测试：玩家表现、无武器、NPC 距离交互、对话关闭与越界倒计时。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . res://Tests/SystemTests/village_scene_test.tscn

var _failed: bool = false
var _context: WorldContext = null
var _village: VillageScene = null
var _player_unit: UnitData = null
var _equipment_before: Dictionary = {}
var _exit_signal_received: bool = false


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[village] 测试失败")
		get_tree().quit(1)
	else:
		print("[village] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)

	_context = WorldContext.new()
	_context.name = "VillageSceneTestContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return

	var village := _find_village()
	_check(village != null, "存在村庄")
	if village == null:
		return
	_check(not village.scene_path.is_empty(), "村庄关联场景配置")
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id
	GameManager.current_settlement_id = village.settlement_id

	var player_party := _context.get_player_party()
	for unit_id: String in player_party.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit != null and unit.is_player_character:
			_player_unit = unit
			break
	_check(_player_unit != null, "找到玩家角色")
	if _player_unit == null:
		return
	_equipment_before = _player_unit.equipment.duplicate(true)
	var unit_count_before: int = _context.unit_manager.get_all_units().size()

	var packed := load("res://Scenes/Village/village.tscn") as PackedScene
	_village = packed.instantiate() as VillageScene
	add_child(_village)
	await get_tree().process_frame
	await get_tree().process_frame

	var event_banner := _village.find_child(
		"ImportantEventBanner", true, false
	) as ImportantEventBanner
	_check(event_banner != null, "村庄场景挂载重要事件 TIPS")
	_check(_village.get_village_name() == village.display_name, "村庄名称来自地点数据")
	var name_label := _village.find_child("VillageNameLabel", true, false) as Label
	_check(name_label != null and name_label.text.contains(village.display_name),
		"界面显示村庄名称")

	var visual := _village.get_player_visual()
	_check(visual != null and visual.unit_data == _player_unit,
		"村庄复用玩家权威 UnitData")
	_check(visual != null and not visual.is_weapon_visible(),
		"村庄中玩家不显示武器")
	_check(_village.find_child("VillageElderVisual", true, false) != null,
		"村庄头人使用 UnitVisual 表现")

	await _test_world_log_panel_read_only()
	_test_interaction_range()
	await _test_dialogue_and_movement()
	_test_exit_countdown()

	_check(_player_unit.equipment == _equipment_before, "村庄不修改玩家装备数据")
	_check(_context.unit_manager.get_all_units().size() == unit_count_before,
		"村庄不复制或删除单位")
	_check(_player_unit.current_hp > 0, "玩家权威生命值未被村庄场景改写")


## 小场景复用大地图日志面板：位置/尺寸/折叠规则一致，显示日志但不接收鼠标交互。
func _test_world_log_panel_read_only() -> void:
	var panel := _village.get_world_log_panel()
	_check(panel != null, "村庄创建共用的世界日志面板")
	if panel == null:
		return
	_check(panel.is_collapsible(), "村庄日志沿用大地图折叠规则")
	_check(panel.is_collapsed(), "村庄日志默认处于折叠状态")
	_check(not panel.is_interaction_enabled(), "村庄日志禁用鼠标交互")
	_check(
		panel.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"村庄日志面板本身不拦截鼠标"
	)
	_check(is_equal_approx(panel.anchor_left, 0.0), "村庄日志锚定左侧")
	_check(is_equal_approx(panel.anchor_top, 1.0), "村庄日志锚定底部")
	_check(is_equal_approx(panel.anchor_bottom, 1.0), "村庄日志固定在左下角")
	_check(
		is_equal_approx(
			panel.offset_right - panel.offset_left,
			WorldLogPanel.PANEL_WIDTH
		),
		"村庄日志宽度与大地图一致"
	)
	_check(
		is_equal_approx(-panel.offset_bottom, WorldLogPanel.BOTTOM_MARGIN),
		"村庄日志底边距与大地图一致"
	)
	var title := panel.find_child("WorldLogTitle", true, false) as Label
	var scroll := panel.find_child("WorldLogScroll", true, false) as ScrollContainer
	var collapsed := panel.find_child(
		"WorldLogCollapsedText", true, false
	) as Label
	_check(
		title != null and scroll != null and collapsed != null,
		"村庄日志保留与大地图相同的节点结构"
	)
	_check(
		title != null and not title.visible
			and scroll != null and not scroll.visible
			and collapsed != null and collapsed.visible,
		"村庄日志折叠态显示事件文本而不隐藏内容"
	)
	if collapsed != null:
		_check(
			collapsed.get_theme_font_size("font_size")
				== UiTheme.scaled_font_size(WorldLogPanel.COLLAPSED_FONT_SIZE),
			"村庄日志折叠字体大小与大地图一致"
		)
		_check(
			collapsed.get_theme_color("font_color")
				== WorldLogPanel.TONE_NEUTRAL_COLOR,
			"村庄日志中性事件颜色与大地图一致"
		)
	var all_ignore: bool = true
	for node: Node in panel.find_children("*", "Control", true, false):
		var control := node as Control
		if control != null and control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			all_ignore = false
			break
	_check(all_ignore, "村庄日志所有子控件都不拦截鼠标")

	_context.world_log_manager.add_event(
		WorldLogEntry.EventType.OTHER, "村庄只读日志测试"
	)
	await get_tree().process_frame
	_check(
		panel.get_collapsed_text().contains("村庄只读日志测试"),
		"村庄日志继续接收数据并显示最新文本"
	)
	_check(
		panel.is_collapsed() and not title.visible and not scroll.visible,
		"日志更新后仍保持只读折叠状态"
	)


func _test_interaction_range() -> void:
	_check(_village.get_player_position().distance_to(_village.get_elder_position()) > 130.0,
		"默认出生点距离村庄头人较远")
	_check(not _village.try_interact_with_elder(), "距离不足时不能触发对话")
	_check(not _village.is_dialogue_open(), "距离不足时对话保持关闭")
	var panel := _village.get_dialogue_panel()
	_check(panel != null and is_equal_approx(panel.anchor_top, 1.0),
		"对话栏锚定在屏幕下方")


func _test_dialogue_and_movement() -> void:
	# 本段先验证“玩家家族不统治该村”的普通招呼，最后再验证统治家族招呼。
	var saved_house_id: String = _context.player_house_id
	_context.player_house_id = ""
	var dialogue_village := _find_village()
	var elder := dialogue_village.village_elder if dialogue_village != null else null
	_check(elder != null, "找到村庄头人数据")
	if elder != null:
		_check(
			not _context.character_discovery_manager.is_discovered(
				elder.elder_id
			),
			"对话前头人尚未被发现"
		)
	_village.set_player_position(_village.get_elder_position() + Vector2(-80.0, 40.0))
	_check(_village.try_interact_with_elder(), "靠近后可以打开对话")
	_check(_village.is_dialogue_open(), "对话界面打开")
	if elder != null:
		_check(
			_context.character_discovery_manager.is_discovered(elder.elder_id),
			"成功对话后发现头人"
		)
		var banner := _village.find_child(
			"ImportantEventBanner", true, false
		) as ImportantEventBanner
		_check(
			banner != null and banner.get_display_text() == "发现新人物！",
			"首次对话在村庄场景显示发现 TIPS"
		)
		_check(
			_log_has_text(
				"你新结识了%s的头人%s"
					% [dialogue_village.display_name, elder.display_name]
			),
			"首次发现写入头人身份日志"
		)

	var speaker := _village.find_child(
		"VillageDialogueSpeakerLabel", true, false
	) as Label
	var text_label := _village.find_child(
		"VillageDialogueTextLabel", true, false
	) as Label
	var choice_list := _village.find_child(
		"VillageDialogueChoiceList", true, false
	) as VBoxContainer
	var leave_choice: Button = null
	var last_choice: Button = null
	if choice_list != null:
		for child: Node in choice_list.get_children():
			if child is Button:
				last_choice = child as Button
				if last_choice.text == "谢谢你，我要走了":
					leave_choice = last_choice
	var village := _find_village()
	var expected_elder_name: String = "%s头人" % _village.get_village_name()
	if village != null and village.village_elder != null \
			and not village.village_elder.display_name.is_empty():
		expected_elder_name = village.village_elder.display_name
	_check(
		speaker != null and speaker.text == expected_elder_name,
		"对话显示 NPC 的持久化姓名"
	)
	_check(
		text_label != null
			and text_label.text == "我是%s的头人，有什么事情吗"
				% _village.get_village_name(),
		"玩家家族不统治该村时使用普通招呼"
	)
	var identity_label := _village.find_child(
		"VillageDialogueIdentityLabel", true, false
	) as Label
	var portrait := _village.find_child(
		"VillageDialoguePortrait", true, false
	) as EncounterPortrait
	_check(
		identity_label != null
			and identity_label.text == "%s的头人" % _village.get_village_name(),
		"头人对话显示身份介绍"
	)
	_check(
		portrait != null and portrait.has_leader_visual(),
		"头人对话显示当前 NPC 人物贴图"
	)
	_check(
		portrait != null
			and is_equal_approx(portrait.get_content_offset_y(), -100.0),
		"头人对话人物贴图上移 40 像素"
	)
	_check(leave_choice != null, "保留原有离开对话选项")
	_check(last_choice != null and last_choice == leave_choice,
		"离开对话选项位于所有交互选项最后")

	var position_before: Vector2 = _village.get_player_position()
	_village.set_test_input(Vector2.RIGHT, true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(
		_village.get_player_position().is_equal_approx(position_before),
		"对话期间玩家不能移动"
	)

	if leave_choice != null:
		leave_choice.pressed.emit()
	await get_tree().process_frame
	_check(not _village.is_dialogue_open(), "点击离开选项后关闭对话")

	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(
		_village.get_player_position().x > position_before.x,
		"关闭对话后恢复移动"
	)
	_village.set_test_input(Vector2.ZERO, false)

	var village_data := _find_village()
	if village_data != null and not village_data.owner_house_id.is_empty():
		_context.player_house_id = village_data.owner_house_id
		_check(
			_village.try_interact_with_elder(),
			"玩家家族统治该村时可再次打开头人对话"
		)
		var ruler_greeting := _village.find_child(
			"VillageDialogueTextLabel", true, false
		) as Label
		_check(
			ruler_greeting != null
				and ruler_greeting.text == "大人，我是%s村的头人，有何吩咐"
					% _village.get_village_name(),
			"玩家家族统治该村时使用专属招呼"
		)
		_village.call("_close_dialogue")
		await get_tree().process_frame
	_context.player_house_id = saved_house_id


func _test_exit_countdown() -> void:
	_village.set_auto_return_enabled(false)
	_village.set_player_position(Vector2(40.0, 900.0))
	_village.advance_exit_countdown(1.0)
	_check(_village.get_exit_countdown() > 0.9, "越界后开始倒计时")
	var exit_label := _village.find_child("VillageExitLabel", true, false) as Label
	_check(exit_label != null and exit_label.text.contains("离开村庄"),
		"界面显示离开倒计时")

	# 返回可活动区域后取消倒计时。
	_village.set_player_position(Vector2(300.0, 900.0))
	_village.advance_exit_countdown(0.1)
	_check(is_zero_approx(_village.get_exit_countdown()), "返回边界内取消倒计时")

	# 长按 TAB 不要求站在边缘；松开立即取消。
	_village.set_test_tab_hold(true)
	_village.advance_tab_exit(0.5)
	_check(
		_village.get_tab_hold_progress() > 0.4
			and not _village.is_returning_to_world(),
		"村庄长按 TAB 显示进度且尚未返回"
	)
	_village.set_test_tab_hold(false)
	_village.advance_tab_exit(0.1)
	_check(
		is_zero_approx(_village.get_tab_hold_progress()),
		"村庄松开 TAB 立即取消返回"
	)

	_village.exit_requested.connect(_on_village_exit_requested)

	_village.set_player_position(Vector2(40.0, 900.0))
	_village.advance_exit_countdown(5.1)
	_check(_exit_signal_received, "连续越界 5 秒触发离开请求")
	_check(_village.is_returning_to_world(), "触发后进入返回状态")


func _on_village_exit_requested() -> void:
	_exit_signal_received = true


func _log_has_text(needle: String) -> bool:
	if _context == null:
		return false
	for entry: WorldLogEntry in _context.world_log_manager.get_entries():
		if entry != null and entry.text.contains(needle):
			return true
	return false


func _find_village() -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement.settlement_type == SettlementData.SettlementType.VILLAGE:
			return settlement
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[village] OK: %s" % message)
	else:
		_failed = true
		push_error("[village] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	GameManager.current_settlement_id = ""
	GameManager.pending_settlement_latch_id = ""
	if is_instance_valid(_village):
		_village.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
