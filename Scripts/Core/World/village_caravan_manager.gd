class_name VillageCaravanManager
extends RefCounted
## 村民队伍的唯一状态机：每村一支，按日循环运货。
##
## 规则：
## - 只从村庄实际市场库存取货（比例与载量来自 SettlementEconomyConfig）；
## - 目的地固定为村庄所属城镇/城堡（parent_settlement_id），不按距离推断；
## - 抵达后先在地点停留，按时间窗口完成一次存粮交付与出售，再停留到允许返程；
## - 城堡没有市场，剩余货物随村民队伍返回村庄后再按村庄市场出售；
## - 移动只调用 WorldMapManager.set_party_target()，不直接写坐标；
## - 发现敌对部队优先逃离，不主动追击；
## - 阶段/日/目的地/停留时间持久化在 PartyData 上，读档不会重复装货或交易。

## 必须与 `FactionManager.VILLAGER_FACTION_ID` 保持一致。
## 这里保留同值字符串，避免首次导入前全局类常量缓存未刷新导致无法开档。
const VILLAGER_FACTION_ID: String = "FACTION_VILLAGER"

## 与 AIManager 保持一致：tier 1/2/3 = 1/2/4，只统计存活战斗成员。
const UNIT_TIER_POWER: Dictionary = {1: 1.0, 2: 2.0, 3: 4.0}
const FIELD_POWER_ADVANTAGE: float = 8.0
## 村民队伍重建扣除户数时使用的来源标签。
const REBUILD_HOUSEHOLD_SOURCE: String = "村民队伍重建"
## 巡逻日围绕村庄循环使用的巡逻点数量；只影响表现路线，不进入存档。
const PATROL_POINT_COUNT: int = 4

var _party_manager: PartyManager = null
var _settlement_manager: SettlementManager = null
var _market_manager: MarketManager = null
var _economy_manager = null
var _world_map_manager: WorldMapManager = null
var _vision_manager: VisionManager = null
var _unit_manager: UnitManager = null
var _world_log_manager: WorldLogManager = null
var _config: SettlementEconomyConfig = null
## 村民罩袍随机池；由 WorldContext 装配，只用于村民单位的外观初始化。
var _appearance_config: AppearanceConfig = null

## party_id -> 威胁部队 ID；仅在发现威胁期间存在，不进入存档。
var _flee_threat: Dictionary = {}
## 单次 update 内的部队兵力缓存；多个村民队伍会查询同一批敌军。
var _power_cache: Dictionary = {}
## party_id -> 村庄显示名；用于村民队伍被消灭时的日志文本。
var _known_caravans: Dictionary = {}
## party_id -> 当前巡逻点序号。仅运行时使用；读档后从 0 开始，
## 贸易日/巡逻日由世界日期奇偶决定，不依赖该序号。
var _patrol_index: Dictionary = {}


func setup(
	party_manager: PartyManager,
	settlement_manager: SettlementManager,
	market_manager: MarketManager,
	economy_manager,
	world_map_manager: WorldMapManager,
	vision_manager: VisionManager,
	unit_manager: UnitManager,
	config: SettlementEconomyConfig,
	appearance_config: AppearanceConfig = null
) -> void:
	_party_manager = party_manager
	_settlement_manager = settlement_manager
	_market_manager = market_manager
	_economy_manager = economy_manager
	_world_map_manager = world_map_manager
	_vision_manager = vision_manager
	_unit_manager = unit_manager
	_config = config
	_appearance_config = appearance_config


func set_world_log_manager(world_log_manager: WorldLogManager) -> void:
	_world_log_manager = world_log_manager


## 静态配置在管理器装配之后加载；这里补齐村民罩袍池引用。
func set_appearance_config(config: AppearanceConfig) -> void:
	_appearance_config = config


## 新世界与读档后都调用：为每个缺少村民队伍的村庄补建一支。
## 已存在的队伍（含旧存档）保持原位置与阶段，不重复创建。
## initial_new_game 仅新世界初始化时为 true：村民队伍直接生成在所属村庄内部；
## 读档补建/重建仍使用野外位置，不覆盖旧存档已有队伍。
func ensure_caravans(initial_new_game: bool = false) -> void:
	if _party_manager == null or _settlement_manager == null or _config == null:
		return
	_known_caravans.clear()
	for party: PartyData in _party_manager.get_all_parties():
		if _is_caravan(party) and not party.village_id.is_empty():
			# 旧存档中的旧名称按新身份迁移；不改所属村庄或货物。
			if party.party_name.contains("村民商队"):
				party.party_name = party.party_name.replace(
					"村民商队", "村民队伍"
				)
			# 村民速度/视野属于独立配置，读档时同步到当前配置；
			# 不触碰其他部队，也不改所属村庄、货物或交易数据。
			party.movement_speed = _config.caravan_move_speed
			party.sight_range = _config.caravan_sight_range
			_known_caravans[party.party_id] = {
				"village_id": party.village_id,
				"village_name": _village_name(party.village_id),
			}
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement == null or settlement.is_destroyed():
			continue
		if settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
			continue
		var existing := _find_caravan_for_village(settlement.settlement_id)
		if existing != null:
			# 已有队伍时清除任何残留重建标记，保证一村最多一支。
			_clear_rebuild_state(settlement)
			continue
		# 已排定重建的村庄不得立即补建；读档时保留原时间，不重新随机。
		if settlement.villager_caravan_eliminated \
				or settlement.villager_caravan_rebuild_at > 0.0:
			if settlement.villager_caravan_rebuild_at <= 0.0:
				_schedule_caravan_rebuild(settlement)
			continue
		_create_caravan(settlement, initial_new_game)
	# 旧存档中的村民单位（含已转存到其他部队的成员）缺少罩袍记录时补齐一次。
	_ensure_all_villager_appearance()


## 由 WorldSimulation 每个世界 tick 调用。
func update(_world_delta: float) -> void:
	if _party_manager == null or _config == null:
		return
	_power_cache.clear()
	_cleanup_destroyed()
	_process_rebuilds()
	var day: int = _current_day()
	var hour: int = _current_hour()
	for party: PartyData in _party_manager.get_all_parties():
		if not _is_caravan(party):
			continue
		if not party.is_available_for_world():
			continue
		_known_caravans[party.party_id] = {
			"village_id": party.village_id,
			"village_name": _village_name(party.village_id),
		}
		if _try_flee(party):
			continue
		_tick_caravan(party, day, hour)


func _tick_caravan(party: PartyData, day: int, hour: int) -> void:
	match party.caravan_phase:
		PartyData.CaravanPhase.AT_VILLAGE:
			_tick_at_village(party, day, hour)
		PartyData.CaravanPhase.TO_DESTINATION:
			_tick_to_destination(party, day)
		PartyData.CaravanPhase.TRADING:
			_tick_trading(party, day)
		PartyData.CaravanPhase.RETURNING:
			_tick_returning(party)
		PartyData.CaravanPhase.PATROLLING:
			_tick_patrolling(party, day, hour)
		_:
			party.caravan_phase = PartyData.CaravanPhase.AT_VILLAGE


func _tick_at_village(party: PartyData, day: int, hour: int) -> void:
	# 只在清晨窗口出发；傍晚/夜间回村后休息到次日。
	if hour < _config.caravan_depart_hour \
			or hour >= _config.caravan_return_hour:
		return
	if party.caravan_last_depart_day == day:
		return
	var village := _settlement_manager.get_settlement(party.village_id)
	if village == null:
		return
	# 贸易日与巡逻日按世界日期交替：偶数日贸易，奇数日巡逻。
	# 使用绝对游戏日而不是运行计时，暂停/加速不会改变周期。
	if not is_trade_day(day):
		_begin_patrol_day(party, village, day)
		return
	var destination := _destination_for(village)
	if destination == null:
		return
	# 每次出发前从村庄补货到容量上限；上次未卖完的货物继续保留，
	# _load_from_village 按剩余空间取货，不会重复装满。
	_load_from_village(party, village)
	_reset_stay(party)
	party.caravan_target_settlement_id = destination.settlement_id
	party.caravan_last_depart_day = day
	party.caravan_phase = PartyData.CaravanPhase.TO_DESTINATION
	_send_to(party, destination)


## 贸易日与巡逻日按世界日期交替：第 0/2/4… 天贸易，第 1/3/5… 天巡逻。
## 使用绝对游戏日，不依赖运行时长或帧率；读档后周期保持一致。
func is_trade_day(day: int) -> bool:
	return day % 2 == 0


## 巡逻日开始：不装货、不设定贸易目的地，只在村庄附近活动。
func _begin_patrol_day(
	party: PartyData, village: SettlementData, day: int
) -> void:
	party.caravan_phase = PartyData.CaravanPhase.PATROLLING
	party.caravan_last_depart_day = day
	# 巡逻不是贸易行程：即使背包残留旧货物，也不在回村时结算出售。
	party.caravan_loaded = false
	_reset_stay(party)
	_patrol_index[party.party_id] = 0
	_send_to_patrol_point(party, village, 0)


## 巡逻日移动：在村庄周围巡逻点之间循环，傍晚前按返程耗时回村。
func _tick_patrolling(party: PartyData, day: int, hour: int) -> void:
	var village := _village(party)
	if village == null:
		party.caravan_phase = PartyData.CaravanPhase.AT_VILLAGE
		return
	var now: float = TimeManager.world_elapsed_seconds
	var hour_seconds: float = TimeManager.REAL_SECONDS_PER_GAME_HOUR
	var return_deadline: float = _day_start_seconds(day) + float(
		_config.caravan_return_hour
	) * hour_seconds
	var distance: float = party.world_position.distance_to(
		village.world_position
	)
	var speed: float = 0.0
	if _world_map_manager != null:
		speed = _world_map_manager.get_effective_movement_speed(party)
	var travel_seconds: float = distance / speed if speed > 0.0 else 0.0
	# 到达返村截止时刻或需要提前出发时立即回村，夜间不在外巡逻。
	if hour >= _config.caravan_return_hour \
			or now + travel_seconds >= return_deadline:
		party.caravan_phase = PartyData.CaravanPhase.RETURNING
		_send_to(party, village)
		return
	# 抵达一个巡逻点后切换到下一个，复用现有巡逻点循环，不新建 AI。
	if party.movement_state == PartyData.MovementState.IDLE:
		var next_index: int = (
			int(_patrol_index.get(party.party_id, 0)) + 1
		) % PATROL_POINT_COUNT
		_patrol_index[party.party_id] = next_index
		_send_to_patrol_point(party, village, next_index)


func _send_to_patrol_point(
	party: PartyData, village: SettlementData, index: int
) -> void:
	if _world_map_manager == null or village == null:
		return
	_world_map_manager.set_party_target(
		party.party_id, _patrol_point(village, party, index)
	)


## 巡逻点按村庄 ID 固定角度，避免读档后路线随机漂移；不可通行时回退最近可行点。
func _patrol_point(
	village: SettlementData, party: PartyData, index: int
) -> Vector2:
	var radius: float = maxf(0.0, _config.caravan_patrol_radius)
	var base_angle: float = float(abs(hash(party.village_id)) % 360)
	var angle: float = deg_to_rad(
		base_angle + 360.0 * float(index) / float(PATROL_POINT_COUNT)
	)
	var candidate: Vector2 = village.world_position + Vector2(
		cos(angle), sin(angle)
	) * radius
	if _world_map_manager != null \
			and not _world_map_manager.is_passable_position(candidate):
		candidate = _nearest_passable_point(candidate)
	return candidate


func _tick_to_destination(party: PartyData, day: int) -> void:
	var destination := _settlement_manager.get_settlement(
		party.caravan_target_settlement_id
	)
	if destination == null:
		party.caravan_phase = PartyData.CaravanPhase.RETURNING
		return
	var distance: float = party.world_position.distance_to(
		destination.world_position
	)
	if distance <= WorldMapManager.PARTY_SETTLEMENT_RADIUS:
		_begin_stay(party, destination, day)
		return
	# 寻路失败时 movement_state 会被置为 IDLE；重新下达目标尝试恢复。
	if party.movement_state == PartyData.MovementState.IDLE:
		_send_to(party, destination)


## 地点停留：先等待最低停留时间，再实际交易；之后继续停留到允许返程。
## 所有时间都使用 TimeManager 的世界累计秒，读档后按绝对时间继续。
func _tick_trading(party: PartyData, day: int) -> void:
	var destination := _settlement_manager.get_settlement(
		party.caravan_target_settlement_id
	)
	var village := _village(party)
	if destination == null or village == null \
			or not _destination_still_valid(village, destination):
		_abort_stay(party)
		return
	# 逃跑或战斗可能把队伍带离地点；离开后不得凭空交易。
	var distance: float = party.world_position.distance_to(
		destination.world_position
	)
	if distance > WorldMapManager.PARTY_SETTLEMENT_RADIUS:
		_abort_stay(party)
		return
	# 旧存档若已有 TRADING 阶段但缺少停留时间：按当前时刻安全重算，
	# 不能把缺失值当成“已到时间”而立刻补交易。
	if party.caravan_trade_seconds < 0.0 \
			or party.caravan_depart_seconds < 0.0:
		_begin_stay(party, destination, day)
		return
	var now: float = TimeManager.world_elapsed_seconds
	var trip_day: int = party.caravan_last_depart_day
	if trip_day >= 0 and party.caravan_traded_day != trip_day \
			and party.caravan_trade_seconds >= 0.0 \
			and now >= party.caravan_trade_seconds:
		party.caravan_traded_day = trip_day
		_execute_trade(party, destination)
	if now >= party.caravan_depart_seconds:
		_leave_destination(party)


## 进入地点：停止移动，按实际返程距离与当日时间计算交易/离开时刻。
func _begin_stay(party: PartyData, destination: SettlementData, day: int) -> void:
	if _world_map_manager != null:
		_world_map_manager.stop_party(party.party_id)
	var village := _village(party)
	var now: float = TimeManager.world_elapsed_seconds
	var hour_seconds: float = TimeManager.REAL_SECONDS_PER_GAME_HOUR
	var day_start: float = _day_start_seconds(day)
	var return_seconds: float = 0.0
	if village != null and _world_map_manager != null:
		var return_distance: float = destination.world_position.distance_to(
			village.world_position
		)
		var speed: float = _world_map_manager.get_effective_movement_speed(party)
		if speed > 0.0:
			return_seconds = return_distance / speed
	var trade_at: float = now + maxf(
		0.0, _config.caravan_trade_delay_hours
	) * hour_seconds
	var base_depart: float = trade_at + maxf(
		0.0, _config.caravan_post_trade_stay_hours
	) * hour_seconds
	var earliest_depart: float = day_start + float(
		_config.caravan_earliest_depart_hour
	) * hour_seconds
	# 目标返村时刻倒推返程耗时；短途会接近 18:00 回村，长途允许晚归。
	var target_depart: float = day_start + float(
		_config.caravan_return_hour
	) * hour_seconds - return_seconds
	party.caravan_arrive_seconds = now
	party.caravan_trade_seconds = trade_at
	party.caravan_depart_seconds = maxf(
		base_depart, maxf(earliest_depart, target_depart)
	)
	party.caravan_phase = PartyData.CaravanPhase.TRADING


func _leave_destination(party: PartyData) -> void:
	party.caravan_phase = PartyData.CaravanPhase.RETURNING
	party.caravan_trade_seconds = -1.0
	party.caravan_depart_seconds = -1.0
	_send_to(party, _village(party))


## 目标失效或队伍被带离：放弃本次交易并立即返村，不产生虚假交易。
func _abort_stay(party: PartyData) -> void:
	_leave_destination(party)


func _reset_stay(party: PartyData) -> void:
	party.caravan_arrive_seconds = -1.0
	party.caravan_trade_seconds = -1.0
	party.caravan_depart_seconds = -1.0


func _tick_returning(party: PartyData) -> void:
	var village := _village(party)
	if village == null:
		return
	var distance: float = party.world_position.distance_to(
		village.world_position
	)
	if distance <= WorldMapManager.PARTY_SETTLEMENT_RADIUS:
		party.caravan_phase = PartyData.CaravanPhase.AT_VILLAGE
		# 只有贸易行程返回时才结算剩余货物；巡逻返村不触发任何交易。
		var was_trade_trip: bool = party.caravan_loaded
		party.caravan_loaded = false
		_world_map_manager.stop_party(party.party_id)
		if was_trade_trip:
			_sell_remaining_at_village(party, village)
		return
	if party.movement_state == PartyData.MovementState.IDLE:
		_send_to(party, village)


## 发现满足兵力差的敌对部队时优先逃离；返回 true 表示本 tick 已被逃离行为接管。
## 村民不主动攻击、不追击；只有敌方加权兵力高出自身 8 点才逃跑。
func _try_flee(party: PartyData) -> bool:
	if _vision_manager == null:
		return false
	var threat := _find_strongest_flee_threat(party)
	if threat == null:
		# 威胁解除后恢复原本的阶段目标。
		if _flee_threat.erase(party.party_id):
			_resume_phase_target(party)
		return false
	var previous_threat: String = str(
		_flee_threat.get(party.party_id, "")
	)
	# 同一威胁持续存在时只在换威胁或路径走完时重下目标，
	# 避免每 tick 重建 A* 路线。
	if previous_threat != threat.party_id \
			or party.movement_state == PartyData.MovementState.IDLE:
		var away: Vector2 = party.world_position - threat.world_position
		if away.length_squared() < 0.0001:
			away = Vector2.LEFT
		away = away.normalized()
		var flee_target: Vector2 = party.world_position + away * 260.0
		var village := _village(party)
		# 优先朝远离方向脱离；若不可通行则退回村庄。
		if _world_map_manager != null \
				and not _world_map_manager.is_passable_position(flee_target) \
				and village != null:
			flee_target = village.world_position
		if _world_map_manager != null:
			_world_map_manager.set_party_target(party.party_id, flee_target)
	_flee_threat[party.party_id] = threat.party_id
	return true


## 可见敌对部队中满足“敌方加权兵力 > 我方 + 8”的最强威胁。
## 多支敌军时从最强的那支逃跑；不满足兵力差则不触发逃跑。
func _find_strongest_flee_threat(party: PartyData) -> PartyData:
	if party == null or _vision_manager == null:
		return null
	var own_power: float = _party_power(party)
	var best: PartyData = null
	var best_power: float = -1.0
	var best_distance: float = INF
	for enemy: PartyData in _vision_manager.get_visible_hostile_parties(
		party.party_id
	):
		if enemy == null:
			continue
		var power: float = _party_power(enemy)
		if power < own_power + FIELD_POWER_ADVANTAGE:
			continue
		var distance: float = party.world_position.distance_to(enemy.world_position)
		if power > best_power or (is_equal_approx(power, best_power) \
				and distance < best_distance):
			best = enemy
			best_power = power
			best_distance = distance
	return best


## 与 AIManager 使用同一套加权兵力，保证村民与领主判断一致。
func _party_power(party: PartyData) -> float:
	if party == null:
		return 0.0
	if _power_cache.has(party.party_id):
		return float(_power_cache[party.party_id])
	if _unit_manager == null:
		return float(party.member_unit_ids.size())
	var power: float = 0.0
	for unit_id: String in party.member_unit_ids:
		var unit := _unit_manager.get_unit(unit_id)
		if unit == null or not unit.is_alive() or unit.is_prisoner():
			continue
		var tier: int = 1
		var config := _unit_manager.get_unit_config(unit.config_id)
		if config != null:
			tier = clampi(config.tier, 1, 3)
		power += float(UNIT_TIER_POWER.get(tier, 1.0))
	_power_cache[party.party_id] = power
	return power


func _resume_phase_target(party: PartyData) -> void:
	if _world_map_manager == null:
		return
	match party.caravan_phase:
		PartyData.CaravanPhase.TO_DESTINATION:
			var destination := _settlement_manager.get_settlement(
				party.caravan_target_settlement_id
			)
			if destination != null:
				_send_to(party, destination)
		PartyData.CaravanPhase.TRADING:
			# 逃离后回到地点附近则继续停留；被带离则放弃交易返村。
			var destination := _settlement_manager.get_settlement(
				party.caravan_target_settlement_id
			)
			var village := _village(party)
			if destination != null and village != null \
					and _destination_still_valid(village, destination) \
					and party.world_position.distance_to(
						destination.world_position
					) <= WorldMapManager.PARTY_SETTLEMENT_RADIUS:
				_world_map_manager.stop_party(party.party_id)
			else:
				_abort_stay(party)
		PartyData.CaravanPhase.RETURNING:
			var village := _village(party)
			if village != null:
				_send_to(party, village)
		PartyData.CaravanPhase.PATROLLING:
			var village := _village(party)
			if village != null:
				_send_to_patrol_point(
					party, village,
					int(_patrol_index.get(party.party_id, 0))
				)
		_:
			pass


## UI 只读查询：村民队伍当前是否因敌对部队而处于逃离状态。
func is_fleeing(party_id: String) -> bool:
	return _flee_threat.has(party_id)


func _send_to(party: PartyData, settlement: SettlementData) -> void:
	if _world_map_manager == null or settlement == null:
		return
	_world_map_manager.set_party_target(
		party.party_id, settlement.world_position
	)


func _load_from_village(party: PartyData, village: SettlementData) -> void:
	if _market_manager == null:
		return
	var market := _market_manager.get_market(village.settlement_id)
	if market == null:
		return
	var capacity: int = maxi(0, _config.caravan_capacity)
	var space: int = maxi(0, capacity - _cargo_count(party))
	if space <= 0:
		return
	var stock: Dictionary = market.stock.duplicate()
	var item_ids: Array[String] = []
	for key: Variant in stock.keys():
		item_ids.append(str(key))
	# 食品优先装车，其余按 ID 稳定排序，避免读档后取货顺序漂移。
	item_ids.sort_custom(func(a: String, b: String) -> bool:
		var a_food: bool = a == SupplyManager.BREAD_ID
		var b_food: bool = b == SupplyManager.BREAD_ID
		if a_food != b_food:
			return a_food
		return a < b
	)
	for item_id: String in item_ids:
		if space <= 0:
			break
		var available: int = int(stock.get(item_id, 0))
		if available <= 0:
			continue
		var take: int = mini(
			int(floor(float(available) * _config.caravan_load_ratio)), space
		)
		if take <= 0:
			continue
		if not _market_manager.remove_village_stock(
			village.settlement_id, item_id, take
		):
			continue
		if party.inventory_data.add_item(item_id, take):
			space -= take
		else:
			# 理论上不会发生；回滚库存，保证数量守恒。
			_market_manager.add_village_stock(
				village.settlement_id, item_id, take
			)
	party.caravan_loaded = true


## 实际执行一次目标地点交易。返回的明细只包含真正完成的交付/出售，
## 由 EventBus 通知 UI 弹出与领主交易风格一致的浮动提示。
func _execute_trade(
	party: PartyData, destination: SettlementData
) -> Dictionary:
	var result: Dictionary = {
		"settlement_id": destination.settlement_id,
		"settlement_name": destination.display_name,
		"food_delivered": 0,
		"sold_items": {},
	}
	# 粮食 1:1 转入地点存粮；实际入库量由经济管理器统一结算。
	var food_count: int = party.inventory_data.get_item_count(
		SupplyManager.BREAD_ID
	)
	if food_count > 0 and _economy_manager != null:
		var delivered: float = _economy_manager.record_caravan_delivery(
			destination.settlement_id,
			_village_name(party.village_id),
			float(food_count),
			party.village_id
		)
		var removed: int = mini(food_count, int(floor(delivered)))
		if removed > 0:
			party.inventory_data.remove_item(
				SupplyManager.BREAD_ID, removed
			)
			result["food_delivered"] = removed
	# 城镇与城堡都有实际市场；村民剩余货物按现有规则出售并计入目标地库存。
	if _market_manager != null \
			and _market_manager.is_market_settlement(destination):
		result["sold_items"] = _sell_cargo_at(party, destination)
	var food_delivered: int = int(result.get("food_delivered", 0))
	var sold_items: Dictionary = result.get("sold_items", {})
	var sold_total: int = 0
	for value: Variant in sold_items.values():
		sold_total += maxi(0, int(value))
	if food_delivered > 0 or sold_total > 0:
		EventBus.villager_trade_completed.emit(
			party.party_id,
			destination.settlement_id,
			destination.display_name,
			food_delivered,
			sold_items.duplicate()
		)
	return result


## 到达城堡后剩余货物在村庄市场出售；失败则留在队伍背包，次日继续。
func _sell_remaining_at_village(
	party: PartyData, village: SettlementData
) -> void:
	if _cargo_count(party) <= 0:
		return
	_sell_cargo_at(party, village)


## 返回本次实际卖出的 { item_id: 数量 }；失败/无可售商品时为空字典。
func _sell_cargo_at(
	party: PartyData, settlement: SettlementData
) -> Dictionary:
	if _market_manager == null:
		return {}
	var sales: Dictionary = {}
	for key: Variant in party.inventory_data.stackable_counts.keys():
		var item_id: String = str(key)
		var count: int = int(
			party.inventory_data.stackable_counts.get(key, 0)
		)
		if count <= 0:
			continue
		var config := _market_manager.get_goods_config(item_id)
		if config == null or not config.can_sell():
			continue
		if not _market_manager.is_goods_available_at(config, settlement):
			continue
		sales[item_id] = count
	if sales.is_empty():
		return {}
	var trade_result: Dictionary = _market_manager.execute_npc_trade(
		settlement.settlement_id, {}, sales, party
	)
	if not bool(trade_result.get("success", false)):
		return {}
	var sold: Variant = trade_result.get("sold_items", {})
	return (sold as Dictionary).duplicate() if sold is Dictionary else {}


func _destination_for(village: SettlementData) -> SettlementData:
	if village == null:
		return null
	if not village.parent_settlement_id.is_empty():
		return _settlement_manager.get_settlement(
			village.parent_settlement_id
		)
	return _settlement_manager.get_parent_settlement(village.settlement_id)


## 停留期间重新校验：目标仍存在、未毁灭，且仍是该村庄的所属城镇/城堡。
func _destination_still_valid(
	village: SettlementData, destination: SettlementData
) -> bool:
	if village == null or destination == null or destination.is_destroyed():
		return false
	if village.is_destroyed():
		return false
	var current := _destination_for(village)
	return current != null and current.settlement_id == destination.settlement_id


## 游戏日 00:00 对应的世界累计秒。1 游戏小时 = 2 世界秒。
func _day_start_seconds(day: int) -> float:
	return float(day) * 24.0 * TimeManager.REAL_SECONDS_PER_GAME_HOUR


func _village(party: PartyData) -> SettlementData:
	if party == null or party.village_id.is_empty():
		return null
	return _settlement_manager.get_settlement(party.village_id)


func _village_name(village_id: String) -> String:
	var village := _settlement_manager.get_settlement(village_id) \
		if _settlement_manager != null else null
	return village.display_name if village != null else "村庄"


func _find_caravan_for_village(village_id: String) -> PartyData:
	for party: PartyData in _party_manager.get_all_parties():
		if _is_caravan(party) and party.village_id == village_id:
			return party
	return null


## 为所有使用村民兵种配置的单位补齐村民罩袍；已有 VILLAGER 样式保持不变。
## 覆盖旧存档中的村民队伍成员，以及已被俘/转存到其他部队的村民。
## 只写 UnitData.appearance，不修改成员、属性、装备或所属村庄。
func _ensure_all_villager_appearance() -> void:
	if _unit_manager == null or _config == null:
		return
	for party: PartyData in _party_manager.get_all_parties():
		if party == null:
			continue
		for unit_id: String in party.member_unit_ids:
			var unit := _unit_manager.get_unit(unit_id)
			if unit == null:
				continue
			var unit_config := _unit_manager.get_unit_config(unit.config_id)
			if unit_config == null \
					or unit_config.config_id != _config.caravan_unit_config_id:
				continue
			UnitAppearance.ensure_villager_random(unit, _appearance_config)


func _create_caravan(
	village: SettlementData, spawn_inside_village: bool = false
) -> void:
	var destination := _destination_for(village)
	# 新世界初始化时，村民队伍直接生成在所属村庄内部（与村庄坐标一致），
	# 初始即判定为驻留；之后的出发、交易与返程完全沿用既有日程。
	# 读档补建/重建仍生成在村庄外围野外，避免改变旧存档已有行为。
	var spawn_position: Vector2 = (
		village.world_position if spawn_inside_village
		else _initial_field_position(village)
	)
	var party := _party_manager.create_party(
		VILLAGER_FACTION_ID,
		spawn_position,
		"%s村民队伍" % village.display_name,
		PartyData.PartyKind.VILLAGER
	)
	if party == null:
		return
	party.village_id = village.settlement_id
	party.caravan_target_settlement_id = (
		destination.settlement_id if destination != null else ""
	)
	party.caravan_phase = PartyData.CaravanPhase.AT_VILLAGE
	party.caravan_last_depart_day = -1
	party.caravan_loaded = false
	party.movement_speed = _config.caravan_move_speed
	party.sight_range = _config.caravan_sight_range
	party.ai_type = PartyData.PartyAIType.NONE
	party.gold = 0.0

	if _unit_manager != null:
		var unit_config := _unit_manager.get_unit_config(
			_config.caravan_unit_config_id
		)
		if unit_config != null:
			# 初始人数一次性随机 5~10 并写入成员列表；读档不会重新随机。
			for _index: int in range(_roll_caravan_member_count()):
				var unit := _unit_manager.create_unit(
					unit_config, party.faction_id, "村民"
				)
				if unit == null:
					continue
				# 村民罩袍一次性随机并随 UnitData.appearance 持久化。
				UnitAppearance.ensure_villager_random(unit, _appearance_config)
				if _party_manager.add_member(party.party_id, unit.unit_id) \
						and party.leader_unit_id.is_empty():
					party.leader_unit_id = unit.unit_id
	_known_caravans[party.party_id] = {
		"village_id": village.settlement_id,
		"village_name": village.display_name,
	}


## 新世界初始位置：围绕所属村庄的野外散布点。
## 约束与贵族部队的初始散布一致：可通行、避开任意建筑占用区、
## 与其他部队保持最小间距；多次随机失败后走确定性环形兜底。
func _initial_field_position(village: SettlementData) -> Vector2:
	if village == null:
		return Vector2.ZERO
	var settlement_positions: Array[Vector2] = []
	if _settlement_manager != null:
		for settlement: SettlementData in _settlement_manager.get_all_settlements():
			if settlement != null:
				settlement_positions.append(settlement.world_position)
	var occupied_positions: Array[Vector2] = []
	if _party_manager != null:
		for party: PartyData in _party_manager.get_all_parties():
			if party != null:
				occupied_positions.append(party.world_position)
	var rng := RandomNumberGenerator.new()
	# 以村庄 ID 固定种子，保证同一世界重开时散布位置稳定可复现。
	rng.seed = hash(village.settlement_id)
	for _attempt: int in range(32):
		var angle: float = rng.randf_range(0.0, TAU)
		var distance: float = rng.randf_range(
			_config.caravan_spawn_min_radius,
			_config.caravan_spawn_max_radius
		)
		var candidate: Vector2 = village.world_position + Vector2(
			cos(angle), sin(angle)
		) * distance
		if _is_valid_caravan_spawn(
			candidate, settlement_positions, occupied_positions, true
		):
			return candidate
	return _fallback_caravan_spawn(
		village.world_position, settlement_positions, occupied_positions
	)


## 候选点是否适合作为村民队伍初始位置。
func _is_valid_caravan_spawn(
	candidate: Vector2,
	settlement_positions: Array[Vector2],
	occupied_positions: Array[Vector2],
	enforce_spacing: bool
) -> bool:
	if _world_map_manager != null:
		if _world_map_manager.world_bounds.has_area() \
				and not _world_map_manager.world_bounds.has_point(candidate):
			return false
		if not _world_map_manager.is_passable_position(candidate):
			return false
	for settlement_position: Vector2 in settlement_positions:
		if candidate.distance_to(settlement_position) \
				< _config.caravan_spawn_settlement_clearance:
			return false
	if not enforce_spacing:
		return true
	for occupied: Vector2 in occupied_positions:
		if candidate.distance_to(occupied) < _config.caravan_spawn_min_spacing:
			return false
	return true


## 随机散布失败后的确定性兜底：从村庄向外按环搜索合法点。
func _fallback_caravan_spawn(
	village_position: Vector2,
	settlement_positions: Array[Vector2],
	occupied_positions: Array[Vector2]
) -> Vector2:
	var radius: float = _config.caravan_spawn_min_radius
	var max_radius: float = maxf(_config.caravan_spawn_max_radius * 2.0, 1.0)
	while radius <= max_radius:
		var samples: int = maxi(8, int(ceil(TAU * radius / 45.0)))
		for sample: int in range(samples):
			var angle: float = TAU * float(sample) / float(samples)
			var candidate: Vector2 = village_position + Vector2(
				cos(angle), sin(angle)
			) * radius
			if _is_valid_caravan_spawn(
				candidate, settlement_positions, occupied_positions, true
			):
				return candidate
		radius += 40.0
	# 仍失败时放宽部队间距，至少保证可通行且不落在建筑占用区。
	radius = _config.caravan_spawn_min_radius
	while radius <= max_radius:
		var samples: int = maxi(8, int(ceil(TAU * radius / 45.0)))
		for sample: int in range(samples):
			var angle: float = TAU * float(sample) / float(samples)
			var candidate: Vector2 = village_position + Vector2(
				cos(angle), sin(angle)
			) * radius
			if _is_valid_caravan_spawn(
				candidate, settlement_positions, occupied_positions, false
			):
				return candidate
		radius += 40.0
	return _nearest_passable_point(village_position + Vector2(0.0, 96.0))


func _nearest_passable_point(position: Vector2) -> Vector2:
	if _world_map_manager == null or _world_map_manager.terrain == null:
		return position
	return _world_map_manager.terrain.nearest_passable_point(position)


func _roll_caravan_member_count() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return rng.randi_range(
		_config.caravan_member_min, _config.caravan_member_max
	)


## 重建排期：只在“永久消灭且尚未排期”时随机一次 24~48 游戏小时。
## 读档后只保留 settlement.villager_caravan_rebuild_at，不重新随机。
func _schedule_caravan_rebuild(settlement: SettlementData) -> void:
	if settlement == null or settlement.is_destroyed():
		return
	if settlement.villager_caravan_rebuild_at > 0.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var hours: int = rng.randi_range(
		_config.caravan_rebuild_delay_min_hours,
		_config.caravan_rebuild_delay_max_hours
	)
	settlement.villager_caravan_eliminated = true
	settlement.villager_caravan_rebuild_at = (
		TimeManager.world_elapsed_seconds
		+ float(hours) * TimeManager.REAL_SECONDS_PER_GAME_HOUR
	)


## 到达重建时间：先扣 4 户，再生成一支新的 5~10 人村民队伍。
## 每村最多一支：已有队伍时只清理排期，不重复生成。
func _process_rebuilds() -> void:
	if _settlement_manager == null or _config == null:
		return
	var now: float = TimeManager.world_elapsed_seconds
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement == null or settlement.is_destroyed():
			continue
		if settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
			continue
		if settlement.villager_caravan_rebuild_at <= 0.0:
			continue
		if settlement.villager_caravan_rebuild_at > now:
			continue
		if _find_caravan_for_village(settlement.settlement_id) != null:
			_clear_rebuild_state(settlement)
			continue
		_create_caravan(settlement)
		var rebuilt := _find_caravan_for_village(settlement.settlement_id)
		if rebuilt == null or rebuilt.member_unit_ids.is_empty():
			# 生成失败（例如单位配置缺失）时不扣户数，保留排期下次重试。
			if rebuilt != null:
				_party_manager.remove_party(rebuilt.party_id)
				_known_caravans.erase(rebuilt.party_id)
			continue
		# 生成成功后才扣除村庄户数；同一次重建只扣一次。
		if _economy_manager != null:
			_economy_manager.consume_households(
				settlement,
				REBUILD_HOUSEHOLD_SOURCE,
				_config.caravan_rebuild_household_cost
			)
		_clear_rebuild_state(settlement)


func _clear_rebuild_state(settlement: SettlementData) -> void:
	if settlement == null:
		return
	settlement.villager_caravan_eliminated = false
	settlement.villager_caravan_rebuild_at = 0.0


func _cargo_count(party: PartyData) -> int:
	if party == null:
		return 0
	var total: int = 0
	for value: Variant in party.inventory_data.stackable_counts.values():
		total += maxi(0, int(value))
	return total


func _cleanup_destroyed() -> void:
	for party_id: String in _known_caravans.keys():
		if _party_manager.get_party(party_id) != null:
			continue
		var info: Dictionary = _known_caravans[party_id] as Dictionary
		var village_name: String = str(info.get("village_name", "村庄"))
		var village_id: String = str(info.get("village_id", ""))
		_known_caravans.erase(party_id)
		_flee_threat.erase(party_id)
		_patrol_index.erase(party_id)
		if _world_log_manager != null:
			_world_log_manager.add_event(
				WorldLogEntry.EventType.PARTY_ELIMINATED,
				"%s的村民队伍被消灭，货物全部损失。" % village_name,
				{"village_id": village_id},
				int(WorldLogEntry.Category.PUBLIC),
				int(WorldLogEntry.Tone.NEGATIVE)
			)
		# 原队伍永久消失后才排定重建；已有排期时保持原等待时间。
		var village := _settlement_manager.get_settlement(village_id) \
			if _settlement_manager != null else null
		if village != null and not village.is_destroyed() \
				and _find_caravan_for_village(village_id) == null:
			_schedule_caravan_rebuild(village)


func _is_caravan(party: PartyData) -> bool:
	return party != null and party.party_kind == PartyData.PartyKind.VILLAGER


func _current_day() -> int:
	return int(TimeManager.get_date_parts().get("total_days", 0))


func _current_hour() -> int:
	return int(TimeManager.get_date_parts().get("hour", 0))
