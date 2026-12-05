class_name AIManager
extends RefCounted
## AI 决策调度器。
##
## 三层决策频率：
## - 单位实时行为：小场景物理帧，由 UnitController/UnitAI 自行处理；
## - 部队战术决策：每个 PARTY_DECISION_INTERVAL 世界秒；
## - 领主战略决策：每个 LORD_DECISION_INTERVAL 世界秒。
##
## 部队层行为：
## - TRADE_ROUTE：按 stable settlement_id 往返；
## - PATROL：固定巡逻点循环；
## - BANDIT：视野内寻找敌对目标并追击，找不到时沿路线游荡；
## - GUARD：优先拦截威胁友军（商队）的强盗，其次处理视野内强盗，否则巡逻。
##
## 敌对判断只来自 FactionManager，目标发现只来自 VisionManager；
## 决策只通过 WorldMapManager 下达目标，不直接修改位置。

const PARTY_DECISION_INTERVAL: float = 1.0
const LORD_DECISION_INTERVAL: float = 30.0

## 领主战略状态（LordData.current_state）。沿用既有字符串字段，不新增平行状态数据。
const LORD_STATE_IDLE: String = "IDLE"
const LORD_STATE_RECRUITING: String = "RECRUITING"
const LORD_STATE_RESUPPLYING: String = "RESUPPLYING"
const LORD_STATE_DEFENDING: String = "DEFENDING"
const LORD_STATE_SUPPORTING: String = "SUPPORTING"
const LORD_STATE_ATTACKING: String = "ATTACKING"
const LORD_STATE_RETREATING: String = "RETREATING"
const LORD_STATE_PATROLLING: String = "PATROLLING"
const LORD_STATE_RESPONDING: String = "RESPONDING"

## 领主长期目标（LordData.current_goal）。
const LORD_GOAL_FIEF_RECRUIT: String = "FIEF_RECRUIT"
const LORD_GOAL_ADVENTURER_RECRUIT: String = "ADVENTURER_RECRUIT"
const LORD_GOAL_DEFEND_SETTLEMENT: String = "DEFEND_SETTLEMENT"
const LORD_GOAL_SUPPORT_ALLY: String = "SUPPORT_ALLY"
const LORD_GOAL_ATTACK_SETTLEMENT: String = "ATTACK_SETTLEMENT"
const LORD_GOAL_RESPOND_TO_THREAT: String = "RESPOND_TO_THREAT"
const LORD_GOAL_RETREAT: String = "RETREAT"
const LORD_GOAL_RESUPPLY: String = "RESUPPLY"
const LORD_GOAL_PATROL: String = "PATROL"

## 会接管移动目标、禁止普通巡逻/补给覆盖的战略任务状态。
const LORD_MISSION_STATES: Array[String] = [
	LORD_STATE_DEFENDING,
	LORD_STATE_SUPPORTING,
	LORD_STATE_ATTACKING,
	LORD_STATE_RETREATING,
	LORD_STATE_RESPONDING,
]

## 到达判定容差。WorldMapManager 到达时会把位置精确设为目标点。
const AI_ARRIVAL_RADIUS: float = 4.0
## 发现离屏战斗后开始接近的范围。
const BATTLE_APPROACH_RADIUS: float = 700.0
## 已经看见战场并开始接近后，失去视野仍保持目标的时间（世界秒）。
## 防止部队在“发现/失去视野”之间每个决策周期来回抖动。
const BATTLE_RESPONSE_HOLD_SECONDS: float = 15.0
## 补给采购失败或暂时没有目标后的重试间隔，避免每 tick 扫描所有地点。
const SUPPLY_RETRY_SECONDS: float = 20.0
## NPC 在自己王国找不到招募地点时，允许在家族领地该半径内的非敌对村庄招募。
## 只用于限制“附近友好地区”，避免舍近求远前往无关区域。
const NPC_RECRUIT_FAMILY_RADIUS: float = 1200.0

## 加权兵力：tier 1/2/3 分别计 1/2/4；只统计存活、非俘虏成员。
const UNIT_TIER_POWER: Dictionary = {1: 1.0, 2: 2.0, 3: 4.0}
## 追击/逃跑的绝对兵力差：只有高出目标 8 点才追击，敌方高出我方 8 点即逃跑。
const FIELD_POWER_ADVANTAGE: float = 8.0
## 领主/逃兵单次追击的最长游戏小时数。
const FIELD_CHASE_TIMEOUT_HOURS: float = 12.0
## 放弃同一目标后的冷却游戏小时数，避免立刻重新锁定同一敌人。
const FIELD_CHASE_ABANDON_HOURS: float = 12.0
## 一次逃跑移动的距离；由 WorldMapManager 收敛到可通行区域。
const FIELD_FLEE_DISTANCE: float = 900.0

## 强盗目标评分：最终评分 = 基础优先级分 - 距离 × 权重。
const BANDIT_TARGET_SCORE_MERCHANT: float = 300.0
const BANDIT_TARGET_SCORE_GUARD: float = 200.0
const BANDIT_TARGET_SCORE_PLAYER: float = 100.0
const BANDIT_TARGET_SCORE_OTHER: float = 50.0
const BANDIT_TARGET_DISTANCE_WEIGHT: float = 0.1
## 新目标至少高出该分数才主动切换，避免在相近目标间反复横跳。
const BANDIT_TARGET_SWITCH_MARGIN: float = 30.0

## 旧存档/无专属巡逻点治安部队的回退巡逻点，按数组顺序循环。
const PATROL_POINTS: Array[Vector2] = [
	Vector2(2200.0, 500.0),
	Vector2(2600.0, 900.0),
	Vector2(2400.0, 1500.0),
	Vector2(1900.0, 1200.0),
]

var player_party_id: String = ""

## 逃脱保护期查询入口；为 null 时视为没有保护期。
var _captivity_manager: CaptivityManager = null
var _unit_manager: UnitManager = null
var _party_manager: PartyManager = null
var _world_map_manager: WorldMapManager = null
var _settlement_manager: SettlementManager = null
var _faction_manager: FactionManager = null
var _vision_manager: VisionManager = null
var _battle_manager: BattleManager = null
var _lord_manager: LordManager = null
var _fief_recruitment_manager: FiefRecruitmentManager = null
## NPC 领主在自有村庄招募普通冒险者的统一业务入口（与玩家共用同一管理器）。
var _adventurer_recruitment_manager: AdventurerRecruitmentManager = null
var _economy_config: SettlementEconomyConfig = null
## 阶段 12：补给需求查询与市场采购都走既有统一系统，AI 只负责决策与移动。
var _supply_manager: SupplyManager = null
var _market_manager: MarketManager = null
var _kingdom_manager: KingdomManager = null
var _house_manager: HouseManager = null
## 领主战略阈值/评分与性格权重；只读静态配置，不进入存档。
var _strategy_config: LordStrategyConfig = null
var _personality_configs: Dictionary = {}
var _neutral_personality: LordPersonalityConfig = null
## 本战略周期内由当前 mission 派生的目标占用计数，不持久化。
var _defense_claims: Dictionary = {}
var _attack_claims: Dictionary = {}
var _support_claims: Dictionary = {}
var _party_timer: float = 0.0
var _lord_timer: float = 0.0
## 决策周期内的只读缓存：同一 tick 内部队兵力与家族领地位置不会变化。
## 每次战术/战略决策开始时清空，避免跨 tick 使用过期数据。
var _power_cache: Dictionary = {}
var _family_positions_cache: Dictionary = {}
var _house_relation_cache: Dictionary = {}
var _party_relation_cache: Dictionary = {}
var _hostile_parties_cache: Dictionary = {}
var _defense_reserve_cache: Dictionary = {}
var _candidate_availability_cache: Dictionary = {}
## 地点可通行性只取决于静态地形与地点坐标，同一决策周期内缓存即可。
var _reachable_settlement_cache: Dictionary = {}
## 封地附近可用部队（按防御威胁半径）。距离筛选与领主无关，每周期按地点算一次。
var _settlement_nearby_parties_cache: Dictionary = {}
## party_id → LordData。LordManager 的按部队查询是线性扫描，
## 在逐部队决策中会重复 O(领主数) 次，因此在决策周期内建立一次索引。
var _lord_by_party_cache: Dictionary = {}
var _lord_index_built: bool = false


func setup(
	unit_manager: UnitManager,
	party_manager: PartyManager,
	world_map_manager: WorldMapManager,
	settlement_manager: SettlementManager,
	faction_manager: FactionManager = null,
	vision_manager: VisionManager = null,
	battle_manager: BattleManager = null,
	lord_manager: LordManager = null,
	fief_recruitment_manager: FiefRecruitmentManager = null,
	economy_config: SettlementEconomyConfig = null,
	supply_manager: SupplyManager = null,
	market_manager: MarketManager = null,
	adventurer_recruitment_manager: AdventurerRecruitmentManager = null,
	strategy_config: LordStrategyConfig = null,
	kingdom_manager: KingdomManager = null,
	house_manager: HouseManager = null
) -> void:
	_unit_manager = unit_manager
	_party_manager = party_manager
	_world_map_manager = world_map_manager
	_settlement_manager = settlement_manager
	_faction_manager = faction_manager
	_vision_manager = vision_manager
	_battle_manager = battle_manager
	_lord_manager = lord_manager
	_fief_recruitment_manager = fief_recruitment_manager
	_economy_config = economy_config if economy_config != null \
		else SettlementEconomyConfig.new()
	_economy_config.sanitize()
	_supply_manager = supply_manager
	_market_manager = market_manager
	_adventurer_recruitment_manager = adventurer_recruitment_manager
	_kingdom_manager = kingdom_manager
	_house_manager = house_manager
	_strategy_config = strategy_config if strategy_config != null \
		else LordStrategyConfig.new()
	_strategy_config.sanitize()
	_load_personality_configs()


func set_captivity_manager(captivity_manager: CaptivityManager) -> void:
	_captivity_manager = captivity_manager


## 逃脱保护期内，AI 不得把玩家部队选为主动攻击/追击目标。
func _is_protected_player(party: PartyData) -> bool:
	if party == null or _captivity_manager == null:
		return false
	if not _captivity_manager.is_player_protected():
		return false
	return party.party_id == player_party_id \
		or (party.is_player_controlled() and player_party_id.is_empty())


func tick(world_delta: float) -> void:
	if _party_manager == null:
		return

	_party_timer += world_delta
	_lord_timer += world_delta

	if _party_timer >= PARTY_DECISION_INTERVAL:
		# 不补跑错过的时间桶，避免卡顿后集中决策。
		_party_timer = fmod(_party_timer, PARTY_DECISION_INTERVAL)
		_tick_party_tactical()

	if _lord_timer >= LORD_DECISION_INTERVAL:
		_lord_timer = fmod(_lord_timer, LORD_DECISION_INTERVAL)
		_tick_lord_strategic()


func _tick_party_tactical() -> void:
	if _party_manager == null or _world_map_manager == null:
		return
	# 一次决策内兵力/领地位置保持稳定，可复用；下一周期重新计算。
	_clear_decision_caches()

	for party: PartyData in _party_manager.get_all_parties():
		# 玩家控制权由 PartyData.control_type 表达；player_party_id 保留为旧数据回退。
		if party == null or party.is_player_controlled() \
				or party.party_id == player_party_id:
			continue
		# 村民队伍由 VillageCaravanManager 独立驱动，不参与普通 AI/补给采购。
		if party.party_kind == PartyData.PartyKind.VILLAGER:
			continue
		# 商队由 TownCaravanManager 独立驱动；领主/强盗仍可将其视为敌对目标。
		if party.party_kind == PartyData.PartyKind.CARAVAN:
			continue
		if not party.is_available_for_world():
			continue
		# 领主正在执行封地征召时，普通巡逻/路线 AI 不得覆盖移动目标；
		# 但视野内出现高出 8 点的敌军时仍要立即中断征召逃跑。
		if _is_lord_recruiting(party.party_id):
			if _is_lord_field_party(party):
				var recruit_lord := _lord_of_party(party)
				var recruit_threat := _find_strongest_visible_hostile(party)
				if recruit_lord != null and recruit_threat != null \
						and _party_power(recruit_threat) \
						>= _party_power(party) + FIELD_POWER_ADVANTAGE:
					_start_lord_retreat(recruit_lord, party, recruit_threat)
			continue
		# 防御/支援/进攻/撤退由战略层接管移动；此处只处理遭遇与战斗响应，
		# 防止巡逻或补给把领主从战略目标上拉走。
		if _is_lord_on_strategic_mission(party.party_id):
			_tick_lord_mission_party(party)
			continue
		# 补给采购是普通行为：战斗中/追击中不触发，也不会覆盖封地征召。
		# 领主补给不足时优先级高于追击：先放弃追击完成采购（见函数内部）。
		if _try_handle_supply_purchase(party):
			continue

		# 领主与逃兵使用统一的加权兵力规则：只有高出目标 8 点才追击，
		# 视野内出现高出自身 8 点的敌军立即逃跑。其余部队保持原有 AI。
		if _is_lord_field_party(party):
			_update_lord_field_party(party)
			continue
		if party.party_kind == PartyData.PartyKind.DESERTER \
				or party.ai_type == PartyData.PartyAIType.DESERTER:
			_update_deserter_party(party)
			continue

		match party.ai_type:
			PartyData.PartyAIType.TRADE_ROUTE:
				if party.movement_state == PartyData.MovementState.MOVING:
					continue
				_update_trade_route_party(party)
			PartyData.PartyAIType.PATROL:
				if party.movement_state == PartyData.MovementState.MOVING:
					continue
				_update_patrol_party(party)
			PartyData.PartyAIType.BANDIT:
				_update_bandit_party(party)
			PartyData.PartyAIType.GUARD:
				_update_guard_party(party)
			_:
				pass


# ---------------------------------------------------------------------------
# 敌对 AI
# ---------------------------------------------------------------------------


func _update_bandit_party(party: PartyData) -> void:
	# 刚结束战斗：先脱离接触并恢复游荡，不立即追回同一目标。
	if _is_in_post_battle_cooldown(party):
		_clear_battle_response(party)
		party.attack_intent = false
		party.current_target_id = ""
		_update_bandit_route(party)
		return
	# 附近有可加入的战斗时优先响应，再考虑自己的追击目标。
	if _try_respond_to_battle(party):
		_clear_chase_intent(party)
		return

	var had_target: bool = not party.current_target_id.is_empty()
	var current_target := _resolve_chase_target(party)
	var best_target := _select_bandit_target(party)
	var target := _choose_bandit_target(party, current_target, best_target)

	if target != null:
		_chase_target(party, target)
		return

	party.attack_intent = false
	if had_target:
		# 刚失去目标：立即覆盖旧的追击移动。
		_update_bandit_route(party)
	elif party.movement_state != PartyData.MovementState.MOVING:
		_update_bandit_route(party)


func _update_guard_party(party: PartyData) -> void:
	# 刚结束战斗：先脱离接触并恢复巡逻，不立即追回同一目标。
	if _is_in_post_battle_cooldown(party):
		_clear_battle_response(party)
		party.attack_intent = false
		party.current_target_id = ""
		_update_patrol_party(party)
		return
	if _try_respond_to_battle(party):
		_clear_chase_intent(party)
		return

	var had_target: bool = not party.current_target_id.is_empty()
	var target := _find_bandit_threatening_friendly(party)
	if target == null:
		target = _resolve_chase_target(party)
	if target == null and _vision_manager != null:
		target = _vision_manager.get_nearest_visible_hostile(party.party_id)
	if _is_protected_player(target):
		target = null

	if target != null:
		_chase_target(party, target)
		return

	party.attack_intent = false
	if had_target:
		_update_patrol_party(party)
	elif party.movement_state != PartyData.MovementState.MOVING:
		_update_patrol_party(party)


## 目标离开视野、被删除或进入战斗后清除追击目标。
func _resolve_chase_target(party: PartyData) -> PartyData:
	if _vision_manager == null or party.current_target_id.is_empty():
		return null
	var target := _party_manager.get_party(party.current_target_id)
	if target == null or not _vision_manager.can_see(party.party_id, target.party_id) \
			or _is_protected_player(target):
		party.current_target_id = ""
		party.attack_intent = false
		return null
	return target


func _select_bandit_target(party: PartyData) -> PartyData:
	if _vision_manager == null:
		return null
	var candidates := _vision_manager.get_visible_hostile_parties(party.party_id)
	var best: PartyData = null
	var best_score: float = -INF
	for candidate: PartyData in candidates:
		if _is_protected_player(candidate):
			continue
		var score := _score_bandit_target(party, candidate)
		if score > best_score:
			best_score = score
			best = candidate
	return best


## 结合类型优先级与距离评分；分差不足切换阈值时保留当前目标。
func _choose_bandit_target(
	party: PartyData, current_target: PartyData, best_target: PartyData
) -> PartyData:
	if best_target == null:
		return null
	if current_target == null or best_target == current_target:
		return best_target
	var current_score := _score_bandit_target(party, current_target)
	var best_score := _score_bandit_target(party, best_target)
	if best_score >= current_score + BANDIT_TARGET_SWITCH_MARGIN:
		return best_target
	return current_target


func _score_bandit_target(party: PartyData, target: PartyData) -> float:
	if _is_protected_player(target):
		return -INF
	var base_score: float = BANDIT_TARGET_SCORE_OTHER
	if _faction_manager != null:
		match target.faction_id:
			FactionManager.MERCHANT_FACTION_ID:
				base_score = BANDIT_TARGET_SCORE_MERCHANT
			FactionManager.GUARD_FACTION_ID:
				base_score = BANDIT_TARGET_SCORE_GUARD
			FactionManager.PLAYER_FACTION_ID:
				base_score = BANDIT_TARGET_SCORE_PLAYER
			_:
				base_score = BANDIT_TARGET_SCORE_OTHER
	var distance := party.world_position.distance_to(target.world_position)
	return base_score - distance * BANDIT_TARGET_DISTANCE_WEIGHT


## 治安队优先处理“正在追击友军（商队）”的强盗。
func _find_bandit_threatening_friendly(guard: PartyData) -> PartyData:
	if _vision_manager == null or _faction_manager == null:
		return null
	var hostiles := _vision_manager.get_visible_hostile_parties(guard.party_id)
	var best: PartyData = null
	var best_distance: float = INF
	for hostile: PartyData in hostiles:
		if hostile.current_target_id.is_empty():
			continue
		var victim := _party_manager.get_party(hostile.current_target_id)
		if victim == null or victim.party_id == guard.party_id:
			continue
		if _cached_party_relation(
			guard.party_id, victim.party_id
		) != FactionManager.Relation.FRIENDLY:
			continue
		var distance := guard.world_position.distance_to(hostile.world_position)
		if distance < best_distance:
			best_distance = distance
			best = hostile
	return best


## 领主野战 AI：无战略任务时按加权兵力追击/逃跑，其余时间保持原巡逻路线。
## 规则：
## - 视野内任意敌对部队高出自身 8 点：立即向远离最强敌军的方向逃跑；
## - 只有自身高出目标 8 点才追击；
## - 同一目标连续追击 12 游戏小时仍未接战则放弃。
func _update_lord_field_party(party: PartyData) -> void:
	var lord := _lord_of_party(party)
	if lord == null:
		_advance_field_idle(party)
		return
	if _is_in_post_battle_cooldown(party):
		_clear_battle_response(party)
		_clear_chase_intent(party)
		_advance_field_idle(party)
		return
	# 逃跑优先于加入附近战斗：视野内出现 +8 强敌时先脱离，不先冲向战场。
	var threat := _find_strongest_visible_hostile(party)
	if threat != null and _party_power(threat) \
			>= _party_power(party) + FIELD_POWER_ADVANTAGE:
		_start_lord_retreat(lord, party, threat)
		return
	if _try_respond_to_battle(party):
		_clear_chase_intent(party)
		return

	var had_target: bool = not party.current_target_id.is_empty()
	if had_target:
		if _chase_timed_out(party):
			_abandon_chase(party)
			had_target = false
		else:
			var current := _resolve_chase_target(party)
			if current != null:
				if _has_field_advantage(party, current):
					_chase_target(party, current)
					return
				_abandon_chase(party)
				had_target = false

	var next_target := _find_field_chase_target(party)
	if next_target != null:
		_chase_target(party, next_target)
		return

	party.attack_intent = false
	if had_target or party.movement_state != PartyData.MovementState.MOVING:
		_advance_field_idle(party)


## 逃兵 AI：复用强盗式视野/追击框架，但不参与领主政治、征召与补给。
## 不攻击强盗、劫匪或其他逃兵（关系由 FactionManager 返回中立）。
func _update_deserter_party(party: PartyData) -> void:
	if _is_in_post_battle_cooldown(party):
		_clear_battle_response(party)
		_clear_chase_intent(party)
		_advance_field_idle(party)
		return
	# 与领主一致：强敌出现时先逃跑，再考虑加入附近战斗。
	var threat := _find_strongest_visible_hostile(party)
	if threat != null and _party_power(threat) \
			>= _party_power(party) + FIELD_POWER_ADVANTAGE:
		_move_away_from_threat(party, threat)
		return
	if _try_respond_to_battle(party):
		_clear_chase_intent(party)
		return

	var had_target: bool = not party.current_target_id.is_empty()
	if had_target:
		if _chase_timed_out(party):
			_abandon_chase(party)
			had_target = false
		else:
			var current := _resolve_chase_target(party)
			if current != null:
				if _has_field_advantage(party, current):
					_chase_target(party, current)
					return
				_abandon_chase(party)
				had_target = false

	var next_target := _find_field_chase_target(party)
	if next_target != null:
		_chase_target(party, next_target)
		return

	party.attack_intent = false
	if had_target or party.movement_state != PartyData.MovementState.MOVING:
		_advance_field_idle(party)


## 无追击/逃跑目标时沿用原部队类型的移动方式；领主通常走巡逻路线。
func _advance_field_idle(party: PartyData) -> void:
	match party.ai_type:
		PartyData.PartyAIType.TRADE_ROUTE:
			_update_trade_route_party(party)
		PartyData.PartyAIType.BANDIT:
			_update_bandit_route(party)
		_:
			_update_patrol_party(party)


## 决策周期内 party_id → LordData 索引，避免线性扫描领主列表。
func _lord_by_party(party_id: String) -> LordData:
	if _lord_manager == null or party_id.is_empty():
		return null
	if not _lord_index_built:
		_lord_index_built = true
		_lord_by_party_cache.clear()
		for lord: LordData in _lord_manager.get_all_lords():
			if lord != null:
				_lord_by_party_cache[lord.party_id] = lord
	return _lord_by_party_cache.get(party_id) as LordData


func _lord_of_party(party: PartyData) -> LordData:
	if _lord_manager == null or party == null:
		return null
	return _lord_by_party(party.party_id)


func _is_lord_field_party(party: PartyData) -> bool:
	var lord := _lord_of_party(party)
	return lord != null and lord.is_alive and not lord.is_player_lord


## 可见敌对部队中加权兵力最高者；兵力相同取距离更近者。
func _find_strongest_visible_hostile(party: PartyData) -> PartyData:
	return _find_strongest_visible_hostile_near(party, party.world_position, INF)


func _find_strongest_visible_hostile_near(
	party: PartyData, center: Vector2, radius: float
) -> PartyData:
	if party == null or _vision_manager == null:
		return null
	var best: PartyData = null
	var best_power: float = -1.0
	var best_distance: float = INF
	for enemy: PartyData in _vision_manager.get_visible_hostile_parties(
		party.party_id
	):
		if enemy == null or _is_protected_player(enemy):
			continue
		var distance: float = enemy.world_position.distance_to(center)
		if distance > radius:
			continue
		var power: float = _party_power(enemy)
		if power > best_power or (is_equal_approx(power, best_power) \
				and distance < best_distance):
			best = enemy
			best_power = power
			best_distance = distance
	return best


## 选择可追击目标：自身加权兵力必须高出目标 8 点；跳过刚放弃的同一目标。
func _find_field_chase_target(party: PartyData) -> PartyData:
	if party == null or _vision_manager == null:
		return null
	var own_power: float = _party_power(party)
	var best: PartyData = null
	var best_distance: float = INF
	for enemy: PartyData in _vision_manager.get_visible_hostile_parties(
		party.party_id
	):
		if enemy == null or _is_protected_player(enemy):
			continue
		if _is_abandoned_chase_target(party, enemy.party_id):
			continue
		if own_power < _party_power(enemy) + FIELD_POWER_ADVANTAGE:
			continue
		var distance: float = party.world_position.distance_to(enemy.world_position)
		if distance < best_distance:
			best_distance = distance
			best = enemy
	return best


func _has_field_advantage(party: PartyData, target: PartyData) -> bool:
	return _party_power(party) >= _party_power(target) + FIELD_POWER_ADVANTAGE


func _chase_timed_out(party: PartyData) -> bool:
	if party == null or party.chase_started_at <= 0.0:
		return false
	return TimeManager.world_elapsed_seconds - party.chase_started_at \
		>= _game_hours_to_world_seconds(FIELD_CHASE_TIMEOUT_HOURS)


func _is_abandoned_chase_target(party: PartyData, target_id: String) -> bool:
	if party == null or target_id.is_empty():
		return false
	if party.chase_abandoned_target_id != target_id:
		return false
	return TimeManager.world_elapsed_seconds < party.chase_abandoned_until


## 放弃当前追击并记录短期冷却，避免下一 tick 立刻重新锁定同一目标。
func _abandon_chase(party: PartyData) -> void:
	if party == null:
		return
	if not party.current_target_id.is_empty():
		party.chase_abandoned_target_id = party.current_target_id
		party.chase_abandoned_until = TimeManager.world_elapsed_seconds \
			+ _game_hours_to_world_seconds(FIELD_CHASE_ABANDON_HOURS)
	party.current_target_id = ""
	party.attack_intent = false
	party.chase_started_at = 0.0


## 向远离威胁部队的方向逃跑；WorldMapManager 会收敛到可通行区域。
func _move_away_from_threat(party: PartyData, threat: PartyData) -> void:
	if party == null or threat == null or _world_map_manager == null:
		return
	var direction: Vector2 = party.world_position - threat.world_position
	if direction.length_squared() < 0.0001:
		direction = Vector2.RIGHT
	party.attack_intent = false
	party.current_target_id = ""
	party.chase_started_at = 0.0
	_world_map_manager.set_party_target(
		party.party_id,
		party.world_position + direction.normalized() * FIELD_FLEE_DISTANCE
	)


func _game_hours_to_world_seconds(hours: float) -> float:
	return maxf(0.0, hours) * TimeManager.REAL_SECONDS_PER_GAME_HOUR


## 只负责追击移动与攻击意图；实际遭遇判定由 EncounterManager.update_encounters() 统一处理。
func _chase_target(party: PartyData, target: PartyData) -> void:
	if party.current_target_id != target.party_id or party.chase_started_at <= 0.0:
		party.chase_started_at = TimeManager.world_elapsed_seconds
	party.current_target_id = target.party_id
	party.attack_intent = true
	_world_map_manager.set_party_target(party.party_id, target.world_position)


## 响应附近正在进行的离屏战斗：只负责发现、判断与接近；
## 实际加入仍由 EncounterManager 与 BattleManager 统一完成。
##
## 关键约束：
## 1. 只能通过 VisionManager 发现参战方，不能仅凭与战场中心距离就“知道”战斗；
## 2. 阵营关系全部交给 BattleManager.get_join_side()，本类不复制关系算法；
## 3. 看见后保持一段时间的接近目标，避免丢失视野时来回抖动。
func _try_respond_to_battle(party: PartyData) -> bool:
	if party == null or _world_map_manager == null:
		return false
	if _is_in_post_battle_cooldown(party):
		_clear_battle_response(party)
		return false
	if _battle_manager == null or _vision_manager == null:
		return false
	# 已参战部队不再响应其他战场。
	if _battle_manager.get_battle_for_party(party.party_id) != null:
		_clear_battle_response(party)
		return false

	var visible_ids: Dictionary = _visible_party_ids_including_battles(party)

	# 已发现并开始接近：在保持时间内即使暂时看不见也继续前往。
	if not party.battle_response_id.is_empty():
		var held := _battle_manager.get_battle(party.battle_response_id)
		if held != null and held.offscreen \
				and _battle_manager.get_join_side(party.party_id, held.battle_id) >= 0:
			if _battle_has_visible_participant(held, visible_ids):
				party.battle_response_until = TimeManager.world_elapsed_seconds \
					+ BATTLE_RESPONSE_HOLD_SECONDS
			if party.battle_response_until > TimeManager.world_elapsed_seconds:
				_world_map_manager.set_party_target(party.party_id, held.world_position)
				return true
		_clear_battle_response(party)

	# 新发现：必须实际看见至少一名参战部队。
	var target: BattleSession = null
	var best_distance: float = INF
	for battle: BattleSession in _battle_manager.get_active_battles():
		if not battle.offscreen:
			continue
		if _battle_manager.get_join_side(party.party_id, battle.battle_id) < 0:
			continue
		var distance: float = party.world_position.distance_to(battle.world_position)
		if distance > BATTLE_APPROACH_RADIUS:
			continue
		if not _battle_has_visible_participant(battle, visible_ids):
			continue
		if distance < best_distance:
			best_distance = distance
			target = battle
	if target == null:
		_clear_battle_response(party)
		return false

	party.battle_response_id = target.battle_id
	party.battle_response_until = TimeManager.world_elapsed_seconds \
		+ BATTLE_RESPONSE_HOLD_SECONDS
	_world_map_manager.set_party_target(party.party_id, target.world_position)
	return true


## 视野查询必须包含正在战斗的参战方；否则永远无法“看见战斗”。
func _visible_party_ids_including_battles(party: PartyData) -> Dictionary:
	var ids: Dictionary = {}
	if _vision_manager == null:
		return ids
	for visible: PartyData in _vision_manager.get_visible_parties(party.party_id, true):
		if visible != null:
			ids[visible.party_id] = true
	return ids


func _battle_has_visible_participant(
	battle: BattleSession, visible_ids: Dictionary
) -> bool:
	if battle == null:
		return false
	for party_id: String in battle.get_all_party_ids():
		if visible_ids.has(party_id):
			return true
	return false


## 开始响应战场时清除旧的追击意图，避免“正在追 A 却去战场”的状态冲突。
func _clear_chase_intent(party: PartyData) -> void:
	party.attack_intent = false
	party.current_target_id = ""
	party.chase_started_at = 0.0


func _clear_battle_response(party: PartyData) -> void:
	if party == null:
		return
	party.battle_response_id = ""
	party.battle_response_until = 0.0


# ---------------------------------------------------------------------------
# 补给采购
# ---------------------------------------------------------------------------


## NPC 部队在补给不足时前往最近的村庄/城镇采购。
## 返回 true 表示本 tick 的移动目标已由补给逻辑接管，应跳过普通路线 AI。
## 战斗中、追击中与战后冷却期间不触发，避免打断战斗。
func _try_handle_supply_purchase(party: PartyData) -> bool:
	if _supply_manager == null or _market_manager == null \
			or _world_map_manager == null or party == null:
		return false
	# 强盗没有稳定经济来源，不参与补给采购；逃兵同样不承担领主式补给行为。
	if party.party_kind == PartyData.PartyKind.BANDIT \
			or party.party_kind == PartyData.PartyKind.DESERTER:
		return false
	if party.member_unit_ids.is_empty():
		return false
	if party.battle_state != PartyData.BattleState.AVAILABLE:
		return false
	if _battle_manager != null \
			and _battle_manager.get_battle_for_party(party.party_id) != null:
		return false
	# 正在赶去支援的部队不打断；否则先判断补给，补给不足时允许放弃追击。
	if not party.battle_response_id.is_empty():
		return false
	if _is_in_post_battle_cooldown(party):
		return false
	if party.supply_purchase_retry_after > TimeManager.world_elapsed_seconds:
		return false
	# 防御、支援、进攻与撤退任务期间不跑普通补给，避免离开战略目标。
	if _is_lord_on_strategic_mission(party.party_id):
		return false

	# 只有真正进入低补给（剩余天数 <= LOW_SUPPLY_DAYS）才跑一趟，
	# 采购量再按 7 天储备计算；否则 5~6 天的部队会无谓往返。
	if not _supply_manager.has_low_supply(party):
		_clear_supply_purchase(party)
		return false

	# 低补给优先于追击：领主先停止追击再采购。
	# 但若视野内已有高出自身 8 点的敌军，保命优先，交给逃跑逻辑处理。
	var supply_hold: bool = false
	if _is_lord_field_party(party):
		var threat := _find_strongest_visible_hostile(party)
		if threat != null and _party_power(threat) \
				>= _party_power(party) + FIELD_POWER_ADVANTAGE:
			return false
		if party.attack_intent or not party.current_target_id.is_empty():
			# 补给中断不计入“追击超时放弃”，补给恢复后仍可重新选择同一目标。
			_clear_chase_intent(party)
			supply_hold = true
			# 立即停止旧追击移动，避免本 tick 继续朝敌人前进。
			_world_map_manager.stop_party(party.party_id)
	if party.attack_intent:
		return false
	var needs: Dictionary = _supply_manager.get_purchase_needs(party)
	if needs.is_empty():
		_clear_supply_purchase(party)
		return supply_hold
	if party.gold <= 0:
		# 没钱时不再每 tick 扫描市场；保留低补给状态供 UI 显示。
		_clear_supply_purchase(party)
		party.supply_purchase_retry_after = TimeManager.world_elapsed_seconds \
			+ SUPPLY_RETRY_SECONDS
		# 已放弃追击时保持补给优先，不让本 tick 立刻重新追击。
		return supply_hold

	var target: SettlementData = _resolve_supply_target(party, needs)
	if target == null:
		_clear_supply_purchase(party)
		party.supply_purchase_retry_after = TimeManager.world_elapsed_seconds \
			+ SUPPLY_RETRY_SECONDS
		return supply_hold

	party.supply_purchase_active = true
	party.supply_purchase_settlement_id = target.settlement_id
	if party.world_position.distance_to(target.world_position) > AI_ARRIVAL_RADIUS:
		_world_map_manager.set_party_target(party.party_id, target.world_position)
		return true

	# 到达市场：采购一次并结束本次任务；不足的部分留到下次判断。
	_execute_supply_purchase(party, target, needs)
	_clear_supply_purchase(party)
	party.supply_purchase_retry_after = TimeManager.world_elapsed_seconds \
		+ SUPPLY_RETRY_SECONDS
	return true


## 优先保持已选定的采购目标；目标失效或库存耗尽时再找最近的可用村庄/城镇。
func _resolve_supply_target(
	party: PartyData,
	needs: Dictionary
) -> SettlementData:
	if party.supply_purchase_active \
			and not party.supply_purchase_settlement_id.is_empty():
		var kept := _settlement_manager.get_settlement(
			party.supply_purchase_settlement_id
		) if _settlement_manager != null else null
		if kept != null and _can_buy_supply_at(kept, needs, party):
			return kept
	if _settlement_manager == null:
		return null
	var nearest: SettlementData = null
	var nearest_distance: float = INF
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if not _can_buy_supply_at(settlement, needs, party):
			continue
		var distance: float = party.world_position.distance_to(
			settlement.world_position
		)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = settlement
	return nearest


## 村庄与城镇都可以补给；城堡永远不在候选列表里。
func _can_buy_supply_at(
	settlement: SettlementData,
	needs: Dictionary,
	party: PartyData
) -> bool:
	if settlement == null or _market_manager == null:
		return false
	if settlement.settlement_type != SettlementData.SettlementType.VILLAGE \
			and settlement.settlement_type != SettlementData.SettlementType.TOWN:
		return false
	var market := _market_manager.get_market(settlement.settlement_id)
	if market == null:
		return false
	for item_id_value: Variant in needs:
		var item_id: String = str(item_id_value)
		var config := _market_manager.get_goods_config(item_id)
		if config == null or not config.can_buy():
			continue
		if not _market_manager.is_goods_available_at(config, settlement):
			continue
		if market.get_stock(item_id) <= 0:
			continue
		var unit_price: float = _market_manager.get_buy_price(
			settlement.settlement_id, item_id
		)
		if unit_price <= 0.0 or unit_price > party.gold:
			continue
		return true
	return false


## 按“剩余天数更少”的优先级购买，最多补到 SupplyManager 给出的目标储备。
## 采购只通过 MarketManager.execute_npc_trade，不写玩家世界日志。
func _execute_supply_purchase(
	party: PartyData,
	settlement: SettlementData,
	needs: Dictionary
) -> bool:
	var market := _market_manager.get_market(settlement.settlement_id)
	if market == null:
		return false
	var status: Dictionary = _supply_manager.get_status(party)
	var item_ids: Array[String] = []
	for key: Variant in needs:
		item_ids.append(str(key))
	item_ids.sort_custom(func(a: String, b: String) -> bool:
		return _supply_days(status, a) < _supply_days(status, b)
	)

	var purchases: Dictionary = {}
	var remaining_gold: float = party.gold
	for item_id: String in item_ids:
		var config := _market_manager.get_goods_config(item_id)
		if config == null or not config.can_buy() \
				or not _market_manager.is_goods_available_at(config, settlement):
			continue
		# 村庄价格随库存变化，必须按当前单价估算预算，不能读静态 buy_price。
		var unit_price: float = _market_manager.get_buy_price(
			settlement.settlement_id, item_id
		)
		if unit_price <= 0.0:
			continue
		var affordable: int = int(floor(remaining_gold / unit_price))
		var quantity: int = mini(
			int(needs[item_id]),
			mini(market.get_stock(item_id), affordable)
		)
		if quantity <= 0:
			continue
		purchases[item_id] = quantity
		remaining_gold -= float(quantity) * unit_price
	if purchases.is_empty():
		return false

	var result: Dictionary = _market_manager.execute_npc_trade(
		settlement.settlement_id,
		purchases,
		{},
		party,
		"npc_supply_%s_%d" % [party.party_id, Time.get_ticks_usec()]
	)
	if not bool(result.get("success", false)):
		return false
	var bread_bought: int = int(purchases.get(SupplyManager.BREAD_ID, 0))
	var fodder_bought: int = int(purchases.get(SupplyManager.FODDER_ID, 0))
	EventBus.npc_supply_purchased.emit(
		party.party_id, bread_bought, fodder_bought
	)
	return true


func _supply_days(status: Dictionary, item_id: String) -> float:
	if item_id == SupplyManager.BREAD_ID:
		return float(status.get("food_days_remaining", SupplyManager.NO_CONSUMPTION_DAYS))
	if item_id == SupplyManager.FODDER_ID:
		return float(status.get("fodder_days_remaining", SupplyManager.NO_CONSUMPTION_DAYS))
	return SupplyManager.NO_CONSUMPTION_DAYS


func _clear_supply_purchase(party: PartyData) -> void:
	if party == null:
		return
	party.supply_purchase_active = false
	party.supply_purchase_settlement_id = ""


# ---------------------------------------------------------------------------
# 路线行为
# ---------------------------------------------------------------------------


func _update_trade_route_party(party: PartyData) -> void:
	if _settlement_manager == null or party.ai_route_settlement_ids.size() < 2:
		return

	var route_size: int = party.ai_route_settlement_ids.size()
	var index: int = _wrapped_index(party.ai_route_index, route_size)
	if party.ai_route_index != index:
		party.ai_route_index = index

	var target := _settlement_manager.get_settlement(
		party.ai_route_settlement_ids[index]
	)
	if target == null:
		push_warning(
			"商队路线地点不存在: %s（部队 %s）"
			% [party.ai_route_settlement_ids[index], party.party_id]
		)
		return

	if party.world_position.distance_to(target.world_position) <= AI_ARRIVAL_RADIUS:
		index = (index + 1) % route_size
		party.ai_route_index = index
		target = _settlement_manager.get_settlement(
			party.ai_route_settlement_ids[index]
		)
		if target == null:
			push_warning(
				"商队路线地点不存在: %s（部队 %s）"
				% [party.ai_route_settlement_ids[index], party.party_id]
			)
			return

	_world_map_manager.set_party_target(party.party_id, target.world_position)


func _update_bandit_route(party: PartyData) -> void:
	# 强盗没有独立营地系统，复用已有的路线地点数据作为游荡区域。
	_update_trade_route_party(party)


func _update_patrol_party(party: PartyData) -> void:
	# 家族骑士与治安队等巡逻部队同样可以通过视野发现战场并前往协助。
	if _try_respond_to_battle(party):
		_clear_chase_intent(party)
		return
	# 部队可以携带自己的巡逻路线（家族骑士、特殊守卫）；
	# 没有专属路线时继续使用全局默认巡逻点。
	var points: Array[Vector2] = (
		party.ai_patrol_points if not party.ai_patrol_points.is_empty()
		else PATROL_POINTS
	)
	var route_size: int = points.size()
	if route_size == 0:
		return

	var index: int = _wrapped_index(party.ai_route_index, route_size)
	if party.ai_route_index != index:
		party.ai_route_index = index

	var target: Vector2 = points[index]
	if party.world_position.distance_to(target) <= AI_ARRIVAL_RADIUS:
		index = (index + 1) % route_size
		party.ai_route_index = index
		target = points[index]

	_world_map_manager.set_party_target(party.party_id, target)


## 领主战略层总入口（每 LORD_DECISION_INTERVAL 世界秒）。
##
## 决策优先级（高 → 低）：
##   1. 战斗中/战后冷却：由 BattleManager 与战术层处理，不做普通战略决策；
##   2. 紧急脱离：被明显更强的敌军追击，或进攻中遭遇强敌；
##   3. 防御：自己家族/同王国封地受到威胁；
##   4. 支援：附近同家族/同王国友军正在离屏战斗；
##   5. 进攻：所属势力处于战争状态且自身具备进攻能力；
##   6. 征召：人数低于阈值（保留原有封地采邑/普通冒险者规则）；
##   7. 补给：低补给时交给部队战术层采购；
##   8. 和平：家族巡逻。
##
## 目标保持：每个分支先校验 current_target，仍有效就沿用，只有失效或出现
## 更高优先级事件时才切换，避免每隔 30 秒反复改道。
func _tick_lord_strategic() -> void:
	if _lord_manager == null or _party_manager == null \
			or _world_map_manager == null or _settlement_manager == null:
		return
	if _strategy_config == null:
		_strategy_config = LordStrategyConfig.new()
		_strategy_config.sanitize()
	if not _strategy_config.enabled:
		_tick_lord_recruit_only()
		return

	_clear_decision_caches()
	_rebuild_strategic_claims()
	for lord: LordData in _lord_manager.get_all_lords():
		if lord == null or not lord.is_alive or lord.is_player_lord:
			continue
		var party := _party_manager.get_party(lord.party_id)
		if party == null or not party.is_available_for_world():
			continue
		# 空部队仍要参与征召决策（初始家族部队从 0 人开始补充）；
		# 防御/进攻/支援会因兵力不足自然被排除。
		_tick_single_lord_strategy(lord, party)


## 兼容开关关闭时的旧行为：只做征召，不做防御/支援/进攻。
func _tick_lord_recruit_only() -> void:
	for lord: LordData in _lord_manager.get_all_lords():
		if lord == null or not lord.is_alive or lord.is_player_lord:
			continue
		var party := _party_manager.get_party(lord.party_id)
		if party == null or not party.is_available_for_world():
			continue
		_advance_lord_recruit_mission(lord, party)


func _tick_single_lord_strategy(lord: LordData, party: PartyData) -> void:
	# 1. 战斗与战后恢复：不覆盖正在进行的战斗；冷却结束后的下一个周期重新评估。
	if _battle_manager != null \
			and _battle_manager.get_battle_for_party(party.party_id) != null:
		return
	if _is_in_post_battle_cooldown(party):
		_clear_lord_mission(lord)
		return

	# 2. 紧急脱离：强敌追击或进攻受挫时先保命，撤退完成后再重新决策。
	if lord.current_state == LORD_STATE_RETREATING:
		if _advance_lord_retreat(lord, party):
			return
		_clear_lord_mission(lord)
	if _should_lord_retreat(lord, party):
		_start_lord_retreat(lord, party)
		return

	# 3~5. 防御 → 支援 → 进攻，高优先级任务可以中断较低优先级任务。
	if _advance_lord_defense(lord, party):
		return
	if _advance_lord_support(lord, party):
		return
	if _advance_lord_attack(lord, party):
		return

	# 6. 征召（保留既有规则）。
	if _advance_lord_recruit_mission(lord, party):
		return

	# 7. 补给由战术层实际执行；战略层只维护状态，不覆盖更高优先级任务。
	if _mark_lord_resupply_state(lord, party):
		return

	# 8. 和平时期：保留家族巡逻与战场响应。
	_set_lord_peace_state(lord, party)


## 统一的征召推进入口；返回 true 表示本周期由征召任务接管。
## 原有目标保持、采邑/冒险者选择与容量限制全部复用下方既有实现。
func _advance_lord_recruit_mission(lord: LordData, party: PartyData) -> bool:
	if _fief_recruitment_manager == null \
			and _adventurer_recruitment_manager == null:
		return false
	var remaining: int = (
		_economy_config.ai_lord_recruit_threshold
		- party.member_unit_ids.size()
	)
	if remaining <= 0:
		_clear_lord_recruit_state(lord)
		return false
	var order: Dictionary = _resolve_lord_recruit_target(lord, party, remaining)
	var target := order.get("settlement") as SettlementData
	if target == null:
		_clear_lord_recruit_state(lord)
		return false
	_advance_lord_recruit(
		lord, party, target, str(order.get("goal", "")), remaining
	)
	return true


## 选择/保留本次征召目标。
## 当前目标仍有效时直接沿用，避免每次战略决策都改道；
## 目标失效（战争、所有权变化、候选人或储备耗尽、容量不足）则清空重选。
## 返回 { settlement: SettlementData, goal: String }；无合适目标时为空字典。
func _resolve_lord_recruit_target(
	lord: LordData, party: PartyData, remaining: int
) -> Dictionary:
	if lord.current_state == LORD_STATE_RECRUITING \
			and not lord.current_target_settlement_id.is_empty():
		var current: SettlementData = _settlement_manager.get_settlement(
			lord.current_target_settlement_id
		)
		if current != null and _is_recruit_target_valid(
			current, lord, party, remaining, lord.current_goal
		):
			return {"settlement": current, "goal": lord.current_goal}
		_clear_lord_recruit_state(lord)

	# 采邑征召是既有机制；只有剩余容量足够整组时才前往，避免超过目标兵力。
	if _fief_recruitment_manager != null \
			and remaining >= _economy_config.fief_group_size:
		var fief := _find_owned_recruit_settlement(lord, party)
		if fief != null:
			return {"settlement": fief, "goal": LORD_GOAL_FIEF_RECRUIT}

	var adventurer_target := _find_adventurer_recruit_settlement(lord, party)
	if adventurer_target != null:
		return {"settlement": adventurer_target, "goal": LORD_GOAL_ADVENTURER_RECRUIT}
	return {}


## 推进一次领主征召目标：先记录状态并移动；到达后再次校验目标，
## 在剩余容量与村庄可用候选范围内招募，然后退出征召状态恢复普通 AI。
func _advance_lord_recruit(
	lord: LordData,
	party: PartyData,
	target: SettlementData,
	goal: String,
	remaining: int
) -> void:
	lord.current_state = LORD_STATE_RECRUITING
	lord.current_goal = goal
	lord.current_target_settlement_id = target.settlement_id

	if party.world_position.distance_to(target.world_position) > AI_ARRIVAL_RADIUS:
		# 无法下达移动目标时退出征召，下个战略周期重新选择。
		if not _world_map_manager.set_party_target(
			party.party_id, target.world_position
		):
			_clear_lord_recruit_state(lord)
		return

	# 行军途中战争/所有权/候选人可能已变化；到达后不满足条件就放弃。
	if not _is_recruit_target_valid(target, lord, party, remaining, goal):
		_clear_lord_recruit_state(lord)
		return

	if goal == LORD_GOAL_FIEF_RECRUIT:
		if _fief_recruitment_manager != null:
			_fief_recruitment_manager.recruit_group(
				target.settlement_id, lord.lord_id
			)
	elif _adventurer_recruitment_manager != null:
		_adventurer_recruitment_manager.recruit_normal_candidates_for_party(
			target.settlement_id, party.party_id, lord.lord_id, remaining, false
		)
	_clear_lord_recruit_state(lord)


func _is_recruit_target_valid(
	settlement: SettlementData,
	lord: LordData,
	party: PartyData,
	remaining: int,
	goal: String
) -> bool:
	if settlement == null \
			or settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
		return false
	if goal == LORD_GOAL_FIEF_RECRUIT:
		return remaining >= _economy_config.fief_group_size \
			and _is_settlement_reachable(settlement) \
			and _is_lord_authorized_owner(settlement, lord) \
			and settlement.fief_recruitment_stock > 0
	if goal != LORD_GOAL_ADVENTURER_RECRUIT:
		return false
	if remaining <= 0 or _adventurer_recruitment_manager == null:
		return false
	if not _is_settlement_reachable(settlement):
		return false
	if not _is_safe_adventurer_settlement(settlement, lord, party):
		return false
	if not _has_available_normal_candidate(settlement):
		return false
	return party.can_afford(
		_adventurer_recruitment_manager.get_normal_recruit_cost()
	)


func _find_owned_recruit_settlement(
	lord: LordData, party: PartyData
) -> SettlementData:
	if _settlement_manager == null or _fief_recruitment_manager == null:
		return null
	var nearest: SettlementData = null
	var nearest_distance: float = INF
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement == null \
				or settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
			continue
		if not _is_settlement_reachable(settlement):
			continue
		if not _is_lord_authorized_owner(settlement, lord):
			continue
		if settlement.fief_recruitment_stock <= 0:
			continue
		var distance := party.world_position.distance_to(settlement.world_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = settlement
	return nearest


## 普通冒险者招募地点：优先家族自有村庄，其次同王国/友好村庄，
## 最后是家族领地附近的非敌对村庄；敌对/交战地区一律排除。
## 同一优先级内选择距离部队最近的村庄，避免舍近求远。
func _find_adventurer_recruit_settlement(
	lord: LordData, party: PartyData
) -> SettlementData:
	if _settlement_manager == null or _adventurer_recruitment_manager == null:
		return null
	if not party.can_afford(
		_adventurer_recruitment_manager.get_normal_recruit_cost()
	):
		return null
	var lord_house: String = _lord_house_id(lord, party)
	var family_positions: Array[Vector2] = _family_settlement_positions(lord_house)
	var best: SettlementData = null
	var best_tier: int = 3
	var best_distance: float = INF
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement == null \
				or settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
			continue
		if not _has_available_normal_candidate(settlement):
			continue
		if not _is_settlement_reachable(settlement):
			continue
		var tier: int = _adventurer_target_tier(
			settlement, lord_house, family_positions
		)
		if tier < 0:
			continue
		var distance := party.world_position.distance_to(settlement.world_position)
		if tier < best_tier or (tier == best_tier and distance < best_distance):
			best = settlement
			best_tier = tier
			best_distance = distance
	return best


## 0=家族自有村庄；1=同王国/友好家族村庄；2=家族领地附近的非敌对村庄；
## -1=敌对、交战或无实际控制者，禁止前往。
func _adventurer_target_tier(
	settlement: SettlementData,
	lord_house: String,
	family_positions: Array[Vector2]
) -> int:
	if settlement == null or settlement.owner_house_id.is_empty():
		return -1
	if settlement.owner_house_id == lord_house:
		return 0
	if _faction_manager == null:
		# 无政治关系数据时保持旧行为：只允许自有村庄。
		return -1
	var relation: int = _cached_house_relation(
		lord_house, settlement.owner_house_id
	)
	if relation == FactionManager.Relation.HOSTILE:
		return -1
	if relation == FactionManager.Relation.FRIENDLY:
		return 1
	for position: Vector2 in family_positions:
		if settlement.world_position.distance_to(position) \
				<= NPC_RECRUIT_FAMILY_RADIUS:
			return 2
	return -1


## 地点目标落在可通行区域才视为可前往；未绑定地形的测试世界保持原有行为。
func _is_settlement_reachable(settlement: SettlementData) -> bool:
	if settlement == null or _world_map_manager == null:
		return settlement != null
	# 地形与地点坐标在世界创建后不变；避免每个领主重复做多边形包含检测。
	if _reachable_settlement_cache.has(settlement.settlement_id):
		return bool(_reachable_settlement_cache[settlement.settlement_id])
	var reachable: bool = _world_map_manager.is_passable_position(
		settlement.world_position
	)
	_reachable_settlement_cache[settlement.settlement_id] = reachable
	return reachable


func _is_safe_adventurer_settlement(
	settlement: SettlementData, lord: LordData, party: PartyData
) -> bool:
	var lord_house: String = _lord_house_id(lord, party)
	var family_positions: Array[Vector2] = _family_settlement_positions(lord_house)
	return _adventurer_target_tier(settlement, lord_house, family_positions) >= 0


## 领主家族：有 FactionManager 时复用统一部队家族查询，否则回退到贵族数据。
func _lord_house_id(lord: LordData, party: PartyData) -> String:
	if _faction_manager != null:
		return _faction_manager.get_party_house_id(party.party_id)
	var noble := lord as NobleData
	return noble.house_id if noble != null else ""


## 家族自有地点位置（村庄/城镇/城堡均可），用于判断“家族领地附近”。
func _family_settlement_positions(lord_house: String) -> Array[Vector2]:
	if lord_house.is_empty() or _settlement_manager == null:
		return []
	if _family_positions_cache.has(lord_house):
		var cached: Array[Vector2] = _family_positions_cache[lord_house]
		return cached
	var positions: Array[Vector2] = []
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement != null and settlement.owner_house_id == lord_house:
			positions.append(settlement.world_position)
	_family_positions_cache[lord_house] = positions
	return positions


func _is_lord_authorized_owner(settlement: SettlementData, lord: LordData) -> bool:
	if _fief_recruitment_manager != null:
		return _fief_recruitment_manager.is_authorized_owner(
			settlement, lord.lord_id
		)
	var noble := lord as NobleData
	return noble != null and not settlement.owner_house_id.is_empty() \
		and noble.house_id == settlement.owner_house_id


func _has_available_normal_candidate(settlement: SettlementData) -> bool:
	for candidate: AdventurerCandidateData in settlement.get_available_candidates():
		if candidate != null and not candidate.is_noble:
			return true
	return false


func _clear_lord_recruit_state(lord: LordData) -> void:
	if lord == null:
		return
	if lord.current_state == LORD_STATE_RECRUITING \
			or lord.current_goal == LORD_GOAL_FIEF_RECRUIT \
			or lord.current_goal == LORD_GOAL_ADVENTURER_RECRUIT:
		lord.current_state = LORD_STATE_IDLE
		lord.current_goal = ""
		lord.current_target_settlement_id = ""


func _is_lord_recruiting(party_id: String) -> bool:
	if _lord_manager == null or party_id.is_empty():
		return false
	var lord: LordData = _lord_by_party(party_id)
	return lord != null and lord.current_state == LORD_STATE_RECRUITING


# ---------------------------------------------------------------------------
# 领主战略：状态、目标保持与占用
# ---------------------------------------------------------------------------


func _load_personality_configs() -> void:
	_personality_configs.clear()
	if _strategy_config == null:
		return
	for path: String in _strategy_config.personality_config_paths:
		if path.strip_edges().is_empty():
			continue
		var config := load(path) as LordPersonalityConfig
		if config == null:
			push_warning("无法加载领主性格配置: %s" % path)
			continue
		config.sanitize()
		if not config.personality_id.is_empty():
			_personality_configs[config.personality_id] = config


func _personality_for(lord: LordData) -> LordPersonalityConfig:
	if lord != null and not lord.personality_id.is_empty():
		var configured := _personality_configs.get(lord.personality_id) \
			as LordPersonalityConfig
		if configured != null:
			return configured
	if _strategy_config != null and not _strategy_config.fallback_personality_id.is_empty():
		var fallback := _personality_configs.get(
			_strategy_config.fallback_personality_id
		) as LordPersonalityConfig
		if fallback != null:
			return fallback
	if _neutral_personality == null:
		_neutral_personality = LordPersonalityConfig.new()
		_neutral_personality.sanitize()
	return _neutral_personality


func _effective_attack_ratio(lord: LordData) -> float:
	var personality := _personality_for(lord)
	var ratio: float = _strategy_config.attack_advantage_ratio \
		- personality.aggression * 0.25 \
		+ personality.caution * 0.30 \
		+ personality.prudence * 0.10
	return clampf(ratio, 0.80, 3.0)


func _effective_retreat_ratio(lord: LordData) -> float:
	var personality := _personality_for(lord)
	var ratio: float = _strategy_config.retreat_power_ratio \
		- personality.aggression * 0.20 \
		+ personality.caution * 0.30
	return clampf(ratio, 1.0, 4.0)


func _effective_defense_ratio(lord: LordData) -> float:
	var personality := _personality_for(lord)
	var ratio: float = _strategy_config.min_defense_ratio \
		- personality.aggression * 0.20 \
		+ personality.caution * 0.25
	return clampf(ratio, 0.10, 2.0)


## 忠诚领主更愿意为友军赶更远的路；实际半径限制在配置值附近。
func _effective_support_radius(lord: LordData) -> float:
	var personality := _personality_for(lord)
	return maxf(
		200.0,
		_strategy_config.support_radius + (personality.loyalty - 0.5) * 400.0
	)


func _rebuild_strategic_claims() -> void:
	_defense_claims.clear()
	_attack_claims.clear()
	_support_claims.clear()
	if _lord_manager == null or _party_manager == null:
		return
	for lord: LordData in _lord_manager.get_all_lords():
		if lord == null or not lord.is_alive or lord.is_player_lord:
			continue
		var party := _party_manager.get_party(lord.party_id)
		# 参战/不可用部队不再占用目标，避免目标被永久锁定。
		if party == null or not party.is_available_for_world():
			continue
		if lord.current_state == LORD_STATE_DEFENDING \
				and not lord.current_target_settlement_id.is_empty():
			_increment_claim(_defense_claims, lord.current_target_settlement_id)
		elif lord.current_state == LORD_STATE_ATTACKING \
				and not lord.current_target_settlement_id.is_empty():
			_increment_claim(_attack_claims, lord.current_target_settlement_id)
		elif lord.current_state == LORD_STATE_SUPPORTING \
				and not party.battle_response_id.is_empty():
			_increment_claim(_support_claims, party.battle_response_id)


func _increment_claim(claims: Dictionary, key: String) -> void:
	if key.is_empty():
		return
	claims[key] = int(claims.get(key, 0)) + 1


## 当前领主自己已占用的目标不重复计数，其余领主数量用于目标分散。
func _other_claim_count(
	claims: Dictionary,
	key: String,
	lord: LordData,
	state: String
) -> int:
	if key.is_empty():
		return 0
	var count: int = int(claims.get(key, 0))
	if lord != null and lord.current_state == state \
			and lord.current_target_settlement_id == key:
		count -= 1
	return maxi(0, count)


func _clear_lord_mission(lord: LordData) -> void:
	if lord == null:
		return
	lord.current_state = LORD_STATE_IDLE
	lord.current_goal = ""
	lord.current_target_settlement_id = ""


func _is_lord_on_strategic_mission(party_id: String) -> bool:
	if _lord_manager == null or party_id.is_empty():
		return false
	var lord: LordData = _lord_by_party(party_id)
	if lord == null:
		return false
	return LORD_MISSION_STATES.has(lord.current_state)


## 战略任务期间的部队级处理：只负责附近遭遇与战斗响应，不改写战略目标。
func _tick_lord_mission_party(party: PartyData) -> void:
	if _lord_manager == null or party == null:
		return
	var lord: LordData = _lord_by_party(party.party_id)
	if lord == null:
		return
	if lord.current_state == LORD_STATE_RETREATING:
		return
	# 战略任务期间也要即时逃跑：不等 30 秒战略决策周期。
	var threat := _find_strongest_visible_hostile(party)
	if threat != null and _party_power(threat) \
			>= _party_power(party) + FIELD_POWER_ADVANTAGE:
		_start_lord_retreat(lord, party, threat)
		return
	if lord.current_state == LORD_STATE_SUPPORTING \
			or lord.current_state == LORD_STATE_RESPONDING:
		if _try_respond_to_battle(party):
			_clear_chase_intent(party)
		return
	if lord.current_state == LORD_STATE_DEFENDING \
			or lord.current_state == LORD_STATE_ATTACKING:
		if _is_in_post_battle_cooldown(party):
			_clear_chase_intent(party)
			_clear_battle_response(party)
			return
		_try_handle_lord_mission_engagement(lord, party)


func _try_handle_lord_mission_engagement(
	lord: LordData, party: PartyData
) -> bool:
	var anchor := party.world_position
	var has_anchor: bool = false
	if not lord.current_target_settlement_id.is_empty() \
			and _settlement_manager != null:
		var settlement := _settlement_manager.get_settlement(
			lord.current_target_settlement_id
		)
		if settlement != null:
			anchor = settlement.world_position
			has_anchor = true
	var chase := _resolve_chase_target(party)
	if chase != null:
		if has_anchor and chase.world_position.distance_to(anchor) \
				> _strategy_config.defense_engage_radius * 1.5:
			_clear_chase_intent(party)
		else:
			_chase_target(party, chase)
			return true
	var target := _find_visible_hostile_near(
		party, anchor, _strategy_config.defense_engage_radius
	)
	if target != null:
		_chase_target(party, target)
		return true
	# 没有可交战目标时继续回到战略地点，避免在野外停留。
	if has_anchor and party.world_position.distance_to(anchor) > AI_ARRIVAL_RADIUS:
		_world_map_manager.set_party_target(party.party_id, anchor)
	return false


func _find_visible_hostile_near(
	party: PartyData, center: Vector2, radius: float
) -> PartyData:
	if _vision_manager == null:
		return null
	var best: PartyData = null
	var best_distance: float = INF
	for candidate: PartyData in _vision_manager.get_visible_hostile_parties(
		party.party_id
	):
		if candidate == null or _is_protected_player(candidate):
			continue
		var distance: float = candidate.world_position.distance_to(center)
		if distance > radius:
			continue
		if distance < best_distance:
			best_distance = distance
			best = candidate
	return best


# ---------------------------------------------------------------------------
# 领主战略：撤退
# ---------------------------------------------------------------------------


func _should_lord_retreat(_lord: LordData, party: PartyData) -> bool:
	# 只要视野内存在高出自身 8 点的敌军，立即撤退，不论是否被追击或正在防守。
	var threat := _find_strongest_visible_hostile(party)
	if threat == null:
		return false
	return _party_power(threat) >= _party_power(party) + FIELD_POWER_ADVANTAGE


## 逃跑方向始终远离最强敌军；威胁未知时才回退到最近的友方安全地点。
func _start_lord_retreat(
	lord: LordData, party: PartyData, threat: PartyData = null
) -> void:
	if lord == null or party == null:
		return
	if threat == null:
		threat = _find_strongest_visible_hostile(party)
	_clear_battle_response(party)
	party.current_target_id = ""
	party.attack_intent = false
	party.chase_started_at = 0.0
	lord.current_state = LORD_STATE_RETREATING
	lord.current_goal = LORD_GOAL_RETREAT
	lord.current_target_settlement_id = ""
	if threat != null:
		_move_away_from_threat(party, threat)
		return
	var house_id: String = _lord_house_id(lord, party)
	var safe := _find_safe_settlement(house_id, party.world_position)
	if safe == null:
		_clear_lord_mission(lord)
		return
	lord.current_target_settlement_id = safe.settlement_id
	_world_map_manager.set_party_target(party.party_id, safe.world_position)


## 返回 true 表示仍在撤退；返回 false 表示已脱离威胁，允许重新决策。
func _advance_lord_retreat(lord: LordData, party: PartyData) -> bool:
	var threat := _find_strongest_visible_hostile_near(
		party, party.world_position, _strategy_config.retreat_safe_radius
	)
	if threat == null:
		return false
	if _party_power(threat) < _party_power(party) + FIELD_POWER_ADVANTAGE:
		return false
	lord.current_state = LORD_STATE_RETREATING
	lord.current_goal = LORD_GOAL_RETREAT
	lord.current_target_settlement_id = ""
	_move_away_from_threat(party, threat)
	return true


func _find_safe_settlement(
	house_id: String, from_position: Vector2
) -> SettlementData:
	if house_id.is_empty() or _settlement_manager == null:
		return null
	var best: SettlementData = null
	var best_distance: float = INF
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement == null or settlement.is_destroyed():
			continue
		if not _is_settlement_friendly(settlement, house_id):
			continue
		if not _is_settlement_reachable(settlement):
			continue
		var distance: float = from_position.distance_to(settlement.world_position)
		if distance < best_distance:
			best_distance = distance
			best = settlement
	return best


# ---------------------------------------------------------------------------
# 领主战略：封地防御
# ---------------------------------------------------------------------------


func _advance_lord_defense(lord: LordData, party: PartyData) -> bool:
	if _party_power(party) <= 0.0:
		return false
	var house_id: String = _lord_house_id(lord, party)
	if house_id.is_empty():
		return false
	if lord.current_state == LORD_STATE_DEFENDING \
			and not lord.current_target_settlement_id.is_empty():
		var current := _settlement_manager.get_settlement(
			lord.current_target_settlement_id
		)
		if current != null and _is_defense_target_valid(
			lord, party, current, house_id
		):
			lord.current_goal = LORD_GOAL_DEFEND_SETTLEMENT
			if party.world_position.distance_to(current.world_position) \
					> AI_ARRIVAL_RADIUS:
				_world_map_manager.set_party_target(
					party.party_id, current.world_position
				)
			return true
		_clear_lord_mission(lord)
	var target := _select_defense_target(lord, party, house_id)
	if target == null:
		return false
	lord.current_state = LORD_STATE_DEFENDING
	lord.current_goal = LORD_GOAL_DEFEND_SETTLEMENT
	lord.current_target_settlement_id = target.settlement_id
	# 立即登记占用，使同一战略周期内后续领主能看到并避开该目标。
	_increment_claim(_defense_claims, target.settlement_id)
	if party.world_position.distance_to(target.world_position) \
			> AI_ARRIVAL_RADIUS:
		_world_map_manager.set_party_target(party.party_id, target.world_position)
	return true


func _is_defense_target_valid(
	lord: LordData,
	party: PartyData,
	settlement: SettlementData,
	house_id: String
) -> bool:
	if settlement == null or settlement.is_destroyed():
		return false
	if _defense_priority_tier(settlement, house_id) < 0:
		return false
	if not _is_settlement_reachable(settlement):
		return false
	var threat_power: float = _settlement_threat_power(
		party, settlement
	)
	if threat_power <= 0.0:
		return false
	return _party_power(party) \
		>= threat_power * _effective_defense_ratio(lord)


func _select_defense_target(
	lord: LordData, party: PartyData, house_id: String
) -> SettlementData:
	var best: SettlementData = null
	var best_tier: int = 4
	var best_distance: float = INF
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement == null or settlement.is_destroyed():
			continue
		var tier: int = _defense_priority_tier(settlement, house_id)
		if tier < 0:
			continue
		if not _is_settlement_reachable(settlement):
			continue
		if _other_claim_count(
			_defense_claims, settlement.settlement_id, lord, LORD_STATE_DEFENDING
		) >= _strategy_config.max_defenders_per_settlement:
			continue
		var distance: float = party.world_position.distance_to(
			settlement.world_position
		)
		if distance > _strategy_config.defense_max_distance:
			continue
		var threat_power: float = _settlement_threat_power(party, settlement)
		if threat_power <= 0.0:
			continue
		if _party_power(party) \
				< threat_power * _effective_defense_ratio(lord):
			continue
		if tier < best_tier or (tier == best_tier and distance < best_distance):
			best_tier = tier
			best_distance = distance
			best = settlement
	return best


## 0/1：自己家族的城堡城镇/村庄；2/3：同王国或其他友好家族的城堡城镇/村庄。
func _defense_priority_tier(
	settlement: SettlementData, house_id: String
) -> int:
	if settlement == null or settlement.owner_house_id.is_empty():
		return -1
	if settlement.owner_house_id == house_id:
		return 0 if _is_major_settlement(settlement) else 1
	if _faction_manager == null:
		return -1
	if _cached_house_relation(
		house_id, settlement.owner_house_id
	) != FactionManager.Relation.FRIENDLY:
		return -1
	return 2 if _is_major_settlement(settlement) else 3


func _is_major_settlement(settlement: SettlementData) -> bool:
	return settlement != null \
		and (settlement.settlement_type == SettlementData.SettlementType.TOWN \
		or settlement.settlement_type == SettlementData.SettlementType.CASTLE)


## 封地威胁：附近可用敌对部队兵力；围城标记至少视为 1 点威胁。
func _settlement_threat_power(
	party: PartyData, settlement: SettlementData
) -> float:
	if settlement == null:
		return 0.0
	var power: float = 0.0
	# 地点附近的部队列表每周期只构建一次；这里只按当前领主判断敌对关系。
	for other: PartyData in _nearby_parties_for_settlement(settlement):
		if other.party_id == party.party_id:
			continue
		if _cached_party_relation(party.party_id, other.party_id) \
				!= FactionManager.Relation.HOSTILE:
			continue
		power += _party_power(other)
	if power < _strategy_config.defense_min_threat_power:
		# 围城始终视为威胁；普通零星骚扰不打断征召/巡逻。
		return 1.0 if settlement.is_under_siege else 0.0
	return power


func _is_settlement_friendly(
	settlement: SettlementData, house_id: String
) -> bool:
	if settlement == null or house_id.is_empty() \
			or settlement.owner_house_id.is_empty():
		return false
	if settlement.owner_house_id == house_id:
		return true
	if _faction_manager == null:
		return false
	return _cached_house_relation(
		house_id, settlement.owner_house_id
	) == FactionManager.Relation.FRIENDLY


# ---------------------------------------------------------------------------
# 领主战略：友军支援
# ---------------------------------------------------------------------------


func _advance_lord_support(lord: LordData, party: PartyData) -> bool:
	if _party_power(party) <= 0.0:
		return false
	var house_id: String = _lord_house_id(lord, party)
	if house_id.is_empty() or _battle_manager == null \
			or _vision_manager == null:
		return false
	if lord.current_state == LORD_STATE_SUPPORTING:
		var held := _battle_manager.get_battle(party.battle_response_id)
		if held != null and held.offscreen \
				and _battle_manager.get_join_side(
					party.party_id, held.battle_id
				) >= 0 \
				and _battle_ally_tier(held, house_id) >= 0:
			party.battle_response_until = TimeManager.world_elapsed_seconds \
				+ BATTLE_RESPONSE_HOLD_SECONDS
			lord.current_goal = LORD_GOAL_SUPPORT_ALLY
			_world_map_manager.set_party_target(
				party.party_id, held.world_position
			)
			return true
		_clear_lord_mission(lord)
		_clear_battle_response(party)
	var target := _select_support_battle(lord, party, house_id)
	if target == null:
		return false
	lord.current_state = LORD_STATE_SUPPORTING
	lord.current_goal = LORD_GOAL_SUPPORT_ALLY
	lord.current_target_settlement_id = ""
	_increment_claim(_support_claims, target.battle_id)
	party.battle_response_id = target.battle_id
	party.battle_response_until = TimeManager.world_elapsed_seconds \
		+ BATTLE_RESPONSE_HOLD_SECONDS
	_world_map_manager.set_party_target(party.party_id, target.world_position)
	return true


func _select_support_battle(
	lord: LordData, party: PartyData, house_id: String
) -> BattleSession:
	var active_battles: Array[BattleSession] = _battle_manager.get_active_battles()
	var has_offscreen_battle: bool = false
	for battle: BattleSession in active_battles:
		if battle != null and battle.offscreen:
			has_offscreen_battle = true
			break
	if not has_offscreen_battle:
		# 没有可支援的离屏战斗时直接返回，避免为每个领主重复做一次视野扫描。
		return null
	var visible_ids: Dictionary = _visible_party_ids_including_battles(party)
	var best: BattleSession = null
	var best_tier: int = 2
	var best_distance: float = INF
	for battle: BattleSession in active_battles:
		if battle == null or not battle.offscreen:
			continue
		if _battle_manager.get_join_side(party.party_id, battle.battle_id) < 0:
			continue
		if _other_claim_count(
			_support_claims, battle.battle_id, lord, LORD_STATE_SUPPORTING
		) >= _strategy_config.max_supporters_per_battle:
			continue
		var distance: float = party.world_position.distance_to(
			battle.world_position
		)
		if distance > _effective_support_radius(lord):
			continue
		if not _battle_has_visible_participant(battle, visible_ids):
			continue
		var tier: int = _battle_ally_tier(battle, house_id)
		if tier < 0:
			continue
		if tier < best_tier or (tier == best_tier and distance < best_distance):
			best_tier = tier
			best_distance = distance
			best = battle
	return best


## 0=同家族参战；1=同王国/友好家族参战；-1=没有可支援的友军。
func _battle_ally_tier(battle: BattleSession, house_id: String) -> int:
	if battle == null or _party_manager == null or _faction_manager == null \
			or house_id.is_empty():
		return -1
	var friendly_house: bool = false
	for party_id: String in battle.get_all_party_ids():
		var other := _party_manager.get_party(party_id)
		if other == null:
			continue
		var other_house: String = _faction_manager.get_party_house_id(party_id)
		if other_house.is_empty():
			continue
		if other_house == house_id:
			return 0
		if _cached_house_relation(
			house_id, other_house
		) == FactionManager.Relation.FRIENDLY:
			friendly_house = true
	return 1 if friendly_house else -1


# ---------------------------------------------------------------------------
# 领主战略：战争进攻
# ---------------------------------------------------------------------------


func _advance_lord_attack(lord: LordData, party: PartyData) -> bool:
	var house_id: String = _lord_house_id(lord, party)
	if house_id.is_empty():
		return false
	var previous_state: String = lord.current_state
	var previous_target: String = lord.current_target_settlement_id
	var current: SettlementData = null
	if lord.current_state == LORD_STATE_ATTACKING \
			and not lord.current_target_settlement_id.is_empty():
		current = _settlement_manager.get_settlement(
			lord.current_target_settlement_id
		)
		if current == null or not _is_attack_target_still_valid(
			party, current, house_id
		):
			_clear_lord_mission(lord)
			current = null
	# 当前目标仍有效时严格执行目标保持，不因其他目标评分变化而改道。
	var chosen: SettlementData = current
	if chosen == null:
		chosen = _select_attack_target(lord, party, house_id)
	if chosen == null:
		return false
	lord.current_state = LORD_STATE_ATTACKING
	lord.current_goal = LORD_GOAL_ATTACK_SETTLEMENT
	lord.current_target_settlement_id = chosen.settlement_id
	if previous_state != LORD_STATE_ATTACKING \
			or previous_target != chosen.settlement_id:
		_increment_claim(_attack_claims, chosen.settlement_id)
	if party.world_position.distance_to(chosen.world_position) > AI_ARRIVAL_RADIUS:
		_world_map_manager.set_party_target(party.party_id, chosen.world_position)
	return true


func _is_attack_target_still_valid(
	party: PartyData,
	settlement: SettlementData,
	house_id: String
) -> bool:
	if settlement == null or settlement.is_destroyed():
		return false
	if _faction_manager == null or settlement.owner_house_id.is_empty():
		return false
	if _cached_house_relation(
		house_id, settlement.owner_house_id
	) != FactionManager.Relation.HOSTILE:
		return false
	if not _is_settlement_reachable(settlement):
		return false
	if _party_power(party) < float(
		_strategy_config.attack_min_combat_strength
	):
		return false
	if not _has_family_defense_reserve(party, house_id):
		return false
	return true


func _select_attack_target(
	lord: LordData, party: PartyData, house_id: String
) -> SettlementData:
	if _party_power(party) < float(
		_strategy_config.attack_min_combat_strength
	):
		return null
	if not _has_family_defense_reserve(party, house_id):
		return null
	# 稳健领主在低补给时先补给，不主动发起远征。
	var personality := _personality_for(lord)
	if _supply_manager != null and _supply_manager.has_low_supply(party) \
			and personality.prudence >= 0.7:
		return null
	var best: SettlementData = null
	var best_score: float = -INF
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement == null or settlement.is_destroyed():
			continue
		if settlement.owner_house_id.is_empty():
			continue
		if _faction_manager == null or _cached_house_relation(
			house_id, settlement.owner_house_id
		) != FactionManager.Relation.HOSTILE:
			continue
		if not _is_settlement_reachable(settlement):
			continue
		if party.world_position.distance_to(settlement.world_position) \
				> _strategy_config.attack_max_distance:
			continue
		if _other_claim_count(
			_attack_claims, settlement.settlement_id, lord, LORD_STATE_ATTACKING
		) >= _strategy_config.max_attackers_per_target:
			continue
		var score: float = _score_attack_target(
			lord, party, settlement, house_id
		)
		if score <= -INF / 2.0:
			continue
		if score > best_score:
			best_score = score
			best = settlement
	return best


func _score_attack_target(
	lord: LordData,
	party: PartyData,
	settlement: SettlementData,
	house_id: String
) -> float:
	if settlement == null or settlement.is_destroyed():
		return -INF
	if settlement.owner_house_id.is_empty() or _faction_manager == null:
		return -INF
	if _cached_house_relation(
		house_id, settlement.owner_house_id
	) != FactionManager.Relation.HOSTILE:
		return -INF
	var other_claims: int = _other_claim_count(
		_attack_claims, settlement.settlement_id, lord, LORD_STATE_ATTACKING
	)
	if other_claims >= _strategy_config.max_attackers_per_target:
		return -INF
	var own_power: float = _party_power(party) + _nearby_friendly_power(
		party,
		party.world_position,
		_strategy_config.attack_support_radius
	)
	var defense_power: float = _settlement_defense_power(party, settlement)
	if own_power < defense_power * _effective_attack_ratio(lord):
		return -INF
	var base_score: float = _attack_base_score(lord, settlement)
	# 与家族领地相邻的敌方目标更容易成为目标。
	if _is_near_family_settlement(settlement, house_id):
		base_score += 120.0
	var distance: float = party.world_position.distance_to(
		settlement.world_position
	)
	var score: float = base_score \
		- distance * _strategy_config.attack_distance_weight \
		- defense_power * _strategy_config.attack_enemy_power_weight \
		- float(other_claims) * _strategy_config.attack_claim_penalty
	return score


func _attack_base_score(lord: LordData, settlement: SettlementData) -> float:
	var score: float = _strategy_config.attack_score_village
	if settlement.settlement_type == SettlementData.SettlementType.TOWN:
		score = _strategy_config.attack_score_town
	elif settlement.settlement_type == SettlementData.SettlementType.CASTLE:
		score = _strategy_config.attack_score_castle
	# 野心提高城堡/城镇等高价值目标权重，但不改变基础规则。
	if _is_major_settlement(settlement):
		var personality := _personality_for(lord)
		score += (personality.ambition - 0.5) * 160.0
	return score


func _settlement_defense_power(
	party: PartyData, settlement: SettlementData
) -> float:
	var power: float = float(settlement.garrison_unit_ids.size())
	for other: PartyData in _hostile_parties_for(party):
		if other.world_position.distance_to(settlement.world_position) \
				> _strategy_config.attack_enemy_radius:
			continue
		power += _party_power(other)
	return power


func _nearby_friendly_power(
	party: PartyData, center: Vector2, radius: float
) -> float:
	if _faction_manager == null:
		return 0.0
	var power: float = 0.0
	for other: PartyData in _party_manager.get_all_parties():
		if other == null or other.party_id == party.party_id:
			continue
		if not other.is_available_for_world() or other.member_unit_ids.is_empty():
			continue
		if other.world_position.distance_to(center) > radius:
			continue
		if _cached_party_relation(
			party.party_id, other.party_id
		) == FactionManager.Relation.FRIENDLY:
			power += _party_power(other)
	return power


func _is_near_family_settlement(
	settlement: SettlementData, house_id: String
) -> bool:
	for family_settlement: SettlementData in _settlement_manager.get_all_settlements():
		if family_settlement == null \
				or family_settlement.owner_house_id != house_id:
			continue
		if family_settlement.world_position.distance_to(
			settlement.world_position
		) <= _strategy_config.family_adjacency_radius:
			return true
	return false


## 家族领地周围至少保留指定数量的、仍有兵力的友军；否则不主动远征。
func _has_family_defense_reserve(
	party: PartyData, house_id: String
) -> bool:
	if _strategy_config.min_family_defenders <= 0:
		return true
	var family_positions: Array[Vector2] = _family_settlement_positions(house_id)
	if family_positions.is_empty():
		return true
	var defenders: int = 0
	for other: PartyData in _party_manager.get_all_parties():
		if other == null or other.party_id == party.party_id:
			continue
		if not other.is_available_for_world() or other.member_unit_ids.is_empty():
			continue
		if _faction_manager == null or _cached_party_relation(
			party.party_id, other.party_id
		) != FactionManager.Relation.FRIENDLY:
			continue
		# 先做廉价的距离判断，只有真正留在家族领地附近的友军才查询领主状态。
		var near_family: bool = false
		for position: Vector2 in family_positions:
			if other.world_position.distance_to(position) \
					<= _strategy_config.family_reserve_radius:
				near_family = true
				break
		if not near_family:
			continue
		# 已经离开家族领地执行进攻/支援的友军不算留守力量。
		var other_lord: LordData = _lord_by_party(other.party_id)
		if other_lord != null and (
			other_lord.current_state == LORD_STATE_ATTACKING \
			or other_lord.current_state == LORD_STATE_SUPPORTING
		):
			continue
		defenders += 1
		if defenders >= _strategy_config.min_family_defenders:
			return true
	return false


# ---------------------------------------------------------------------------
# 领主战略：补给与和平
# ---------------------------------------------------------------------------


func _mark_lord_resupply_state(lord: LordData, party: PartyData) -> bool:
	if _supply_manager == null:
		if lord.current_state == LORD_STATE_RESUPPLYING:
			_clear_lord_mission(lord)
		return false
	if _supply_manager.has_low_supply(party):
		lord.current_state = LORD_STATE_RESUPPLYING
		lord.current_goal = LORD_GOAL_RESUPPLY
		lord.current_target_settlement_id = \
			party.supply_purchase_settlement_id
		return true
	if lord.current_state == LORD_STATE_RESUPPLYING:
		_clear_lord_mission(lord)
	return false


func _set_lord_peace_state(lord: LordData, party: PartyData) -> void:
	if not party.battle_response_id.is_empty():
		lord.current_state = LORD_STATE_RESPONDING
		lord.current_goal = LORD_GOAL_RESPOND_TO_THREAT
		lord.current_target_settlement_id = ""
		return
	lord.current_state = LORD_STATE_PATROLLING
	lord.current_goal = LORD_GOAL_PATROL
	lord.current_target_settlement_id = ""


## 加权兵力：tier 1/2/3 = 1/2/4；只统计存活、非俘虏的战斗成员。
## 负伤/死亡单位不计入，俘虏不在 member_unit_ids 中但额外防御性排除。
## 清空一次决策周期内的只读缓存。关系/兵力/领地在同一 tick 内不会变化。
func _clear_decision_caches() -> void:
	_power_cache.clear()
	_family_positions_cache.clear()
	_house_relation_cache.clear()
	_party_relation_cache.clear()
	_hostile_parties_cache.clear()
	_defense_reserve_cache.clear()
	_candidate_availability_cache.clear()
	_reachable_settlement_cache.clear()
	_settlement_nearby_parties_cache.clear()
	_lord_by_party_cache.clear()
	_lord_index_built = false


## 战略周期内缓存家族关系；同一对家族会被多个领主/目标反复查询。
func _cached_house_relation(a_house_id: String, b_house_id: String) -> int:
	if a_house_id == b_house_id:
		return FactionManager.Relation.FRIENDLY
	if _faction_manager == null:
		return FactionManager.Relation.NEUTRAL
	var key: String = a_house_id + "|" + b_house_id
	if _house_relation_cache.has(key):
		return int(_house_relation_cache[key])
	var relation: int = _faction_manager.get_house_relation(
		a_house_id, b_house_id
	)
	_house_relation_cache[key] = relation
	return relation


## 战术周期内缓存部队关系；威胁评估会对同一对部队重复查询。
func _cached_party_relation(a_party_id: String, b_party_id: String) -> int:
	if a_party_id == b_party_id:
		return FactionManager.Relation.FRIENDLY
	if _faction_manager == null:
		return FactionManager.Relation.NEUTRAL
	var key: String = a_party_id + "|" + b_party_id
	if _party_relation_cache.has(key):
		return int(_party_relation_cache[key])
	var relation: int = _faction_manager.get_party_relation(
		a_party_id, b_party_id
	)
	_party_relation_cache[key] = relation
	return relation


## 某支部队视野外的“敌对方兵力列表”，一次决策周期内只构建一次。
## 威胁/守军评估原本对每个地点都遍历全部部队，改为复用该列表：
## 过滤条件与原先逐地点循环完全一致，只是把与地点无关的条件提前。
func _hostile_parties_for(party: PartyData) -> Array[PartyData]:
	if party == null:
		return []
	if _hostile_parties_cache.has(party.party_id):
		var cached: Array[PartyData] = _hostile_parties_cache[party.party_id]
		return cached
	var result: Array[PartyData] = []
	for other: PartyData in _party_manager.get_all_parties():
		if other == null or other.party_id == party.party_id:
			continue
		if not other.is_available_for_world() or other.member_unit_ids.is_empty():
			continue
		if _is_protected_player(other):
			continue
		if _cached_party_relation(party.party_id, other.party_id) \
				!= FactionManager.Relation.HOSTILE:
			continue
		result.append(other)
	_hostile_parties_cache[party.party_id] = result
	return result


## 封地防御威胁半径内的可用部队。距离/可用性/玩家保护与具体领主无关，
## 因此每个战略周期按地点缓存一次，避免“领主 × 地点 × 全部部队”的重复遍历。
func _nearby_parties_for_settlement(
	settlement: SettlementData
) -> Array[PartyData]:
	if settlement == null:
		return []
	if _settlement_nearby_parties_cache.has(settlement.settlement_id):
		var cached: Array[PartyData] = _settlement_nearby_parties_cache[
			settlement.settlement_id
		]
		return cached
	var result: Array[PartyData] = []
	for other: PartyData in _party_manager.get_all_parties():
		if other == null:
			continue
		if other.world_position.distance_to(settlement.world_position) \
				> _strategy_config.defense_threat_radius:
			continue
		if not other.is_available_for_world() or other.member_unit_ids.is_empty():
			continue
		if _is_protected_player(other):
			continue
		result.append(other)
	_settlement_nearby_parties_cache[settlement.settlement_id] = result
	return result


func _party_power(party: PartyData) -> float:
	if party == null:
		return 0.0
	# 同一决策周期内同一部队的兵力会被反复查询（威胁评估/追击/防守），
	# 成员与单位状态在周期内不变，直接复用首次计算结果。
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


func _visible_hostile_power_near(
	party: PartyData, center: Vector2, radius: float
) -> float:
	if party == null or _vision_manager == null:
		return 0.0
	var power: float = 0.0
	for enemy: PartyData in _vision_manager.get_visible_hostile_parties(
		party.party_id
	):
		if enemy == null or _is_protected_player(enemy):
			continue
		if enemy.world_position.distance_to(center) > radius:
			continue
		power += _party_power(enemy)
	return power


func _wrapped_index(index: int, size: int) -> int:
	return ((index % size) + size) % size


## 战斗刚结束时，存活部队在短时间内不得重新追击/参战。
func _is_in_post_battle_cooldown(party: PartyData) -> bool:
	if party == null:
		return false
	return party.engagement_cooldown_until > TimeManager.world_elapsed_seconds
