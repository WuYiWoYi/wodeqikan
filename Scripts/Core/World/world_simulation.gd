class_name WorldSimulation
extends RefCounted
## 世界模拟调度器：只消费 TimeManager 的固定步长 tick，按固定顺序推进数据。
##
## 本类不依赖场景节点，因此大地图场景未加载时世界仍然可以运行。

var _unit_manager: UnitManager = null
var _party_manager: PartyManager = null
var _world_map_manager: WorldMapManager = null
var _ai_manager: AIManager = null
var _battle_manager: BattleManager = null
var _encounter_manager: EncounterManager = null
var _fief_recruitment_manager: FiefRecruitmentManager = null
var _adventurer_recruitment_manager: AdventurerRecruitmentManager = null
## 阶段 12：每日补给消耗必须由统一的 SupplyManager 在 WorldTime 日边界结算。
var _supply_manager: SupplyManager = null
## 村庄库存的每日 00:00 补货；只依赖 WorldTime，暂停不推进。
var _market_manager: MarketManager = null
## 阶段 13：伤兵治疗由 WorldTime 整小时边界结算，暂停时不会推进。
var _wounded_healing_manager: WoundedHealingManager = null
## 阶段 13：领主赎回等待只按 WorldTime 推进，暂停时不会提前生成请求。
var _lord_ransom_manager: LordRansomManager = null
## 雇佣兵总量增长、酒馆分配与流动只按 WorldTime 推进。
var _mercenary_manager: MercenaryManager = null
## 俘虏恢复与玩家逃脱同样只按 WorldTime 推进；不占用伤兵治疗名额。
var _captivity_manager: CaptivityManager = null
## 家族税收、和平/战争指数、议和与贡金的统一每日入口。
var _diplomacy_manager: DiplomacyManager = null
## 野外部队日薪的每日入口；与封地税收/驻军工资分开结算。
var _family_economy_manager: FamilyEconomyManager = null
## 城堡驻军工资的每日入口；只在游戏日边界结算一次。
var _garrison_manager: GarrisonManager = null
## 城镇/城堡存粮、户数与繁荣度的每日结算。
var _settlement_economy_manager = null
## 每村一支村民队伍的日循环状态机。
var _village_caravan_manager = null
## 城镇要人商队的贸易/逃离状态机；与其他世界部队共用移动接口。
var _town_caravan_manager = null
## 领主战死残部转逃兵的延迟刷新；只按世界时间推进。
var _deserter_manager = null


func bind(
	unit_manager: UnitManager,
	party_manager: PartyManager,
	world_map_manager: WorldMapManager,
	ai_manager: AIManager,
	battle_manager: BattleManager = null,
	encounter_manager: EncounterManager = null,
	fief_recruitment_manager: FiefRecruitmentManager = null,
	adventurer_recruitment_manager: AdventurerRecruitmentManager = null,
	supply_manager: SupplyManager = null,
	wounded_healing_manager: WoundedHealingManager = null,
	lord_ransom_manager: LordRansomManager = null,
	mercenary_manager: MercenaryManager = null,
	captivity_manager: CaptivityManager = null,
	market_manager: MarketManager = null,
	diplomacy_manager: DiplomacyManager = null,
	garrison_manager: GarrisonManager = null,
	settlement_economy_manager = null,
	village_caravan_manager = null,
	deserter_manager = null,
	town_caravan_manager = null,
	family_economy_manager: FamilyEconomyManager = null
) -> void:
	_unit_manager = unit_manager
	_party_manager = party_manager
	_world_map_manager = world_map_manager
	_ai_manager = ai_manager
	_battle_manager = battle_manager
	_encounter_manager = encounter_manager
	_fief_recruitment_manager = fief_recruitment_manager
	_adventurer_recruitment_manager = adventurer_recruitment_manager
	_supply_manager = supply_manager
	_wounded_healing_manager = wounded_healing_manager
	_lord_ransom_manager = lord_ransom_manager
	_mercenary_manager = mercenary_manager
	_captivity_manager = captivity_manager
	_market_manager = market_manager
	_diplomacy_manager = diplomacy_manager
	_garrison_manager = garrison_manager
	_settlement_economy_manager = settlement_economy_manager
	_village_caravan_manager = village_caravan_manager
	_deserter_manager = deserter_manager
	_town_caravan_manager = town_caravan_manager
	_family_economy_manager = family_economy_manager


func on_world_tick(fixed_delta: float) -> void:
	if _party_manager == null or _world_map_manager == null or _ai_manager == null:
		return

	# 离屏战斗计时：世界保持运行，允许第三方接近并中途加入。
	if _battle_manager != null:
		_battle_manager.tick(fixed_delta)

	# 固定顺序：移动 -> 视野/遭遇 -> AI 决策 -> 地点模拟（阶段 5 接入）。
	_world_map_manager.update_party_movement(fixed_delta)
	_world_map_manager.update_visibility()

	# 封地经济与候选人刷新只依赖 WorldTime；遭遇弹窗期间暂停时不会推进。
	if _fief_recruitment_manager != null:
		_fief_recruitment_manager.tick(fixed_delta)
	if _adventurer_recruitment_manager != null:
		_adventurer_recruitment_manager.tick(fixed_delta)

	# 赎回等待到点后生成家族请求；事件本身由 EventCenter 只读聚合。
	if _lord_ransom_manager != null:
		_lord_ransom_manager.tick()

	# 补给只在 WorldTime 跨日时结算；暂停不调用 tick，2 倍速也只会按日推进。
	# 放在 AI 之前，保证 NPC 决策看到的是当天结算后的补给状态。
	if _supply_manager != null:
		_supply_manager.update_daily()

	# 村庄库存：跨日每日补货（无缓慢恢复）。放在 AI 之前，
	# 保证 NPC 采购决策看到的是本 tick 已补货的库存。
	if _market_manager != null:
		_market_manager.tick_village_stock(fixed_delta)

	# 村民队伍：装货/出发/到达交付/返程只按世界时间推进；移动由 WorldMapManager 执行。
	if _village_caravan_manager != null:
		_village_caravan_manager.update(fixed_delta)

	# 城镇要人商队：低频选择贸易目标、到达后真实买卖；移动由同一世界地图执行。
	if _town_caravan_manager != null:
		_town_caravan_manager.update(fixed_delta)

	# 战死领主残部：到达预计时间后生成独立逃兵队伍。
	if _deserter_manager != null:
		_deserter_manager.tick()

	# 存粮/户数/繁荣度日结算先于家族税收，保证税基使用当天最新繁荣度。
	if _settlement_economy_manager != null:
		_settlement_economy_manager.update_daily()

	# 野外部队日薪先于家族税收：玩家从个人金币、NPC 贵族从各自部队资金扣除，
	# 不使用封地税收抵扣。驻军工资仍留在封地税收结算中。
	if _family_economy_manager != null:
		_family_economy_manager.update_daily_party_wages()

	# 每日世界模拟：家族税收（含驻军工资）→ 和平指数 → 自动宣战 → 议和 → 贡金。
	# 驻军工资已并入 FamilyEconomyManager 的封地税收结算，不再单独扣款。
	# 只按游戏日推进；暂停不调用 tick，2 倍速也只结算一次/日。
	if _diplomacy_manager != null:
		_diplomacy_manager.update_daily()

	# 伤兵治疗同样只依赖 WorldTime；放在战斗/遭遇处理前，
	# 避免同一 tick 内刚产生的伤兵立刻获得整小时治疗。
	if _wounded_healing_manager != null:
		_wounded_healing_manager.tick()

	# 俘虏恢复与玩家逃脱在伤兵治疗之后结算：两者使用独立的计时与点数，
	# 俘虏不会占用伤兵治疗名额。
	if _captivity_manager != null:
		_captivity_manager.on_world_tick(fixed_delta)

	# 雇佣兵池增长/流动/NPC 招募只依赖 WorldTime，和补给一样在 AI 前推进。
	if _mercenary_manager != null:
		_mercenary_manager.tick(fixed_delta)

	if _encounter_manager != null:
		_encounter_manager.update_encounters()
		_encounter_manager.update_player_battle_interaction()
		# 玩家遭遇/中途参战交互已触发时，本 tick 不再执行 AI。
		if _encounter_manager.has_pending_player_encounter() \
				or _encounter_manager.has_pending_battle_interaction():
			return
	_ai_manager.tick(fixed_delta)
