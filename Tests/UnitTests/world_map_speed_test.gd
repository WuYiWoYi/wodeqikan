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

	# 38 人：20 骑兵 + 18 步兵，其中 10 名步兵未骑马（8 名步兵骑马）。
	for i: int in range(20):
		_add_unit(_player, cavalry)
	for i: int in range(18):
		var unit := _add_unit(_player, infantry)
		if i < 8:
			unit.is_mounted = true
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


func _test_acceptance_formula() -> void:
	var breakdown: Dictionary = _map.get_movement_speed_breakdown(_player)
	_check(
		is_equal_approx(float(breakdown["size_penalty"]), 0.8),
		"38 人部队规模惩罚 -0.8"
	)
	_check(
		is_equal_approx(float(breakdown["cavalry_bonus"]), 4.0),
		"20 名骑兵加成 +4.0"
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
		is_equal_approx(float(breakdown["day_speed"]), 33.7),
		"白天移速 33.7"
	)
	_check(
		is_equal_approx(float(breakdown["effective"]), 33.7),
		"白天最终移速 33.7"
	)
	_check(
		is_equal_approx(
			_map.get_effective_movement_speed(_player), 33.7
		),
		"统一入口返回 33.7"
	)

	var labels: Array[String] = []
	var displays: Array[String] = []
	for item_value: Variant in breakdown["items"]:
		var item: Dictionary = item_value
		labels.append(str(item.get("label", "")))
		displays.append(str(item.get("display", "")))
	_check(labels.has("基础移速") and displays.has("+30"), "ALT 明细包含基础移速 +30")
	_check(labels.has("部队规模") and displays.has("-0.8"), "ALT 明细包含部队规模 -0.8")
	_check(labels.has("部队中的骑兵") and displays.has("+4"), "ALT 明细包含骑兵 +4")
	_check(labels.has("空闲的马") and displays.has("+1"), "ALT 明细包含空闲的马 +1")
	_check(labels.has("俘虏") and displays.has("-0.5"), "ALT 明细包含俘虏 -0.5")
	_check(not labels.has("夜间行军"), "白天不显示夜间行军项")
	_check(not labels.has("大地图移动系数"), "ALT 不再暴露内部移动系数")

	_set_time_hour(20, 0)
	var night: Dictionary = _map.get_movement_speed_breakdown(_player)
	_check(
		is_equal_approx(float(night["effective"]), 25.3),
		"夜间最终移速 25.3（33.7 × 0.75）"
	)
	_check(
		not is_equal_approx(float(night["effective"]), 33.7 - 7.5),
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
		and is_equal_approx(_map.get_effective_movement_speed(_player), 33.7),
		"18:59 仍为白天速度"
	)
	_set_time_hour(19, 0)
	_check(
		_map.is_night_time()
		and is_equal_approx(_map.get_effective_movement_speed(_player), 25.3),
		"19:00 进入夜间并应用 25% 惩罚"
	)
	_set_time_hour(4, 59)
	_check(
		_map.is_night_time()
		and is_equal_approx(_map.get_effective_movement_speed(_player), 25.3),
		"04:59 仍为夜间速度"
	)
	_set_time_hour(5, 0)
	_check(
		not _map.is_night_time()
		and is_equal_approx(_map.get_effective_movement_speed(_player), 33.7),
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
			_add_unit(party, load(CAVALRY_PATH) as UnitConfig)
		for i: int in range(18):
			var unit := _add_unit(party, load(INFANTRY_PATH) as UnitConfig)
			if i < 8:
				unit.is_mounted = true
		for i: int in range(5):
			party.prisoner_unit_ids.append("P_%d_%d" % [kind, i])
		party.inventory_data.add_item(MOUNT_ID, 15)
		# 旧字段取不同值，验证不会绕过统一公式。
		party.movement_speed = 80.0 + float(kind) * 100.0
		_check(
			is_equal_approx(_map.get_effective_movement_speed(party), expected),
			"部队类型 %d 使用同一移速公式" % kind
		)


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
