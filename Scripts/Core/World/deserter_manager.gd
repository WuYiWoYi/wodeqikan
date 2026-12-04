class_name DeserterManager
extends RefCounted
## 领主战死后的残部处理与逃兵延迟刷新。
##
## 只处理“本场战斗中领主单位永久死亡”的情况：
## - 领主所在方战败：原部队移除，伤兵仍走既有俘虏流程；
## - 领主所在方获胜：剩余成员转为独立逃兵队伍；
## - 双方领主都战死：两方剩余成员各自转为逃兵队伍，不合并。
##
## 延迟刷新只保存待生成记录（身份、成员、位置、预计时间），
## 不保存场景节点；读档后按绝对世界时间继续，不重新随机等待时间。

const DESERTER_FACTION_ID: String = "FACTION_DESERTER"
const DESERTER_PARTY_NAME: String = "逃兵队伍"
## 延迟刷新时间范围（游戏小时，含端点）。
const SPAWN_DELAY_MIN_HOURS: int = 6
const SPAWN_DELAY_MAX_HOURS: int = 12
## 在原始位置附近随机生成；随机失败时用固定偏移兜底。
const SPAWN_MIN_RADIUS: float = 60.0
const SPAWN_MAX_RADIUS: float = 180.0
const SPAWN_ATTEMPTS: int = 32
## 与现有部队的最小生成间距，避免完全重叠。
const SPAWN_PARTY_CLEARANCE: float = 50.0
## 无法生成时，按该间隔重试（世界秒）。
const SPAWN_RETRY_SECONDS: float = 60.0

var _unit_manager: UnitManager = null
var _party_manager: PartyManager = null
var _noble_manager: NobleManager = null
var _world_map_manager: WorldMapManager = null
var _world_log_manager: WorldLogManager = null

## 待生成的逃兵记录；顺序即创建顺序，不依赖节点或数组下标。
var _pending: Array[Dictionary] = []
## 已处理的稳定记录 ID（battle_id + 原部队 ID），防止重复转换/生成。
var _processed: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func setup(
	unit_manager: UnitManager,
	party_manager: PartyManager,
	noble_manager: NobleManager,
	world_map_manager: WorldMapManager,
	world_log_manager: WorldLogManager = null
) -> void:
	_unit_manager = unit_manager
	_party_manager = party_manager
	_noble_manager = noble_manager
	_world_map_manager = world_map_manager
	_world_log_manager = world_log_manager
	_rng.randomize()


func set_world_log_manager(world_log_manager: WorldLogManager) -> void:
	_world_log_manager = world_log_manager


## 在负伤判定之后、结算移除阵亡单位之前调用。
## 只返回“领主单位已永久死亡”的参战部队；伤兵或仍存活的领主不算战死。
func collect_fallen_lords(session: BattleSession) -> Array[Dictionary]:
	var fallen: Array[Dictionary] = []
	if session == null or _party_manager == null or _noble_manager == null:
		return fallen
	for participant_value: Variant in session.participants.values():
		var participant := participant_value as BattleParticipant
		if participant == null:
			continue
		var party := _party_manager.get_party(participant.party_id)
		if party == null or party.is_player_controlled():
			continue
		var noble := _noble_of_party(party)
		if noble == null or not noble.alive:
			continue
		var leader_id: String = party.leader_unit_id
		if leader_id.is_empty():
			continue
		var state := session.get_unit_state(leader_id)
		if state == null:
			continue
		if state.alive and state.battle_hp > 0:
			continue
		if state.wounded:
			continue
		fallen.append({
			"party_id": party.party_id,
			"noble_id": noble.lord_id,
			"side_index": participant.side_index,
			"leader_unit_id": leader_id,
		})
	return fallen


func has_fallen_lords_on_multiple_sides(fallen: Array[Dictionary]) -> bool:
	var sides: Dictionary = {}
	for entry: Dictionary in fallen:
		sides[int(entry.get("side_index", -1))] = true
	return sides.size() >= 2


## 结算后调用：标记领主死亡，并按结果安排逃兵队伍。
## - 获胜方残部 / 双方领主都战死：安排延迟生成；
## - 仅战败方领主战死：原部队由 cleanup_losing_lord_parties() 移除。
func resolve_fallen_lords(
	session: BattleSession,
	fallen: Array[Dictionary],
	winning_side: int,
	both_sides: bool
) -> void:
	if session == null or fallen.is_empty():
		return
	for entry: Dictionary in fallen:
		var noble_id: String = str(entry.get("noble_id", ""))
		if not noble_id.is_empty() and _noble_manager != null:
			_noble_manager.kill_noble(noble_id)
		var party_id: String = str(entry.get("party_id", ""))
		var party := _party_manager.get_party(party_id) \
			if _party_manager != null else null
		if party == null:
			continue
		var won: bool = winning_side >= 0 \
			and int(entry.get("side_index", -1)) == winning_side
		if both_sides or won:
			_schedule_deserter(party, session, entry)


## 仅战败方领主战死时移除原部队；双方都战死时两方均已转为逃兵，不能删除。
func cleanup_losing_lord_parties(
	session: BattleSession,
	fallen: Array[Dictionary],
	winning_side: int,
	both_sides: bool
) -> void:
	if session == null or fallen.is_empty() or both_sides:
		return
	for entry: Dictionary in fallen:
		var party_id: String = str(entry.get("party_id", ""))
		var party := _party_manager.get_party(party_id) \
			if _party_manager != null else null
		if party == null:
			continue
		var won: bool = winning_side >= 0 \
			and int(entry.get("side_index", -1)) == winning_side
		if won:
			continue
		_remove_party_and_units(party)


## 世界 tick：到达预计时间后生成逃兵队伍。
func tick() -> void:
	if _pending.is_empty() or _party_manager == null:
		return
	var now: float = TimeManager.world_elapsed_seconds
	for index: int in range(_pending.size() - 1, -1, -1):
		var record: Dictionary = _pending[index]
		if float(record.get("spawn_at", 0.0)) > now:
			continue
		_pending.remove_at(index)
		if _spawn_record(record):
			_processed[str(record.get("record_id", ""))] = true
		else:
			# 生成环境暂不满足（例如没有有效 ID）时保留记录，稍后重试。
			record["spawn_at"] = now + SPAWN_RETRY_SECONDS
			_pending.append(record)


func to_dict() -> Dictionary:
	var pending: Array = []
	for record: Dictionary in _pending:
		pending.append(_record_to_dict(record))
	var processed: Array = []
	for record_id: String in _processed.keys():
		processed.append(record_id)
	processed.sort()
	return {"pending": pending, "processed": processed}


## 读档：保留原预计时间；若记录已处理或重复则丢弃，避免重复生成。
func load_from_dict(payload: Dictionary) -> void:
	_pending.clear()
	_processed.clear()
	if payload is not Dictionary:
		return
	var processed_value: Variant = payload.get("processed", [])
	if processed_value is Array:
		for value: Variant in processed_value:
			var record_id: String = str(value)
			if not record_id.is_empty():
				_processed[record_id] = true
	var pending_value: Variant = payload.get("pending", [])
	if pending_value is Array:
		for value: Variant in pending_value:
			if not value is Dictionary:
				continue
			var entry: Dictionary = value as Dictionary
			var record := _record_from_dict(entry)
			var record_id: String = str(record.get("record_id", ""))
			if record_id.is_empty() or _processed.has(record_id):
				continue
			if _has_pending(record_id):
				continue
			_pending.append(record)


func get_pending_count() -> int:
	return _pending.size()


func get_pending_records() -> Array[Dictionary]:
	return _pending.duplicate(true)


func _noble_of_party(party: PartyData) -> NobleData:
	if party == null or _noble_manager == null:
		return null
	var noble := _noble_manager.get_noble_by_party_id(party.party_id)
	if noble != null:
		return noble
	if party.leader_unit_id.is_empty():
		return null
	var unit := _unit_manager.get_unit(party.leader_unit_id) \
		if _unit_manager != null else null
	if unit == null or unit.noble_id.is_empty():
		return null
	return _noble_manager.get_noble(unit.noble_id)


func _schedule_deserter(
	party: PartyData, session: BattleSession, entry: Dictionary
) -> void:
	var record_id: String = "%s|%s" % [session.battle_id, party.party_id]
	if _processed.has(record_id) or _has_pending(record_id):
		return
	var unit_ids: Array[String] = []
	for unit_id: String in party.member_unit_ids:
		var unit := _unit_manager.get_unit(unit_id) \
			if _unit_manager != null else null
		if unit == null or unit.is_dead() or unit.is_prisoner():
			continue
		unit_ids.append(unit_id)
	var record: Dictionary = {
		"record_id": record_id,
		"battle_id": session.battle_id,
		"source_party_id": party.party_id,
		"source_noble_id": str(entry.get("noble_id", "")),
		"unit_ids": unit_ids,
		"spawn_position": [party.world_position.x, party.world_position.y],
		"spawn_at": TimeManager.world_elapsed_seconds + _roll_spawn_delay(),
		"movement_speed": maxf(1.0, party.movement_speed),
		"sight_range": maxf(1.0, party.sight_range),
		"gold": GoldUtils.normalize(maxf(0.0, party.gold)),
	}
	# 先移除原部队，成员保留在 UnitManager 中等待延迟生成。
	_party_manager.remove_party(party.party_id)
	_pending.append(record)


func _roll_spawn_delay() -> float:
	var hours: int = _rng.randi_range(
		SPAWN_DELAY_MIN_HOURS, SPAWN_DELAY_MAX_HOURS
	)
	return float(hours) * TimeManager.REAL_SECONDS_PER_GAME_HOUR


## 生成一支独立逃兵队伍；成员只从原部队保留的 Unit ID 中取，
## 已属于其他部队、已成为俘虏或永久死亡的单位会被跳过。
func _spawn_record(record: Dictionary) -> bool:
	if _party_manager == null:
		return false
	var candidates: Array[String] = []
	var values: Variant = record.get("unit_ids", [])
	if values is Array:
		for value: Variant in values:
			var unit_id: String = str(value)
			var unit := _unit_manager.get_unit(unit_id) \
				if _unit_manager != null else null
			if unit == null or unit.is_dead() or unit.is_prisoner():
				continue
			if not unit.current_party_id.is_empty():
				continue
			candidates.append(unit_id)
	if candidates.is_empty():
		return true

	var base := _read_vector2(record.get("spawn_position", []))
	var spawn_position := _resolve_spawn_position(base)
	var party := _party_manager.create_party(
		DESERTER_FACTION_ID,
		spawn_position,
		DESERTER_PARTY_NAME,
		PartyData.PartyKind.DESERTER
	)
	if party == null:
		return false
	party.ai_type = PartyData.PartyAIType.DESERTER
	party.family_id = ""
	party.movement_speed = maxf(1.0, float(record.get("movement_speed", 1.0)))
	party.sight_range = maxf(1.0, float(record.get("sight_range", 1.0)))
	party.gold = GoldUtils.normalize(maxf(0.0, float(record.get("gold", 0.0))))
	party.battle_state = PartyData.BattleState.AVAILABLE
	var points: Array[Vector2] = [
		spawn_position + Vector2(160.0, 0.0),
		spawn_position + Vector2(-120.0, 140.0),
	]
	party.ai_patrol_points = points
	party.ai_route_index = 0

	var added: int = 0
	for unit_id: String in candidates:
		var unit := _unit_manager.get_unit(unit_id)
		if unit == null:
			continue
		# 逃兵不再属于原家族/王国；政治关系通过特殊阵营统一判断。
		unit.faction_id = DESERTER_FACTION_ID
		unit.family_id = ""
		unit.noble_id = ""
		if not _party_manager.add_member(party.party_id, unit_id):
			continue
		added += 1
		if party.leader_unit_id.is_empty():
			party.leader_unit_id = unit_id
	if added <= 0:
		_party_manager.remove_party(party.party_id)
		return true

	if _world_log_manager != null:
		_world_log_manager.add_event(
			WorldLogEntry.EventType.OTHER,
			"一支逃兵队伍在野外出现了。",
			{
				"party_id": party.party_id,
				"source_party_id": str(record.get("source_party_id", "")),
			},
			int(WorldLogEntry.Category.PUBLIC),
			int(WorldLogEntry.Tone.NEUTRAL)
		)
	return true


## 在原始位置附近寻找可通行、且不与现有部队完全重叠的生成点。
func _resolve_spawn_position(base: Vector2) -> Vector2:
	for _attempt: int in range(SPAWN_ATTEMPTS):
		var angle: float = _rng.randf_range(0.0, TAU)
		var distance: float = _rng.randf_range(SPAWN_MIN_RADIUS, SPAWN_MAX_RADIUS)
		var candidate: Vector2 = base + Vector2(cos(angle), sin(angle)) * distance
		if _is_valid_spawn_position(candidate):
			return candidate
	var fallback: Vector2 = _nearest_passable_point(
		base + Vector2(SPAWN_MIN_RADIUS, 0.0)
	)
	if _world_map_manager != null and _world_map_manager.world_bounds.has_area():
		var bounds: Rect2 = _world_map_manager.world_bounds
		fallback.x = clampf(fallback.x, bounds.position.x, bounds.end.x)
		fallback.y = clampf(fallback.y, bounds.position.y, bounds.end.y)
	return _nearest_passable_point(fallback)


func _is_valid_spawn_position(candidate: Vector2) -> bool:
	if _world_map_manager != null:
		if _world_map_manager.world_bounds.has_area() \
				and not _world_map_manager.world_bounds.has_point(candidate):
			return false
		if not _world_map_manager.is_passable_position(candidate):
			return false
	for party: PartyData in _party_manager.get_all_parties():
		if party != null and party.world_position.distance_to(candidate) \
				< SPAWN_PARTY_CLEARANCE:
			return false
	return true


func _nearest_passable_point(position: Vector2) -> Vector2:
	if _world_map_manager == null or _world_map_manager.terrain == null:
		return position
	return _world_map_manager.terrain.nearest_passable_point(position)


func _remove_party_and_units(party: PartyData) -> void:
	if party == null or _party_manager == null:
		return
	var unit_ids: Array[String] = []
	for unit_id: String in party.member_unit_ids:
		unit_ids.append(unit_id)
	for unit_id: String in unit_ids:
		_party_manager.remove_member(party.party_id, unit_id)
		if _unit_manager != null:
			var unit := _unit_manager.get_unit(unit_id)
			if unit != null:
				unit.mark_dead()
				_unit_manager.remove_unit(unit_id)
	_party_manager.remove_party(party.party_id)


func _has_pending(record_id: String) -> bool:
	for record: Dictionary in _pending:
		if str(record.get("record_id", "")) == record_id:
			return true
	return false


func _record_to_dict(record: Dictionary) -> Dictionary:
	var unit_ids: Array = []
	var values: Variant = record.get("unit_ids", [])
	if values is Array:
		for value: Variant in values:
			unit_ids.append(str(value))
	var position: Variant = record.get("spawn_position", [0.0, 0.0])
	var position_values: Array = []
	if position is Vector2:
		position_values = [position.x, position.y]
	elif position is Array:
		for value: Variant in position:
			position_values.append(float(value))
	if position_values.size() < 2:
		position_values = [0.0, 0.0]
	return {
		"record_id": str(record.get("record_id", "")),
		"battle_id": str(record.get("battle_id", "")),
		"source_party_id": str(record.get("source_party_id", "")),
		"source_noble_id": str(record.get("source_noble_id", "")),
		"unit_ids": unit_ids,
		"spawn_position": position_values,
		"spawn_at": maxf(0.0, float(record.get("spawn_at", 0.0))),
		"movement_speed": maxf(1.0, float(record.get("movement_speed", 1.0))),
		"sight_range": maxf(1.0, float(record.get("sight_range", 1.0))),
		"gold": GoldUtils.normalize(maxf(0.0, float(record.get("gold", 0.0)))),
	}


func _record_from_dict(data: Dictionary) -> Dictionary:
	var unit_ids: Array[String] = []
	var values: Variant = data.get("unit_ids", [])
	if values is Array:
		for value: Variant in values:
			var unit_id: String = str(value)
			if not unit_id.is_empty():
				unit_ids.append(unit_id)
	return {
		"record_id": str(data.get("record_id", "")),
		"battle_id": str(data.get("battle_id", "")),
		"source_party_id": str(data.get("source_party_id", "")),
		"source_noble_id": str(data.get("source_noble_id", "")),
		"unit_ids": unit_ids,
		"spawn_position": _read_vector2(data.get("spawn_position", [])),
		"spawn_at": maxf(
			TimeManager.world_elapsed_seconds,
			float(data.get("spawn_at", 0.0))
		),
		"movement_speed": maxf(1.0, float(data.get("movement_speed", 1.0))),
		"sight_range": maxf(1.0, float(data.get("sight_range", 1.0))),
		"gold": GoldUtils.normalize(maxf(0.0, float(data.get("gold", 0.0)))),
	}


func _read_vector2(value: Variant) -> Vector2:
	if value is Array:
		var values: Array = value
		if values.size() >= 2:
			return Vector2(float(values[0]), float(values[1]))
	return Vector2.ZERO
