class_name WorldMapManager
extends RefCounted
## 大地图坐标、移动与跟随时目标的统一处理者。
##
## 只修改 PartyData 的大地图字段；不创建图标、不操作 UI。
## 视觉节点读取数据并在 _process 中插值。

const ARRIVAL_RADIUS: float = 2.0
## 大地图实际移动速度倍率。所有部队都经过 update_party_movement 的统一入口，
## 因此只在这里乘一次；PartyData.movement_speed 仍保存原始基础速度，
## 小地图/战斗移动完全不受影响。
##
## 0.08 来自地图时间标定：参考图中最近的两个地点相距 86.2 像素，
## 换算为世界坐标 431 像素；玩家基础速度 150，6 游戏小时 = 36 世界秒，
## 因此 150 × 36 × scale ≈ 431 → scale ≈ 0.08。
const WORLD_MAP_SPEED_SCALE: float = 0.08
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
		if party.movement_speed <= 0.0:
			continue

		if terrain != null:
			_update_party_with_terrain(party, fixed_delta)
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

		var step_distance: float = minf(
			get_effective_movement_speed(party) * fixed_delta, distance
		)
		var next_position := party.world_position + to_target.normalized() * step_distance
		party.world_position = _clamp_to_world(next_position)
		EventBus.party_position_changed.emit(party.party_id)


## 地形模式：沿 A* 折线逐段移动；直线可通行时折线只有首尾两点，
## 与旧版直线移动完全一致，避免为无障碍路段引入额外抖动。
func _update_party_with_terrain(party: PartyData, fixed_delta: float) -> void:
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
	var remaining: float = get_effective_movement_speed(party) * fixed_delta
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


## 大地图实际速度（含统一倍率）。仅用于移动计算与测试展示；
## 不改写 PartyData.movement_speed，避免重复乘系数。
func get_effective_movement_speed(party: PartyData) -> float:
	if party == null:
		return 0.0
	return party.movement_speed * WORLD_MAP_SPEED_SCALE


## 当前速度的统一构成明细，供顶部信息栏与悬浮提示直接展示。
## 不实现第二套速度公式：最终值必须等于 get_effective_movement_speed()。
func get_movement_speed_breakdown(party: PartyData) -> Dictionary:
	if party == null:
		return {
			"effective": 0.0,
			"base": 0.0,
			"scale": WORLD_MAP_SPEED_SCALE,
			"items": [] as Array[Dictionary],
		}
	var base: float = maxf(0.0, party.movement_speed)
	var effective: float = get_effective_movement_speed(party)
	var items: Array[Dictionary] = [
		{"label": "基础移速", "value": base, "display": "%.1f" % base},
		{
			"label": "大地图移动系数",
			"value": WORLD_MAP_SPEED_SCALE,
			"display": "×%.2f" % WORLD_MAP_SPEED_SCALE,
		},
	]
	return {
		"effective": effective,
		"base": base,
		"scale": WORLD_MAP_SPEED_SCALE,
		"items": items,
	}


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
