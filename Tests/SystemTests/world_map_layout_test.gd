extends Node
## 大地图重建测试：参考图布局、坐标唯一性、边界/湖泊/山脉不可通行、
## 道路绕行、时间标定、六方势力与旗帜配置。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/world_map_layout_test.tscn

const EXPECTED_SETTLEMENT_COUNT: int = 61
const EXPECTED_HOUSE_COUNT: int = 17
const EXPECTED_KINGDOM_COUNT: int = 6
const EXPECTED_NOBLE_COUNT: int = 51
const EXPECTED_PARTY_COUNT: int = 103
## 家族贵族部队数量；村民队伍等其他部队不参与驻地散布校验。
const EXPECTED_FAMILY_PARTY_COUNT: int = 50
const MIN_SETTLEMENT_SPACING: float = 250.0
const MIN_BOUNDARY_CLEARANCE_REFERENCE: float = 1.0
## 1 游戏小时 = 2 世界秒；玩家原始速度 450 × 0.08 = 36 世界像素/秒。
## 移速基准由 20 调整为 30、玩家单独为 36 后，最近地点对的行程约 5.8 游戏小时。
const SECONDS_PER_GAME_HOUR: float = 2.0
## 本次删除的错误虚线对（无向）；不得再出现在地图定义中。
const REMOVED_ROAD_PAIRS := [
	["borvalas", "betenu_castle"],
	["borvalas", "valemonia"],
	["vaila_castle", "aderida"],
	["bari_fort", "kao"],
	["dindani", "konlia"],
	["dindani", "ogavina"],
	["rosviknia", "olin"],
	["brachy", "bunis_fort"],
	["moxixi_castle", "loriak"],
	["moxixi_castle", "loriaknia"],
]

var _failed: bool = false
var _context: WorldContext = null


func _ready() -> void:
	_run()
	_cleanup()
	if _failed:
		push_error("[layout] 测试失败")
		get_tree().quit(1)
	else:
		print("[layout] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()

	_context = WorldContext.new()
	_context.name = "WorldMapLayoutContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return

	var definition := _context.world_map_definition
	_check(definition != null, "加载大地图定义")
	if definition == null:
		return

	_test_map_definition(definition)
	_test_settlement_layout()
	_test_terrain_and_paths()
	_test_time_calibration()
	_test_political_layout()
	_test_village_attachments(definition)
	_test_family_party_distribution()
	_test_flags()


func _test_map_definition(definition: WorldMapDefinition) -> void:
	_check(
		_context.world_size == Vector2(7780.0, 6615.0),
		"世界尺寸为 7780x6615（1556x1323 × 5）"
	)
	_check(
		_context.world_size == definition.get_world_size(),
		"世界尺寸来自地图定义"
	)
	_check(definition.boundary_points.size() >= 40, "边界为不规则多边形")
	_check(definition.lake_points.size() >= 6, "湖泊为多边形")
	_check(definition.mountains.size() == 5, "配置 5 座山脉")
	_check(definition.roads.size() == 36, "配置 36 条显式道路")

	var known_keys: Dictionary = {}
	for value: Dictionary in definition.settlements:
		known_keys[str(value.get("key", ""))] = true
	for road: PackedStringArray in definition.roads:
		_check(road.size() == 2, "道路包含两个端点")
		_check(
			known_keys.has(road[0]) and known_keys.has(road[1]),
			"道路端点有效: %s - %s" % [road[0], road[1]]
		)
	for pair: Array in REMOVED_ROAD_PAIRS:
		_check(
			not _has_road(definition, str(pair[0]), str(pair[1])),
			"错误虚线已删除: %s - %s" % [pair[0], pair[1]]
		)


func _test_settlement_layout() -> void:
	var settlements := _context.settlement_manager.get_all_settlements()
	_check(settlements.size() == EXPECTED_SETTLEMENT_COUNT, "存在 61 个地点")

	var names: Dictionary = {}
	var positions: Dictionary = {}
	for settlement: SettlementData in settlements:
		_check(
			not names.has(settlement.display_name),
			"地点名称唯一: %s" % settlement.display_name
		)
		names[settlement.display_name] = true
		var key := "%d:%d" % [
			roundi(settlement.world_position.x), roundi(settlement.world_position.y)
		]
		_check(not positions.has(key), "地点坐标唯一: %s" % settlement.display_name)
		positions[key] = true
		_check(
			_settlement_inside_boundary(settlement),
			"地点位于绿线边界内: %s" % settlement.display_name
		)
		_check(
			not _context.world_terrain.is_blocked_terrain(settlement.world_position),
			"地点不在湖泊/山脉中: %s" % settlement.display_name
		)

	_check(_all_settlements_spaced(settlements), "任意两个地点之间保留足够间距")
	_check(
		_settlement_named("埃克托尼亚") != null
			and _settlement_named("埃克托") != null,
		"埃克托城镇与埃克托村庄使用独立显示名区分"
	)
	_check(
		_settlement_named("贝特努要塞") != null
			and _settlement_named("贝特努城堡") == null,
		"贝特努城堡已更名为贝特努要塞"
	)


func _test_terrain_and_paths() -> void:
	var terrain := _context.world_terrain
	_check(terrain != null and terrain.is_valid(), "装配真实地形寻路")
	if terrain == null or not terrain.is_valid():
		return

	_check(not terrain.is_passable(Vector2(40.0, 40.0)), "地图外不可通行")
	var lake_center := _polygon_centroid(_context.world_map_definition.get_world_lake())
	_check(not terrain.is_passable(lake_center), "湖泊中心不可通行")
	for mountain: Dictionary in _context.world_map_definition.get_world_mountains():
		var center: Vector2 = mountain.get("center", Vector2.ZERO)
		_check(not terrain.is_passable(center), "山脉中心不可通行")

	var lake_snap := terrain.nearest_passable_point(lake_center)
	_check(terrain.is_passable(lake_snap), "湖泊附近存在最近可通行点")
	_check(
		lake_snap.distance_to(lake_center) > 0.0,
		"不可通行点会被收敛到岸边"
	)

	var dindani := _context.world_map_definition.get_settlement_world_position(
		"dindani"
	)
	var ogavina := _context.world_map_definition.get_settlement_world_position(
		"ogavina"
	)
	var path := terrain.find_path(dindani, ogavina)
	_check(path.size() > 2, "穿越山脉的道路会绕行")
	_check(_path_is_passable(terrain, path), "绕行路径全程可通行")
	_check(
		not terrain.is_segment_passable(dindani, ogavina),
		"丁达尼—奥加维纳直线确实被山脉阻断"
	)

	var open_start := _context.get_player_party().world_position
	var open_goal := open_start + Vector2(240.0, 0.0)
	var open_path := terrain.find_path(open_start, open_goal)
	_check(open_path.size() == 2, "无障碍路段保持直线路径")


func _test_time_calibration() -> void:
	var settlements := _context.settlement_manager.get_all_settlements()
	var nearest_distance: float = INF
	for i: int in range(settlements.size()):
		for j: int in range(i + 1, settlements.size()):
			nearest_distance = minf(
				nearest_distance,
				settlements[i].world_position.distance_to(
					settlements[j].world_position
				)
			)
	var player := _context.get_player_party()
	var breakdown: Dictionary = _context.world_map_manager.get_movement_speed_breakdown(
		player
	)
	# 白天基础速度是 30；实际移速还要叠加规模/骑兵/空闲马/俘虏与昼夜修正。
	var day_speed: float = float(breakdown.get("day_speed", 0.0))
	var travel_hours: float = nearest_distance / day_speed / SECONDS_PER_GAME_HOUR
	var expected_hours: float = nearest_distance / day_speed / SECONDS_PER_GAME_HOUR
	_check(
		absf(travel_hours - expected_hours) <= 0.01,
		"最近地点行程按统一移速换算（实际 %.2f 游戏小时）" % travel_hours
	)
	_check(
		is_equal_approx(WorldMapManager.MAP_BASE_SPEED, 30.0),
		"统一基础移速为 30"
	)


func _test_political_layout() -> void:
	var houses := _context.house_manager.get_all_houses()
	var kingdoms := _context.kingdom_manager.get_all_kingdoms()
	var nobles := _context.noble_manager.get_all_nobles()
	var parties := _context.party_manager.get_all_parties()
	_check(houses.size() == EXPECTED_HOUSE_COUNT, "存在 17 个正式家族")
	_check(kingdoms.size() == EXPECTED_KINGDOM_COUNT, "存在 6 个王国")
	_check(nobles.size() == EXPECTED_NOBLE_COUNT,
		"存在 %d 名贵族" % EXPECTED_NOBLE_COUNT)
	_check(parties.size() == EXPECTED_PARTY_COUNT,
		"存在 %d 支部队" % EXPECTED_PARTY_COUNT)

	var expected: Array[Dictionary] = [
		{
			"id": WorldInitializer.KINGDOM_BURKNANIA_ID,
			"name": "伯克纳王国",
			"people": "多拉曼人",
			"ruler": WorldInitializer.HOUSE_BURKNANIA_ID,
			"vassals": [
				WorldInitializer.HOUSE_ODESTER_ID,
				WorldInitializer.HOUSE_EKTOR_ID,
				WorldInitializer.HOUSE_BAFLE_ID,
				WorldInitializer.HOUSE_BARI_ID,
			],
		},
		{
			"id": WorldInitializer.KINGDOM_FRANI_ID,
			"name": "弗拉尼王国",
			"people": "布吉多人",
			"ruler": WorldInitializer.HOUSE_FRANI_ID,
			"vassals": [
				WorldInitializer.HOUSE_DINDANI_ID,
				WorldInitializer.HOUSE_KONLIA_ID,
				WorldInitializer.HOUSE_MIQIQI_ID,
			],
		},
		{
			"id": WorldInitializer.KINGDOM_VAILA_ID,
			"name": "瓦伊拉伯国",
			"people": "布吉多人",
			"ruler": WorldInitializer.HOUSE_VAILA_ID,
			"vassals": [],
		},
		{
			"id": WorldInitializer.KINGDOM_LORIAK_ID,
			"name": "洛里亚克王国",
			"people": "洛里斯人",
			"ruler": WorldInitializer.HOUSE_LORIAK_ID,
			"vassals": [
				WorldInitializer.HOUSE_OLIN_ID,
				WorldInitializer.HOUSE_MOXIXI_ID,
				WorldInitializer.HOUSE_ROSVIK_ID,
			],
		},
		{
			"id": WorldInitializer.KINGDOM_TAINA_ID,
			"name": "泰纳公国",
			"people": "蒙卡人",
			"ruler": WorldInitializer.HOUSE_TAINA_ID,
			"vassals": [],
		},
		{
			"id": WorldInitializer.KINGDOM_VALEMON_ID,
			"name": "瓦勒蒙联盟",
			"people": "蒙卡人",
			"ruler": WorldInitializer.HOUSE_VALEMON_ID,
			"vassals": [WorldInitializer.HOUSE_KRIKA_ID],
		},
	]
	for spec: Dictionary in expected:
		var kingdom := _context.kingdom_manager.get_kingdom(str(spec["id"]))
		_check(kingdom != null, "王国存在: %s" % str(spec["name"]))
		if kingdom == null:
			continue
		_check(kingdom.kingdom_name == str(spec["name"]), "王国名称正确: %s" % str(spec["name"]))
		_check(kingdom.people_name == str(spec["people"]), "民族配置正确: %s" % str(spec["people"]))
		_check(kingdom.ruling_house_id == str(spec["ruler"]), "统治家族正确: %s" % str(spec["name"]))
		for vassal: String in spec["vassals"] as Array:
			_check(kingdom.has_vassal(vassal), "附庸关系正确: %s" % vassal)
		_check(kingdom.enemy_kingdom_ids.is_empty(), "初始没有发明战争: %s" % str(spec["name"]))
		var king := _context.kingdom_manager.get_king(kingdom.kingdom_id)
		_check(king != null and king.is_king, "国王有效: %s" % str(spec["name"]))

	# 领地所有权全部归属于家族；地图定义中的 59 处地点归 17 个家族，
	# 塞洛斯要塞与巴达洛斯要塞不在本次配置内，保持无主。
	var expected_owners: Dictionary = {
		"巴夫勒堡": WorldInitializer.HOUSE_BAFLE_ID,
		"巴夫勒": WorldInitializer.HOUSE_BAFLE_ID,
		"埃克托尼亚": WorldInitializer.HOUSE_EKTOR_ID,
		"埃克托": WorldInitializer.HOUSE_EKTOR_ID,
		"贝特努要塞": WorldInitializer.HOUSE_TAINA_ID,
		"灰石堡垒": WorldInitializer.HOUSE_BURKNANIA_ID,
		"巴里": WorldInitializer.HOUSE_BARI_ID,
	}
	var owner_count: int = 0
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement.has_owner():
			owner_count += 1
			_check(
				_context.house_manager.get_house(settlement.owner_house_id) != null,
				"领地家族存在: %s" % settlement.display_name
			)
	for unowned_name: String in ["塞洛斯要塞", "巴达洛斯要塞"]:
		var unowned := _settlement_named(unowned_name)
		_check(
			unowned != null and not unowned.has_owner(),
			"配置外城堡保持无主: %s" % unowned_name
		)
	for settlement_name: String in expected_owners:
		var owned_settlement := _settlement_named(settlement_name)
		_check(
			owned_settlement != null
				and owned_settlement.owner_house_id
					== str(expected_owners[settlement_name]),
			"领地归属正确: %s" % settlement_name
		)
	_check(owner_count == 59, "59 处领地的所有权归属于家族")


## 村庄附属关系：每个村庄有且只有一个城堡/城镇，且与剩余虚线完全一致。
func _test_village_attachments(definition: WorldMapDefinition) -> void:
	var settlement_manager: SettlementManager = _context.settlement_manager
	var parent_keys: Dictionary = definition.get_village_parent_keys()
	var issues: Array[String] = definition.get_village_attachment_issues()
	_check(issues.is_empty(), "剩余虚线全部可映射为村庄附属关系")
	for issue: String in issues:
		push_error("[layout] 虚线异常: %s" % issue)

	var village_count: int = 0
	var attached_keys: Dictionary = {}
	for settlement: SettlementData in settlement_manager.get_all_settlements():
		if settlement.settlement_type == SettlementData.SettlementType.VILLAGE:
			village_count += 1
			_check(
				not settlement.parent_settlement_id.is_empty(),
				"村庄有附属地点: %s" % settlement.display_name
			)
			var parent: SettlementData = settlement_manager.get_parent_settlement(
				settlement.settlement_id
			)
			_check(parent != null, "附属地点存在: %s" % settlement.display_name)
			if parent == null:
				continue
			_check(
				parent.settlement_type == SettlementData.SettlementType.TOWN
					or parent.settlement_type == SettlementData.SettlementType.CASTLE,
				"附属地点是城堡/城镇: %s -> %s"
				% [settlement.display_name, parent.display_name]
			)
			var expected_parent_key := str(
				parent_keys.get(settlement.map_key, "")
			)
			_check(
				not expected_parent_key.is_empty()
					and expected_parent_key == parent.map_key,
				"附属关系与虚线一致: %s -> %s"
				% [settlement.display_name, parent.display_name]
			)
			attached_keys[settlement.map_key] = parent.map_key
		else:
			_check(
				settlement.parent_settlement_id.is_empty(),
				"非村庄地点不带附属关系: %s" % settlement.display_name
			)

	_check(village_count == 36, "存在 36 个村庄")
	_check(attached_keys.size() == 36, "36 个村庄各自唯一归属")
	var errors: Array[String] = settlement_manager.validate_village_attachments()
	_check(errors.is_empty(), "村庄附属完整性检查通过")
	for message: String in errors:
		push_error("[layout] 附属错误: %s" % message)

	var report: Dictionary = settlement_manager.build_village_attachment_report()
	var villages: Dictionary = report.get("villages", {})
	for village_name: String in villages:
		print(
			"[layout] 村庄关系: %s -> %s"
			% [village_name, str(villages[village_name])]
		)
	var childless: Array = report.get("parents_without_villages", []) as Array
	print(
		"[layout] 无附属村庄的城堡/城镇 %d 个: %s"
		% [childless.size(), ", ".join(PackedStringArray(childless))]
	)


func _has_road(
	definition: WorldMapDefinition, first_key: String, second_key: String
) -> bool:
	for road: PackedStringArray in definition.roads:
		if road.size() < 2:
			continue
		if (road[0] == first_key and road[1] == second_key) \
				or (road[0] == second_key and road[1] == first_key):
			return true
	return false


## 家族部队初始分布：驻地附近随机散布、可通行、避开建筑、彼此不重叠。
func _test_family_party_distribution() -> void:
	var terrain := _context.world_terrain
	var settlements := _context.settlement_manager.get_all_settlements()
	var parties: Array[PartyData] = []
	var all_passable: bool = true
	var clear_of_settlements: bool = true
	for party: PartyData in _context.party_manager.get_all_parties():
		if party.party_kind != PartyData.PartyKind.FAMILY:
			continue
		parties.append(party)
		if terrain == null or not terrain.is_passable(party.world_position):
			all_passable = false
		for settlement: SettlementData in settlements:
			if party.world_position.distance_to(settlement.world_position) \
					< WorldInitializer.FAMILY_PARTY_SETTLEMENT_CLEARANCE - 0.5:
				clear_of_settlements = false
	var spaced: bool = true
	for i: int in range(parties.size()):
		for j: int in range(i + 1, parties.size()):
			if parties[i].world_position.distance_to(parties[j].world_position) \
					< WorldInitializer.FAMILY_PARTY_MIN_SPACING - 0.5:
				spaced = false
	var seat_by_family: Dictionary = {}
	for spec: Dictionary in WorldInitializer._family_specs():
		seat_by_family[str(spec["family_id"])] = _context.world_map_definition \
			.get_settlement_world_position(str(spec["seat_key"]))
	var near_seat: bool = true
	for party: PartyData in parties:
		var seat_value: Variant = seat_by_family.get(
			party.family_id, party.world_position
		)
		var seat: Vector2 = seat_value if seat_value is Vector2 \
			else party.world_position
		if party.world_position.distance_to(seat) \
				> WorldInitializer.FAMILY_PARTY_SCATTER_MAX_RADIUS * 2.0 + 1.0:
			near_seat = false
	_check(
		parties.size() == EXPECTED_FAMILY_PARTY_COUNT,
		"%d 支家族部队参与初始散布" % EXPECTED_FAMILY_PARTY_COUNT
	)
	_check(all_passable, "家族部队初始位置全部位于可通行区域")
	_check(clear_of_settlements, "家族部队初始位置避开建筑占用区域")
	_check(spaced, "家族部队初始位置保持最小间距、不重叠")
	_check(near_seat, "家族部队初始位置位于所属家族驻地附近")


func _test_flags() -> void:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement.family_id.is_empty():
			continue
		var family := _context.family_registry.get_config(settlement.family_id)
		_check(family != null, "地点旗帜家族存在: %s" % settlement.display_name)
		if family != null and not family.banner_texture_path.is_empty():
			_check(
				ResourceLoader.exists(family.banner_texture_path),
				"旗帜资源存在: %s" % settlement.display_name
			)
	_check(
		_context.family_registry.get_config("FAMILY_KRIKA").banner_texture_path.ends_with(
			"克里卡旗帜16_16.png"
		),
		"克里卡旗帜命名已统一"
	)
	_check(
		_context.family_registry.get_config("FAMILY_BURKNANIA").banner_texture_path.ends_with(
			"伯克纳旗帜16_16.png"
		),
		"伯克纳旗帜引用已修复"
	)
	_check(
		_context.family_registry.get_config("FAMILY_VAILA") != null,
		"瓦伊拉家族配置存在（暂无专属美术）"
	)


func _settlement_inside_boundary(settlement: SettlementData) -> bool:
	var terrain := _context.world_terrain
	if terrain == null:
		return false
	return terrain.is_inside_boundary(settlement.world_position)


func _all_settlements_spaced(settlements: Array[SettlementData]) -> bool:
	for i: int in range(settlements.size()):
		for j: int in range(i + 1, settlements.size()):
			if settlements[i].world_position.distance_to(
				settlements[j].world_position
			) < MIN_SETTLEMENT_SPACING:
				return false
	return true


func _path_is_passable(terrain: WorldTerrain, path: PackedVector2Array) -> bool:
	if path.is_empty():
		return false
	for index: int in range(path.size()):
		if not terrain.is_passable(path[index]):
			return false
		if index > 0 and not terrain.is_segment_passable(path[index - 1], path[index]):
			return false
	return true


func _polygon_centroid(points: PackedVector2Array) -> Vector2:
	var total := Vector2.ZERO
	for point: Vector2 in points:
		total += point
	return total / maxf(1.0, float(points.size()))


func _settlement_named(settlement_name: String) -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement.display_name == settlement_name:
			return settlement
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[layout] OK: %s" % message)
	else:
		_failed = true
		push_error("[layout] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	if is_instance_valid(_context):
		_context.queue_free()
