extends Node
## 大地图统一移速测试：
## - 玩家/NPC/村民/商队共用同一公式 V = 30 - S + C + H - P；
## - 夜间（19:00–24:00、00:00–05:00）×0.75；
## - ALT 明细与实际移动距离完全一致；
## - 旧 PartyData.movement_speed 不再影响实际移速。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/UnitTests/world_map_speed_test.tscn

const INFANTRY_PATH: String = "res://Data/Units/infantry_militia.tres"
const CAVALRY_PATH: String = "res://Data/Units/mercenary_mounted_sergeant.tres"
const MOUNT_PATH: String = "res://Data/Equipment/mount_horse_01.tres"
const MOUNT_ID: String = "mount_horse_01"
## 1x 下 30 游戏分钟 = 1 世界秒。
const SECONDS_PER_GAME_MINUTE: float = 1.0 / 30.0

var _failed: bool = false
var _ids: IdGenerator = null
var _units: UnitManager = null
var _parties: PartyManager = null
var _map: WorldMapManager = null
var _profile: PlayerProfile = null
var _player: PartyData = null


func _ready() -> void:
	_run()
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	if _failed:
		push_error("[world_map_speed] 测试失败")
		get_tree().quit(1)
	else:
		print("[world_map_speed] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	if not _setup_fixture():
		return
	_test_acceptance_formula()
	_test_night_boundaries()
	_test_all_party_kinds_use_same_formula()
	_test_mount_based_cavalry_and_player()
	_test_mounted_horse_not_double_counted()
	_test_zero_value_items_hidden()
	_test_actual_movement_matches_breakdown()


func _setup_fixture() -> bool:
	var infantry := load(INFANTRY_PATH) as UnitConfig
	var cavalry := load(CAVALRY_PATH) as UnitConfig
	var mount := load(MOUNT_PATH) as EquipmentConfig
	_check(
		infantry != null and cavalry != null and mount != null,
		"加载步兵、骑兵与马匹配置"
	)
	if infantry == null or cavalry == null or mount == null:
		return false

	_ids = IdGenerator.new()
	_units = UnitManager.new()
	_units.setup(_ids)
	_units.register_unit_config(infantry)
	_units.register_unit_config(cavalry)
	# 注册马匹配置会登记 mount_horse_01 为独立马匹物品，背包数量才按匹统计。
	_units.register_equipment_config(mount)
	_parties = PartyManager.new()
	_parties.setup(_units, _ids)
	_profile = PlayerProfile.new()
	_map = WorldMapManager.new()
	_map.setup(_parties)
	_map.bind_unit_manager(_units)
	_map.bind_player_profile(_profile)

	_player = _parties.create_party(
		"FACTION_PLAYER", Vector2.ZERO, "玩家部队", PartyData.PartyKind.PLAYER
	)
	_player.control_type = PartyData.ControlType.PLAYER
	if _player == null:
		_check(false, "创建玩家部队")
		return false

	# 38 人：28 名实际装备马匹的人员 + 10 名未骑马步兵。
	# 骑兵判定只看 MOUNT 装备：骑兵兵种未装马不算骑兵，步兵装马同样计入。
	for i: int in range(20):
		_equip_mount(_add_unit(_player, cavalry))
	for i: int in range(18):
		var unit := _add_unit(_player, infantry)
		if i < 8:
			_equip_mount(unit)
	# 5 名俘虏。
	for i: int in range(5):
		_player.prisoner_unit_ids.append("PRISONER_%d" % i)
	# 背包 15 匹马（只统计数量，不要求真实分配）。
	_profile.add_item(MOUNT_ID, 15)
	_set_time_hour(12, 0)
	return true


func _add_unit(party: PartyData, config: UnitConfig) -> UnitData:
	var unit := _units.create_unit(config, party.faction_id)
	_parties.add_member(party.party_id, unit.unit_id)
	return unit


## 测试夹具：写入 MOUNT 装备槽（与真实装备流程保持同一权威字段）。
func _equip_mount(unit: UnitData) -> void:
	if unit == null:
		return
	unit.equipment[EquipmentConfig.SLOT_NAMES[EquipmentConfig.Slot.MOUNT]] = MOUNT_ID
	unit.is_mounted = true


func _test_acceptance_formula() -> void:
	var breakdown: Dictionary = _map.get_movement_speed_breakdown(_player)
	_check(
		is_equal_approx(float(breakdown["size_penalty"]), 0.8),
		"38 人部队规模惩罚 -0.8"
	)
	_check(
		is_equal_approx(float(breakdown["cavalry_bonus"]), 5.6),
		"28 名装备马匹人员加成 +5.6"
	)
	_check(
		int(breakdown["cavalry_count"]) == 28
			and int(breakdown["unmounted_foot_count"]) == 10,
		"骑兵按实际装备马匹统计（含步兵与玩家规则）"
	)
	_check(
		is_equal_approx(float(breakdown["spare_horse_bonus"]), 1.0),
		"15 匹背包马受 10 名未骑马步兵限制，仅 +1.0"
	)
	_check(
		is_equal_approx(float(breakdown["prisoner_penalty"]), 0.5),
		"5 名俘虏惩罚 -0.5"
	)
	_check(
		is_equal_approx(float(breakdown["day_speed"]), 35.3),
		"白天移速 35.3"
	)
	_check(
		is_equal_approx(float(breakdown["effective"]), 35.3),
		"白天最终移速 35.3"
	)
	_check(
		is_equal_approx(
			_map.get_effective_movement_speed(_player), 35.3
		),
		"统一入口返回 35.3"
	)

	var labels: Array[String] = []
	var displays: Array[String] = []
	for item_value: Variant in breakdown["items"]:
		var item: Dictionary = item_value
		labels.append(str(item.get("label", "")))
		displays.append(str(item.get("display", "")))
	_check(labels.has("基础移速") and displays.has("+30"), "ALT 明细包含基础移速 +30")
	_check(labels.has("部队规模") and displays.has("-0.8"), "ALT 明细包含部队规模 -0.8")
	_check(labels.has("部队中的骑兵") and displays.has("+5.6"), "ALT 明细包含骑兵 +5.6")
	_check(labels.has("空闲的马") and displays.has("+1"), "ALT 明细包含空闲的马 +1")
	_check(labels.has("俘虏") and displays.has("-0.5"), "ALT 明细包含俘虏 -0.5")
	_check(not labels.has("夜间行军"), "白天不显示夜间行军项")
	_check(not labels.has("大地图移动系数"), "ALT 不再暴露内部移动系数")

	_set_time_hour(20, 0)
	var night: Dictionary = _map.get_movement_speed_breakdown(_player)
	_check(
		is_equal_approx(float(night["effective"]), 26.5),
		"夜间最终移速 26.5（35.3 × 0.75）"
	)
	_check(
		not is_equal_approx(float(night["effective"]), 35.3 - 7.5),
		"夜间惩罚不是固定扣除 7.5"
	)
	var has_night_item: bool = false
	for item_value: Variant in night["items"]:
		if str((item_value as Dictionary).get("label", "")) == "夜间行军":
			has_night_item = true
	_check(has_night_item, "夜间显示夜间行军明细")
	_set_time_hour(12, 0)


func _test_night_boundaries() -> void:
	_set_time_hour(18, 59)
	_check(
		not _map.is_night_time()
		and is_equal_approx(_map.get_effective_movement_speed(_player), 35.3),
		"18:59 仍为白天速度"
	)
	_set_time_hour(19, 0)
	_check(
		_map.is_night_time()
		and is_equal_approx(_map.get_effective_movement_speed(_player), 26.5),
		"19:00 进入夜间并应用 25% 惩罚"
	)
	_set_time_hour(4, 59)
	_check(
		_map.is_night_time()
		and is_equal_approx(_map.get_effective_movement_speed(_player), 26.5),
		"04:59 仍为夜间速度"
	)
	_set_time_hour(5, 0)
	_check(
		not _map.is_night_time()
		and is_equal_approx(_map.get_effective_movement_speed(_player), 35.3),
		"05:00 恢复白天速度"
	)
	_set_time_hour(12, 0)


func _test_all_party_kinds_use_same_formula() -> void:
	var expected: float = _map.get_effective_movement_speed(_player)
	for kind: int in [
		int(PartyData.PartyKind.GENERIC),
		int(PartyData.PartyKind.FAMILY),
		int(PartyData.PartyKind.MERCHANT),
		int(PartyData.PartyKind.VILLAGER),
		int(PartyData.PartyKind.CARAVAN),
	]:
		var party := _parties.create_party(
			"FACTION_TEST",
			Vector2.ZERO,
			"同类部队",
			kind as PartyData.PartyKind
		)
		for i: int in range(20):
			_equip_mount(_add_unit(party, load(CAVALRY_PATH) as UnitConfig))
		for i: int in range(18):
			var unit := _add_unit(party, load(INFANTRY_PATH) as UnitConfig)
			if i < 8:
				_equip_mount(unit)
		for i: int in range(5):
			party.prisoner_unit_ids.append("P_%d_%d" % [kind, i])
		party.inventory_data.add_item(MOUNT_ID, 15)
		# 旧字段取不同值，验证不会绕过统一公式。
		party.movement_speed = 80.0 + float(kind) * 100.0
		_check(
			is_equal_approx(_map.get_effective_movement_speed(party), expected),
			"部队类型 %d 使用同一移速公式" % kind
		)


## 骑兵只按实际装备马匹统计：骑兵兵种未装马不算，玩家/步兵装马同样计入。
func _test_mount_based_cavalry_and_player() -> void:
	var party := _parties.create_party(
		"FACTION_TEST", Vector2.ZERO, "装马判定", PartyData.PartyKind.GENERIC
	)
	var player_unit := _add_unit(party, load(CAVALRY_PATH) as UnitConfig)
	player_unit.is_player_character = true
	# 骑兵兵种配置可能自带默认坐骑；先卸下，验证“未装备马匹不计入”。
	_unequip_mount(player_unit)
	var foot_unit := _add_unit(party, load(INFANTRY_PATH) as UnitConfig)
	_set_time_hour(12, 0)

	var baseline: Dictionary = _map.get_movement_speed_breakdown(party)
	_check(
		int(baseline["cavalry_count"]) == 0
			and not _item_labels(baseline).has("部队中的骑兵"),
		"骑兵兵种未装备马匹时不提供骑兵加成"
	)
	_check(
		is_equal_approx(float(baseline["effective"]), 30.0),
		"无骑兵、无背包马时移速为 30.0"
	)

	_equip_mount(player_unit)
	var player_mounted: Dictionary = _map.get_movement_speed_breakdown(party)
	_check(
		int(player_mounted["cavalry_count"]) == 1
			and is_equal_approx(float(player_mounted["effective"]), 30.2),
		"玩家本人装备马匹后计入骑兵并 +0.2"
	)

	_equip_mount(foot_unit)
	var both_mounted: Dictionary = _map.get_movement_speed_breakdown(party)
	_check(
		int(both_mounted["cavalry_count"]) == 2
			and is_equal_approx(float(both_mounted["effective"]), 30.4),
		"步兵装备马匹同样计入骑兵，按人数累计加成"
	)

	_unequip_mount(foot_unit)
	var player_only: Dictionary = _map.get_movement_speed_breakdown(party)
	_check(
		int(player_only["cavalry_count"]) == 1
			and is_equal_approx(float(player_only["effective"]), 30.2),
		"卸下马匹后对应骑兵加成消失"
	)


## 已装备马匹从背包移出：不会同时计入骑兵加成与空闲马加成。
func _test_mounted_horse_not_double_counted() -> void:
	var party := _parties.create_party(
		"FACTION_TEST", Vector2.ZERO, "马匹去重", PartyData.PartyKind.GENERIC
	)
	var unit := _add_unit(party, load(INFANTRY_PATH) as UnitConfig)
	party.inventory_data.add_item(MOUNT_ID, 2)
	_check(
		_units.equip_mount(unit.unit_id, MOUNT_ID, party),
		"真实装备流程：从背包取一匹马装备"
	)
	_set_time_hour(12, 0)
	var breakdown: Dictionary = _map.get_movement_speed_breakdown(party)
	_check(
		int(breakdown["cavalry_count"]) == 1
			and int(breakdown["backpack_mount_count"]) == 1,
		"已装备的 1 匹马不再计入背包空闲马"
	)
	_check(
		is_equal_approx(float(breakdown["cavalry_bonus"]), 0.2),
		"装备马匹的人员只提供一次骑兵加成"
	)
	_check(
		not _item_labels(breakdown).has("空闲的马"),
		"没有未骑马步兵时不显示空闲马加成"
	)


## 没有实际影响的项目不显示：仅基础移速占一行。
func _test_zero_value_items_hidden() -> void:
	var party := _parties.create_party(
		"FACTION_TEST", Vector2.ZERO, "零值过滤", PartyData.PartyKind.GENERIC
	)
	for i: int in range(10):
		_add_unit(party, load(INFANTRY_PATH) as UnitConfig)
	_set_time_hour(12, 0)
	var breakdown: Dictionary = _map.get_movement_speed_breakdown(party)
	var labels: Array[String] = _item_labels(breakdown)
	_check(
		labels.size() == 1 and labels[0] == "基础移速",
		"零值项目全部隐藏，仅保留基础移速"
	)


func _item_labels(breakdown: Dictionary) -> Array[String]:
	var labels: Array[String] = []
	for item_value: Variant in breakdown.get("items", []):
		labels.append(str((item_value as Dictionary).get("label", "")))
	return labels


func _unequip_mount(unit: UnitData) -> void:
	if unit == null:
		return
	unit.equipment.erase(
		EquipmentConfig.SLOT_NAMES[EquipmentConfig.Slot.MOUNT]
	)
	unit.is_mounted = false


func _test_actual_movement_matches_breakdown() -> void:
	var speed: float = _map.get_effective_movement_speed(_player)
	_player.world_position = Vector2(1000.0, 1000.0)
	_player.target_position = Vector2(3000.0, 1000.0)
	_player.movement_state = PartyData.MovementState.MOVING
	_player.current_order = PartyData.OrderType.MOVE
	var before: Vector2 = _player.world_position
	_map.update_party_movement(1.0)
	_check(
		is_equal_approx(_player.world_position.x - before.x, speed),
		"实际移动距离等于 ALT 显示的最终移速"
	)
	# 跨入夜间后无需重设目标，下一个 tick 立即使用新速度。
	_set_time_hour(20, 0)
	var night_before: Vector2 = _player.world_position
	_map.update_party_movement(1.0)
	_check(
		is_equal_approx(
			_player.world_position.x - night_before.x,
			_map.get_effective_movement_speed(_player)
		),
		"夜间切换后移动中的部队立即更新速度"
	)
	_set_time_hour(12, 0)
	_map.stop_party(_player.party_id)


# ---------------------------------------------------------------------------
# 工具
# ---------------------------------------------------------------------------


func _set_time_hour(hour: int, minute: int) -> void:
	var total_minutes: float = float(hour * 60 + minute)
	TimeManager.restore_world_time(
		total_minutes * SECONDS_PER_GAME_MINUTE, TimeManager.SPEED_PAUSED
	)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[world_map_speed] OK: %s" % message)
	else:
		_failed = true
		push_error("[world_map_speed] FAIL: %s" % message)
