extends Node
## 城堡人口与驻军系统测试：初始化、采邑隔离、权限、双向调动、
## 每日工资结算与新档/存档往返。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/castle_garrison_system_test.tscn

const PLAYER_CASTLE_KEY: String = "kasman_fort"
const DAY_SECONDS: float = 48.0

var _failed: bool = false
var _context: WorldContext = null
var _player_castle: SettlementData = null
var _map: Node = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[garrison] 测试失败")
		get_tree().quit(1)
	else:
		print("[garrison] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	TimeManager.world_elapsed_seconds = 0.0

	_context = WorldContext.new()
	_context.name = "CastleGarrisonTestContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id
	_player_castle = _find_castle_by_key(PLAYER_CASTLE_KEY)
	_check(_player_castle != null, "找到玩家家族城堡")
	if _player_castle == null:
		return

	_test_castle_initialization()
	_test_fief_isolation()
	_test_management_permission()
	await _test_stationed_entries()
	await _test_town_stationed_entries()
	_test_garrison_food_consumption()
	_test_transfers()
	_test_wage_settlement()
	_test_save_roundtrip()
	_test_legacy_save_initialization()
	await _test_garrison_ui()


func _test_castle_initialization() -> void:
	var castle_count: int = 0
	var town_count: int = 0
	var population_ok: bool = true
	var count_ok: bool = true
	var town_count_ok: bool = true
	var composition_ok: bool = true
	var membership_ok: bool = true
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement == null:
			continue
		if settlement.settlement_type == SettlementData.SettlementType.TOWN:
			town_count += 1
			var town_units: Array[UnitData] = \
				_context.garrison_manager.get_garrison_units(
					settlement.settlement_id
				)
			if town_units.size() < GarrisonManager.TOWN_GARRISON_COUNT_MIN \
					or town_units.size() > GarrisonManager.TOWN_GARRISON_COUNT_MAX:
				town_count_ok = false
			if not settlement.garrison_initialized:
				town_count_ok = false
			if town_units.size() != settlement.garrison_unit_ids.size():
				town_count_ok = false
			continue
		if settlement.settlement_type != SettlementData.SettlementType.CASTLE:
			continue
		castle_count += 1
		if settlement.population < GarrisonManager.POPULATION_MIN \
				or settlement.population > GarrisonManager.POPULATION_MAX:
			population_ok = false
		if not settlement.population_initialized:
			population_ok = false
		var units: Array[UnitData] = _context.garrison_manager.get_garrison_units(
			settlement.settlement_id
		)
		if units.size() < GarrisonManager.GARRISON_COUNT_MIN \
				or units.size() > GarrisonManager.GARRISON_COUNT_MAX:
			count_ok = false
		if not settlement.garrison_initialized:
			count_ok = false
		var infantry: int = 0
		var archers: int = 0
		var cavalry: int = 0
		for unit: UnitData in units:
			if unit == null or unit.is_dead():
				membership_ok = false
				continue
			if _context.unit_manager.get_unit(unit.unit_id) != unit:
				membership_ok = false
			if not unit.current_party_id.is_empty():
				membership_ok = false
			if unit.recruit_source != GarrisonManager.RECRUIT_SOURCE:
				membership_ok = false
			match unit.config_id:
				"infantry_militia":
					infantry += 1
				"archer_militia":
					archers += 1
				"mercenary_mounted_sergeant":
					cavalry += 1
				_:
					composition_ok = false
		if units.size() > 0:
			var infantry_min: int = ceili(float(units.size()) * 0.55)
			var infantry_max: int = floori(float(units.size()) * 0.65)
			if infantry < infantry_min or infantry > infantry_max:
				composition_ok = false
			var archer_min: int = ceili(float(units.size()) * 0.30)
			var archer_max: int = floori(float(units.size()) * 0.40)
			if archers < archer_min or archers > archer_max:
				composition_ok = false
			if cavalry > floori(float(units.size()) * 0.05):
				composition_ok = false
		if not _context.garrison_manager.is_garrison_unit(
			settlement.settlement_id,
			settlement.garrison_unit_ids[0] if not settlement.garrison_unit_ids.is_empty() else ""
		):
			membership_ok = false
	_check(castle_count > 0, "世界包含城堡")
	_check(town_count > 0, "世界包含城镇")
	_check(population_ok, "城堡人口初始化为 80–120 且带初始化标记")
	_check(count_ok, "城堡驻军初始化为 15–25 名真实单位")
	_check(
		town_count_ok,
		"城镇驻军初始化为 50–100 名真实单位并带初始化标记"
	)
	_check(composition_ok, "驻军构成为步兵 55–65%、弓手 30–40%、骑兵 0–1")
	_check(membership_ok, "驻军单位属于 UnitManager 且 current_party_id 为空")


func _test_fief_isolation() -> void:
	var castle_ok: bool = true
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement == null \
				or settlement.settlement_type != SettlementData.SettlementType.CASTLE:
			continue
		if settlement.fief_recruitment_capacity != 0 \
				or settlement.fief_recruitment_stock != 0:
			castle_ok = false
		if not settlement.adventurer_candidates.is_empty() \
				or settlement.get_noble_adventurer_candidate() != null:
			castle_ok = false
	_check(castle_ok, "城堡没有采邑征召与冒险者候选人")


func _test_management_permission() -> void:
	_check(
		_context.garrison_manager.can_manage_garrison(
			_player_castle, _context.player_house_id
		),
		"玩家家族城堡允许管理驻军"
	)
	var foreign_castle := _find_foreign_castle()
	_check(foreign_castle != null, "找到非玩家家族城堡")
	if foreign_castle != null:
		_check(
			not _context.garrison_manager.can_manage_garrison(
				foreign_castle, _context.player_house_id
			),
			"非玩家家族城堡拒绝管理驻军"
		)
	var village := _find_settlement_by_type(SettlementData.SettlementType.VILLAGE)
	if village != null:
		_check(
			not _context.garrison_manager.can_manage_garrison(
				village, _context.player_house_id
			),
			"村庄没有驻军管理权限"
		)


func _test_stationed_entries() -> void:
	# 玩家部队停在城堡上时，驻扎列表应分别给出“城堡驻军”与“个人部队”。
	_player_castle = _player_castle
	var player := _context.get_player_party()
	player.world_position = _player_castle.world_position
	player.target_position = player.world_position
	player.movement_state = PartyData.MovementState.IDLE
	await get_tree().process_frame
	var entries: Array[Dictionary] = _context.get_stationed_troop_entries(
		_player_castle.settlement_id
	)
	var garrison_entry: Dictionary = {}
	var player_entry: Dictionary = {}
	for entry: Dictionary in entries:
		if str(entry.get("kind", "")) == "garrison":
			garrison_entry = entry
		elif bool(entry.get("is_player", false)):
			player_entry = entry
	_check(not garrison_entry.is_empty(), "驻扎列表包含城堡驻军条目")
	_check(not player_entry.is_empty(), "驻扎列表包含玩家个人部队条目")
	_check(
		not garrison_entry.is_empty()
			and str(garrison_entry.get("settlement_id", ""))
				== _player_castle.settlement_id,
		"驻军条目绑定城堡 ID"
	)
	_check(
		not garrison_entry.is_empty()
			and int(garrison_entry.get("count", -1))
				== _context.garrison_manager.get_garrison_count(
					_player_castle.settlement_id
				),
		"驻军条目人数等于真实驻军人数"
	)
	_check(
		not player_entry.is_empty()
			and str(player_entry.get("party_id", "")) == player.party_id,
		"驻军与个人部队分开返回，不把驻军当作领主部队"
	)


func _test_town_stationed_entries() -> void:
	var town := _find_settlement_by_type(SettlementData.SettlementType.TOWN)
	_check(town != null, "找到用于驻军展示的城镇")
	if town == null:
		return
	var garrison_count: int = _context.garrison_manager.get_garrison_count(
		town.settlement_id
	)
	_check(garrison_count > 0, "城镇初始化了真实驻军")
	var player := _context.get_player_party()
	player.world_position = town.world_position
	player.target_position = player.world_position
	player.movement_state = PartyData.MovementState.IDLE
	await get_tree().process_frame
	var entries: Array[Dictionary] = _context.get_stationed_troop_entries(
		town.settlement_id
	)
	var garrison_entry: Dictionary = {}
	for entry: Dictionary in entries:
		if str(entry.get("kind", "")) == "garrison":
			garrison_entry = entry
			break
	_check(not garrison_entry.is_empty(), "城镇驻扎列表包含驻军条目")
	if garrison_entry.is_empty():
		return
	_check(
		str(garrison_entry.get("settlement_id", "")) == town.settlement_id,
		"城镇驻军条目绑定城镇 ID"
	)
	_check(
		str(garrison_entry.get("name", "")) == "城镇驻军"
			and str(garrison_entry.get("type_text", "")) == "城镇驻军",
		"城镇驻军沿用城堡驻军布局并使用城镇驻军名称"
	)
	_check(
		int(garrison_entry.get("count", -1)) == garrison_count,
		"城镇驻军条目人数等于真实驻军人数"
	)
	_check(
		garrison_entry.get("composition") is Dictionary,
		"城镇驻军条目提供兵种构成"
	)
	# 恢复玩家位置，后续城堡 UI 测试仍需要同时出现驻军与个人部队。
	player.world_position = _player_castle.world_position
	player.target_position = player.world_position
	player.movement_state = PartyData.MovementState.IDLE


func _test_garrison_food_consumption() -> void:
	var config := _context.settlement_economy_manager.get_config()
	_check(config != null, "加载地点经济配置")
	if config == null:
		return
	_check(
		is_equal_approx(config.food_per_garrison_per_day, 1.0),
		"每名驻军每天消耗 1 份粮食"
	)
	var examples: Dictionary = {0: 0.0, 10: 10.0, 50: 50.0, 100: 100.0, 200: 200.0}
	for count: int in examples.keys():
		_check(
			is_equal_approx(
				SettlementEconomyManager.compute_garrison_food_consumption(
					count, config
				),
				float(examples[count])
			),
			"驻军 %d 人每日消耗 %.0f 份粮食" % [count, float(examples[count])]
		)

	# 跨日后由经济管理器真实结算：日报中的驻军消耗必须等于实际驻军人数。
	TimeManager.world_elapsed_seconds += DAY_SECONDS
	_context.settlement_economy_manager.update_daily()
	var castle_report: Dictionary = (
		_context.settlement_economy_manager.get_last_food_report(_player_castle)
	)
	var castle_count: int = _context.garrison_manager.get_garrison_count(
		_player_castle.settlement_id
	)
	_check(
		is_equal_approx(
			float(castle_report.get("garrison_consumption", -1.0)),
			float(castle_count)
		),
		"城堡日报驻军消耗等于驻军人数"
	)
	var town := _find_settlement_by_type(SettlementData.SettlementType.TOWN)
	if town != null:
		var town_report: Dictionary = (
			_context.settlement_economy_manager.get_last_food_report(town)
		)
		var town_count: int = _context.garrison_manager.get_garrison_count(
			town.settlement_id
		)
		_check(
			is_equal_approx(
				float(town_report.get("garrison_consumption", -1.0)),
				float(town_count)
			),
			"城镇日报驻军消耗等于驻军人数"
		)
	# 同一游戏日重复调用不会再次结算。
	var food_before_repeat: float = _player_castle.food_stock
	_context.settlement_economy_manager.update_daily()
	_check(
		is_equal_approx(_player_castle.food_stock, food_before_repeat),
		"同一游戏日不重复结算驻军粮食"
	)


func _test_transfers() -> void:
	var manager := _context.garrison_manager
	var player := _context.get_player_party()
	var garrison_before: Array[String] = manager.get_garrison_unit_ids(
		_player_castle.settlement_id
	)
	var party_before: int = player.member_unit_ids.size()
	_check(garrison_before.size() >= 2, "驻军至少有 2 名可调动士兵")
	if garrison_before.size() < 2:
		return

	var moving_ids: Array[String] = [garrison_before[0], garrison_before[1]]
	var snapshots: Dictionary = {}
	for unit_id: String in moving_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		snapshots[unit_id] = {
			"level": unit.level,
			"exp": unit.exp,
			"hp": unit.current_hp,
			"equipment": unit.equipment.duplicate(true),
			"appearance": unit.appearance.duplicate(true),
			"config_id": unit.config_id,
		}

	var result: Dictionary = manager.transfer_to_party(
		_player_castle.settlement_id, moving_ids, player.party_id
	)
	_check(bool(result.get("success", false)), "驻军调入玩家部队成功")
	_check(
		int(result.get("transferred", 0)) == moving_ids.size(),
		"调入数量与所选一致"
	)
	_check(
		manager.get_garrison_count(_player_castle.settlement_id)
			== garrison_before.size() - moving_ids.size(),
		"调入后驻军人数减少且没有复制"
	)
	_check(
		player.member_unit_ids.size() == party_before + moving_ids.size(),
		"调入后玩家部队人数增加"
	)
	for unit_id: String in moving_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		var snapshot: Dictionary = snapshots[unit_id]
		_check(
			player.member_unit_ids.has(unit_id)
				and not manager.is_garrison_unit(
					_player_castle.settlement_id, unit_id
				),
			"士兵只存在于玩家部队: %s" % unit_id
		)
		_check(
			unit.current_party_id == player.party_id
				and unit.faction_id == player.faction_id,
			"调入后归属更新为玩家部队"
		)
		_check(
			unit.level == int(snapshot["level"])
				and unit.exp == int(snapshot["exp"])
				and unit.current_hp == int(snapshot["hp"])
				and unit.config_id == str(snapshot["config_id"]),
			"调入保留等级、经验、生命与兵种: %s" % unit_id
		)
		_check(
			unit.equipment == snapshot["equipment"]
				and unit.appearance == snapshot["appearance"],
			"调入保留装备与外观: %s" % unit_id
		)

	var back_result: Dictionary = manager.transfer_from_party(
		_player_castle.settlement_id, moving_ids, player.party_id
	)
	_check(bool(back_result.get("success", false)), "玩家部队存回驻军成功")
	_check(
		manager.get_garrison_count(_player_castle.settlement_id)
			== garrison_before.size(),
		"存回后驻军人数恢复"
	)
	_check(
		player.member_unit_ids.size() == party_before,
		"存回后玩家部队人数恢复"
	)
	for unit_id: String in moving_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		var snapshot: Dictionary = snapshots[unit_id]
		_check(
			manager.is_garrison_unit(_player_castle.settlement_id, unit_id)
				and not player.member_unit_ids.has(unit_id)
				and unit.current_party_id.is_empty(),
			"士兵只存在于城堡驻军: %s" % unit_id
		)
		_check(
			unit.level == int(snapshot["level"])
				and unit.exp == int(snapshot["exp"])
				and unit.current_hp == int(snapshot["hp"])
				and unit.equipment == snapshot["equipment"]
				and unit.appearance == snapshot["appearance"],
			"存回后数据完整保留: %s" % unit_id
		)

	var leader_id: String = player.leader_unit_id
	if not leader_id.is_empty():
		var leader_result: Dictionary = manager.transfer_from_party(
			_player_castle.settlement_id, [leader_id], player.party_id
		)
		_check(
			not bool(leader_result.get("success", false))
				and manager.get_garrison_count(_player_castle.settlement_id)
					== garrison_before.size(),
			"部队领袖不能存入驻军"
		)
	var empty_result: Dictionary = manager.transfer_to_party(
		_player_castle.settlement_id, [], player.party_id
	)
	_check(
		not bool(empty_result.get("success", false)),
		"空选择不会改变任何士兵"
	)


func _test_wage_settlement() -> void:
	var manager := _context.garrison_manager
	var player := _context.get_player_party()
	var total_wage: int = 0
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement == null:
			continue
		if settlement.settlement_type != SettlementData.SettlementType.CASTLE \
				and settlement.settlement_type != SettlementData.SettlementType.TOWN:
			continue
		if settlement.owner_house_id != _context.player_house_id:
			continue
		total_wage += manager.get_garrison_wage(settlement.settlement_id)
	_check(total_wage > 0, "玩家家族城堡/城镇存在驻军工资")

	_context.player_profile.gold = 100000.0
	var family := _context.family_economy_manager
	var lords: Array[NobleData] = family.get_valid_economic_lords_of_house(
		_context.player_house_id
	)
	_check(not lords.is_empty(), "玩家家族存在有效经济领主")
	for noble: NobleData in lords:
		if noble.is_player_lord:
			continue
		var lord_party := _context.party_manager.get_party(noble.party_id)
		if lord_party != null:
			lord_party.gold = 100000.0

	# 工资已并入封地税收日结算：跨日只结算一次，同日重复调用不再变化。
	var day: int = int(TimeManager.get_date_parts()["total_days"])
	family.initialize_last_day(day - 1)
	family.settle_day(day)
	_check(
		family.last_wage_paid > 0.0,
		"封地税收日结算包含真实驻军工资"
	)
	var after_first: float = _context.player_profile.gold
	family.settle_day(day)
	_check(
		is_equal_approx(_context.player_profile.gold, after_first),
		"同一游戏日不会重复结算驻军工资"
	)
	var saw_player_family_wage: bool = false
	for result: Dictionary in family.get_last_settlement_results():
		if str(result.get("owner_house_id", "")) \
				== _context.player_house_id \
				and float(result.get("wage", 0.0)) > 0.0:
			saw_player_family_wage = true
	_check(saw_player_family_wage, "玩家家族封地结算包含驻军工资")
	_check(_context.player_profile.gold >= 0.0, "工资结算不会出现负金币")
	_check(
		not player.member_unit_ids.is_empty(),
		"工资结算不改变玩家部队成员"
	)


func _test_save_roundtrip() -> void:
	var expected_population: int = _player_castle.population
	var expected_garrison: Array[String] = _context.garrison_manager.get_garrison_unit_ids(
		_player_castle.settlement_id
	)
	var player_party := _context.get_player_party()
	var expected_party_count: int = player_party.member_unit_ids.size()
	var save := _context.to_save_data()

	var restored := WorldContext.new()
	restored.name = "CastleGarrisonRestoredContext"
	add_child(restored)
	_check(restored.load_from_save_data(save), "城堡驻军存档可恢复")
	if not restored.is_valid_world():
		return
	var restored_castle := _find_castle_by_key_in(restored, PLAYER_CASTLE_KEY)
	_check(restored_castle != null, "恢复玩家家族城堡")
	if restored_castle == null:
		return
	_check(
		restored_castle.population == expected_population,
		"城堡人口往返一致"
	)
	_check(restored_castle.population_initialized, "恢复后保留人口初始化标记")
	_check(restored_castle.garrison_initialized, "恢复后保留驻军初始化标记")
	var restored_garrison: Array[String] = restored.garrison_manager.get_garrison_unit_ids(
		restored_castle.settlement_id
	)
	_check(
		restored_garrison.size() == expected_garrison.size(),
		"读档不会重复生成驻军"
	)
	var ids_match: bool = true
	for unit_id: String in expected_garrison:
		if not restored_garrison.has(unit_id):
			ids_match = false
	_check(ids_match, "驻军成员 ID 往返一致")
	var restored_party := restored.get_player_party()
	_check(
		restored_party != null
			and restored_party.member_unit_ids.size() == expected_party_count,
		"玩家部队人数往返一致"
	)
	restored.queue_free()


func _test_garrison_ui() -> void:
	var packed := load("res://Scenes/WorldMap/world_map.tscn") as PackedScene
	_check(packed != null, "加载大地图场景")
	if packed == null:
		return
	_map = packed.instantiate()
	add_child(_map)
	await get_tree().process_frame
	await get_tree().process_frame

	# 城镇与城堡共用同一地点面板：城镇也必须生成驻军条目。
	var town := _find_settlement_by_type(SettlementData.SettlementType.TOWN)
	_check(town != null, "找到用于驻军 UI 验证的城镇")
	if town != null:
		_map.call("_open_settlement", town)
		await get_tree().process_frame
		var town_box := _map.find_child(
			"SettlementStationedBox", true, false
		) as Control
		var town_panels: Array[Node] = []
		if town_box != null:
			town_panels = town_box.find_children(
				"Stationed_*", "PanelContainer", true, false
			)
		_check(not town_panels.is_empty(), "城镇地点面板生成驻军 Panel")
		var town_entry: Dictionary = {}
		for entry: Dictionary in _context.get_stationed_troop_entries(
			town.settlement_id
		):
			if str(entry.get("kind", "")) == "garrison":
				town_entry = entry
				break
		_check(
			not town_entry.is_empty()
				and str(town_entry.get("name", "")) == "城镇驻军"
				and int(town_entry.get("count", -1))
					== _context.garrison_manager.get_garrison_count(
						town.settlement_id
					),
			"城镇面板驻军条目使用真实驻军人数"
		)
		_map.call("_on_settlement_leave_pressed")
		await get_tree().process_frame

	_map.call("_open_settlement", _player_castle)
	await get_tree().process_frame
	var stationed_box := _map.find_child(
		"SettlementStationedBox", true, false
	) as Control
	var stationed_panels: Array[Node] = []
	if stationed_box != null:
		stationed_panels = stationed_box.find_children(
			"Stationed_*", "PanelContainer", true, false
		)
	_check(not stationed_panels.is_empty(), "地点面板生成驻扎部队独立 Panel")
	var panel_rects: Array[Rect2] = []
	var soldier_icon_count: int = 0
	var banner_icon_count: int = 0
	for node: Node in stationed_panels:
		var stationed_panel := node as PanelContainer
		_check(
			stationed_panel != null
				and is_equal_approx(
					stationed_panel.custom_minimum_size.x,
					stationed_panel.custom_minimum_size.y
				)
				and is_equal_approx(stationed_panel.custom_minimum_size.x, 80.0),
			"驻扎部队 Panel 为 80×80 正方形且尺寸统一"
		)
		if stationed_panel != null:
			panel_rects.append(stationed_panel.get_global_rect())
			var content := stationed_panel.find_child(
				"StationedContent", true, false
			) as Control
			var stationed_icon: Control = null
			if content != null and content.get_child_count() > 0:
				stationed_icon = content.get_child(0) as Control
			_check(
				stationed_icon != null,
				"驻扎部队条目包含贴图节点"
			)
			_check(
				content != null and content.clip_contents,
				"驻扎部队内容层裁剪超出边框的贴图"
			)
			if stationed_icon != null and content != null:
				var is_soldier: bool = stationed_icon is EncounterPortrait
				var expected_size: float = 152.0 if is_soldier else 72.0
				var expected_offset: float = -34.0 if is_soldier else 0.0
				if is_soldier:
					soldier_icon_count += 1
				else:
					banner_icon_count += 1
				_check(
					is_equal_approx(
						stationed_icon.custom_minimum_size.x, expected_size
					),
					"驻军贴图尺寸符合类型：%s" % (
						"士兵 152×152" if is_soldier else "旗帜 72×72"
					)
				)
				_check(
					absf(
						stationed_icon.get_global_rect().get_center().x
							- content.get_global_rect().get_center().x
					) <= 1.0
					and absf(
						stationed_icon.get_global_rect().get_center().y
							- (content.get_global_rect().get_center().y
								+ expected_offset)
					) <= 1.0,
					"驻军贴图位移符合类型：%s" % (
						"士兵上移 34px" if is_soldier else "旗帜不位移"
					)
				)
				_check(
					(stationed_icon.size.x > content.size.x
						and stationed_icon.size.y > content.size.y)
					if is_soldier else (
						stationed_icon.size.x <= content.size.x
						and stationed_icon.size.y <= content.size.y
					),
					"驻扎部队贴图裁剪方式符合类型"
				)
	var overlap := false
	for left_index: int in range(panel_rects.size()):
		for right_index: int in range(left_index + 1, panel_rects.size()):
			if panel_rects[left_index].intersects(panel_rects[right_index]):
				overlap = true
	_check(not overlap, "多支驻扎部队缩小外框后仍不重叠")
	_check(
		soldier_icon_count > 0 and banner_icon_count > 0,
		"同时覆盖士兵角色贴图与旗帜贴图两种分支"
	)
	var garrison_button := _map.find_child(
		"SettlementGarrisonButton", true, false
	) as Button
	_check(
		garrison_button != null and garrison_button.visible
			and not garrison_button.disabled,
		"自有城堡显示管理驻军入口"
	)
	if garrison_button == null:
		return
	garrison_button.pressed.emit()
	await get_tree().process_frame
	var panel := _map.find_child(
		"GarrisonManagementOverlay", true, false
	) as Control
	_check(panel != null and panel.visible, "打开城堡驻军管理界面")
	if panel == null:
		return
	var garrison_list := _map.find_child(
		"GarrisonGarrisonList", true, false
	) as ScrollContainer
	var party_list := _map.find_child(
		"GarrisonPartyList", true, false
	) as ScrollContainer
	_check(garrison_list != null and party_list != null, "驻军管理使用左右双栏")
	if garrison_list == null or party_list == null:
		return
	var garrison_checks := garrison_list.find_children(
		"GarrisonUnit_g_*", "CheckBox", true, false
	)
	var party_checks := party_list.find_children(
		"GarrisonUnit_p_*", "CheckBox", true, false
	)
	_check(not garrison_checks.is_empty(), "左栏列出真实城堡驻军士兵")
	_check(not party_checks.is_empty(), "右栏列出真实玩家部队士兵")
	if garrison_checks.is_empty():
		return

	var garrison_summary := _map.find_child(
		"GarrisonSummaryLabel", true, false
	) as Label
	var party_summary := _map.find_child(
		"PartySummaryLabel", true, false
	) as Label
	_check(
		garrison_summary != null
			and garrison_summary.text.begins_with("步兵")
			and garrison_summary.text.contains("远程")
			and garrison_summary.text.contains("骑兵"),
		"左栏总览只展示步兵/远程/骑兵三类人数"
	)
	_check(
		party_summary != null
			and party_summary.text.begins_with("步兵")
			and party_summary.text.contains("远程")
			and party_summary.text.contains("骑兵"),
		"右栏总览只展示步兵/远程/骑兵三类人数"
	)
	_check(
		not garrison_list.find_children(
			"GarrisonUnitThumbnail_g_*", "Control", true, false
		).is_empty(),
		"左栏士兵条目复用真实角色美术缩略图"
	)
	_check(
		not party_list.find_children(
			"GarrisonUnitThumbnail_p_*", "Control", true, false
		).is_empty(),
		"右栏士兵条目复用真实角色美术缩略图"
	)

	# 驻扎部队 Tooltip：普通信息带 ALT 提示，ALT 切换为兵种构成。
	var stationed_entry: Dictionary = {}
	for entry: Dictionary in _context.get_stationed_troop_entries(
		_player_castle.settlement_id
	):
		if str(entry.get("kind", "")) == "garrison":
			stationed_entry = entry
			break
	_check(not stationed_entry.is_empty(), "驻扎数据提供城堡驻军条目")
	if not stationed_entry.is_empty():
		_map.call("set_alt_detail_active", false)
		_map.call("set_stationed_hover_for_test", stationed_entry, true)
		var normal_tip := str(_map.call("get_stationed_tooltip_text"))
		_check(
			normal_tip.contains("城堡驻军")
				and normal_tip.contains("按住 ALT 查看详细信息"),
			"驻军普通悬浮显示名称与 ALT 操作说明"
		)
		_map.call("set_alt_detail_active", true)
		var alt_tip := str(_map.call("get_stationed_tooltip_text"))
		_check(
			alt_tip.contains("步兵：") and alt_tip.contains("远程：")
				and alt_tip.contains("骑兵："),
			"驻军 ALT 悬浮显示兵种构成"
		)
		_check(
			not alt_tip.contains("按住 ALT 查看详细信息"),
			"ALT 驻军提示隐藏操作说明"
		)
		_map.call("set_alt_detail_active", false)
		_check(
			str(_map.call("get_stationed_tooltip_text")) \
				.contains("按住 ALT 查看详细信息"),
			"松开 ALT 立即恢复驻军普通提示"
		)
		_map.call("set_stationed_hover_for_test", stationed_entry, false)
		_check(
			not bool(_map.call("is_stationed_tooltip_visible")),
			"鼠标离开驻扎部队后关闭提示"
		)

	var manager := _context.garrison_manager
	var player := _context.get_player_party()
	var garrison_before: int = manager.get_garrison_count(
		_player_castle.settlement_id
	)
	var party_before: int = player.member_unit_ids.size()
	var first_check := garrison_checks[0] as CheckBox
	first_check.button_pressed = true
	var to_party_button := _map.find_child(
		"GarrisonToPartyButton", true, false
	) as Button
	_check(to_party_button != null, "界面提供调入我的部队按钮")
	if to_party_button == null:
		return
	to_party_button.pressed.emit()
	await get_tree().process_frame
	_check(
		manager.get_garrison_count(_player_castle.settlement_id)
			== garrison_before - 1
			and player.member_unit_ids.size() == party_before + 1,
		"界面调动真实士兵且双向数量一致"
	)

	var close_button := _map.find_child(
		"GarrisonCloseButton", true, false
	) as Button
	_check(close_button != null, "驻军管理界面提供关闭按钮")
	if close_button != null:
		close_button.pressed.emit()
		await get_tree().process_frame
		_check(not panel.visible, "关闭后驻军管理界面隐藏")
		var settlement_panel := _map.find_child(
			"SettlementPanel", true, false
		) as PanelContainer
		_check(
			settlement_panel != null and settlement_panel.visible,
			"关闭驻军管理后回到建筑信息面板"
		)
		_map.call("_on_settlement_leave_pressed")


func _test_legacy_save_initialization() -> void:
	var save := _context.to_save_data()
	save.schema_version = 13
	var target_id: String = ""
	for settlement_id_value: Variant in save.settlements.keys():
		var entry: Dictionary = save.settlements[settlement_id_value]
		if str(entry.get("map_key", "")) != PLAYER_CASTLE_KEY:
			continue
		target_id = str(settlement_id_value)
		entry["population"] = 0
		entry["garrison_unit_ids"] = []
		entry.erase("population_initialized")
		entry.erase("garrison_initialized")
	_check(not target_id.is_empty(), "构造旧存档中的城堡")
	if target_id.is_empty():
		return
	# 旧存档没有驻军单位；从单位表移除对应条目，模拟升级前的完整存档。
	var old_garrison: Array[String] = _context.garrison_manager.get_garrison_unit_ids(
		target_id
	)
	for unit_id: String in old_garrison:
		save.units.erase(unit_id)

	var legacy := WorldContext.new()
	legacy.name = "CastleGarrisonLegacyContext"
	add_child(legacy)
	_check(legacy.load_from_save_data(save), "旧存档可加载")
	if not legacy.is_valid_world():
		return
	var legacy_castle := _find_castle_by_key_in(legacy, PLAYER_CASTLE_KEY)
	_check(legacy_castle != null, "旧存档城堡存在")
	if legacy_castle == null:
		return
	_check(
		legacy_castle.population >= GarrisonManager.POPULATION_MIN
			and legacy_castle.population <= GarrisonManager.POPULATION_MAX,
		"旧存档城堡补充 80–120 人口"
	)
	_check(legacy_castle.population_initialized, "旧存档城堡写入人口初始化标记")
	var legacy_count: int = legacy.garrison_manager.get_garrison_count(
		legacy_castle.settlement_id
	)
	_check(
		legacy_count >= GarrisonManager.GARRISON_COUNT_MIN
			and legacy_count <= GarrisonManager.GARRISON_COUNT_MAX,
		"旧存档城堡补充 15–25 名驻军"
	)
	_check(legacy_castle.garrison_initialized, "旧存档城堡写入驻军初始化标记")
	var first_ids: Array[String] = legacy.garrison_manager.get_garrison_unit_ids(
		legacy_castle.settlement_id
	)

	var second := WorldContext.new()
	second.name = "CastleGarrisonLegacyReloadContext"
	add_child(second)
	_check(
		second.load_from_save_data(legacy.to_save_data()),
		"旧存档升级后再次读档"
	)
	if second.is_valid_world():
		var second_castle := _find_castle_by_key_in(second, PLAYER_CASTLE_KEY)
		if second_castle != null:
			var second_ids: Array[String] = (
				second.garrison_manager.get_garrison_unit_ids(
					second_castle.settlement_id
				)
			)
			var same_ids: bool = second_ids.size() == first_ids.size()
			for unit_id: String in first_ids:
				if not second_ids.has(unit_id):
					same_ids = false
			_check(
				second_castle.population == legacy_castle.population,
				"旧存档升级后人口保持稳定"
			)
			_check(same_ids, "旧存档只初始化一次，不重复生成驻军")
		second.queue_free()
	legacy.queue_free()


func _lord_available_gold(noble: NobleData) -> float:
	if noble == null:
		return 0.0
	if noble.is_player_lord:
		return _context.player_profile.gold
	var party := _context.party_manager.get_party(noble.party_id)
	return party.gold if party != null else 0.0


func _find_castle_by_key(key: String) -> SettlementData:
	return _find_castle_by_key_in(_context, key)


func _find_castle_by_key_in(context: WorldContext, key: String) -> SettlementData:
	for settlement: SettlementData in context.settlement_manager.get_all_settlements():
		if settlement != null and settlement.map_key == key:
			return settlement
	return null


func _find_foreign_castle() -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement == null \
				or settlement.settlement_type != SettlementData.SettlementType.CASTLE:
			continue
		if settlement.owner_house_id != _context.player_house_id:
			return settlement
	return null


func _find_settlement_by_type(
	settlement_type: SettlementData.SettlementType
) -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement != null and settlement.settlement_type == settlement_type:
			return settlement
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[garrison] OK: %s" % message)
	else:
		_failed = true
		push_error("[garrison] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	if is_instance_valid(_map):
		_map.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
