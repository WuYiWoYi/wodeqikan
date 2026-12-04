extends Node
## 村民队伍 L2 测试：
## - 新世界初始化时生成在所属村庄外围的野外，初始为普通队伍状态；
## - 抵达城镇/城堡但未进入时仍显示普通图标，不提前生成旗帜；
## - 进入 TRADING 驻留后图标隐藏、建筑下方显示村民旗帜；
## - 返村休息（AT_VILLAGE）同样隐藏图标并在村庄下方显示旗帜；
## - 移动图标与驻留旗帜都使用所属村庄当前家族的旗帜；
## - 队伍数据、货物、所属村庄与阶段不丢失；
## - 交易在停留时间到达后发生，TIPS 在建筑位置浮出；
## - 离开地点后恢复普通图标并返村；城镇与城堡流程一致；
## - 悬浮信息与普通 NPC 完全一致，不包含村民专属字段。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/villager_settlement_station_test.tscn

const MAP_SCENE_PATH: String = "res://Scenes/WorldMap/world_map.tscn"

var _failed: bool = false
var _context: WorldContext = null
var _map: Node = null
var _trade_tips: int = 0


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[villager_station] 测试失败")
		get_tree().quit(1)
	else:
		print("[villager_station] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	if not EventBus.villager_trade_completed.is_connected(_on_trade):
		EventBus.villager_trade_completed.connect(_on_trade)

	_context = WorldContext.new()
	_context.name = "VillagerStationContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id

	var caravan := _find_villager_party()
	_check(caravan != null, "找到村民队伍")
	if caravan == null:
		return
	var destination := _context.settlement_manager.get_settlement(
		caravan.caravan_target_settlement_id
	)
	_check(destination != null, "村民队伍存在所属城镇/城堡")
	if destination == null:
		return
	var village_id: String = caravan.village_id
	var member_count: int = caravan.member_unit_ids.size()
	var cargo_before: int = _cargo_count(caravan)

	# 玩家移动到目标地点附近，保证地点与旗帜处于观测范围。
	var player := _context.get_player_party()
	player.world_position = destination.world_position + Vector2(120.0, 0.0)
	player.target_position = player.world_position
	player.movement_state = PartyData.MovementState.IDLE

	var packed := load(MAP_SCENE_PATH) as PackedScene
	_map = packed.instantiate()
	add_child(_map)
	await get_tree().process_frame
	await get_tree().process_frame
	_map.call("set_battle_mouse_hover_for_test", false)

	_check_initial_field_spawn()

	# 前往途中：仍是普通村民图标，不在地点旗帜中。
	caravan.world_position = destination.world_position + Vector2(200.0, 0.0)
	caravan.target_position = destination.world_position
	caravan.movement_state = PartyData.MovementState.MOVING
	caravan.caravan_phase = PartyData.CaravanPhase.TO_DESTINATION
	_map.call("_process", 0.016)
	_check(
		not bool(_map.call("is_party_stationed", caravan.party_id)),
		"前往途中不判定为已进入地点"
	)
	_check(_icon(caravan).visible, "前往途中显示普通村民部队图标")

	# 抵达：走真实的到达判定，进入停留交易阶段。
	caravan.world_position = destination.world_position
	caravan.target_position = destination.world_position
	caravan.movement_state = PartyData.MovementState.IDLE
	caravan.caravan_phase = PartyData.CaravanPhase.TO_DESTINATION
	caravan.caravan_last_depart_day = _current_day()
	var bar := _map.call(
		"get_stationed_bar", destination.settlement_id
	) as SettlementStationedBar

	# 已抵达但尚未成功进入：不得仅因距离接近就提前隐藏图标或生成旗帜。
	_map.call("_process", 0.5)
	_check(
		not bool(_map.call("is_party_stationed", caravan.party_id)),
		"抵达但未进入时仍不算停留"
	)
	_check(_icon(caravan).visible, "抵达但未进入时仍显示普通部队图标")
	_check(
		bar == null or not bar.get_banner_party_ids().has(caravan.party_id),
		"抵达但未进入时不生成驻留旗帜"
	)

	_context.village_caravan_manager.call(
		"_tick_to_destination", caravan, _current_day()
	)
	_check(
		caravan.caravan_phase == PartyData.CaravanPhase.TRADING,
		"抵达后进入停留交易阶段"
	)

	_map.call("_process", 0.5)
	_check(bool(_map.call("is_party_stationed", caravan.party_id)),
		"进入地点后判定为停留")
	_check(
		_map.call("get_stationed_settlement_id", caravan.party_id)
			== destination.settlement_id,
		"停留地点为所属城镇/城堡"
	)
	_check(not _icon(caravan).visible, "进入地点后隐藏普通部队图标")
	_check(bar != null, "目标地点存在停留旗帜条")
	var village := _context.settlement_manager.get_settlement(village_id)
	var village_family := _context.family_registry.get_config(
		village.family_id if village != null else ""
	)
	var expected_banner: String = (
		village_family.banner_texture_path if village_family != null else ""
	)
	_check(
		_icon(caravan).get_flag_texture_path() == expected_banner,
		"村民移动图标使用所属村庄家族旗帜"
	)
	if bar != null:
		_check(
			bar.get_banner_party_ids().has(caravan.party_id),
			"建筑下方显示村民旗帜"
		)
		var index: int = bar.get_banner_party_ids().find(caravan.party_id)
		var entry: Dictionary = bar.get_entry(index)
		_check(
			str(entry.get("texture_path", "")) == expected_banner,
			"驻留旗帜使用所属村庄家族旗帜"
		)
		if village_family != null:
			_check(
				(entry.get("color", Color.WHITE) as Color)
					== village_family.primary_color,
				"驻留旗帜颜色与所属村庄家族一致"
			)
		# 后续地图刷新不能把旗帜清掉。
		for _i: int in range(30):
			_map.call("_process", 0.016)
		_check(
			bar.visible
				and bar.get_banner_party_ids().has(caravan.party_id),
			"旗帜在后续地图刷新中持续显示"
		)
		# 驻留旗帜只用于识别，与 NPC 旗帜一致，不提供悬浮信息面板。
		_map.call("_apply_party_hover", destination.world_position)
		_check(
			not bool(_map.call("is_hover_panel_visible")),
			"悬浮村民驻留旗帜不弹出队伍信息面板"
		)
	_check(
		_context.party_manager.get_party(caravan.party_id) == caravan,
		"进入地点不删除队伍实体"
	)
	_check(
		caravan.member_unit_ids.size() == member_count
			and caravan.village_id == village_id,
		"进入地点保留成员与所属村庄"
	)

	# 停留时间未到：不提前交易。
	_check(_trade_tips == 0, "刚进入地点不提前弹出交易 TIPS")
	# 目标地点初始可能已满仓；先降到固定值，确保交付可被观测。
	destination.food_stock = 100.0
	var food_before: float = destination.food_stock
	caravan.inventory_data.add_item(SupplyManager.BREAD_ID, 12)
	TimeManager.restore_world_time(
		caravan.caravan_trade_seconds + 0.1,
		TimeManager.SPEED_PAUSED
	)
	_context.village_caravan_manager.call(
		"_tick_trading", caravan, _current_day()
	)
	_check(destination.food_stock > food_before, "停留时间到达后实际交付存粮")
	_check(_trade_tips == 1, "实际交易时弹出一次 TIPS")
	_check(
		_map.find_child("WorldFloatingText", true, false) != null,
		"图标隐藏时交易 TIPS 在建筑位置浮出"
	)

	# 离开地点：恢复普通图标，旗帜移除，队伍继续返村。
	TimeManager.restore_world_time(
		caravan.caravan_depart_seconds + 0.1,
		TimeManager.SPEED_PAUSED
	)
	_context.village_caravan_manager.call(
		"_tick_trading", caravan, _current_day()
	)
	_check(
		caravan.caravan_phase == PartyData.CaravanPhase.RETURNING,
		"停留结束后开始返村"
	)
	_map.call("_process", 0.5)
	_check(
		not bool(_map.call("is_party_stationed", caravan.party_id)),
		"离开地点后不再判定为停留"
	)
	_check(_icon(caravan).visible, "离开地点后恢复普通村民部队图标")
	if bar != null:
		_check(
			not bar.get_banner_party_ids().has(caravan.party_id),
			"离开地点后移除村民旗帜"
		)
	_check(
		_cargo_count(caravan) <= cargo_before + 12,
		"交易后货物数量按实际交付结算"
	)

	_check_distinct_villager_families()
	_check_castle_station()
	_check_home_village_stay()
	_check_unified_party_hover()


## 新世界初始化：村民队伍必须生成在所属村庄外围的野外，而不是村庄内部；
## 初始显示普通队伍图标，不提前进入驻留状态。
func _check_initial_field_spawn() -> void:
	var checked: int = 0
	var failures: Array[String] = []
	var clearance: float = (
		_context.economy_config.caravan_spawn_settlement_clearance
	)
	var sample: PartyData = null
	for party: PartyData in _context.party_manager.get_all_parties():
		if party.party_kind != PartyData.PartyKind.VILLAGER:
			continue
		checked += 1
		if sample == null:
			sample = party
		var village := _context.settlement_manager.get_settlement(
			party.village_id
		)
		if village == null:
			failures.append("%s 缺少所属村庄" % party.party_id)
			continue
		var distance: float = party.world_position.distance_to(
			village.world_position
		)
		if distance < clearance - 0.01:
			failures.append(
				"%s 距村庄 %.1f < %.1f"
				% [party.party_id, distance, clearance]
			)
		if party.caravan_phase != PartyData.CaravanPhase.AT_VILLAGE:
			failures.append("%s 初始阶段异常" % party.party_id)
		if party.movement_state != PartyData.MovementState.IDLE:
			failures.append("%s 初始移动状态异常" % party.party_id)
		if not _context.world_map_manager.get_party_settlement_id(
			party
		).is_empty():
			failures.append("%s 初始就在建筑判定范围内" % party.party_id)
		if bool(_map.call("is_party_stationed", party.party_id)):
			failures.append("%s 初始被判为驻留" % party.party_id)
	_check(
		checked > 0 and failures.is_empty(),
		"新世界村民队伍生成在村庄外野外且初始为普通队伍"
	)
	if not failures.is_empty():
		for failure: String in failures:
			push_error("[villager_station] 初始位置: %s" % failure)

	# 代表性队伍在玩家视野内应显示普通图标，而不是驻留旗帜。
	# 只临时移动玩家，检查后恢复，避免影响后续测试的观测范围。
	if sample != null:
		var player := _context.get_player_party()
		var saved_position: Vector2 = player.world_position
		var saved_target: Vector2 = player.target_position
		player.world_position = sample.world_position + Vector2(60.0, 0.0)
		player.target_position = player.world_position
		player.movement_state = PartyData.MovementState.IDLE
		for _i: int in range(40):
			_map.call("_process", 0.016)
		_check(_icon(sample).visible, "初始化后村民队伍显示普通大地图图标")
		_check(
			not bool(_map.call("is_party_stationed", sample.party_id)),
			"初始化后村民队伍不处于驻留状态"
		)
		player.world_position = saved_position
		player.target_position = saved_target
		player.movement_state = PartyData.MovementState.IDLE


## 返村后真实停留：AT_VILLAGE 且位于自家村庄时，隐藏图标并显示村庄旗帜。
func _check_home_village_stay() -> void:
	var party: PartyData = null
	for candidate: PartyData in _context.party_manager.get_all_parties():
		if candidate.party_kind == PartyData.PartyKind.VILLAGER \
				and candidate.caravan_phase == PartyData.CaravanPhase.AT_VILLAGE:
			party = candidate
			break
	if party == null:
		print("[villager_station] SKIP: 没有可用的返村村民队伍")
		return
	var village := _context.settlement_manager.get_settlement(party.village_id)
	if village == null:
		return
	var player := _context.get_player_party()
	player.world_position = village.world_position + Vector2(120.0, 0.0)
	player.target_position = player.world_position
	player.movement_state = PartyData.MovementState.IDLE

	# 用真实返村抵达逻辑进入 AT_VILLAGE，而不是直接写阶段。
	party.world_position = village.world_position
	party.target_position = village.world_position
	party.movement_state = PartyData.MovementState.IDLE
	party.caravan_phase = PartyData.CaravanPhase.RETURNING
	_context.village_caravan_manager.call("_tick_returning", party)
	_check(
		party.caravan_phase == PartyData.CaravanPhase.AT_VILLAGE,
		"返村抵达后进入村庄休息阶段"
	)
	_map.call("_process", 0.5)
	_check(
		bool(_map.call("is_party_stationed", party.party_id)),
		"村民在所属村庄停留时判定为已进入"
	)
	_check(
		_map.call("get_stationed_settlement_id", party.party_id)
			== village.settlement_id,
		"村庄驻留地点为所属村庄"
	)
	_check(not _icon(party).visible, "村庄驻留时隐藏普通部队图标")
	var bar := _map.call(
		"get_stationed_bar", village.settlement_id
	) as SettlementStationedBar
	_check(
		bar != null and bar.visible
			and bar.get_banner_party_ids().has(party.party_id),
		"村庄下方显示村民驻留旗帜"
	)
	var village_family := _context.family_registry.get_config(
		village.family_id
	)
	if bar != null and village_family != null:
		var index: int = bar.get_banner_party_ids().find(party.party_id)
		var entry: Dictionary = bar.get_entry(index)
		_check(
			str(entry.get("texture_path", ""))
				== village_family.banner_texture_path,
			"村庄驻留旗帜使用村庄所有者家族旗帜"
		)
	for _i: int in range(30):
		_map.call("_process", 0.016)
	_check(
		bar != null and bar.visible
			and bar.get_banner_party_ids().has(party.party_id),
		"村庄驻留旗帜在地图刷新中持续显示"
	)
	_map.call("_apply_party_hover", village.world_position)
	_check(
		not bool(_map.call("is_hover_panel_visible")),
		"悬浮村庄驻留旗帜不弹出队伍信息面板"
	)

	# 清晨从村庄出发：恢复普通图标，移除驻留旗帜。
	_context.village_caravan_manager.call(
		"_tick_at_village", party, _current_day(),
		_context.economy_config.caravan_depart_hour
	)
	_check(
		party.caravan_phase == PartyData.CaravanPhase.TO_DESTINATION,
		"清晨从村庄按既有行程出发"
	)
	_map.call("_process", 0.5)
	_check(
		not bool(_map.call("is_party_stationed", party.party_id)),
		"离开村庄后不再判定为驻留"
	)
	_check(_icon(party).visible, "离开村庄后恢复普通部队图标")
	_check(
		bar != null and not bar.get_banner_party_ids().has(party.party_id),
		"离开村庄后移除驻留旗帜"
	)


## 悬浮信息与普通 NPC 完全一致：字段结构相同，且没有村民专属内容。
func _check_unified_party_hover() -> void:
	var villager: PartyData = null
	for party: PartyData in _context.party_manager.get_all_parties():
		if party.party_kind == PartyData.PartyKind.VILLAGER \
				and not party.member_unit_ids.is_empty():
			villager = party
			break
	if villager == null:
		return
	var villager_classes := _class_keys(villager)
	var reference: PartyData = null
	for party: PartyData in _context.party_manager.get_all_parties():
		if party == villager \
				or party.party_kind == PartyData.PartyKind.VILLAGER \
				or party.party_kind == PartyData.PartyKind.PLAYER:
			continue
		if not party.leader_noble_id.is_empty():
			continue
		if party.member_unit_ids.is_empty():
			continue
		if _class_keys(party) == villager_classes:
			reference = party
			break
	if reference == null:
		print("[villager_station] SKIP: 没有可对比的普通 NPC 队伍")
		return

	_map.call("_show_party_hover", reference)
	var reference_names := _hover_label_names()
	_map.call("_show_party_hover", villager)
	var villager_names := _hover_label_names()
	_check(
		villager_names == reference_names,
		"村民悬浮字段结构与普通 NPC 完全一致"
	)
	for child: Node in _hover_content().get_children():
		if child is not Label:
			continue
		var text: String = (child as Label).text
		for forbidden: String in [
			"所属村庄", "目的地：", "阶段：", "预计返程", "载货："
		]:
			_check(
				not text.contains(forbidden),
				"村民悬浮信息不包含专属字段：%s" % forbidden
			)

	# 野地中的村民与普通 NPC 一样可被悬浮命中。
	_map.call("_hide_party_hover")
	_map.call("_apply_party_hover", villager.world_position)
	_check(
		bool(_map.call("is_hover_panel_visible")),
		"野地村民与普通 NPC 一样可被悬浮命中"
	)


func _class_keys(party: PartyData) -> Array[String]:
	var keys: Array[String] = []
	var counts: Variant = _map.call("_party_class_counts", party)
	for entry: Dictionary in counts:
		if int(entry.get("count", 0)) > 0:
			keys.append(str(entry.get("key", "")))
	keys.sort()
	return keys


func _hover_label_names() -> Array[String]:
	var names: Array[String] = []
	for child: Node in _hover_content().get_children():
		if child is Label:
			names.append(str(child.name))
	return names


func _hover_content() -> Control:
	return _map.get("_hover_content") as Control


## 不同村庄家族的村民队伍各自使用本村家族旗帜，不能共用同一面旗帜。
func _check_distinct_villager_families() -> void:
	var seen_families: Dictionary = {}
	var checked: int = 0
	for party: PartyData in _context.party_manager.get_all_parties():
		if party.party_kind != PartyData.PartyKind.VILLAGER:
			continue
		var village := _context.settlement_manager.get_settlement(
			party.village_id
		)
		if village == null or village.family_id.is_empty():
			continue
		if seen_families.has(village.family_id):
			continue
		var family := _context.family_registry.get_config(village.family_id)
		if family == null:
			continue
		seen_families[village.family_id] = true
		checked += 1
		_check(
			_icon(party).get_flag_texture_path()
				== family.banner_texture_path,
			"村民队伍 %s 使用所属村庄家族旗帜" % party.party_id
		)
		if checked >= 2:
			break
	_check(checked >= 2, "世界中存在至少两个不同家族的村庄村民队伍")


## 城堡目的地同样采用停止-进入-旗帜-离开的完整流程。
func _check_castle_station() -> void:
	var caravan: PartyData = null
	var destination: SettlementData = null
	for party: PartyData in _context.party_manager.get_all_parties():
		if party.party_kind != PartyData.PartyKind.VILLAGER:
			continue
		var candidate := _context.settlement_manager.get_settlement(
			party.caravan_target_settlement_id
		)
		if candidate != null \
				and candidate.settlement_type == SettlementData.SettlementType.CASTLE:
			caravan = party
			destination = candidate
			break
	if caravan == null:
		print("[villager_station] SKIP: 没有以城堡为目的地的村民队伍")
		return

	# 玩家移到城堡附近，保证城堡与其旗帜处于观测范围。
	var player := _context.get_player_party()
	player.world_position = destination.world_position + Vector2(120.0, 0.0)
	player.target_position = player.world_position
	player.movement_state = PartyData.MovementState.IDLE

	caravan.world_position = destination.world_position
	caravan.target_position = destination.world_position
	caravan.movement_state = PartyData.MovementState.IDLE
	caravan.caravan_phase = PartyData.CaravanPhase.TO_DESTINATION
	caravan.caravan_last_depart_day = _current_day()
	_context.village_caravan_manager.call(
		"_tick_to_destination", caravan, _current_day()
	)
	_check(
		caravan.caravan_phase == PartyData.CaravanPhase.TRADING,
		"村民抵达城堡后进入停留"
	)
	_map.call("_process", 0.5)
	var bar := _map.call(
		"get_stationed_bar", destination.settlement_id
	) as SettlementStationedBar
	_check(not _icon(caravan).visible, "进入城堡后隐藏普通部队图标")
	_check(
		bar != null and bar.visible
			and bar.get_banner_party_ids().has(caravan.party_id),
		"城堡下方显示村民驻留旗帜"
	)

	_context.village_caravan_manager.call("_leave_destination", caravan)
	_map.call("_process", 0.5)
	_check(_icon(caravan).visible, "离开城堡后恢复普通部队图标")
	_check(
		bar != null and not bar.get_banner_party_ids().has(caravan.party_id),
		"离开城堡后移除驻留旗帜"
	)


func _find_villager_party() -> PartyData:
	for party: PartyData in _context.party_manager.get_all_parties():
		if party.party_kind == PartyData.PartyKind.VILLAGER:
			return party
	return null


func _icon(party: PartyData) -> PartyIcon:
	return _map.call("get_party_icon", party.party_id) as PartyIcon


func _cargo_count(party: PartyData) -> int:
	var total: int = 0
	for value: Variant in party.inventory_data.stackable_counts.values():
		total += maxi(0, int(value))
	return total


func _current_day() -> int:
	return int(TimeManager.get_date_parts().get("total_days", 0))


func _on_trade(
	_party_id: String,
	_settlement_id: String,
	_settlement_name: String,
	_food: int,
	_sold: Dictionary
) -> void:
	_trade_tips += 1


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[villager_station] OK: %s" % message)
	else:
		_failed = true
		push_error("[villager_station] FAIL: %s" % message)


func _cleanup() -> void:
	if EventBus.villager_trade_completed.is_connected(_on_trade):
		EventBus.villager_trade_completed.disconnect(_on_trade)
	GameManager.world_context = null
	GameManager.player_party_id = ""
	TimeManager.stop_session()
