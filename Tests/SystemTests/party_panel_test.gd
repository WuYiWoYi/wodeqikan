extends Node
## 大地图部队管理面板测试：入口、概览、成员列表、详情切换、履历与暂停恢复。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . res://Tests/SystemTests/party_panel_test.tscn

var _failed: bool = false
var _context: WorldContext = null
var _map: Node = null
var _player: PartyData = null
var _panel: PartyPanel = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[partyui] 测试失败")
		get_tree().quit(1)
	else:
		print("[partyui] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)

	_context = WorldContext.new()
	_context.name = "PartyPanelTestContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")

	_player = _context.get_player_party()
	_check(_player != null, "玩家部队存在")
	if _player == null:
		return
	_check(
		_player.member_unit_ids.size() == WorldInitializer.PLAYER_TOTAL_MEMBER_COUNT,
		"玩家初始兵力完整"
	)

	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id

	var packed_map := load("res://Scenes/WorldMap/world_map.tscn") as PackedScene
	_map = packed_map.instantiate()
	add_child(_map)
	await get_tree().process_frame
	await get_tree().process_frame

	await _test_open_and_overview()
	await _test_member_list_and_switch()
	await _test_removed_management_controls()
	await _test_history_section()
	await _test_preview()
	await _test_member_sorting()
	await _test_invalid_member_reference()
	await _test_close_and_pause_stack()


func _test_open_and_overview() -> void:
	var button := _map.find_child("PartyButton", true, false) as Button
	_check(button != null, "大地图存在部队按钮")
	if button == null:
		return

	TimeManager.set_base_world_speed(TimeManager.SPEED_DOUBLE)
	TimeManager.clear_pauses()
	button.pressed.emit()
	await get_tree().process_frame

	_panel = _map.find_child("PartyPanel", true, false) as PartyPanel
	_check(_panel != null and _panel.visible, "点击部队按钮打开面板")
	if _panel == null or not _panel.visible:
		return
	_check(is_zero_approx(TimeManager.get_effective_world_scale()), "面板打开时世界暂停")
	_check(
		is_equal_approx(TimeManager.get_base_world_speed(), TimeManager.SPEED_DOUBLE),
		"打开面板不修改基础倍率"
	)
	_check(
		not bool(_map.call("request_player_move", Vector2(900.0, 700.0))),
		"面板打开时地图点击被拦截"
	)

	var title := _panel.find_child("PartyPanelTitle", true, false) as Label
	var counts := _panel.find_child("PartyPanelClassCounts", true, false) as Label
	var wage_label := _panel.find_child("PartyPanelWageLabel", true, false) as Label
	var member_header := _panel.find_child("PartyPanelMemberHeader", true, false) as Label
	var prisoner_header := _panel.find_child("PartyPanelPrisonerHeader", true, false) as Label
	_check(title != null and title.text == "部队", "顶部标题只显示“部队”")
	_check(counts != null, "显示兵种数量")
	_check(wage_label != null and wage_label.text.contains("每日工资："), "单独显示每日工资")
	_check(
		member_header != null
			and member_header.text == "士兵（%d）" % _player.member_unit_ids.size(),
		"士兵标题显示总人数"
	)
	_check(
		prisoner_header != null
			and prisoner_header.text == "俘虏（%d）" % _player.prisoner_unit_ids.size(),
		"俘虏标题显示总人数"
	)

	var expected_counts := _expected_class_counts()
	if counts != null:
		_check(
			counts.text.contains("步兵：%d" % expected_counts["infantry"]),
			"步兵数量与实际兵种一致"
		)
		_check(
			counts.text.contains("远程：%d" % expected_counts["ranged"]),
			"远程数量与实际兵种一致"
		)
		_check(
			counts.text.contains("骑兵：%d" % expected_counts["cavalry"]),
			"骑兵数量与实际兵种一致"
		)
	_check(
		wage_label != null
			and wage_label.text == "每日工资：%d" % _context.party_manager.get_total_wage(
				_player.party_id
			),
		"每日工资与 PartyManager 汇总一致"
	)
	_check(
		_panel.find_child("PartyPanelNameLabel", true, false) == null,
		"删除重复的部队名称概览"
	)
	_check(
		_panel.find_child("PartyPanelSpeedLabel", true, false) == null,
		"删除重复的移动速度概览"
	)


func _test_member_list_and_switch() -> void:
	if _panel == null:
		return
	var list := _panel.find_child("PartyMemberList", true, false) as GridContainer
	_check(list != null, "存在士兵列表")
	if list == null:
		return
	_check(list.columns == 2, "士兵列表使用双列排列")
	_check(list.get_child_count() == _player.member_unit_ids.size(), "列表人数与 PartyData 一致")
	var prisoner_list := _panel.find_child("PartyPrisonerList", true, false) as GridContainer
	_check(
		prisoner_list != null and prisoner_list.columns == 2,
		"俘虏列表使用双列排列"
	)

	var seen: Dictionary = {}
	for child: Node in list.get_children():
		var item := child as PartyMemberItem
		_check(item != null, "列表项类型正确")
		if item != null:
			_check(not seen.has(item.unit_id), "同一士兵只显示一次")
			seen[item.unit_id] = true
	_check(seen.size() == _player.member_unit_ids.size(), "列表人数与 PartyData 一致")

	var displayed_ids: Array[String] = _panel.get_displayed_member_ids()
	var player_id: String = ""
	for unit_id: String in _player.member_unit_ids:
		var member := _context.unit_manager.get_unit(unit_id)
		if member != null and member.is_player_character:
			player_id = unit_id
			break
	_check(
		not displayed_ids.is_empty() and displayed_ids[0] == player_id,
		"玩家角色固定显示在第一位"
	)
	var first_id: String = displayed_ids[0] if not displayed_ids.is_empty() \
		else _player.member_unit_ids[0]
	var first_unit := _context.unit_manager.get_unit(first_id)
	_check(_panel.get_selected_unit_id() == first_id, "默认选中第一名士兵")

	var first_item := _panel.find_child("MemberItem_%s" % first_id, true, false) as PartyMemberItem
	_check(first_item != null, "第一名士兵列表项存在")
	if first_item != null:
		var member_name := first_item.find_child("MemberName", true, false) as Label
		var member_exp := first_item.find_child("MemberCombatExperience", true, false) as Label
		var member_hp_bar: PartyHpBar = first_item.get_hp_bar()
		_check(
			member_name != null and member_name.text == first_unit.display_name,
			"玩家角色第一行只显示姓名"
		)
		_check(member_name != null and not member_name.text.contains(" - "), "玩家不显示兵种后缀")
		_check(
			member_exp != null
				and member_exp.text == CombatExperience.tier_name_for_level(
					first_unit.level
				),
			"列表显示战斗经验称号"
		)
		_check(member_hp_bar != null, "列表显示生命血条")
		if member_hp_bar != null:
			_check(
				member_hp_bar.get_text() == "%d/%d" % [
					first_unit.current_hp, first_unit.max_hp
				],
				"血条文本显示当前/最大生命值"
			)
			_check(
				is_equal_approx(
					member_hp_bar.get_ratio(),
					float(first_unit.current_hp) / float(maxi(1, first_unit.max_hp))
				),
				"血条比例与当前生命值一致"
			)
			var hp_before: int = first_unit.current_hp
			first_unit.current_hp = maxi(0, hp_before - 1)
			await get_tree().process_frame
			_check(
				member_hp_bar.get_text() == "%d/%d" % [
					first_unit.current_hp, first_unit.max_hp
				]
					and is_equal_approx(
						member_hp_bar.get_ratio(),
						float(first_unit.current_hp)
							/ float(maxi(1, first_unit.max_hp))
					),
				"生命值变化时血条与文本同步更新"
			)
			first_unit.current_hp = hp_before
			await get_tree().process_frame
		_check(first_item.find_child("MemberStats", true, false) == null, "缩略项不显示详细属性")
		_check(first_item.find_child("MemberClass", true, false) == null, "缩略项不重复兵种控件")
		_check(first_item.get_thumbnail() != null, "列表保留头像缩略图")

	var detail_name := _panel.find_child("DetailUnitName", true, false) as Label
	var detail_class := _panel.find_child("DetailUnitClass", true, false) as Label
	var detail_combat_exp := _panel.find_child("DetailCombatExperience", true, false) as Label
	var detail_wage := _panel.find_child("DetailWage", true, false) as Label
	var detail_hp := _panel.find_child("DetailHp", true, false) as Label
	var detail_attack := _panel.find_child("DetailAttack", true, false) as Label
	var detail_interval := _panel.find_child("DetailAttackInterval", true, false) as Label
	var detail_speed := _panel.find_child("DetailMoveSpeed", true, false) as Label
	var detail_range := _panel.find_child("DetailAttackRange", true, false) as Label
	_check(detail_name != null and detail_name.text == first_unit.display_name, "默认显示第一名士兵名称")
	var first_config := _context.unit_manager.get_unit_config(first_unit.config_id)
	_check(
		detail_class != null and first_config != null
			and detail_class.text == "%s（%s）" % [
				first_config.display_name,
				UnitConfig.tier_rank_name(first_config.tier)
			],
		"兵种名称与兵种等级正确"
	)
	_check(
		detail_combat_exp != null and first_config != null
			and detail_combat_exp.text == _expected_combat_exp_text(first_unit, first_config),
		"战斗经验等级与经验进度正确"
	)
	_check(
		detail_wage != null and detail_wage.text == "每日工资：%d" % maxi(0, first_unit.wage),
		"详情显示该士兵实际工资"
	)
	_check(_panel.find_child("DetailUnitClassType", true, false) == null, "删除重复兵种类型行")
	_check(_panel.find_child("DetailTier", true, false) == null, "兵种等级不另起重复行")
	_check(_panel.find_child("DetailLevel", true, false) == null, "详情不显示数值等级")
	_check(_panel.find_child("DetailExp", true, false) == null, "详情不显示独立经验数值行")
	_check(
		_panel.find_child("DetailExpProgress", true, false) == null,
		"详情不重复创建经验进度条"
	)
	_check(
		detail_hp != null and detail_hp.text.contains("%d / %d" % [first_unit.current_hp, first_unit.max_hp]),
		"HP 显示正确"
	)
	_check(detail_attack != null and detail_attack.text.contains(str(first_unit.attack)), "攻击显示正确")
	_check(
		detail_interval != null
			and detail_interval.text.contains("%.2f" % first_unit.attack_interval),
		"攻击间隔显示正确"
	)
	_check(
		detail_speed != null
			and detail_speed.text.contains("%.1f" % first_unit.move_speed),
		"移动速度显示正确"
	)
	_check(
		detail_range != null
			and detail_range.text.contains("%.1f" % first_unit.attack_range),
		"攻击距离显示正确"
	)

	var second_id: String = ""
	for unit_id: String in _player.member_unit_ids:
		var member := _context.unit_manager.get_unit(unit_id)
		if member != null and not member.is_player_character:
			second_id = unit_id
			break
	var second_item := _panel.find_child("MemberItem_%s" % second_id, true, false) as PartyMemberItem
	_check(second_item != null, "普通士兵列表项存在")
	if second_item != null:
		second_item.pressed.emit()
		await get_tree().process_frame
		var second_unit := _context.unit_manager.get_unit(second_id)
		var second_config := _context.unit_manager.get_unit_config(second_unit.config_id)
		var second_name := second_item.find_child("MemberName", true, false) as Label
		_check(_panel.get_selected_unit_id() == second_id, "点击后切换选中士兵")
		_check(detail_name.text == second_unit.display_name, "详情切换到选中士兵")
		_check(second_item.is_selected(), "选中项有选中状态")
		_check(
			second_name != null and second_config != null
				and second_name.text == "%s - %s" % [
					second_unit.display_name, second_config.display_name
				],
			"普通士兵显示姓名 - 兵种"
		)

	var third_id: String = _player.member_unit_ids[2]
	var third_item := _panel.find_child("MemberItem_%s" % third_id, true, false) as PartyMemberItem
	if third_item != null:
		third_item.pressed.emit()
		await get_tree().process_frame


## 面板已移除装备与兵种晋升操作；坐骑管理保留装备/卸下入口。
func _test_removed_management_controls() -> void:
	if _panel == null:
		return
	_check(
		_panel.find_child("DetailEquipmentManagement", true, false) == null,
		"详情不再显示装备管理区"
	)
	_check(
		_panel.find_child("DetailEquipment_WEAPON", true, false) == null
			and _panel.find_child("DetailEquipment_OFFHAND", true, false) == null
			and _panel.find_child("DetailEquipment_HEAD", true, false) == null
			and _panel.find_child("DetailEquipment_BODY", true, false) == null,
		"详情不再显示装备槽列表"
	)
	_check(
		_panel.find_child("DetailEquipButton_WEAPON", true, false) == null
			and _panel.find_child("DetailUnequipButton_WEAPON", true, false) == null,
		"详情不再提供换装/卸装按钮"
	)
	_check(
		_panel.find_child("DetailMountSection", true, false) != null
			and _panel.find_child("DetailUnequipMountButton", true, false) != null,
		"详情保留坐骑分区与卸下坐骑入口"
	)
	_check(
		_panel.find_child("DetailMountOption", true, false) != null
			and _panel.find_child("DetailEquipMountButton", true, false) != null,
		"详情提供装备坐骑入口"
	)
	_check(
		_panel.find_child("DetailPromotionSection", true, false) == null
			and _panel.find_child("DetailPromotionButton", true, false) == null,
		"详情不再提供兵种晋升入口"
	)

	# 底层装备系统保持可用：只移除本面板操作入口，不影响数据层与其他界面。
	var normal_id: String = ""
	for unit_id: String in _player.member_unit_ids:
		var candidate := _context.unit_manager.get_unit(unit_id)
		if candidate != null and not candidate.is_player_character \
				and not candidate.is_mercenary:
			normal_id = unit_id
			break
	_check(not normal_id.is_empty(), "找到用于数据层回归的普通士兵")
	if normal_id.is_empty():
		return
	var unit := _context.unit_manager.get_unit(normal_id)
	_check(
		_context.unit_manager.equip_item(normal_id, "weapon_sword_01"),
		"数据层装备系统仍然可用"
	)
	_check(
		str(unit.equipment.get("WEAPON", "")) == "weapon_sword_01",
		"数据层装备写入单位"
	)
	_check(
		_context.unit_manager.unequip_slot_to_holder(
			normal_id, "WEAPON", _context.player_profile
		),
		"数据层卸装系统仍然可用"
	)
	_panel.refresh()
	await get_tree().process_frame


## 履历分区必须独立存在，只展示已持久化的真实数据；缺失时显示“暂无记录”。
func _test_history_section() -> void:
	if _panel == null:
		return
	var normal_id: String = ""
	for unit_id: String in _player.member_unit_ids:
		var candidate := _context.unit_manager.get_unit(unit_id)
		if candidate != null and not candidate.is_player_character:
			normal_id = unit_id
			break
	_check(not normal_id.is_empty(), "找到用于履历测试的士兵")
	if normal_id.is_empty():
		return
	await _select_member(normal_id)

	var history := _panel.find_child("DetailHistory", true, false) as Label
	var history_section := _panel.find_child(
		"DetailHistorySection", true, false
	) as VBoxContainer
	var history_title := _panel.find_child(
		"DetailHistoryTitle", true, false
	) as Label
	_check(history_section != null and history_section.visible, "详情存在独立的士兵履历分区")
	_check(history_title != null and history_title.text == "士兵履历", "履历分区标题正确")
	_check(history != null, "履历分区包含文本")
	if history == null:
		return
	# 初始测试单位没有真实征召记录：显示“暂无记录”，不伪造历史。
	_check(history.text == "暂无记录。", "缺少履历数据时显示暂无记录")

	var settlement := _first_settlement()
	_check(settlement != null, "找到用于履历测试的地点")
	if settlement == null:
		return
	var unit := _context.unit_manager.get_unit(normal_id)
	var saved_world_time: float = TimeManager.world_elapsed_seconds
	TimeManager.world_elapsed_seconds = 48.0 * 10.0
	unit.joined_at_game_time = 48.0 * 9.0
	unit.recruit_source = "fief_recruitment"
	unit.recruit_settlement_id = settlement.settlement_id
	unit.battles_participated = 16
	unit.kills = 20
	_panel.refresh()
	await get_tree().process_frame
	await _select_member(normal_id)
	_check(history_section.visible, "有履历数据时显示履历分区")
	_check(history.text.contains(unit.display_name), "履历包含士兵姓名")
	_check(history.text.contains(settlement.display_name), "履历包含真实征召地点")
	_check(history.text.contains("采邑士兵"), "履历包含征召来源类型")
	_check(history.text.contains("跟随你1天"), "履历包含跟随玩家天数")
	_check(history.text.contains("参与战斗16场"), "履历包含参战场次")
	_check(history.text.contains("击杀敌方士兵20人"), "履历包含击杀数")
	_check(not history.text.contains("settlement_"), "履历不暴露内部地点 ID")

	# 切换到另一名士兵时不能读取到上一名士兵的履历。
	var other_id: String = ""
	for unit_id: String in _player.member_unit_ids:
		if unit_id == normal_id:
			continue
		var candidate := _context.unit_manager.get_unit(unit_id)
		if candidate != null:
			other_id = unit_id
			break
	if not other_id.is_empty():
		await _select_member(other_id)
		_check(
			not history.text.contains("参与战斗16场")
				and not history.text.contains("击杀敌方士兵20人"),
			"切换士兵后履历不串位"
		)

	# 恢复测试数据，避免影响后续排序与预览测试。
	unit.joined_at_game_time = 0.0
	unit.recruit_source = ""
	unit.recruit_settlement_id = ""
	unit.battles_participated = 0
	unit.kills = 0
	TimeManager.world_elapsed_seconds = saved_world_time
	_panel.refresh()
	await get_tree().process_frame
	await _select_member(normal_id)
	_check(history.text == "暂无记录。", "清除数据后不保留虚构履历")


func _select_member(unit_id: String) -> void:
	var item := _panel.find_child(
		"MemberItem_%s" % unit_id, true, false
	) as PartyMemberItem
	if item != null:
		item.pressed.emit()
		await get_tree().process_frame


func _first_settlement() -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement != null:
			return settlement
	return null


func _expected_class_counts() -> Dictionary:
	var result := {"infantry": 0, "ranged": 0, "cavalry": 0}
	for unit_id: String in _player.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit == null:
			continue
		var config := _context.unit_manager.get_unit_config(unit.config_id)
		if config == null:
			continue
		match config.unit_class:
			UnitConfig.UnitClass.RANGED:
				result["ranged"] += 1
			UnitConfig.UnitClass.CAVALRY:
				result["cavalry"] += 1
			_:
				result["infantry"] += 1
	return result


func _expected_combat_exp_text(unit: UnitData, config: UnitConfig) -> String:
	var tier_name := CombatExperience.tier_name_for_level(unit.level)
	var required: int = config.exp_to_next_level(unit.level)
	if required <= 0:
		return "%s（EXP：已满级）" % tier_name
	return "%s（EXP：%d/%d）" % [tier_name, maxi(0, unit.exp), required]


func _test_preview() -> void:
	if _panel == null:
		return
	var preview := _panel.find_child("PreviewUnitVisual", true, false) as UnitVisual
	_check(preview != null, "士兵详情包含美术预览")
	_check(
		_panel.find_child("DetailPreviewTitle", true, false) == null,
		"详情不再显示美术预览标题"
	)
	if preview == null:
		return
	_check(preview.scale.x > 2.0, "详情美术预览图片已放大")
	_check(preview.get_human_visual() != null, "预览使用人物表现组")
	_check(preview.get_horse_visual() != null, "预览使用马匹表现组")
	_check(preview.has_part("Body"), "预览显示人物身体")

	# 显式选一名步兵，避免受前一个装备测试给选中单位装备马匹的影响。
	var foot_id: String = ""
	for unit_id: String in _player.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit != null and not unit.is_mounted:
			foot_id = unit_id
			break
	_check(not foot_id.is_empty(), "玩家部队存在步兵")
	var foot_item := _panel.find_child(
		"MemberItem_%s" % foot_id, true, false
	) as PartyMemberItem
	if foot_item != null:
		foot_item.pressed.emit()
		await get_tree().process_frame
		_check(preview.unit_data != null and preview.unit_data.unit_id == foot_id,
			"步兵预览同步到选中士兵")
		_check(preview.get_horse_visual().visible == false, "步兵预览不显示马匹部件")
		_check(preview.get_part("FootShadow").is_visible_in_tree(), "步兵预览显示人物影子")

		# 预览复用 UnitVisual 的待机动画，而不是静态贴图。
		var foot_upper: Node2D = preview.get_human_visual().get_upper_body()
		var idle_rotation_before: float = foot_upper.rotation
		var idle_bob_before: float = foot_upper.position.y
		await get_tree().create_timer(0.6).timeout
		_check(
			absf(angle_difference(foot_upper.rotation, idle_rotation_before)) > 0.001
				or absf(foot_upper.position.y - idle_bob_before) > 0.05,
			"步兵 UI 预览播放待机动画"
		)

	var mounted_id: String = ""
	var fallback_mounted_id: String = ""
	for unit_id: String in _player.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit == null or not unit.is_mounted:
			continue
		if fallback_mounted_id.is_empty():
			fallback_mounted_id = unit_id
		if unit.config_id == "infantry_trained":
			mounted_id = unit_id
			break
	if mounted_id.is_empty():
		mounted_id = fallback_mounted_id
	_check(not mounted_id.is_empty(), "玩家部队存在骑乘士兵")
	if mounted_id.is_empty():
		return

	var mounted_item := _panel.find_child(
		"MemberItem_%s" % mounted_id, true, false
	) as PartyMemberItem
	_check(mounted_item != null, "列表包含骑乘士兵")
	if mounted_item == null:
		return
	var unit_count_before: int = _context.unit_manager.get_all_units().size()
	var mount_stock_before: int = _context.player_profile.get_item_count("mount_horse_01")
	var mounted_unit := _context.unit_manager.get_unit(mounted_id)
	var hp_before: int = mounted_unit.current_hp
	var equipment_before: Dictionary = mounted_unit.equipment.duplicate(true)

	mounted_item.pressed.emit()
	await get_tree().process_frame
	_check(_panel.get_selected_unit_id() == mounted_id, "切换到骑乘士兵")
	_check(preview.unit_data != null and preview.unit_data.unit_id == mounted_id,
		"预览同步到选中士兵")
	_check(preview.get_horse_visual().visible, "骑兵预览显示马匹表现组")
	_check(preview.get_part("MountBody").is_visible_in_tree(), "骑兵预览显示马身")
	_check(preview.get_part("MountSaddle").is_visible_in_tree(), "骑兵预览显示马鞍")
	_check(not preview.get_part("FootShadow").visible, "骑兵预览隐藏人物影子")
	_check(preview.get_part("MountShadow").is_visible_in_tree(), "骑兵预览显示骑马影子")
	_check(preview.get_part("LegLeft").is_visible_in_tree(), "骑兵预览保留人体双腿")
	_check(
		is_equal_approx(
			preview.get_human_visual().position.y,
			-15.0 + preview.get_horse_visual().get_body_offset_y()
		),
		"骑兵预览人物跟随马身起伏并保持 15 像素基础偏移"
	)
	_check(
		is_equal_approx(preview.get_human_visual().position.x, 3.0),
		"骑兵预览人物相对马匹向右偏移 3 像素"
	)

	# 骑乘预览播放马匹/骑手待机动画，且两者周期同步。
	var horse_rig: Node2D = preview.get_horse_visual().get_body_rig()
	var horse_bob_before: float = horse_rig.position.y
	var mounted_upper: Node2D = preview.get_human_visual().get_upper_body()
	var rider_bob_before: float = mounted_upper.position.y
	await get_tree().create_timer(0.6).timeout
	_check(
		absf(horse_rig.position.y - horse_bob_before) > 0.1,
		"骑兵 UI 预览播放马匹待机起伏"
	)
	_check(
		is_equal_approx(
			preview.get_human_visual().position.y,
			-15.0 + horse_rig.position.y
		),
		"骑兵 UI 预览骑手整体跟随马身"
	)
	_check(
		absf(mounted_upper.position.y - rider_bob_before) > 0.05,
		"骑兵 UI 预览骑手同步待机起伏"
	)
	_check(
		mounted_upper.position.y * horse_rig.position.y >= -0.01,
		"骑兵预览的骑手与马身起伏方向一致"
	)

	_check(mounted_unit.current_hp == hp_before, "预览不修改真实单位 HP")
	_check(
		mounted_unit.equipment.get("MOUNT", "") == equipment_before.get("MOUNT", ""),
		"预览不修改真实装备"
	)
	_check(
		_context.unit_manager.get_all_units().size() == unit_count_before,
		"预览不创建真实单位"
	)
	_check(
		_context.player_profile.get_item_count("mount_horse_01") == mount_stock_before,
		"预览不消耗马匹库存"
	)

	if foot_item != null:
		foot_item.pressed.emit()
		await get_tree().process_frame
		_check(preview.get_horse_visual().visible == false, "切回步兵后预览恢复步兵外观")
		_check(preview.get_part("FootShadow").is_visible_in_tree(), "切回步兵后显示人物影子")

	# 反复切换不累积预览部件/节点。
	var human_child_count: int = preview.get_human_visual().get_child_count()
	var horse_child_count: int = preview.get_horse_visual().get_child_count()
	for i: int in range(4):
		if mounted_item != null:
			mounted_item.pressed.emit()
			await get_tree().process_frame
		if foot_item != null:
			foot_item.pressed.emit()
			await get_tree().process_frame
	_check(
		preview.get_human_visual().get_child_count() == human_child_count,
		"反复切换不累积人物预览节点"
	)
	_check(
		preview.get_horse_visual().get_child_count() == horse_child_count,
		"反复切换不累积马匹预览节点"
	)


## 列表排序：玩家固定首位，其余按经验/等级独立升降序；
## 排序只改变显示顺序，操作仍按 unit_id 绑定，成员数据顺序不变。
func _test_member_sorting() -> void:
	if _panel == null:
		return
	var sort_option := _panel.find_child(
		"PartySortModeOption", true, false
	) as OptionButton
	var direction_button := _panel.find_child(
		"PartySortDirectionButton", true, false
	) as Button
	_check(sort_option != null and direction_button != null, "士兵列表存在排序方式与方向控件")
	if sort_option == null or direction_button == null:
		return

	var player_id: String = ""
	var original_ids: Array[String] = _player.member_unit_ids.duplicate()
	var non_player_ids: Array[String] = []
	for unit_id: String in original_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit == null:
			continue
		if unit.is_player_character:
			player_id = unit_id
		else:
			non_player_ids.append(unit_id)
	_check(not player_id.is_empty(), "排序测试找到玩家角色")
	_check(non_player_ids.size() >= 3, "排序测试需要至少三名普通士兵")
	if player_id.is_empty() or non_player_ids.size() < 3:
		return

	var player_unit := _context.unit_manager.get_unit(player_id)
	if player_unit != null:
		# 玩家数值最低，确保“固定首位”不是碰巧按数值排到第一。
		player_unit.exp = 0
		player_unit.level = 1

	var tier_config_ids: Array[String] = [
		"infantry_militia", "infantry_trained", "infantry_veteran"
	]
	var original_configs: Dictionary = {}
	var region_by_id: Dictionary = {}
	for index: int in range(non_player_ids.size()):
		var unit := _context.unit_manager.get_unit(non_player_ids[index])
		if unit == null:
			continue
		original_configs[unit.unit_id] = unit.config_id
		unit.exp = (index + 1) * 100
		# 兵种等级与经验无关；循环使用 1/2/3 级配置验证独立排序。
		var config_id: String = tier_config_ids[index % tier_config_ids.size()]
		unit.config_id = config_id
		var config := _context.unit_manager.get_unit_config(config_id)
		region_by_id[unit.unit_id] = config.tier if config != null else 0
	_panel.refresh()
	await get_tree().process_frame

	var expected_exp_asc: Array[String] = non_player_ids.duplicate()
	var expected_exp_desc: Array[String] = non_player_ids.duplicate()
	expected_exp_desc.reverse()
	var expected_tier_asc := _expected_order(non_player_ids, region_by_id, false)
	var expected_tier_desc := _expected_order(non_player_ids, region_by_id, true)

	sort_option.item_selected.emit(0)
	if _panel.is_sort_descending():
		direction_button.pressed.emit()
	_check(
		_panel.get_sort_mode() == PartyPanel.SortMode.EXPERIENCE
			and not _panel.is_sort_descending(),
		"按经验升序状态明确"
	)
	_check_displayed_order(player_id, expected_exp_asc, "按经验升序")

	direction_button.pressed.emit()
	_check(_panel.is_sort_descending(), "方向按钮切换为降序")
	_check_displayed_order(player_id, expected_exp_desc, "按经验降序")

	sort_option.item_selected.emit(1)
	_check(_panel.get_sort_mode() == PartyPanel.SortMode.LEVEL, "切换为按兵种等级排序")
	_check_displayed_order(player_id, expected_tier_desc, "按兵种等级降序")
	direction_button.pressed.emit()
	_check_displayed_order(player_id, expected_tier_asc, "按兵种等级升序")
	_check(
		_player.member_unit_ids == original_ids,
		"排序不修改 PartyData 成员顺序与成员列表"
	)

	# 兵种等级变化后立即重建列表；玩家仍然固定在首位。
	var changed_id: String = non_player_ids[0]
	var changed_unit := _context.unit_manager.get_unit(changed_id)
	if changed_unit != null:
		changed_unit.config_id = "infantry_veteran"
	_panel.refresh()
	await get_tree().process_frame
	sort_option.item_selected.emit(1)
	if not _panel.is_sort_descending():
		direction_button.pressed.emit()
	var displayed_after_change := _panel.get_displayed_member_ids()
	_check(
		displayed_after_change.size() > 1
			and displayed_after_change[1] == changed_id,
		"兵种等级变化后排序立即反映新配置"
	)
	_check(displayed_after_change[0] == player_id, "数值变化后玩家仍固定首位")

	# 相同兵种等级/经验时保持原成员顺序，不随机跳动。
	for unit_id: String in non_player_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit != null:
			unit.exp = 500
			unit.config_id = "infantry_militia"
	_panel.refresh()
	await get_tree().process_frame
	sort_option.item_selected.emit(0)
	if _panel.is_sort_descending():
		direction_button.pressed.emit()
	_check_displayed_order(player_id, expected_exp_asc, "相同经验保持原成员顺序")

	# 点击排序后的某个条目仍按 unit_id 选中，不会误操作其他士兵。
	var target_id: String = expected_exp_asc[1]
	var target_item := _panel.find_child(
		"MemberItem_%s" % target_id, true, false
	) as PartyMemberItem
	_check(target_item != null, "排序后目标士兵条目存在")
	if target_item != null:
		target_item.pressed.emit()
		await get_tree().process_frame
		_check(_panel.get_selected_unit_id() == target_id, "排序后点击按士兵 ID 正确选中")
	_check(
		_player.member_unit_ids == original_ids,
		"排序后操作不修改部队成员顺序"
	)

	# 成员移除/重新加入后列表刷新，不保留旧条目。
	var removed_id: String = non_player_ids[-1]
	_check(
		_context.party_manager.remove_member(_player.party_id, removed_id),
		"测试准备：移除一名普通士兵"
	)
	_panel.refresh()
	await get_tree().process_frame
	_check(
		_panel.find_child("MemberItem_%s" % removed_id, true, false) == null,
		"成员移除后从排序列表消失"
	)
	_check(
		_context.party_manager.add_member(_player.party_id, removed_id),
		"测试准备：重新加入该士兵"
	)
	_panel.refresh()
	await get_tree().process_frame
	_check(
		_panel.find_child("MemberItem_%s" % removed_id, true, false) != null,
		"成员重新加入后回到排序列表"
	)

	# 恢复测试修改的兵种配置，避免影响后续断言。
	for unit_id_value: Variant in original_configs:
		var unit := _context.unit_manager.get_unit(str(unit_id_value))
		if unit != null:
			unit.config_id = str(original_configs[unit_id_value])
	_panel.refresh()


## 测试侧稳定排序：metric 降/升序，同值按原成员顺序，再按 unit_id。
func _expected_order(
	ids: Array[String], metric_by_id: Dictionary, descending: bool
) -> Array[String]:
	var entries: Array[Dictionary] = []
	for index: int in range(ids.size()):
		entries.append({
			"id": ids[index],
			"index": index,
			"metric": int(metric_by_id.get(ids[index], 0)),
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var metric_a: int = int(a.get("metric", 0))
		var metric_b: int = int(b.get("metric", 0))
		if metric_a != metric_b:
			return metric_a > metric_b if descending else metric_a < metric_b
		var index_a: int = int(a.get("index", 0))
		var index_b: int = int(b.get("index", 0))
		if index_a != index_b:
			return index_a < index_b
		return str(a.get("id", "")) < str(b.get("id", ""))
	)
	var result: Array[String] = []
	for entry: Dictionary in entries:
		result.append(str(entry.get("id", "")))
	return result


func _check_displayed_order(
	player_id: String, expected_non_player: Array[String], label: String
) -> void:
	var displayed := _panel.get_displayed_member_ids()
	_check(
		not displayed.is_empty() and displayed[0] == player_id,
		"%s时玩家角色固定第一位" % label
	)
	var actual_non_player: Array[String] = []
	for index: int in range(1, displayed.size()):
		actual_non_player.append(displayed[index])
	_check(actual_non_player == expected_non_player, "%s顺序正确" % label)


func _test_invalid_member_reference() -> void:
	if _panel == null:
		return
	var valid_count: int = _player.member_unit_ids.size()
	_player.member_unit_ids.append("UNIT_999999")
	_panel.refresh()
	await get_tree().process_frame
	var list := _panel.find_child("PartyMemberList", true, false) as GridContainer
	_check(
		list != null and list.get_child_count() == valid_count,
		"无效成员引用不会导致 UI 崩溃"
	)
	_player.member_unit_ids.erase("UNIT_999999")
	_panel.refresh()


func _test_close_and_pause_stack() -> void:
	if _panel == null:
		return
	var close_button := _panel.find_child("PartyPanelCloseButton", true, false) as Button
	_check(close_button != null, "面板存在关闭按钮")
	if close_button == null:
		return

	close_button.pressed.emit()
	await get_tree().process_frame
	_check(not _panel.visible, "关闭后隐藏部队面板")
	var hidden_preview := _panel.find_child("PreviewUnitVisual", true, false) as UnitVisual
	if hidden_preview != null and hidden_preview.unit_data != null:
		var hidden_upper: Node2D = hidden_preview.get_human_visual().get_upper_body()
		var hidden_rotation_before: float = hidden_upper.rotation
		await get_tree().create_timer(0.4).timeout
		_check(
			is_equal_approx(hidden_upper.rotation, hidden_rotation_before),
			"面板隐藏后预览不再推进待机动画"
		)
	_check(
		is_equal_approx(TimeManager.get_effective_world_scale(), TimeManager.SPEED_DOUBLE),
		"关闭后恢复此前基础倍率"
	)
	_check(
		is_equal_approx(TimeManager.get_base_world_speed(), TimeManager.SPEED_DOUBLE),
		"关闭后基础倍率保持不变"
	)

	TimeManager.push_pause(&"party_panel_test_hold")
	var button := _map.find_child("PartyButton", true, false) as Button
	button.pressed.emit()
	await get_tree().process_frame
	_check(_panel.visible, "存在其他暂停原因时仍可打开")
	_check(is_zero_approx(TimeManager.get_effective_world_scale()), "其他暂停原因保持生效")
	close_button.pressed.emit()
	await get_tree().process_frame
	_check(is_zero_approx(TimeManager.get_effective_world_scale()), "关闭面板不清除其他暂停原因")
	TimeManager.pop_pause(&"party_panel_test_hold")
	_check(
		is_equal_approx(TimeManager.get_effective_world_scale(), TimeManager.SPEED_DOUBLE),
		"移除其他暂停原因后恢复基础倍率"
	)


func _find_settlement(display_name: String) -> SettlementData:
	if _context == null:
		return null
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement != null and settlement.display_name == display_name:
			return settlement
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[partyui] OK: %s" % message)
	else:
		_failed = true
		push_error("[partyui] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	if is_instance_valid(_map):
		_map.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
