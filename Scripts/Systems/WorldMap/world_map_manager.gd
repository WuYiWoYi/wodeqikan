class_name WorldMapManager
extends RefCounted
## 大地图坐标、移动与跟随时目标的统一处理者。
##
## 只修改 PartyData 的大地图字段；不创建图标、不操作 UI。
## 视觉节点读取数据并在 _process 中插值。

const ARRIVAL_RADIUS: float = 2.0
## ---------------------------------------------------------------------------
## 大地图统一实际移速（所有玩家/NPC/村民/商队共用）
## ---------------------------------------------------------------------------
## V0 = 30 - S + C + H - P
## 夜间再乘以 0.75。结果四舍五入保留一位小数，并保证不低于 MIN_MAP_SPEED。
## 旧版“基础速度 × 0.08”的换算只保留在存档兼容字段中，不再参与实际移动。
const MAP_BASE_SPEED: float = 30.0
## 部队人数超过该值后，每多 1 人移速 -0.1。
const SPEED_SIZE_THRESHOLD: int = 30
const SPEED_SIZE_PENALTY_PER_UNIT: float = 0.1
## 每名骑兵 +0.2 移速。
const SPEED_CAVALRY_BONUS_PER_UNIT: float = 0.2
## 每匹空闲背包马 +0.1，但最多按未骑马步兵人数计算。
const SPEED_SPARE_HORSE_BONUS_PER_UNIT: float = 0.1
## 每名俘虏 -0.1 移速。
const SPEED_PRISONER_PENALTY_PER_UNIT: float = 0.1
## 夜间（19:00–24:00、00:00–05:00）整体移速乘以该系数。
const NIGHT_SPEED_MULTIPLIER: float = 0.75
const NIGHT_START_HOUR: int = 19
const NIGHT_END_HOUR: int = 5
## 最终安全下限：任何修正都不会让部队获得 0 或负移速。
const MIN_MAP_SPEED: float = 1.0
## 跟随目标位置的刷新间隔（世界秒），避免每个 tick 都重新寻路。
const FOLLOW_REFRESH_INTERVAL: float = 0.5
## 与跟随目标距离小于该值视为追上，结束跟随。
const FOLLOW_COMPLETE_RADIUS: float = 14.0
## 跟随目标移动超过该距离才重新寻路，避免原地抖动时反复计算 A*。
const PATH_REFRESH_DISTANCE: float = 32.0
## 部队停止移动且与建筑距离不超过该值时，视为已进入建筑。
## 与大地图停留部队旗帜使用同一判定半径。
const PARTY_SETTLEMENT_RADIUS: float = 26.0

var world_bounds: Rect2 = Rect2()
## 绑定时启用边界/湖泊/山脉寻路；旧存档或手动构造的测试世界保持直线移动。
var terrain: WorldTerrain = null
var _party_manager: PartyManager = null
var _vision_manager: VisionManager = null
var _settlement_manager: SettlementManager = null
## 移速公式需要读取真实兵种构成与骑乘状态；未绑定时退回成员数量。
var _unit_manager: UnitManager = null
## 玩家背包马匹由 PlayerProfile 持有，NPC 使用 PartyData 背包。
var _player_profile: PlayerProfile = null
var _follow_timer: float = 0.0
## party_id → {points: PackedVector2Array, index: int, goal: Vector2}
## 路径是移动过程的临时状态，不写入 PartyData，也不进入存档。
var _party_paths: Dictionary = {}
## 地点空间索引：Vector2i 单元格 → SettlementData 数组。
## “部队是否位于建筑内”每帧会被全部停留部队查询；逐地点遍历会随
## 部队 × 地点数量增长。索引只缓存地点位置（地点创建后不再移动），
## 在 SettlementManager 的集合版本变化时重建。
var _settlement_cells: Dictionary = {}
var _settlement_index_revision: int = -1
## 单元格边长与进入判定半径一致，保证半径内的地点最多落在相邻单元格。
const SETTLEMENT_INDEX_CELL_SIZE: float = PARTY_SETTLEMENT_RADIUS


func setup(party_manager: PartyManager, vision_manager: VisionManager = null) -> void:
	_party_manager = party_manager
	_vision_manager = vision_manager


## 统一移速所需的只读依赖；未绑定（纯逻辑测试）时使用安全回退值。
func bind_unit_manager(unit_manager: UnitManager) -> void:
	_unit_manager = unit_manager


func bind_player_profile(player_profile: PlayerProfile) -> void:
	_player_profile = player_profile


func bind_vision(vision_manager: VisionManager) -> void:
	_vision_manager = vision_manager


## 由 WorldContext 装配；未绑定时不产生建筑状态判定，旧测试保持原行为。
func bind_settlement_manager(settlement_manager: SettlementManager) -> void:
	_settlement_manager = settlement_manager
	# 换绑仓储后旧索引可能指向旧世界的地点，必须强制重建。
	_settlement_cells.clear()
	_settlement_index_revision = -1


## 部队“已进入建筑”的权威判定：必须已停止移动，且当前坐标位于某个建筑范围内。
## 只看真实当前位置，不读取移动目标或 target_position。
## 返回 stable settlement_id；未进入建筑时返回空字符串。
func get_party_settlement_id(party: PartyData) -> String:
	if party == null or _settlement_manager == null:
		return ""
	if party.movement_state == PartyData.MovementState.MOVING:
		return ""
	_ensure_settlement_index()
	var position: Vector2 = party.world_position
	var cell := _settlement_cell(position)
	var nearest: SettlementData = null
	var nearest_distance: float = PARTY_SETTLEMENT_RADIUS
	# 半径不超过单元格边长，因此只需检查所在格与相邻 8 格。
	for offset_x: int in range(-1, 2):
		for offset_y: int in range(-1, 2):
			var bucket: Variant = _settlement_cells.get(
				cell + Vector2i(offset_x, offset_y)
			)
			if not bucket is Array:
				continue
			for value: Variant in bucket:
				var settlement := value as SettlementData
				if settlement == null:
					continue
				var distance := settlement.world_position.distance_to(position)
				# 与旧判定保持一致：正好落在进入半径上也算已进入。
				if distance <= nearest_distance:
					nearest_distance = distance
					nearest = settlement
	return nearest.settlement_id if nearest != null else ""


func _settlement_cell(position: Vector2) -> Vector2i:
	return Vector2i(
		floori(position.x / SETTLEMENT_INDEX_CELL_SIZE),
		floori(position.y / SETTLEMENT_INDEX_CELL_SIZE)
	)


## 惰性重建：地点集合版本变化或首次查询时建立。
## 地点坐标在创建后不变；毁灭只改变状态，不改变位置，因此无需重新索引。
func _ensure_settlement_index() -> void:
	if _settlement_manager == null:
		return
	var revision: int = _settlement_manager.get_revision()
	if revision == _settlement_index_revision:
		return
	_settlement_index_revision = revision
	_settlement_cells.clear()
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement == null:
			continue
		var cell := _settlement_cell(settlement.world_position)
		var bucket: Array[SettlementData] = []
		if _settlement_cells.has(cell):
			bucket = _settlement_cells[cell] as Array[SettlementData]
		else:
			_settlement_cells[cell] = bucket
		bucket.append(settlement)


## 由 WorldContext 在新世界尺寸与地图定义匹配时装配；传 null 表示回退到直线移动。
func bind_terrain(value: WorldTerrain) -> void:
	terrain = value if value != null and value.is_valid() else null
	_party_paths.clear()


## 玩家移动指令的目标预检：绑定地形时必须落在可通行区域。
## 未绑定地形的旧存档/测试世界保持原有行为，不做额外限制。
func is_passable_position(position: Vector2) -> bool:
	if terrain == null:
		return true
	return terrain.is_passable(position)


func set_party_target(party_id: String, target: Vector2) -> bool:
	if _party_manager == null:
		return false
	var party := _party_manager.get_party(party_id)
	if party == null or not party.is_available_for_world():
		return false

	# 新移动指令覆盖跟随指令；AI 追击仍然是 MOVE，不受这里清除目标的影响。
	if party.current_order == PartyData.OrderType.FOLLOW_PARTY:
		party.current_target_id = ""
	party.target_position = _clamp_to_world(target)
	party.current_order = PartyData.OrderType.MOVE
	party.movement_state = PartyData.MovementState.MOVING
	_party_paths.erase(party.party_id)
	return true


## 让 follower 持续追赶 target 的最新位置。
## 目标必须存在、可用、有存活成员。
## 跟随只由玩家主动点击地图部队触发：部队图标始终可见，
## 因此不要求目标处于观察者视野内，否则远距离点击只会走向旧坐标，
## 目标继续巡逻后就再也追不上（中立家族骑士等不会主动接近玩家）。
func set_party_follow(follower_id: String, target_id: String) -> bool:
	if _party_manager == null:
		return false
	var follower := _party_manager.get_party(follower_id)
	var target := _party_manager.get_party(target_id)
	if follower == null or target == null or follower_id == target_id:
		return false
	if not follower.is_available_for_world() or not target.is_available_for_world():
		return false
	if target.member_unit_ids.is_empty():
		return false
	# 目标已经在建筑内时不建立新的跟随；调用方可退回普通移动。
	if not get_party_settlement_id(target).is_empty():
		return false

	follower.current_order = PartyData.OrderType.FOLLOW_PARTY
	follower.current_target_id = target_id
	follower.target_position = _clamp_to_world(target.world_position)
	follower.movement_state = PartyData.MovementState.MOVING
	_party_paths.erase(follower.party_id)
	return true


## 清除跟随指令；普通移动指令不受影响。
func cancel_follow(party_id: String) -> bool:
	if _party_manager == null:
		return false
	var party := _party_manager.get_party(party_id)
	if party == null or party.current_order != PartyData.OrderType.FOLLOW_PARTY:
		return false
	_clear_follow(party)
	return true


## 仅由 WorldSimulation 在 world_tick 中调用。
func update_party_movement(fixed_delta: float) -> void:
	if _party_manager == null:
		return

	# 每个 tick 先检查被跟随目标是否已进入建筑；进入后立即结束跟随，
	# 不等待 0.5 秒的跟随刷新周期，也不读取目标的移动目标点。
	_clear_follows_into_settlements()

	_follow_timer += fixed_delta
	if _follow_timer >= FOLLOW_REFRESH_INTERVAL:
		_follow_timer = fmod(_follow_timer, FOLLOW_REFRESH_INTERVAL)
		_refresh_follow_targets()

	for party: PartyData in _party_manager.get_all_parties():
		if party == null or not party.is_available_for_world():
			continue
		if party.movement_state != PartyData.MovementState.MOVING:
			continue
		# 每个 tick 只计算一次统一实际移速；夜间 19:00/05:00 切换后
		# 正在移动的部队会在下一个 tick 立即使用新速度，无需重设目标。
		var effective_speed: float = get_effective_movement_speed(party)
		if effective_speed <= 0.0:
			continue

		if terrain != null:
			_update_party_with_terrain(party, fixed_delta, effective_speed)
			continue

		var to_target: Vector2 = party.target_position - party.world_position
		var distance: float = to_target.length()
		if distance <= ARRIVAL_RADIUS:
			party.world_position = party.target_position
			if party.current_order == PartyData.OrderType.FOLLOW_PARTY:
				# 到达的是旧目标点：立即读取目标最新位置，避免每 0.5 秒停顿一次。
				if _refresh_follow_party(party):
					continue
				party.movement_state = PartyData.MovementState.IDLE
			else:
				party.movement_state = PartyData.MovementState.IDLE
				party.current_order = PartyData.OrderType.NONE
			EventBus.party_position_changed.emit(party.party_id)
			# 只在真正到达当前目标时广播；重新下达指令后旧目标不会补发。
			EventBus.party_arrived.emit(party.party_id)
			continue

		var step_distance: float = minf(effective_speed * fixed_delta, distance)
		var next_position := party.world_position + to_target.normalized() * step_distance
		party.world_position = _clamp_to_world(next_position)
		EventBus.party_position_changed.emit(party.party_id)


## 地形模式：沿 A* 折线逐段移动；直线可通行时折线只有首尾两点，
## 与旧版直线移动完全一致，避免为无障碍路段引入额外抖动。
func _update_party_with_terrain(
	party: PartyData, fixed_delta: float, effective_speed: float
) -> void:
	var goal: Vector2 = party.target_position
	var entry_value: Variant = _party_paths.get(party.party_id)
	var needs_path: bool = not (entry_value is Dictionary)
	if not needs_path:
		var entry_snapshot: Dictionary = entry_value
		var entry_goal: Vector2 = entry_snapshot.get("goal", goal)
		if entry_goal.distance_to(goal) > PATH_REFRESH_DISTANCE:
			needs_path = true
		var entry_points: PackedVector2Array = entry_snapshot.get(
			"points", PackedVector2Array()
		)
		if int(entry_snapshot.get("index", 0)) >= entry_points.size():
			needs_path = true
	if needs_path and not _assign_path(party, goal):
		# 没有可通行路线（例如目标位于湖心且无法靠近）：原地停下，
		# 绝不退化为穿山直线。
		party.target_position = party.world_position
		party.movement_state = PartyData.MovementState.IDLE
		party.current_order = PartyData.OrderType.NONE
		_party_paths.erase(party.party_id)
		EventBus.party_position_changed.emit(party.party_id)
		return

	var entry: Dictionary = _party_paths.get(party.party_id)
	if entry.is_empty():
		return
	var points: PackedVector2Array = entry.get("points", PackedVector2Array())
	var index: int = int(entry.get("index", 0))
	var remaining: float = effective_speed * fixed_delta
	var moved: bool = false
	while remaining > 0.0 and index < points.size():
		var waypoint: Vector2 = points[index]
		var offset: Vector2 = waypoint - party.world_position
		var distance: float = offset.length()
		if distance <= ARRIVAL_RADIUS:
			party.world_position = waypoint
			index += 1
			continue
		var step: float = minf(remaining, distance)
		party.world_position = _clamp_to_world(
			party.world_position + offset.normalized() * step
		)
		remaining -= step
		moved = true
		if distance - step <= ARRIVAL_RADIUS:
			party.world_position = waypoint
			index += 1
	entry["index"] = index
	if moved:
		EventBus.party_position_changed.emit(party.party_id)

	if index >= points.size():
		_finish_terrain_arrival(party)


func _assign_path(party: PartyData, goal: Vector2) -> bool:
	if terrain == null or party == null:
		return false
	if not terrain.is_passable(party.world_position):
		party.world_position = terrain.nearest_passable_point(party.world_position)
	var path: PackedVector2Array = terrain.find_path(party.world_position, goal)
	if path.size() < 2:
		_party_paths.erase(party.party_id)
		return false
	# path[0] 是当前（或收敛后的）位置；从下一个点开始走。
	_party_paths[party.party_id] = {
		"points": path,
		"index": 1,
		"goal": goal,
	}
	return true


func _finish_terrain_arrival(party: PartyData) -> void:
	_party_paths.erase(party.party_id)
	if party.current_order == PartyData.OrderType.FOLLOW_PARTY:
		if _refresh_follow_party(party):
			EventBus.party_position_changed.emit(party.party_id)
			return
		party.movement_state = PartyData.MovementState.IDLE
	else:
		party.movement_state = PartyData.MovementState.IDLE
		party.current_order = PartyData.OrderType.NONE
	party.target_position = party.world_position
	EventBus.party_position_changed.emit(party.party_id)
	# 只在真正到达当前目标时广播；跟随目标移动导致的重新寻路不广播。
	EventBus.party_arrived.emit(party.party_id)


## 大地图实际速度的唯一计算入口。玩家、NPC、村民、商队等所有部队共用；
## 移动、顶栏、悬浮与 ALT 明细都读取该结果，不存在第二套公式。
## PartyData.movement_speed 仅为旧存档兼容字段，不再参与实际移速。
func get_effective_movement_speed(party: PartyData) -> float:
	return float(get_movement_speed_breakdown(party).get("effective", 0.0))


## 完整的统一移速构成；UI 只读取这里的结果，不自行重算。
## 白天：V = Round1(30 - S + C + H - P)
## 夜间：V = Round1((30 - S + C + H - P) × 0.75)
func get_movement_speed_breakdown(party: PartyData) -> Dictionary:
	var empty_items: Array[Dictionary] = []
	if party == null:
		return {
			"effective": 0.0,
			"base": MAP_BASE_SPEED,
			"day_speed": 0.0,
			"size_penalty": 0.0,
			"cavalry_bonus": 0.0,
			"spare_horse_bonus": 0.0,
			"prisoner_penalty": 0.0,
			"night_penalty": 0.0,
			"is_night": false,
			"member_count": 0,
			"cavalry_count": 0,
			"unmounted_foot_count": 0,
			"backpack_mount_count": 0,
			"prisoner_count": 0,
			"items": empty_items,
		}

	var stats: Dictionary = _get_speed_stats(party)
	var member_count: int = int(stats.get("member_count", 0))
	var cavalry_count: int = int(stats.get("cavalry_count", 0))
	var foot_count: int = int(stats.get("unmounted_foot_count", 0))
	var backpack_mounts: int = int(stats.get("backpack_mount_count", 0))
	var prisoner_count: int = int(stats.get("prisoner_count", 0))

	var size_penalty: float = (
		float(maxi(0, member_count - SPEED_SIZE_THRESHOLD))
		* SPEED_SIZE_PENALTY_PER_UNIT
	)
	var cavalry_bonus: float = (
		float(cavalry_count) * SPEED_CAVALRY_BONUS_PER_UNIT
	)
	# 空闲马最多按未骑马步兵人数加成，避免倒卖马匹无限加速。
	var spare_horses: int = mini(
		maxi(0, backpack_mounts), maxi(0, foot_count)
	)
	var spare_horse_bonus: float = (
		float(spare_horses) * SPEED_SPARE_HORSE_BONUS_PER_UNIT
	)
	var prisoner_penalty: float = (
		float(prisoner_count) * SPEED_PRISONER_PENALTY_PER_UNIT
	)

	var day_speed: float = _round_speed(
		MAP_BASE_SPEED - size_penalty + cavalry_bonus
		+ spare_horse_bonus - prisoner_penalty
	)
	var is_night: bool = is_night_time()
	var effective: float = day_speed
	var night_penalty: float = 0.0
	if is_night:
		effective = _round_speed(day_speed * NIGHT_SPEED_MULTIPLIER)
		night_penalty = _round_speed(effective - day_speed)
	effective = maxf(MIN_MAP_SPEED, effective)

	# 只展示当前实际生效的项目：数值为零的加成/惩罚不占一行。
	# 基础移速与最终移速始终由 UI 展示，不受该过滤影响。
	var items: Array[Dictionary] = [
		_make_speed_item("基础移速", MAP_BASE_SPEED),
	]
	_append_active_speed_item(items, "部队规模", -size_penalty)
	_append_active_speed_item(items, "部队中的骑兵", cavalry_bonus)
	_append_active_speed_item(items, "空闲的马", spare_horse_bonus)
	_append_active_speed_item(items, "俘虏", -prisoner_penalty)
	# 白天不显示夜间项；夜间显示实际 25% 惩罚值。
	if is_night:
		_append_active_speed_item(items, "夜间行军", night_penalty)

	return {
		"effective": effective,
		"base": MAP_BASE_SPEED,
		"day_speed": day_speed,
		"size_penalty": size_penalty,
		"cavalry_bonus": cavalry_bonus,
		"spare_horse_bonus": spare_horse_bonus,
		"prisoner_penalty": prisoner_penalty,
		"night_penalty": night_penalty,
		"is_night": is_night,
		"member_count": member_count,
		"cavalry_count": cavalry_count,
		"unmounted_foot_count": foot_count,
		"backpack_mount_count": backpack_mounts,
		"prisoner_count": prisoner_count,
		"items": items,
	}


## 夜间行军：19:00–24:00 与 00:00–05:00，按游戏世界时间判断。
func is_night_time() -> bool:
	var hour: int = int(TimeManager.get_date_parts()["hour"])
	return hour >= NIGHT_START_HOUR or hour < NIGHT_END_HOUR


## 统计移速公式所需的真实部队数据；不修改任何实体字段。
func _get_speed_stats(party: PartyData) -> Dictionary:
	var member_count: int = 0
	var cavalry_count: int = 0
	var unmounted_foot_count: int = 0
	if _unit_manager != null:
		for unit_id: String in party.member_unit_ids:
			var unit := _unit_manager.get_unit(unit_id)
			if unit == null or not unit.is_alive():
				continue
			member_count += 1
			# 骑兵判定只依据是否实际装备马匹，不依赖兵种类别：
			# 步兵/玩家装备马匹同样计入；未装备马匹的骑兵兵种不计入。
			if _unit_is_mounted(unit):
				cavalry_count += 1
			else:
				unmounted_foot_count += 1
	else:
		# 纯逻辑测试或旧装配：至少使用成员列表，避免移速变成 0。
		member_count = party.member_unit_ids.size()

	# 背包马匹只统计独立马匹实例；已装备马匹在 UnitData.equipment 中，
	# 不会出现在背包持有者里，因此两类马天然互不重复。
	var holder: Variant = _get_inventory_holder(party)
	var backpack_mount_count: int = 0
	if holder != null and holder.has_method("get_mount_count"):
		backpack_mount_count = int(holder.get_mount_count(""))

	return {
		"member_count": member_count,
		"cavalry_count": cavalry_count,
		"unmounted_foot_count": unmounted_foot_count,
		"backpack_mount_count": backpack_mount_count,
		"prisoner_count": party.prisoner_unit_ids.size(),
	}


## 是否实际装备马匹。MOUNT 装备槽是权威数据，UnitData.is_mounted 是其派生状态；
## 两者任一成立即视为骑兵，避免旧数据/测试夹具与装备槽不同步时漏算。
static func _unit_is_mounted(unit: UnitData) -> bool:
	if unit == null:
		return false
	if unit.is_mounted:
		return true
	var mount_slot: String = EquipmentConfig.SLOT_NAMES[EquipmentConfig.Slot.MOUNT]
	return unit.equipment.has(mount_slot)


## 玩家背包权威在 PlayerProfile；NPC 部队使用自己的 PartyData 背包。
func _get_inventory_holder(party: PartyData) -> Variant:
	if party.is_player_controlled() and _player_profile != null:
		return _player_profile
	return party


static func _round_speed(value: float) -> float:
	return roundf(value * 10.0) / 10.0


## 只追加实际生效的移速项目；四舍五入后为零的项直接隐藏。
static func _append_active_speed_item(
	items: Array[Dictionary], label: String, value: float
) -> void:
	if is_zero_approx(_round_speed(value)):
		return
	items.append(_make_speed_item(label, value))


## ALT 明细统一格式：正数带 +，负数带 -，整数不显示 .0。
static func _make_speed_item(label: String, value: float) -> Dictionary:
	var signed: float = _round_speed(value)
	var display: String = "0"
	if not is_zero_approx(signed):
		var magnitude: float = absf(signed)
		var sign_text: String = "+" if signed > 0.0 else "-"
		if is_equal_approx(magnitude, roundf(magnitude)):
			display = "%s%d" % [sign_text, int(roundf(magnitude))]
		else:
			display = "%s%.1f" % [sign_text, magnitude]
	return {"label": label, "value": signed, "display": display}


func stop_party(party_id: String) -> bool:
	if _party_manager == null:
		return false
	var party := _party_manager.get_party(party_id)
	if party == null:
		return false
	party.target_position = party.world_position
	party.movement_state = PartyData.MovementState.IDLE
	party.current_order = PartyData.OrderType.NONE
	party.current_target_id = ""
	party.attack_intent = false
	party.battle_response_id = ""
	party.battle_response_until = 0.0
	_party_paths.erase(party_id)
	return true


func update_visibility() -> void:
	# 视野由 VisionManager 按需查询；本处保留空实现以兼容既有 tick 顺序。
	pass


func _refresh_follow_targets() -> void:
	if _party_manager == null:
		return
	for party: PartyData in _party_manager.get_all_parties():
		if party == null or party.current_order != PartyData.OrderType.FOLLOW_PARTY:
			continue
		if not _refresh_follow_party(party):
			_clear_follow(party)


## 目标已进入任何建筑（村庄/城镇/城堡）时，跟随方立即失去目标：
## 清除跟随指令与目标引用，并广播事实供大地图暂停时间。
func _clear_follows_into_settlements() -> void:
	if _party_manager == null:
		return
	for party: PartyData in _party_manager.get_all_parties():
		if party == null or party.current_order != PartyData.OrderType.FOLLOW_PARTY:
			continue
		var target := _party_manager.get_party(party.current_target_id)
		var settlement_id: String = get_party_settlement_id(target)
		if settlement_id.is_empty():
			continue
		var target_id: String = target.party_id
		_clear_follow(party)
		EventBus.party_follow_target_entered_settlement.emit(
			party.party_id, target_id, settlement_id
		)


## 更新单个跟随者；仍可跟随返回 true，否则 false（由调用方决定清理）。
func _refresh_follow_party(party: PartyData) -> bool:
	if _party_manager == null or party == null:
		return false
	if party.current_order != PartyData.OrderType.FOLLOW_PARTY:
		return false
	if not party.is_available_for_world():
		return false

	var target := _party_manager.get_party(party.current_target_id)
	if target == null or target.party_id == party.party_id:
		return false
	if target.member_unit_ids.is_empty():
		return false
	# 目标已进入建筑：不再刷新其位置，等待统一清理流程结束跟随。
	if not get_party_settlement_id(target).is_empty():
		return false
	# 目标正在离屏战斗中：保持追击关系但原地等待，战斗结束后自动恢复跟随。
	# 不能直接清除跟随指令，否则玩家追上后目标刚打完仗，双方会僵在原地。
	if not target.is_available_for_world():
		if target.battle_state == PartyData.BattleState.IN_BATTLE:
			party.movement_state = PartyData.MovementState.IDLE
			party.target_position = party.world_position
			return true
		return false
	# 玩家主动点击的追击不因目标离开视野而中断；地图图标始终可见，
	# 中断会让远距离点击巡逻部队时永远无法接触。

	if party.world_position.distance_to(target.world_position) <= FOLLOW_COMPLETE_RADIUS:
		return false

	party.target_position = _clamp_to_world(target.world_position)
	party.movement_state = PartyData.MovementState.MOVING
	return true


func _clear_follow(party: PartyData) -> void:
	party.target_position = party.world_position
	party.movement_state = PartyData.MovementState.IDLE
	party.current_order = PartyData.OrderType.NONE
	party.current_target_id = ""
	_party_paths.erase(party.party_id)


## 边界收敛：新地图使用真实边界/湖泊/山脉；旧存档或测试世界仍用矩形范围。
func _clamp_to_world(position: Vector2) -> Vector2:
	if terrain != null:
		if terrain.is_passable(position):
			return position
		return terrain.nearest_passable_point(position)
	if world_bounds.size == Vector2.ZERO:
		return position
	var clamped := position
	clamped.x = clampf(clamped.x, world_bounds.position.x, world_bounds.end.x)
	clamped.y = clampf(clamped.y, world_bounds.position.y, world_bounds.end.y)
	return clamped
