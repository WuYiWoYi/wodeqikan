class_name DiplomacyManager
extends RefCounted
## 王国外交模拟的唯一业务入口。
##
## 权威边界：
## - 战争/和平/结盟状态仍由 KingdomManager 对称关系保存；
## - 本类保存每对王国的双向和平指数、双向战争指数、议和请求与贡金协议；
## - 每对王国只有一条 KingdomDiplomacyData，键为字典序稳定键。
##
## 所有随机只发生在游戏日结算：和平指数下降、议和掷骰每日各一次。
## 本类不依赖场景节点，由 WorldContext 装配、WorldSimulation 驱动。

var _kingdom_manager: KingdomManager = null
var _house_manager: HouseManager = null
var _noble_manager: NobleManager = null
var _party_manager: PartyManager = null
var _settlement_manager: SettlementManager = null
var _unit_manager: UnitManager = null
var _world_log_manager: WorldLogManager = null
var _family_economy: FamilyEconomyManager = null
var _world_map_definition: WorldMapDefinition = null
var _config: DiplomacyConfig = null

## { KingdomDiplomacyData.make_key(a,b): KingdomDiplomacyData }
var _relations: Dictionary = {}
## 上一次完成外交日结算的游戏日；-1 表示尚未初始化。
var _last_settled_day: int = -1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _connected: bool = false
## 只读统计：最近一次日结算的贡金结果，供 UI/测试观察。
var last_tribute_paid: int = 0
var last_tribute_shortfall: int = 0


func setup(
	kingdom_manager: KingdomManager,
	house_manager: HouseManager,
	noble_manager: NobleManager,
	party_manager: PartyManager,
	settlement_manager: SettlementManager,
	unit_manager: UnitManager,
	world_log_manager: WorldLogManager,
	family_economy: FamilyEconomyManager
) -> void:
	_kingdom_manager = kingdom_manager
	_house_manager = house_manager
	_noble_manager = noble_manager
	_party_manager = party_manager
	_settlement_manager = settlement_manager
	_unit_manager = unit_manager
	_world_log_manager = world_log_manager
	_family_economy = family_economy
	_rng.randomize()
	_connect_events()


func set_config(config: DiplomacyConfig) -> void:
	_config = config
	if _config != null:
		_config.sanitize()
	if _family_economy != null:
		_family_economy.set_config(_config)


func get_config() -> DiplomacyConfig:
	return _config


func set_world_map_definition(definition: WorldMapDefinition) -> void:
	_world_map_definition = definition


func set_player_party_id(party_id: String) -> void:
	# 玩家个人金币不进入贡金/税收分摊；这里只把排除规则传给经济结算。
	if _family_economy != null:
		_family_economy.set_player_party_id(party_id)


func set_daily_rng_seed(seed_value: int) -> void:
	_rng.seed = seed_value


func dispose() -> void:
	if not _connected:
		return
	if EventBus.battle_result_finalized.is_connected(_on_battle_result_finalized):
		EventBus.battle_result_finalized.disconnect(
			_on_battle_result_finalized
		)
	_connected = false


## 新游戏初始化：从当天开始计时，首次日结算发生在下一个游戏日。
func initialize_new_world(day: int = 0) -> void:
	_last_settled_day = day
	if _family_economy != null:
		_family_economy.initialize_last_day(day)
	ensure_relations_for_kingdoms()


## 世界 tick 入口。只在 TimeManager 游戏日变化时结算，倍率变化不会增加次数。
func update_daily() -> void:
	if _config == null:
		return
	ensure_relations_for_kingdoms()
	var day: int = get_current_day()
	if _last_settled_day < 0:
		_last_settled_day = day
		if _family_economy != null and _family_economy.last_settled_day < 0:
			_family_economy.initialize_last_day(day)
		return
	while _last_settled_day < day:
		var next_day: int = _last_settled_day + 1
		settle_day(next_day)


## 单日结算；同一天重复调用安全。顺序：
## 家族税收 → 和平指数 → 自动宣战 → 主动议和/接受或拒绝 → 贡金。
## 战争指数的损失由战斗/俘虏/领地事件在发生当下结算，不进入每日循环。
func settle_day(day: int) -> void:
	if _config == null or day <= _last_settled_day:
		return
	ensure_relations_for_kingdoms()
	_sync_all_relations()
	last_tribute_paid = 0
	last_tribute_shortfall = 0
	if _family_economy != null:
		_family_economy.settle_day(day)
	_settle_peace_indexes(day)
	_settle_auto_war(day)
	_settle_peace_offers(day)
	_settle_tributes(day)
	_last_settled_day = day


func get_last_settled_day() -> int:
	return _last_settled_day


func get_current_day() -> int:
	return int(TimeManager.get_date_parts()["total_days"])


# ---------------------------------------------------------------------------
# 关系记录与查询
# ---------------------------------------------------------------------------


func ensure_relations_for_kingdoms() -> void:
	var kingdoms: Array[KingdomData] = _kingdom_manager.get_active_kingdoms()
	kingdoms.sort_custom(func(a: KingdomData, b: KingdomData) -> bool:
		return a.kingdom_id < b.kingdom_id
	)
	for index: int in range(kingdoms.size()):
		for other_index: int in range(index + 1, kingdoms.size()):
			get_relation(
				kingdoms[index].kingdom_id, kingdoms[other_index].kingdom_id
			)


func get_relation(
	kingdom_a_id: String, kingdom_b_id: String
) -> KingdomDiplomacyData:
	if kingdom_a_id.is_empty() or kingdom_b_id.is_empty() \
			or kingdom_a_id == kingdom_b_id:
		return null
	var key := KingdomDiplomacyData.make_key(kingdom_a_id, kingdom_b_id)
	var record := _relations.get(key) as KingdomDiplomacyData
	if record == null:
		record = KingdomDiplomacyData.new()
		record.setup_pair(
			kingdom_a_id,
			kingdom_b_id,
			_config,
			_kingdom_manager.are_at_war(kingdom_a_id, kingdom_b_id)
		)
		_relations[key] = record
	_sync_relation_state(record)
	return record


func get_peace_index(kingdom_id: String, other_kingdom_id: String) -> int:
	var record := get_relation(kingdom_id, other_kingdom_id)
	if record == null:
		return _config.peace_index_initial if _config != null else 100
	return record.get_peace_index(kingdom_id)


func get_war_index(kingdom_id: String, other_kingdom_id: String) -> float:
	var record := get_relation(kingdom_id, other_kingdom_id)
	if record == null:
		return 0.0
	return record.get_war_index(kingdom_id)


## 外交界面统一状态文本；贡金协议期间使用“和平协议（贡金中）”。
func get_diplomacy_status_text(
	kingdom_a_id: String, kingdom_b_id: String
) -> String:
	var record := get_relation(kingdom_a_id, kingdom_b_id)
	var status := _kingdom_manager.get_diplomatic_status(
		kingdom_a_id, kingdom_b_id
	)
	if status == KingdomManager.DiplomaticStatus.WAR:
		return "战争"
	if record != null and record.has_tribute():
		return "和平协议（贡金中）"
	return _kingdom_manager.diplomatic_status_text(status)


func get_tribute_info(
	kingdom_a_id: String, kingdom_b_id: String
) -> Dictionary:
	var record := get_relation(kingdom_a_id, kingdom_b_id)
	if record == null or not record.has_tribute():
		return {}
	var payer := _kingdom_manager.get_kingdom(
		record.tribute_payer_kingdom_id
	)
	var receiver := _kingdom_manager.get_kingdom(
		record.tribute_receiver_kingdom_id
	)
	return {
		"payer_kingdom_id": record.tribute_payer_kingdom_id,
		"payer_name": payer.kingdom_name if payer != null else "未知王国",
		"receiver_kingdom_id": record.tribute_receiver_kingdom_id,
		"receiver_name": receiver.kingdom_name if receiver != null else "未知王国",
		"daily_amount": record.tribute_daily_amount,
		"remaining_days": record.tribute_remaining_days,
		"last_paid_day": record.tribute_last_paid_day,
	}


## 总兵力与总封地；UI 只调用这里，不自行统计。
func get_kingdom_strength(kingdom_id: String) -> Dictionary:
	var kingdom := _kingdom_manager.get_kingdom(kingdom_id)
	if kingdom == null:
		return {
			"troops": 0,
			"settlements": 0,
			"villages": 0,
			"towns": 0,
			"castles": 0,
		}

	var troops: int = 0
	var counted_parties: Dictionary = {}
	for house: HouseData in _kingdom_manager.get_all_houses_of_kingdom(
		kingdom_id
	):
		for noble: NobleData in _house_manager.get_house_nobles(
			house.house_id, false
		):
			if noble.party_id.is_empty():
				continue
			troops += _get_new_party_troops(
				noble.party_id, counted_parties
			)
	# 其他属于该王国的有效部队：按统一起源解析，避免与家族部队重复。
	# 玩家部队若政治归属该王国同样计入；无家族归属时解析为空，自然不会计入。
	for party: PartyData in _party_manager.get_all_parties():
		if party == null:
			continue
		if _get_party_kingdom_id(party.party_id) != kingdom_id:
			continue
		troops += _get_new_party_troops(
			party.party_id, counted_parties
		)

	var counted_units: Dictionary = {}
	for settlement: SettlementData in _kingdom_manager.get_kingdom_settlements(
		kingdom_id
	):
		for unit_id: String in settlement.garrison_unit_ids:
			if counted_units.has(unit_id):
				continue
			var unit := _unit_manager.get_unit(unit_id)
			if unit == null or unit.is_dead() or unit.is_prisoner():
				continue
			counted_units[unit_id] = true
			troops += 1

	var villages: int = 0
	var towns: int = 0
	var castles: int = 0
	for settlement: SettlementData in _kingdom_manager.get_kingdom_settlements(
		kingdom_id
	):
		match settlement.settlement_type:
			SettlementData.SettlementType.VILLAGE:
				villages += 1
			SettlementData.SettlementType.TOWN:
				towns += 1
			SettlementData.SettlementType.CASTLE:
				castles += 1
	return {
		"troops": troops,
		"settlements": villages + towns + castles,
		"villages": villages,
		"towns": towns,
		"castles": castles,
	}


## 同一支部队只统计一次；返回本次新增的有效兵力。
func _get_new_party_troops(
	party_id: String, counted: Dictionary
) -> int:
	if party_id.is_empty() or counted.has(party_id):
		return 0
	var party := _party_manager.get_party(party_id)
	if party == null:
		return 0
	counted[party_id] = true
	return party.member_unit_ids.size()


# ---------------------------------------------------------------------------
# 战争指数：战斗、领主被俘、失去领地
# ---------------------------------------------------------------------------


func _on_battle_result_finalized(
	_battle_id: String, result_data: Variant
) -> void:
	var result := result_data as BattleResultData
	if result == null:
		return
	_apply_troop_losses(result)
	_apply_captured_lords(result)


## 兵力损失只按真实永久阵亡人数扣减；同一方向在同一场战斗只结算一次。
func _apply_troop_losses(result: BattleResultData) -> void:
	var party_kingdom: Dictionary = {}
	var battle_kingdoms: Dictionary = {}
	for side_value: Variant in result.side_party_ids:
		var side_index: int = int(side_value)
		for party_id: String in result.get_side_party_ids(side_index):
			var kingdom_id: String = _get_party_kingdom_id(party_id)
			if kingdom_id.is_empty():
				continue
			party_kingdom[party_id] = kingdom_id
			battle_kingdoms[kingdom_id] = true

	var losses: Dictionary = {}
	for party_id_value: Variant in party_kingdom:
		var party_id: String = str(party_id_value)
		var loss: int = result.get_party_casualties(party_id)
		if loss <= 0:
			continue
		var kingdom_id: String = str(party_kingdom[party_id])
		losses[kingdom_id] = int(losses.get(kingdom_id, 0)) + loss

	var factor: float = _config.war_index_troop_loss_factor
	for kingdom_id_value: Variant in losses:
		var kingdom_id: String = str(kingdom_id_value)
		var loss_count: int = int(losses[kingdom_id])
		var deduction: float = float(loss_count) * factor
		if deduction <= 0.0:
			continue
		var applied: Dictionary = {}
		for enemy_id_value: Variant in battle_kingdoms:
			var enemy_id: String = str(enemy_id_value)
			if enemy_id == kingdom_id or applied.has(enemy_id):
				continue
			if not _kingdom_manager.are_at_war(kingdom_id, enemy_id):
				continue
			applied[enemy_id] = true
			_deduct_war_index(kingdom_id, enemy_id, deduction)


## 同一名 NPC 领主在一次战斗/俘虏事件中只结算一次。
func _apply_captured_lords(result: BattleResultData) -> void:
	if _unit_manager == null or _noble_manager == null:
		return
	var seen_nobles: Dictionary = {}
	for captor_value: Variant in result.prisoner_allocations:
		var captor_party_id: String = str(captor_value)
		var captor_kingdom_id: String = _get_party_kingdom_id(captor_party_id)
		for unit_id: String in result.get_prisoners_for_party(captor_party_id):
			var unit := _unit_manager.get_unit(unit_id)
			if unit == null or not unit.is_noble_lord() \
					or unit.noble_id.is_empty():
				continue
			if seen_nobles.has(unit.noble_id):
				continue
			var noble := _noble_manager.get_noble(unit.noble_id)
			if noble == null or not noble.alive or noble.is_player_lord:
				continue
			var noble_kingdom_id: String = _get_noble_kingdom_id(noble)
			if noble_kingdom_id.is_empty():
				continue
			var target_kingdom_id: String = captor_kingdom_id
			if target_kingdom_id.is_empty() \
					or not _kingdom_manager.are_at_war(
						noble_kingdom_id, target_kingdom_id
					):
				target_kingdom_id = _find_enemy_kingdom_in_result(
					noble_kingdom_id, result
				)
			if target_kingdom_id.is_empty():
				continue
			seen_nobles[unit.noble_id] = true
			_deduct_war_index(
				noble_kingdom_id,
				target_kingdom_id,
				_config.war_index_lord_captured_penalty
			)
			var noble_kingdom := _kingdom_manager.get_kingdom(noble_kingdom_id)
			var target_kingdom := _kingdom_manager.get_kingdom(
				target_kingdom_id
			)
			_log(
				WorldLogEntry.EventType.DIPLOMACY_LORD_CAPTURED,
				"%s 的领主 %s 被 %s 俘虏，战争意愿下降。" % [
					noble_kingdom.kingdom_name
					if noble_kingdom != null else "王国",
					noble.display_name,
					target_kingdom.kingdom_name
					if target_kingdom != null else "敌方",
				],
				{
					"noble_id": noble.lord_id,
					"from_kingdom_id": noble_kingdom_id,
					"to_kingdom_id": target_kingdom_id,
				}
			)


func _find_enemy_kingdom_in_result(
	kingdom_id: String, result: BattleResultData
) -> String:
	for side_value: Variant in result.side_party_ids:
		for party_id: String in result.get_side_party_ids(int(side_value)):
			var other_id: String = _get_party_kingdom_id(party_id)
			if other_id.is_empty() or other_id == kingdom_id:
				continue
			if _kingdom_manager.are_at_war(kingdom_id, other_id):
				return other_id
	return ""


## 领地所有权变更后的唯一战争指数通知入口。
## 当前世界尚无攻城/转让流程；后续占领接口必须在写入 owner_house_id 后调用本方法。
func on_settlement_ownership_changed(
	settlement_id: String, old_house_id: String, new_house_id: String
) -> void:
	if old_house_id.is_empty() or new_house_id.is_empty() \
			or old_house_id == new_house_id:
		return
	var old_kingdom := _kingdom_manager.get_kingdom_for_house(old_house_id)
	var new_kingdom := _kingdom_manager.get_kingdom_for_house(new_house_id)
	if old_kingdom == null or new_kingdom == null:
		return
	if old_kingdom.kingdom_id == new_kingdom.kingdom_id:
		return
	if not _kingdom_manager.are_at_war(
		old_kingdom.kingdom_id, new_kingdom.kingdom_id
	):
		return
	_deduct_war_index(
		old_kingdom.kingdom_id,
		new_kingdom.kingdom_id,
		_config.war_index_settlement_lost_penalty
	)
	# 世界日志只展示玩家所属王国的封地得失；其他王国的易主不进入日志。
	var player_kingdom_id: String = _player_kingdom_id()
	if player_kingdom_id.is_empty():
		return
	var settlement := _settlement_manager.get_settlement(settlement_id)
	var settlement_name: String = settlement.display_name \
		if settlement != null else "一处领地"
	if old_kingdom.kingdom_id == player_kingdom_id:
		_log(
			WorldLogEntry.EventType.DIPLOMACY_SETTLEMENT_LOST,
			"你的王国失去了%s。" % settlement_name,
			{
				"settlement_id": settlement_id,
				"from_kingdom_id": old_kingdom.kingdom_id,
				"to_kingdom_id": new_kingdom.kingdom_id,
			},
			int(WorldLogEntry.Category.KINGDOM),
			int(WorldLogEntry.Tone.NEGATIVE)
		)
	elif new_kingdom.kingdom_id == player_kingdom_id:
		_log(
			WorldLogEntry.EventType.KINGDOM_SETTLEMENT_CAPTURED,
			"你的王国攻占了%s。" % settlement_name,
			{
				"settlement_id": settlement_id,
				"from_kingdom_id": old_kingdom.kingdom_id,
				"to_kingdom_id": new_kingdom.kingdom_id,
			},
			int(WorldLogEntry.Category.KINGDOM),
			int(WorldLogEntry.Tone.POSITIVE)
		)


func _deduct_war_index(
	from_kingdom_id: String, to_kingdom_id: String, amount: float
) -> void:
	if amount <= 0.0:
		return
	var record := get_relation(from_kingdom_id, to_kingdom_id)
	if record == null:
		return
	record.add_war_index(from_kingdom_id, -amount)
	EventBus.kingdom_diplomacy_changed.emit(
		from_kingdom_id, to_kingdom_id
	)


# ---------------------------------------------------------------------------
# 每日外交结算
# ---------------------------------------------------------------------------


func _settle_peace_indexes(_day: int) -> void:
	for key_value: Variant in _relations.keys():
		var record := _relations[key_value] as KingdomDiplomacyData
		if record == null:
			continue
		var a := _kingdom_manager.get_kingdom(record.kingdom_a_id)
		var b := _kingdom_manager.get_kingdom(record.kingdom_b_id)
		if a == null or b == null or not a.is_active or not b.is_active:
			continue
		if _kingdom_manager.get_diplomatic_status(
			record.kingdom_a_id, record.kingdom_b_id
		) != KingdomManager.DiplomaticStatus.PEACE:
			continue
		if not are_kingdoms_adjacent(record.kingdom_a_id, record.kingdom_b_id):
			continue
		var a_decrease: int = _config.draw_peace_decrease(_rng)
		var b_decrease: int = _config.draw_peace_decrease(_rng)
		record.set_peace_index(
			record.kingdom_a_id,
			record.a_peace_index - a_decrease,
			_config
		)
		record.set_peace_index(
			record.kingdom_b_id,
			record.b_peace_index - b_decrease,
			_config
		)


func _settle_auto_war(_day: int) -> void:
	for key_value: Variant in _relations.keys():
		var record := _relations[key_value] as KingdomDiplomacyData
		if record == null:
			continue
		if _kingdom_manager.get_diplomatic_status(
			record.kingdom_a_id, record.kingdom_b_id
		) != KingdomManager.DiplomaticStatus.PEACE:
			continue
		var a_below: bool = (
			record.a_peace_index < _config.peace_war_threshold
		)
		var b_below: bool = (
			record.b_peace_index < _config.peace_war_threshold
		)
		if not a_below and not b_below:
			continue
		var declaring_id: String = record.kingdom_a_id
		if a_below and b_below:
			if record.b_peace_index < record.a_peace_index \
					or (
						record.b_peace_index == record.a_peace_index
						and record.kingdom_b_id < record.kingdom_a_id
					):
				declaring_id = record.kingdom_b_id
		elif b_below:
			declaring_id = record.kingdom_b_id
		_start_war(record, declaring_id)


func _start_war(
	record: KingdomDiplomacyData, declaring_kingdom_id: String
) -> void:
	var target_id: String = record.other_kingdom_id(declaring_kingdom_id)
	if target_id.is_empty():
		return
	if not _kingdom_manager.declare_war(declaring_kingdom_id, target_id):
		return
	record.relation_state = KingdomDiplomacyData.RelationState.WAR
	record.reset_indexes_for_war(_config)
	record.clear_offer()
	var had_tribute: bool = record.has_tribute()
	record.clear_tribute()
	var declaring := _kingdom_manager.get_kingdom(declaring_kingdom_id)
	var target := _kingdom_manager.get_kingdom(target_id)
	_log(
		WorldLogEntry.EventType.DIPLOMACY_WAR_DECLARED,
		"%s 向 %s 宣战。" % [
			declaring.kingdom_name if declaring != null else "王国",
			target.kingdom_name if target != null else "王国",
		],
		{
			"declaring_kingdom_id": declaring_kingdom_id,
			"target_kingdom_id": target_id,
		}
	)
	if had_tribute:
		_log(
			WorldLogEntry.EventType.DIPLOMACY_TRIBUTE_CANCELLED,
			"%s 与 %s 的旧贡金协议因战争终止。" % [
				declaring.kingdom_name if declaring != null else "王国",
				target.kingdom_name if target != null else "王国",
			],
			{
				"kingdom_a_id": declaring_kingdom_id,
				"kingdom_b_id": target_id,
			}
		)
	EventBus.kingdom_diplomacy_changed.emit(declaring_kingdom_id, target_id)


func _settle_peace_offers(day: int) -> void:
	for key_value: Variant in _relations.keys():
		var record := _relations[key_value] as KingdomDiplomacyData
		if record == null:
			continue
		if _kingdom_manager.get_diplomatic_status(
			record.kingdom_a_id, record.kingdom_b_id
		) != KingdomManager.DiplomaticStatus.WAR:
			continue
		# 同一天不能重复处理同一个议和请求。
		if record.offer_day == day:
			continue
		var a_can_offer: bool = (
			record.a_war_index < _config.war_index_offer_threshold
		)
		var b_can_offer: bool = (
			record.b_war_index < _config.war_index_offer_threshold
		)
		if not a_can_offer and not b_can_offer:
			continue
		var proposer_id: String = record.kingdom_a_id
		if a_can_offer and b_can_offer:
			if record.b_war_index < record.a_war_index \
					or (
						is_equal_approx(record.b_war_index, record.a_war_index)
						and record.kingdom_b_id < record.kingdom_a_id
					):
				proposer_id = record.kingdom_b_id
		elif b_can_offer:
			proposer_id = record.kingdom_b_id
		if _rng.randf() > _config.peace_offer_daily_probability:
			continue
		var target_id: String = record.other_kingdom_id(proposer_id)
		record.offer_proposer_kingdom_id = proposer_id
		record.offer_target_kingdom_id = target_id
		record.offer_status = KingdomDiplomacyData.OfferStatus.PENDING
		record.offer_day = day
		var proposer := _kingdom_manager.get_kingdom(proposer_id)
		var target := _kingdom_manager.get_kingdom(target_id)
		_log(
			WorldLogEntry.EventType.DIPLOMACY_PEACE_OFFERED,
			"%s 向 %s 提出议和。" % [
				proposer.kingdom_name if proposer != null else "王国",
				target.kingdom_name if target != null else "王国",
			],
			{
				"proposer_kingdom_id": proposer_id,
				"target_kingdom_id": target_id,
			}
		)
		if record.get_war_index(target_id) \
				< _config.peace_accept_war_index_threshold:
			_accept_peace(record, proposer_id, target_id, day)
		else:
			_reject_peace(record, proposer_id, target_id, day)


func _accept_peace(
	record: KingdomDiplomacyData,
	proposer_id: String,
	target_id: String,
	day: int
) -> void:
	var proposer_index: float = record.get_war_index(proposer_id)
	var target_index: float = record.get_war_index(target_id)
	_kingdom_manager.end_war(record.kingdom_a_id, record.kingdom_b_id)
	record.relation_state = KingdomDiplomacyData.RelationState.PEACE
	record.reset_indexes_for_peace(_config)
	record.offer_status = KingdomDiplomacyData.OfferStatus.ACCEPTED
	var tribute_amount: int = maxi(
		0,
		int(floor(
			(target_index - proposer_index)
			* float(_config.tribute_gold_per_war_index)
		))
	)
	record.tribute_payer_kingdom_id = proposer_id
	record.tribute_receiver_kingdom_id = target_id
	record.tribute_daily_amount = tribute_amount
	record.tribute_remaining_days = _config.treaty_duration_days
	# 议和成功当天不立即收取整日贡金；从下一个游戏日开始。
	record.tribute_last_paid_day = day

	var proposer := _kingdom_manager.get_kingdom(proposer_id)
	var target := _kingdom_manager.get_kingdom(target_id)
	var proposer_name: String = (
		proposer.kingdom_name if proposer != null else "王国"
	)
	var target_name: String = target.kingdom_name if target != null else "王国"
	_log(
		WorldLogEntry.EventType.DIPLOMACY_PEACE_TREATY,
		"%s 与 %s 签订为期 %d 日的和平协议。" % [
			proposer_name, target_name, _config.treaty_duration_days
		],
		{
			"proposer_kingdom_id": proposer_id,
			"target_kingdom_id": target_id,
			"daily_tribute": tribute_amount,
			"remaining_days": _config.treaty_duration_days,
		}
	)
	if tribute_amount > 0:
		_log(
			WorldLogEntry.EventType.DIPLOMACY_TRIBUTE_STARTED,
			"%s 开始向 %s 缴纳每日 %d 金币贡金。" % [
				proposer_name, target_name, tribute_amount
			],
			{
				"payer_kingdom_id": proposer_id,
				"receiver_kingdom_id": target_id,
				"daily_tribute": tribute_amount,
			}
		)
	EventBus.kingdom_diplomacy_changed.emit(
		record.kingdom_a_id, record.kingdom_b_id
	)


func _reject_peace(
	record: KingdomDiplomacyData,
	proposer_id: String,
	target_id: String,
	day: int
) -> void:
	record.offer_status = KingdomDiplomacyData.OfferStatus.REJECTED
	record.offer_day = day
	var proposer := _kingdom_manager.get_kingdom(proposer_id)
	var target := _kingdom_manager.get_kingdom(target_id)
	_log(
		WorldLogEntry.EventType.DIPLOMACY_PEACE_REJECTED,
		"%s 拒绝了 %s 的议和请求。" % [
			target.kingdom_name if target != null else "王国",
			proposer.kingdom_name if proposer != null else "王国",
		],
		{
			"proposer_kingdom_id": proposer_id,
			"target_kingdom_id": target_id,
		}
	)
	EventBus.kingdom_diplomacy_changed.emit(
		record.kingdom_a_id, record.kingdom_b_id
	)


func _settle_tributes(day: int) -> void:
	for key_value: Variant in _relations.keys():
		var record := _relations[key_value] as KingdomDiplomacyData
		if record == null or not record.has_tribute():
			continue
		# 协议生效当天（议和成功日）不重复收取；从下一天开始。
		if day <= record.tribute_last_paid_day:
			continue
		var payer := _kingdom_manager.get_kingdom(
			record.tribute_payer_kingdom_id
		)
		var receiver := _kingdom_manager.get_kingdom(
			record.tribute_receiver_kingdom_id
		)
		if payer == null or receiver == null \
				or not payer.is_active or not receiver.is_active:
			var payer_name: String = (
				payer.kingdom_name if payer != null else "支付方"
			)
			var receiver_name: String = (
				receiver.kingdom_name if receiver != null else "接收方"
			)
			record.clear_tribute()
			_log(
				WorldLogEntry.EventType.DIPLOMACY_TRIBUTE_CANCELLED,
				"%s 与 %s 的贡金协议因王国失效而终止。"
				% [payer_name, receiver_name],
				{}
			)
			continue

		var amount: int = record.tribute_daily_amount
		var collection := {"paid": 0, "shortfall": 0}
		if amount > 0:
			collection = _family_economy.collect_tribute_from_kingdom(
				payer.kingdom_id, amount
			)
			var paid: int = int(collection.get("paid", 0))
			var shortfall: int = int(collection.get("shortfall", 0))
			last_tribute_paid += paid
			last_tribute_shortfall += shortfall
			if paid > 0:
				_family_economy.distribute_to_kingdom_lords(
					receiver.kingdom_id, paid
				)
			if shortfall > 0:
				_log(
					WorldLogEntry.EventType.DIPLOMACY_TRIBUTE_SHORTAGE,
					"%s 向 %s 缴纳贡金时短缺 %d 金币。" % [
						payer.kingdom_name, receiver.kingdom_name, shortfall
					],
					{
						"payer_kingdom_id": payer.kingdom_id,
						"receiver_kingdom_id": receiver.kingdom_id,
						"shortfall": shortfall,
					}
				)
		record.tribute_last_paid_day = day
		record.tribute_remaining_days = maxi(
			0, record.tribute_remaining_days - 1
		)
		if record.tribute_remaining_days <= 0:
			_log(
				WorldLogEntry.EventType.DIPLOMACY_TRIBUTE_COMPLETED,
				"%s 与 %s 完成贡金协议。" % [
					payer.kingdom_name, receiver.kingdom_name
				],
				{
					"payer_kingdom_id": payer.kingdom_id,
					"receiver_kingdom_id": receiver.kingdom_id,
				}
			)
			record.clear_tribute()
		EventBus.kingdom_diplomacy_changed.emit(
			payer.kingdom_id, receiver.kingdom_id
		)


# ---------------------------------------------------------------------------
# 国家状态同步与邻接
# ---------------------------------------------------------------------------


func _sync_all_relations() -> void:
	for key_value: Variant in _relations.keys():
		var record := _relations[key_value] as KingdomDiplomacyData
		if record != null:
			_sync_relation_state(record)


## KingdomManager 仍是战争/和平状态的唯一权威；本方法只把记录同步过去。
func _sync_relation_state(record: KingdomDiplomacyData) -> void:
	var actual_war: bool = _kingdom_manager.are_at_war(
		record.kingdom_a_id, record.kingdom_b_id
	)
	var recorded_war: bool = (
		record.relation_state == KingdomDiplomacyData.RelationState.WAR
	)
	# 旧存档或外部宣战可能留下“战争 + 贡金”的矛盾组合；先终止协议。
	if actual_war and record.has_tribute():
		_cancel_tribute_for_war(record)
	if actual_war == recorded_war:
		return
	if actual_war:
		record.relation_state = KingdomDiplomacyData.RelationState.WAR
		record.reset_indexes_for_war(_config)
		record.clear_offer()
		return
	record.relation_state = KingdomDiplomacyData.RelationState.PEACE
	record.reset_indexes_for_peace(_config)
	record.clear_offer()


## 外部（玩家/FactionManager）宣战同样终止旧贡金协议，必须留下日志。
func _cancel_tribute_for_war(record: KingdomDiplomacyData) -> void:
	var payer_id: String = record.tribute_payer_kingdom_id
	var receiver_id: String = record.tribute_receiver_kingdom_id
	record.clear_tribute()
	var payer := _kingdom_manager.get_kingdom(payer_id)
	var receiver := _kingdom_manager.get_kingdom(receiver_id)
	_log(
		WorldLogEntry.EventType.DIPLOMACY_TRIBUTE_CANCELLED,
		"%s 与 %s 的旧贡金协议因战争终止。" % [
			payer.kingdom_name if payer != null else "支付方",
			receiver.kingdom_name if receiver != null else "接收方",
		],
		{
			"payer_kingdom_id": payer_id,
			"receiver_kingdom_id": receiver_id,
		}
	)


## 领地接壤：只使用世界地图道路端点，不按距离判断。
func are_kingdoms_adjacent(
	kingdom_a_id: String, kingdom_b_id: String
) -> bool:
	if kingdom_a_id.is_empty() or kingdom_b_id.is_empty() \
			or kingdom_a_id == kingdom_b_id:
		return false
	if _world_map_definition == null or _settlement_manager == null:
		return false
	var by_map_key: Dictionary = {}
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement != null and not settlement.map_key.is_empty():
			by_map_key[settlement.map_key] = settlement
	for road: PackedStringArray in _world_map_definition.roads:
		if road.size() < 2:
			continue
		var first := by_map_key.get(road[0]) as SettlementData
		var second := by_map_key.get(road[1]) as SettlementData
		if first == null or second == null:
			continue
		var first_kingdom: String = _get_owner_kingdom_id(first)
		var second_kingdom: String = _get_owner_kingdom_id(second)
		if first_kingdom.is_empty() or second_kingdom.is_empty() \
				or first_kingdom == second_kingdom:
			continue
		if (
			first_kingdom == kingdom_a_id and second_kingdom == kingdom_b_id
		) or (
			first_kingdom == kingdom_b_id and second_kingdom == kingdom_a_id
		):
			return true
	return false


func _get_owner_kingdom_id(settlement: SettlementData) -> String:
	if settlement == null or settlement.owner_house_id.is_empty():
		return ""
	var kingdom := _kingdom_manager.get_kingdom_for_house(
		settlement.owner_house_id
	)
	return kingdom.kingdom_id if kingdom != null else ""


func _get_party_kingdom_id(party_id: String) -> String:
	var party := _party_manager.get_party(party_id)
	if party == null:
		return ""
	if not party.leader_noble_id.is_empty():
		var noble := _noble_manager.get_noble(party.leader_noble_id)
		var noble_kingdom: String = _get_noble_kingdom_id(noble)
		if not noble_kingdom.is_empty():
			return noble_kingdom
	if not party.family_id.is_empty():
		var house := _house_manager.get_house_by_banner_id(party.family_id)
		if house != null:
			var kingdom := _kingdom_manager.get_kingdom_for_house(
				house.house_id
			)
			if kingdom != null:
				return kingdom.kingdom_id
	return ""


func _get_noble_kingdom_id(noble: NobleData) -> String:
	if noble == null or noble.house_id.is_empty():
		return ""
	var house := _house_manager.get_house(noble.house_id)
	if house == null:
		return ""
	var kingdom := _kingdom_manager.get_kingdom_for_house(house.house_id)
	return kingdom.kingdom_id if kingdom != null else ""


# ---------------------------------------------------------------------------
# 持久化
# ---------------------------------------------------------------------------


func to_dict() -> Dictionary:
	ensure_relations_for_kingdoms()
	var relations: Dictionary = {}
	for key: Variant in _relations:
		var record := _relations[key] as KingdomDiplomacyData
		if record != null:
			relations[str(key)] = record.to_dict()
	return {
		"last_settled_day": _last_settled_day,
		"tax_last_settled_day": (
			_family_economy.last_settled_day
			if _family_economy != null else _last_settled_day
		),
		"relations": relations,
	}


## fallback_world_seconds 用于旧存档：没有结算日字段时以存档时刻为起点，
## 不追溯补发读档前已经过去的税收或贡金。
func load_from_dict(payload: Dictionary, fallback_world_seconds: float = 0.0) -> void:
	_relations.clear()
	var fallback_day: int = int(
		TimeManager.get_date_parts(fallback_world_seconds)["total_days"]
	)
	_last_settled_day = int(payload.get("last_settled_day", -1))
	if _last_settled_day < 0:
		_last_settled_day = fallback_day
	var tax_day: int = int(
		payload.get("tax_last_settled_day", _last_settled_day)
	)
	if tax_day < 0:
		tax_day = fallback_day
	if _family_economy != null:
		_family_economy.initialize_last_day(tax_day)
	var relation_values: Variant = payload.get("relations", {})
	if relation_values is Dictionary:
		for key: Variant in relation_values:
			var value: Variant = relation_values[key]
			if not value is Dictionary:
				continue
			var record := KingdomDiplomacyData.from_dict(
				value as Dictionary, _config
			)
			if record.kingdom_a_id.is_empty() \
					or record.kingdom_b_id.is_empty() \
					or record.kingdom_a_id == record.kingdom_b_id:
				continue
			_relations[KingdomDiplomacyData.make_key(
				record.kingdom_a_id, record.kingdom_b_id
			)] = record
	# 旧存档没有新外交字段：保留已有战争状态，仅初始化缺失的双向指数。
	ensure_relations_for_kingdoms()
	_sync_all_relations()


func _connect_events() -> void:
	if _connected:
		return
	if not EventBus.battle_result_finalized.is_connected(
		_on_battle_result_finalized
	):
		EventBus.battle_result_finalized.connect(
			_on_battle_result_finalized
		)
	_connected = true


func _player_kingdom_id() -> String:
	if _house_manager == null:
		return ""
	var house := _house_manager.get_player_house()
	if house == null or house.kingdom_id.is_empty():
		return ""
	return house.kingdom_id


func _log(
	event_type: WorldLogEntry.EventType,
	text: String,
	metadata: Dictionary,
	category: int = -1,
	tone: int = -1
) -> void:
	if _world_log_manager != null:
		_world_log_manager.add_event(event_type, text, metadata, category, tone)
