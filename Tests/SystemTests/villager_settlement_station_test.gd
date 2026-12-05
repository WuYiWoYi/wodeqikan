extends Node
## 村民队伍 L2 测试：
## - 新世界初始化时生成在所属村庄内部，初始即显示驻留旗帜；
## - 抵达城镇/城堡但未进入时仍显示普通图标，不提前生成旗帜；
## - 进入 TRADING 驻留后图标隐藏、建筑下方显示村民旗帜；
## - 返村休息（AT_VILLAGE）同样隐藏图标并在村庄下方显示旗帜；
## - 移动图标与驻留旗帜统一使用村民通用旗帜；
## - 队伍数据、货物、所属村庄与阶段不丢失；
## - 交易在停留时间到达后发生，TIPS 在建筑位置浮出；
## - 离开地点后恢复普通图标并返村；城镇与城堡流程一致；
## - 悬浮信息与普通 NPC 完全一致，不包含村民专属字段。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/villager_settlement_station_test.tscn

const MAP_SCENE_PATH: String = "res://Scenes/WorldMap/world_map.tscn"
const VILLAGER_BANNER_PATH: String = \
	"res://art/正式人物美术/村民相关美术/村民通用旗帜.png"
const GARRISON_BADGE_PATH: String = \
	"res://art/我的骑砍临时美术/正式美术_其他/UI美术/UI_驻军标识.png"
const VILLAGER_BADGE_PATH: String = \
	"res://art/我的骑砍临时美术/正式美术_其他/UI美术/UI_村民标识.png"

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
	var expected_banner: String = VILLAGER_BANNER_PATH
	_check(
		_icon(caravan).get_flag_texture_path() == expected_banner,
		"村民移动图标使用村民通用旗帜"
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
			"驻留旗帜使用村民通用旗帜"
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
	_check_villager_appearance_and_badges()


## 新世界初始化：每支村民队伍必须生成在自己所属村庄内部，
## 初始即判定为驻留，并在地图上显示该村庄的驻留旗帜。
func _check_initial_field_spawn() -> void:
	var checked: int = 0
	var failures: Array[String] = []
	var radius: float = WorldMapManager.PARTY_SETTLEMENT_RADIUS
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
		if distance > radius:
			failures.append(
				"%s 距所属村庄 %.1f > %.1f"
				% [party.party_id, distance, radius]
			)
		if party.caravan_phase != PartyData.CaravanPhase.AT_VILLAGE:
			failures.append("%s 初始阶段异常" % party.party_id)
		if party.movement_state != PartyData.MovementState.IDLE:
			failures.append("%s 初始移动状态异常" % party.party_id)
		if _context.world_map_manager.get_party_settlement_id(
			party
		) != village.settlement_id:
			failures.append("%s 初始不在所属村庄判定范围内" % party.party_id)
	_check(
		checked > 0 and failures.is_empty(),
		"新世界村民队伍均生成在自己所属村庄内部"
	)
	if not failures.is_empty():
		for failure: String in failures:
			push_error("[villager_station] 初始位置: %s" % failure)

	# 代表性队伍在玩家视野内应显示村庄驻留旗帜，而不是野外普通图标。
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
		_check(
			bool(_map.call("is_party_stationed", sample.party_id)),
			"初始化后村民队伍处于所属村庄驻留状态"
		)
		_check(not _icon(sample).visible, "初始化后隐藏普通村民部队图标")
		var sample_bar := _map.call(
			"get_stationed_bar",
			_context.settlement_manager.get_settlement(
				sample.village_id
			).settlement_id
		) as SettlementStationedBar
		_check(
			sample_bar != null and sample_bar.visible
				and sample_bar.get_banner_party_ids().has(sample.party_id),
			"初始化后村庄下方显示村民驻留旗帜"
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
	if bar != null:
		var index: int = bar.get_banner_party_ids().find(party.party_id)
		var entry: Dictionary = bar.get_entry(index)
		_check(
			str(entry.get("texture_path", "")) == VILLAGER_BANNER_PATH,
			"村庄驻留旗帜使用村民通用旗帜"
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
		if party.party_kind != PartyData.PartyKind.VILLAGER \
				or party.member_unit_ids.is_empty():
			continue
		# 初始化后队伍都在村庄内；优先选择已经出发、位于野地的一支，
		# 保证悬浮命中检测的是部队而不是建筑。
		var home := _context.settlement_manager.get_settlement(
			party.village_id
		)
		if home != null and party.world_position.distance_to(
			home.world_position
		) > WorldMapManager.PARTY_SETTLEMENT_RADIUS:
			villager = party
			break
		if villager == null:
			villager = party
	if villager == null:
		return
	if villager == null:
		return
	var villager_home := _context.settlement_manager.get_settlement(
		villager.village_id
	)
	# 无论村民当前在村内还是野地，都移到玩家视野内的空地，
	# 确保命中检测的视野过滤不会排除该村民。
	var player := _context.get_player_party()
	if player != null:
		villager.world_position = player.world_position + Vector2(0.0, -50.0)
	elif villager_home != null:
		villager.world_position = villager_home.world_position + Vector2(
			160.0, 120.0
		)
	villager.target_position = villager.world_position
	villager.movement_state = PartyData.MovementState.IDLE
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
	# 新游戏村民初始在村内，移至野地后需刷新停留判定，否则仍按停留部队过滤。
	_map.call("_update_stationed_parties")
	_map.call("_hide_party_hover")
	_map.call("_apply_party_hover", villager.world_position)
	_check(
		bool(_map.call("is_hover_panel_visible")),
		"野地村民与普通 NPC 一样可被悬浮命中"
	)


## 村民罩袍持久化 / 旧档补齐 / 驻军与村民身份标识仅按真实类型判定。
func _check_villager_appearance_and_badges() -> void:
	var config: AppearanceConfig = _context.appearance_config
	_check(
		config != null and config.villager_tabard_texture_paths.size() == 6,
		"村民罩袍池配置六种样式"
	)
	var caravan := _find_villager_party()
	if caravan == null or config == null:
		return
	var sample := _context.unit_manager.get_unit(caravan.member_unit_ids[0])
	_check(sample != null, "村民队伍包含真实单位")
	if sample == null:
		return
	var first_path: String = UnitAppearance.get_texture_path(
		sample, "tabard_texture_path"
	)
	_check(
		UnitAppearance.get_tabard_variant(sample) == "VILLAGER"
			and config.villager_tabard_texture_paths.has(first_path),
		"村民单位使用村民罩袍池中的样式"
	)
	# 重复确保不会重新随机。
	UnitAppearance.ensure_villager_random(sample, config)
	_check(
		UnitAppearance.get_texture_path(sample, "tabard_texture_path")
			== first_path,
		"已有村民罩袍样式不重新随机"
	)
	# 模拟旧存档缺失外观：读档补齐一次后保持稳定。
	sample.appearance = {}
	_context.village_caravan_manager.call("ensure_caravans")
	var assigned: String = UnitAppearance.get_texture_path(
		sample, "tabard_texture_path"
	)
	_check(
		UnitAppearance.get_tabard_variant(sample) == "VILLAGER"
			and config.villager_tabard_texture_paths.has(assigned),
		"旧存档村民读档时补充分配罩袍"
	)
	_context.village_caravan_manager.call("ensure_caravans")
	_check(
		UnitAppearance.get_texture_path(sample, "tabard_texture_path")
			== assigned,
		"补充分配后再次读档保持同一样式"
	)
	# 模拟再次读取仍无外观记录的旧档：同一 unit_id 必须得到同一样式。
	sample.appearance = {}
	_context.village_caravan_manager.call("ensure_caravans")
	_check(
		UnitAppearance.get_texture_path(sample, "tabard_texture_path")
			== assigned,
		"未保存时重复读档仍按 unit_id 得到同一样式"
	)
	# 场景内纯表现村民以稳定键取样式，重复构建结果一致。
	var key_appearance: Dictionary = \
		UnitAppearance.build_villager_appearance_for_key(
			config, "town_citizen_0"
		)
	var key_appearance_again: Dictionary = \
		UnitAppearance.build_villager_appearance_for_key(
			config, "town_citizen_0"
		)
	_check(
		key_appearance == key_appearance_again
			and str(key_appearance.get("tabard_variant", "")) == "VILLAGER"
			and config.villager_tabard_texture_paths.has(
				str(key_appearance.get("tabard_texture_path", ""))
			),
		"场景市民按稳定键获得固定村民罩袍"
	)
	# 驻扎条目身份标识：驻军按 kind，村民按真实 party_kind，普通部队不显示。
	_check(
		str(_map.call("_stationed_badge_path", {"kind": "garrison"}))
			== GARRISON_BADGE_PATH,
		"驻军条目使用驻军专属标识"
	)
	_check(
		str(_map.call("_stationed_badge_path", {
			"kind": "party", "is_villager": true,
		})) == VILLAGER_BADGE_PATH,
		"村民队伍条目使用村民专属标识"
	)
	_check(
		str(_map.call("_stationed_badge_path", {
			"kind": "party", "is_villager": false,
		})) == "",
		"普通停留部队不显示特殊身份标识"
	)
	# 结构校验：驻军/村民条目同时具有左上角标识与右下角人数，普通条目没有标识。
	var garrison_panel := _map.call("_make_stationed_entry", {
		"kind": "garrison", "count": 12, "name": "城堡驻军",
	}) as Control
	var garrison_badge := garrison_panel.find_child(
		"StationedBadge", true, false
	) as TextureRect
	_check(
		garrison_panel.find_child("StationedCount", true, false) != null
			and garrison_badge != null
			and garrison_badge.position == Vector2(3.0, 3.0)
			and garrison_badge.size == Vector2(24.0, 24.0),
		"驻军条目左上角标识与右下角人数同时存在且尺寸固定"
	)
	var garrison_count := garrison_panel.find_child(
		"StationedCount", true, false
	) as Label
	_check(
		garrison_count != null
			and garrison_count.get_theme_font_size("font_size") >= 15
			and garrison_count.anchor_left == 1.0
			and garrison_count.anchor_top == 1.0
			and garrison_count.anchor_right == 1.0
			and garrison_count.anchor_bottom == 1.0,
		"右下角人数文本字号增大且保持右下角锚定"
	)
	var villager_panel := _map.call("_make_stationed_entry", {
		"kind": "party", "party_id": "villager_badge_probe",
		"is_villager": true, "count": 8, "name": "村民队伍",
		"faction_id": "FACTION_VILLAGER",
	}) as Control
	_check(
		villager_panel.find_child("StationedCount", true, false) != null
			and villager_panel.find_child(
				"StationedBadge", true, false
			) != null,
		"村民队伍条目左上角标识与右下角人数同时存在"
	)
	var normal_panel := _map.call("_make_stationed_entry", {
		"kind": "party", "party_id": "normal_badge_probe",
		"is_villager": false, "count": 6, "name": "普通部队",
	}) as Control
	_check(
		normal_panel.find_child("StationedCount", true, false) != null
			and normal_panel.find_child(
				"StationedBadge", true, false
			) == null,
		"普通停留部队保留人数但不显示身份标识"
	)
	garrison_panel.free()
	villager_panel.free()
	normal_panel.free()
	# 村民与驻军的敌我外圈关系使用同一套政治关系接口。
	for party: PartyData in _context.party_manager.get_all_parties():
		if party.party_kind != PartyData.PartyKind.VILLAGER:
			continue
		var village := _context.settlement_manager.get_settlement(
			party.village_id
		)
		if village == null:
			continue
		var expected: int = _context.faction_manager \
			.get_player_relation_for_house(village.owner_house_id) \
			if not village.owner_house_id.is_empty() \
			else FactionManager.PlayerRelation.NEUTRAL
		_check(
			_context.faction_manager.get_player_relation_for_party(
				party.party_id
			) == expected,
			"村民队伍外圈关系跟随所属村庄政治归属"
		)
		break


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


## 不同村庄家族的村民队伍统一使用村民通用旗帜，不再跟随家族旗帜。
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
			_icon(party).get_flag_texture_path() == VILLAGER_BANNER_PATH,
			"村民队伍 %s 使用村民通用旗帜" % party.party_id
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
	# 地点面板条目按真实部队类型标记村民；驻军条目不得被误判为村民。
	var villager_entry_found: bool = false
	var garrison_marked_villager: bool = false
	for entry: Dictionary in _context.get_stationed_troop_entries(
		destination.settlement_id
	):
		if str(entry.get("party_id", "")) == caravan.party_id:
			villager_entry_found = bool(entry.get("is_villager", false))
		if str(entry.get("kind", "")) == "garrison" \
				and bool(entry.get("is_villager", false)):
			garrison_marked_villager = true
	_check(villager_entry_found, "驻扎条目标记真实村民队伍身份")
	_check(not garrison_marked_villager, "驻军条目不会被误判为村民")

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
