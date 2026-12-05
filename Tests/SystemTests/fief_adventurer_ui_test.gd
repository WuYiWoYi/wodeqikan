extends Node
## 阶段 7 UI 测试：村庄候选人 NPC/对话招募、离开清理、
## 大地图封地信息与采邑征召按钮、部队上方浮动提示。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/fief_adventurer_ui_test.tscn

## 测试夹具：以平民身份开局，再手工装配测试玩家家族与一处封地。
const TEST_VILLAGE_NAME: String = "埃克托"

var _failed: bool = false
var _context: WorldContext = null
var _village: VillageScene = null
var _map: Node = null
var _player_village: SettlementData = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[fiefui] 测试失败")
		get_tree().quit(1)
	else:
		print("[fiefui] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)

	_context = WorldContext.new()
	_context.name = "FiefAdventurerUiContext"
	add_child(_context)
	var catalog := IdentityCatalog.load_default()
	var commoner := catalog.get_identity("IDENTITY_DORAMAN_MERCENARY") \
		if catalog != null else null
	_check(commoner != null, "加载平民身份配置")
	_check(WorldInitializer.create_new_world(_context, commoner), "初始化世界")
	if not _context.is_valid_world():
		return
	_setup_test_player_family()
	_player_village = _find_settlement(TEST_VILLAGE_NAME)
	_check(_player_village != null, "找到玩家封地村庄")
	if _player_village == null:
		return
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id
	GameManager.current_settlement_id = _player_village.settlement_id
	_context.player_profile.gold = 10

	await _test_village_candidates()
	await _test_world_map_panel()


func _test_village_candidates() -> void:
	var packed := load("res://Scenes/Village/village.tscn") as PackedScene
	_village = packed.instantiate() as VillageScene
	add_child(_village)
	await get_tree().process_frame
	await get_tree().process_frame

	_check(
		_village.get_candidate_count() == 2,
		"村庄为每名候选人生成 NPC 表现"
	)
	_check(_village.get_world_log_panel() != null, "村庄显示共享世界日志面板")
	var candidate: AdventurerCandidateData = (
		_player_village.get_available_candidates()[0]
	)
	if candidate == null:
		_check(false, "存在可交互候选人")
		return
	_check(
		_village.get_candidate_visual(candidate.candidate_id) != null,
		"候选人 NPC 绑定权威候选人 ID"
	)
	_check(
		_village.get_candidate_position(candidate.candidate_id).distance_to(
			candidate.world_position
		) < 0.01,
		"候选人 NPC 使用持久化位置，而不是村庄根节点坐标"
	)
	# 同一村庄的候选人必须分散在各自位置上，不能全部叠在世界原点。
	var candidate_positions: Dictionary = {}
	var distinct_positions: bool = true
	for entry: AdventurerCandidateData in _player_village.adventurer_candidates:
		if entry == null:
			continue
		var entry_position: Vector2 = _village.get_candidate_position(
			entry.candidate_id
		)
		if candidate_positions.has(entry_position):
			distinct_positions = false
		candidate_positions[entry_position] = true
	_check(distinct_positions, "同村候选人 NPC 位置互不重叠")

	_village.set_player_position(
		_village.get_candidate_position(candidate.candidate_id) + Vector2(60.0, 0.0)
	)
	_check(
		_village.try_interact_with_candidate(candidate.candidate_id),
		"靠近候选人后可以打开对话"
	)
	_check(_village.is_dialogue_open(), "候选人对话打开")
	var adventurer_portrait := _village.find_child(
		"VillageDialoguePortrait", true, false
	) as EncounterPortrait
	_check(
		adventurer_portrait != null
			and is_equal_approx(adventurer_portrait.get_content_offset_y(), -100.0),
		"冒险者对话人物贴图上移 100 像素"
	)
	var choices: Array = _context.dialogue_manager.get_choices()
	_check(
		choices.size() >= 1
		and str((choices[0] as Dictionary).get("action", ""))
			== "recruit_adventurer",
		"对话提供统一招募动作"
	)
	var members_before: int = _context.get_player_party().member_unit_ids.size()
	var recruit_button := _village.find_child(
		"VillageDialogueChoice_0", true, false
	) as Button
	_check(recruit_button != null, "对话生成招募按钮")
	if recruit_button == null:
		return
	recruit_button.pressed.emit()
	await get_tree().process_frame
	_check(not _village.is_dialogue_open(), "招募后对话关闭")
	_check(
		_context.get_player_party().member_unit_ids.size() == members_before + 1,
		"UI 招募创建 1 个真实单位"
	)
	_check(
		candidate.status
			== AdventurerCandidateData.Status.RECRUITED_PENDING_DEPARTURE,
		"UI 招募更新候选人状态"
	)
	var name_label := _village.find_child(
		"AdventurerCandidateName_%s" % candidate.candidate_id, true, false
	) as Label
	_check(
		name_label != null and name_label.text.contains("已招募"),
		"已招募候选人在离开前仍保留并标记"
	)

	# 再次对话不再出现招募动作。
	_village.set_player_position(
		_village.get_candidate_position(candidate.candidate_id) + Vector2(60.0, 0.0)
	)
	_check(
		_village.try_interact_with_candidate(candidate.candidate_id),
		"已招募候选人仍可对话"
	)
	var second_choices: Array = _context.dialogue_manager.get_choices()
	var has_recruit_action: bool = false
	for value: Variant in second_choices:
		if value is Dictionary \
				and str((value as Dictionary).get("action", "")) \
					== "recruit_adventurer":
			has_recruit_action = true
	_check(not has_recruit_action, "重复对话不再提供招募选项")
	_village.call("_close_dialogue")

	var candidate_id: String = candidate.candidate_id
	_village.set_auto_return_enabled(false)
	_village.call("_request_exit")
	await get_tree().process_frame
	_check(
		_player_village.get_candidate(candidate_id) == null,
		"离开村庄后清理已招募候选人"
	)
	_check(
		_village.get_candidate_count() == 2
		and _village.get_candidate_visual(candidate_id) != null,
		"离开时只清理候选人数据，场景销毁前表现节点仍有效"
	)

	_village.queue_free()
	_village = null
	await get_tree().process_frame


func _test_world_map_panel() -> void:
	GameManager.pending_settlement_latch_id = _player_village.settlement_id
	var packed := load("res://Scenes/WorldMap/world_map.tscn") as PackedScene
	_map = packed.instantiate()
	add_child(_map)
	await get_tree().process_frame
	await get_tree().process_frame

	_map.call("_open_settlement", _player_village)
	await get_tree().process_frame
	var panel := _map.find_child("SettlementPanel", true, false) as PanelContainer
	_check(panel != null and panel.visible, "打开地点信息面板")
	var owner_label := _map.find_child(
		"SettlementOwnerLabel", true, false
	) as Label
	var family_label := _map.find_child(
		"SettlementFamilyLabel", true, false
	) as Label
	var stationed_box := _map.find_child(
		"SettlementStationedBox", true, false
	) as Control
	var population_label := _map.find_child(
		"SettlementPopulationLabel", true, false
	) as Label
	var prosperity_label := _map.find_child(
		"SettlementProsperityLabel", true, false
	) as Label
	var tax_label := _map.find_child("SettlementTaxLabel", true, false) as Label
	_check(owner_label == null, "建筑面板不再显示所有者")
	_check(family_label == null, "建筑面板不再显示所属家族")
	_check(stationed_box != null, "建筑面板顶部存在驻扎部队区域")
	_check(
		population_label != null
		and population_label.text.contains(
			"%d 户" % _player_village.households
		),
		"面板以户数显示人口"
	)
	# 繁荣度由户数随机派生，可能是小数；面板按一位小数显示，这里只校验整数部分。
	_check(
		prosperity_label != null
		and prosperity_label.text.begins_with(
			"%d" % int(_player_village.prosperity)
		),
		"面板显示繁荣度"
	)
	# 繁荣度与户数一致：始终附带带符号日变化预览，零变化也显示“（+0）”。
	var prosperity_delta: float = _player_village.prosperity_daily_change
	var expected_delta_text: String = "+0"
	if not is_zero_approx(prosperity_delta):
		expected_delta_text = (
			"%+d" % int(roundi(prosperity_delta))
			if is_zero_approx(prosperity_delta - roundf(prosperity_delta))
			else "%+.1f" % prosperity_delta
		)
	_check(
		prosperity_label != null
		and prosperity_label.text.ends_with("（%s）" % expected_delta_text),
		"繁荣度显示日变化预览"
	)
	_check(
		str(_map.call("_format_signed_prosperity_delta", 5.0)) == "+5"
			and str(_map.call("_format_signed_prosperity_delta", -3.0)) == "-3"
			and str(_map.call("_format_signed_prosperity_delta", 0.0)) == "+0",
		"繁荣度变化预览支持正增长、负增长与零变化"
	)
	_check(
		tax_label != null and tax_label.text.contains(
			GoldUtils.format(_player_village.tax_income_per_day)
		),
		"面板显示统一计算的税收"
	)
	var population_row := _map.find_child(
		"SettlementPopulationRow", true, false
	) as Control
	var prosperity_row := _map.find_child(
		"SettlementProsperityRow", true, false
	) as Control
	var food_row := _map.find_child(
		"SettlementFoodRow", true, false
	) as Control
	_check(population_row != null and prosperity_row != null and food_row != null,
		"人口、繁荣度与存粮使用图文混排行")
	var population_icon: TextureRect = null
	if population_row != null:
		population_icon = population_row.find_child(
			"Icon", true, false
		) as TextureRect
	var prosperity_icon: TextureRect = null
	if prosperity_row != null:
		prosperity_icon = prosperity_row.find_child(
			"Icon", true, false
		) as TextureRect
	_check(
		population_icon != null and population_icon.texture != null,
		"人口行使用统一人口图标"
	)
	_check(
		prosperity_icon != null and prosperity_icon.texture != null,
		"繁荣度行使用统一繁荣度图标"
	)
	# 悬浮说明使用独立提示面板，不再插入建筑信息面板内部。
	_check(
		_map.find_child("SettlementStatHintLabel", true, false) == null,
		"建筑面板内部不再插入悬浮说明"
	)
	_map.call("_on_settlement_stat_hover", "population", true, population_row)
	_check(
		bool(_map.call("is_settlement_stat_tooltip_visible")),
		"人口悬浮显示独立提示面板"
	)
	var population_text: String = str(
		_map.call("get_settlement_stat_tooltip_text")
	)
	_check(
		population_text.contains("户数：%d" % _player_village.households),
		"人口提示首行绑定当前户数"
	)
	_check(
		not population_text.contains("地点人口规模"),
		"人口提示不再显示无关解释文本"
	)
	_check(
		population_text.contains("自然增长 "),
		"人口提示逐项显示自然增长"
	)
	_check(
		population_text.contains("低繁荣度 -0"),
		"繁荣度影响为零时显示低繁荣度 -0"
	)
	_check(
		population_text.ends_with(
			"变化 %+d" % _player_village.household_daily_change
		),
		"人口提示末行为最终净变化"
	)
	_check(
		_count_divider_lines(population_text) == 2,
		"人口提示使用两条统一分割线"
	)
	# 使用受控明细验证高/低繁荣度来源文案（不改动实际结算）。
	var household_report_before: Dictionary = (
		_player_village.household_report.duplicate(true)
	)
	var household_daily_before: int = _player_village.household_daily_change
	_player_village.household_report = {
		"natural_growth": 1,
		"prosperity_dynamic": 2,
		"fief_recruitment": 1,
	}
	_player_village.household_daily_change = 4
	_map.call("_on_settlement_stat_hover", "population", true, population_row)
	var high_prosperity_text: String = str(
		_map.call("get_settlement_stat_tooltip_text")
	)
	_check(
		high_prosperity_text.contains("高繁荣度 +2"),
		"繁荣度高于户数时显示高繁荣度 +N"
	)
	_check(
		high_prosperity_text.contains("采邑征召 +1"),
		"人口提示逐项显示采邑征召来源"
	)
	_check(
		high_prosperity_text.ends_with("变化 +4"),
		"高繁荣度来源合计与最终变化一致"
	)
	_player_village.household_report = {
		"natural_growth": 1,
		"low_prosperity": -2,
		"fief_recruitment": 1,
	}
	_player_village.household_daily_change = 0
	_map.call("_on_settlement_stat_hover", "population", true, population_row)
	var low_prosperity_text: String = str(
		_map.call("get_settlement_stat_tooltip_text")
	)
	_check(
		low_prosperity_text.contains("低繁荣度 -2"),
		"繁荣度不足时显示低繁荣度 -N"
	)
	_check(
		low_prosperity_text.ends_with("变化 +0"),
		"低繁荣度来源合计与最终变化一致"
	)
	_player_village.household_report = {
		"natural_growth": 1,
		"fief_recruitment": 1,
	}
	_player_village.household_daily_change = 2
	_map.call("_on_settlement_stat_hover", "population", true, population_row)
	var zero_prosperity_text: String = str(
		_map.call("get_settlement_stat_tooltip_text")
	)
	_check(
		zero_prosperity_text.contains("低繁荣度 -0"),
		"繁荣度影响为零时固定显示低繁荣度 -0"
	)
	_check(
		zero_prosperity_text.ends_with("变化 +2"),
		"零繁荣度来源不影响最终变化展示"
	)
	_player_village.household_report = household_report_before
	_player_village.household_daily_change = household_daily_before
	_map.call("_on_settlement_stat_hover", "population", false, population_row)
	_check(
		not bool(_map.call("is_settlement_stat_tooltip_visible")),
		"移出人口图标后关闭独立提示"
	)

	var prosperity_report_before: Dictionary = (
		_player_village.prosperity_report.duplicate(true)
	)
	var prosperity_daily_before: float = _player_village.prosperity_daily_change
	_player_village.prosperity_report = {
		"surplus": 2.0,
		"fief_recruitment": 1.0,
	}
	_player_village.prosperity_daily_change = 3.0
	_map.call("_on_settlement_stat_hover", "prosperity", true, prosperity_row)
	var prosperity_text: String = str(
		_map.call("get_settlement_stat_tooltip_text")
	)
	_check(
		prosperity_text.begins_with("繁荣度："),
		"繁荣度提示首行直接显示当前数值"
	)
	_check(
		prosperity_text.contains("多余的存粮 +2"),
		"繁荣度提示使用“多余的存粮”表述"
	)
	_check(
		prosperity_text.contains("采邑征召 +1"),
		"繁荣度提示逐项显示采邑征召来源"
	)
	_check(
		prosperity_text.ends_with("变化 +3"),
		"繁荣度来源合计与最终变化一致"
	)
	_check(
		_count_divider_lines(prosperity_text) == 2,
		"繁荣度提示使用两条统一分割线"
	)
	_player_village.prosperity_report = prosperity_report_before
	_player_village.prosperity_daily_change = prosperity_daily_before
	_map.call("_on_settlement_stat_hover", "prosperity", false, prosperity_row)

	_map.call("_on_settlement_stat_hover", "food", true, food_row)
	var food_text: String = str(
		_map.call("get_settlement_stat_tooltip_text")
	)
	_check(
		food_text.begins_with("存粮：%.0f/%.0f" % [
			_player_village.food_stock,
			_player_village.food_stock_capacity,
		]),
		"存粮提示首行显示当前存粮与容量"
	)
	_check(
		food_text.contains("村庄内部产出"),
		"存粮提示按定居点类型显示内部产出名称"
	)
	_check(
		food_text.contains("繁荣度消耗"),
		"存粮提示保留繁荣度消耗来源"
	)
	_check(
		food_text.ends_with("变化 %+.0f" % float(
			_player_village.food_report.get(
				"net_change", _player_village.food_stock_daily_change
			)
		)),
		"存粮提示末行为最终净变化"
	)
	_check(
		_count_divider_lines(food_text) == 2,
		"存粮提示使用两条统一分割线"
	)
	_map.call("_on_settlement_stat_hover", "food", false, food_row)

	var button := _map.find_child(
		"SettlementRecruitFiefButton", true, false
	) as Button
	_check(button != null and button.visible and not button.disabled,
		"自有村庄显示采邑征召入口")
	if button == null:
		return
	var members_before: int = _context.get_player_party().member_unit_ids.size()
	var stock_before: int = _player_village.fief_recruitment_stock
	var households_before: int = _player_village.households
	var prosperity_before: float = _player_village.prosperity
	var economy := _context.fief_recruitment_manager.get_economy_config()
	button.pressed.emit()
	await get_tree().process_frame
	_check(
		_context.get_player_party().member_unit_ids.size() == members_before + 6,
		"UI 征召生成一组 6 名采邑"
	)
	_check(
		_player_village.fief_recruitment_stock == stock_before - 1,
		"UI 征召消耗封地储备"
	)
	_check(
		_player_village.households
			== maxi(0, households_before - economy.fief_household_cost),
		"UI 征召按配置减少村庄户数"
	)
	_check(
		_player_village.prosperity
			== maxf(0.0, prosperity_before - float(economy.fief_prosperity_cost)),
		"UI 征召保留原有繁荣度扣减"
	)
	_check(not button.disabled, "仍有储备时可继续征召")
	var icon := _map.call(
		"get_party_icon", _context.player_party_id
	) as PartyIcon
	_check(
		icon != null and icon.get_last_floating_text() == "招募了1组采邑",
		"部队图标上方显示征召提示"
	)

	# 非自有村庄不显示征召入口。
	_map.call("_on_settlement_leave_pressed")
	var bari := _find_settlement(WorldInitializer.BARI_VILLAGE_NAME)
	_map.call("_open_settlement", bari)
	await get_tree().process_frame
	_check(
		not button.visible,
		"非自有封地隐藏采邑征召入口"
	)
	_map.call("_on_settlement_leave_pressed")

	# 城镇/城堡存粮提示必须使用对应地点类型的内部产出名称，
	# 并继续逐村展示附属村庄供粮。
	await _check_food_tooltip_for_type(SettlementData.SettlementType.TOWN)
	await _check_food_tooltip_for_type(SettlementData.SettlementType.CASTLE)


## 平民身份不自动创建家族；测试手工装配玩家家族、玩家贵族与一处封地。
func _setup_test_player_family() -> void:
	var house := _context.house_manager.register_house(
		WorldInitializer.HOUSE_PLAYER_ID,
		WorldInitializer.PLAYER_HOUSE_NAME,
		WorldInitializer.FAMILY_PLAYER_ID,
		true
	)
	if house == null:
		return
	_context.player_house_id = house.house_id
	var player_party := _context.get_player_party()
	if player_party == null:
		return
	player_party.family_id = WorldInitializer.FAMILY_PLAYER_ID
	var noble := _context.noble_manager.create_noble(
		WorldInitializer.PLAYER_LORD_NAME,
		WorldInitializer.PLAYER_FACTION_ID,
		player_party.party_id,
		house.house_id,
		NobleData.Rank.KNIGHT,
		true,
		true
	)
	if noble != null:
		_context.player_lord_id = noble.lord_id
		player_party.leader_noble_id = noble.lord_id
	var village := _find_settlement(TEST_VILLAGE_NAME)
	if village != null:
		village.owner_house_id = house.house_id


func _find_settlement(display_name: String) -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement != null and settlement.display_name == display_name:
			return settlement
	return null


## 选择该类型中附属村庄最多的地点，验证内部产出名称与逐村供粮展示。
func _check_food_tooltip_for_type(
	type: SettlementData.SettlementType
) -> void:
	var settlement: SettlementData = null
	var most_villages: int = -1
	for candidate: SettlementData in _context.settlement_manager.get_all_settlements():
		if candidate == null or candidate.settlement_type != type:
			continue
		var village_count: int = _context.settlement_manager.get_villages_of(
			candidate.settlement_id
		).size()
		if village_count > most_villages:
			settlement = candidate
			most_villages = village_count
	if settlement == null:
		_check(false, "找到用于验证存粮提示的地点")
		return
	var type_name: String = "村庄"
	match type:
		SettlementData.SettlementType.TOWN:
			type_name = "城镇"
		SettlementData.SettlementType.CASTLE:
			type_name = "城堡"
	var villages: Array[SettlementData] = (
		_context.settlement_manager.get_villages_of(settlement.settlement_id)
	)
	# 至少两个附属村庄时使用受控明细，验证多来源逐项展示与合计。
	var report_before: Dictionary = settlement.food_report.duplicate(true)
	var daily_before: float = settlement.food_stock_daily_change
	var use_fixture: bool = villages.size() >= 2
	if use_fixture:
		var detail: Dictionary = {}
		detail[villages[0].settlement_id] = 20.0
		detail[villages[1].settlement_id] = 10.0
		# 100 产出 + 20/10 村供 + 5 采购 - 10 驻军 - 50 繁荣度 - 10 盈余 = 65。
		settlement.food_report = {
			"household_production": 100.0,
			"caravan_detail": detail,
			"market_purchase": 5.0,
			"garrison_consumption": 10.0,
			"prosperity_consumption": 50.0,
			"overflow": 10.0,
			"net_change": 65.0,
		}
		settlement.food_stock_daily_change = 65.0
	_map.call("_open_settlement", settlement)
	await get_tree().process_frame
	var food_row := _map.find_child(
		"SettlementFoodRow", true, false
	) as Control
	_map.call("_on_settlement_stat_hover", "food", true, food_row)
	var text: String = str(_map.call("get_settlement_stat_tooltip_text"))
	_check(
		text.contains("%s内部产出" % type_name),
		"%s存粮提示使用明确内部产出名称" % type_name
	)
	for index: int in range(villages.size()):
		var village: SettlementData = villages[index]
		if village == null:
			continue
		var expected_amount: float = 0.0
		if use_fixture and index == 0:
			expected_amount = 20.0
		elif use_fixture and index == 1:
			expected_amount = 10.0
		_check(
			text.contains("%s的产出 %+.0f" % [
				village.display_name, expected_amount,
			]),
			"%s存粮提示逐村显示%s的产出" % [type_name, village.display_name]
		)
	if use_fixture:
		_check(text.contains("市场采购 +5"), "%s存粮提示保留市场采购" % type_name)
		_check(text.contains("驻军消耗 -10"), "%s存粮提示保留驻军消耗" % type_name)
		_check(
			text.contains("繁荣度消耗 -50"),
			"%s存粮提示保留繁荣度消耗" % type_name
		)
		_check(
			text.contains("盈余转化繁荣度 -10"),
			"%s存粮提示保留盈余转化来源" % type_name
		)
		_check(
			text.ends_with("变化 +65"),
			"%s存粮来源合计与最终变化一致" % type_name
		)
		settlement.food_report = report_before
		settlement.food_stock_daily_change = daily_before
	_map.call("_on_settlement_stat_hover", "food", false, food_row)
	_map.call("_on_settlement_leave_pressed")


## 悬浮提示中的统一分割线以长破折号开头，逐行统计用于验证上下各一条。
func _count_divider_lines(text: String) -> int:
	var count: int = 0
	for line: String in text.split("\n"):
		if line.begins_with("—"):
			count += 1
	return count


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[fiefui] OK: %s" % message)
	else:
		_failed = true
		push_error("[fiefui] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	GameManager.current_settlement_id = ""
	GameManager.pending_settlement_latch_id = ""
	if is_instance_valid(_village):
		_village.queue_free()
	if is_instance_valid(_map):
		_map.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
