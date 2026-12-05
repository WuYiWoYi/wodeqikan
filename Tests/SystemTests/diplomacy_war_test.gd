extends Node
## 王国战争、外交与贡金经济系统测试。
## 覆盖：双向指数独立、道路接壤、每日和平指数下降、自动宣战、
## 战争指数损失、议和接受/拒绝、贡金公式与首个支付日、
## 家族税收/贡金金币流向、存档往返。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/diplomacy_war_test.tscn

var _failed: bool = false
var _context: WorldContext = null
var _attacker_id: String = ""
var _defender_id: String = ""
var _tax_house_id: String = ""


func _ready() -> void:
	_run()
	if _failed:
		push_error("[diplomacy] 测试失败")
		get_tree().quit(1)
	else:
		print("[diplomacy] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	TimeManager.world_elapsed_seconds = 0.0

	_context = WorldContext.new()
	_context.name = "DiplomacyWarTestContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return

	if not _pick_adjacent_pair():
		_check(false, "存在可用于测试的接壤王国对")
		_context.queue_free()
		return

	_test_independent_indexes()
	_test_adjacency()
	_test_peace_decline_and_auto_war()
	_test_war_index_losses()
	_test_peace_offer_and_tribute()
	_test_tribute_payment_and_shortfall()
	_test_family_tax()
	_test_save_roundtrip()
	_context.queue_free()


## 选择一对道路接壤、双方都有有效 AI 领主、防守方有可转移封地的王国。
func _pick_adjacent_pair() -> bool:
	var kingdoms: Array[KingdomData] = \
		_context.kingdom_manager.get_active_kingdoms()
	var ids: Array[String] = []
	for kingdom: KingdomData in kingdoms:
		if kingdom != null:
			ids.append(kingdom.kingdom_id)
	for index: int in range(ids.size()):
		for other_index: int in range(index + 1, ids.size()):
			var first: String = ids[index]
			var second: String = ids[other_index]
			if not _context.diplomacy_manager.are_kingdoms_adjacent(
				first, second
			):
				continue
			if _first_ai_noble_of_kingdom(first) == null \
					or _first_ai_noble_of_kingdom(second) == null:
				continue
			if _first_house_of_kingdom(first).is_empty() \
					or _first_house_of_kingdom(second).is_empty():
				continue
			if _first_transferable_settlement(second) == null:
				continue
			_attacker_id = first
			_defender_id = second
			return true
	return false


func _test_independent_indexes() -> void:
	var diplomacy := _context.diplomacy_manager
	var config := diplomacy.get_config()
	_check(config != null, "外交配置已加载")
	if config == null:
		return
	var record := diplomacy.get_relation(_attacker_id, _defender_id)
	_check(record != null, "王国对存在唯一外交记录")
	if record == null:
		return
	record.set_peace_index(_attacker_id, 37, config)
	record.set_peace_index(_defender_id, 64, config)
	_check(
		diplomacy.get_peace_index(_attacker_id, _defender_id) == 37,
		"A→B 和平指数独立保存"
	)
	_check(
		diplomacy.get_peace_index(_defender_id, _attacker_id) == 64,
		"B→A 和平指数独立保存"
	)
	_check(
		diplomacy.get_relation(_defender_id, _attacker_id) == record,
		"反向查询复用同一条双边记录"
	)
	# 恢复初始值，避免影响后续自动宣战测试。
	record.set_peace_index(_attacker_id, config.peace_index_initial, config)
	record.set_peace_index(_defender_id, config.peace_index_initial, config)


func _test_adjacency() -> void:
	var diplomacy := _context.diplomacy_manager
	_check(
		diplomacy.are_kingdoms_adjacent(_attacker_id, _defender_id),
		"按道路端点判定王国接壤"
	)
	_check(
		diplomacy.are_kingdoms_adjacent(_defender_id, _attacker_id),
		"接壤判定与方向无关"
	)
	_check(
		not diplomacy.are_kingdoms_adjacent(_attacker_id, _attacker_id),
		"同一王国不构成接壤"
	)


func _test_peace_decline_and_auto_war() -> void:
	var diplomacy := _context.diplomacy_manager
	var config := diplomacy.get_config()
	var record := diplomacy.get_relation(_attacker_id, _defender_id)
	if record == null or config == null:
		return
	# 只让进攻方低于阈值，确保宣战方向可验证。
	record.set_peace_index(_attacker_id, 9, config)
	record.set_peace_index(_defender_id, 100, config)
	diplomacy.set_daily_rng_seed(20261202)
	diplomacy.settle_day(1)
	_check(
		_context.kingdom_manager.are_at_war(_attacker_id, _defender_id),
		"和平指数低于阈值后自动宣战"
	)
	_check(
		record.relation_state == KingdomDiplomacyData.RelationState.WAR,
		"外交记录同步为战争状态"
	)
	_check(
		is_equal_approx(
			diplomacy.get_war_index(_attacker_id, _defender_id),
			config.war_index_initial
		),
		"宣战后进攻方战争指数初始化为 100"
	)
	_check(
		is_equal_approx(
			diplomacy.get_war_index(_defender_id, _attacker_id),
			config.war_index_initial
		),
		"宣战后防守方战争指数初始化为 100"
	)
	_check(
		diplomacy.get_peace_index(_attacker_id, _defender_id)
			== config.peace_index_initial,
		"宣战后双方和平指数重置"
	)
	# 同一天重复结算不得重复宣战或再次改写指数。
	var before_war: float = diplomacy.get_war_index(
		_defender_id, _attacker_id
	)
	diplomacy.settle_day(1)
	_check(
		diplomacy.get_last_settled_day() == 1,
		"同一天重复结算被忽略"
	)
	_check(
		is_equal_approx(
			diplomacy.get_war_index(_defender_id, _attacker_id),
			before_war
		),
		"重复结算不重复扣减战争指数"
	)


func _test_war_index_losses() -> void:
	var diplomacy := _context.diplomacy_manager
	var config := diplomacy.get_config()
	if config == null:
		return
	# 1) 失去封地：防守方对进攻方 -25。
	var settlement := _first_transferable_settlement(_defender_id)
	var attacker_house := _first_house_of_kingdom(_attacker_id)
	_check(
		settlement != null and not attacker_house.is_empty(),
		"存在可转移封地与接收家族"
	)
	if settlement == null or attacker_house.is_empty():
		return
	var before: float = diplomacy.get_war_index(
		_defender_id, _attacker_id
	)
	diplomacy.on_settlement_ownership_changed(
		settlement.settlement_id,
		settlement.owner_house_id,
		attacker_house
	)
	_check(
		is_equal_approx(
			diplomacy.get_war_index(_defender_id, _attacker_id),
			before - config.war_index_settlement_lost_penalty
		),
		"失去封地降低防守方战争指数"
	)

	# 2) 真实阵亡：每名永久阵亡按系数扣减。
	var attacker_party_id: String = _first_ai_party_of_kingdom(_attacker_id)
	var defender_noble := _first_ai_noble_of_kingdom(_defender_id)
	_check(
		not attacker_party_id.is_empty() and defender_noble != null,
		"双方存在有效 AI 领主部队"
	)
	if attacker_party_id.is_empty() or defender_noble == null:
		return
	var defender_party_id: String = defender_noble.party_id
	before = diplomacy.get_war_index(_defender_id, _attacker_id)
	var battle := BattleResultData.new()
	battle.battle_id = "test_troop_loss"
	var attacker_side: Array[String] = [attacker_party_id]
	var defender_side: Array[String] = [defender_party_id]
	battle.side_party_ids = {0: attacker_side, 1: defender_side}
	battle.casualties = {defender_party_id: 100}
	EventBus.battle_result_finalized.emit(battle.battle_id, battle)
	_check(
		is_equal_approx(
			diplomacy.get_war_index(_defender_id, _attacker_id),
			before - 100.0 * config.war_index_troop_loss_factor
		),
		"永久阵亡按系数降低战争指数"
	)

	# 3) 领主被俘：同一名 NPC 领主只扣一次。
	var defender_party := _context.party_manager.get_party(defender_party_id)
	var leader_unit_id: String = (
		defender_party.leader_unit_id if defender_party != null else ""
	)
	_check(not leader_unit_id.is_empty(), "防守方部队拥有领袖单位")
	if leader_unit_id.is_empty():
		return
	before = diplomacy.get_war_index(_defender_id, _attacker_id)
	var capture := BattleResultData.new()
	capture.battle_id = "test_lord_capture"
	# 同一事件中重复列出同一名领主，仍只结算一次。
	var captives: Array[String] = [leader_unit_id, leader_unit_id]
	capture.prisoner_allocations = {attacker_party_id: captives}
	EventBus.battle_result_finalized.emit(capture.battle_id, capture)
	_check(
		is_equal_approx(
			diplomacy.get_war_index(_defender_id, _attacker_id),
			before - config.war_index_lord_captured_penalty
		),
		"领主被俘降低所属王国战争指数且同一事件不重复扣减"
	)


func _test_peace_offer_and_tribute() -> void:
	var diplomacy := _context.diplomacy_manager
	var config := diplomacy.get_config()
	var record := diplomacy.get_relation(_attacker_id, _defender_id)
	if record == null or config == null:
		return
	# 进攻方战争意愿 5（主动议和），防守方 40（低于 50，接受）。
	record.set_war_index(_attacker_id, 5.0)
	record.set_war_index(_defender_id, 40.0)
	config.peace_offer_daily_probability = 1.0
	diplomacy.settle_day(2)
	_check(
		not _context.kingdom_manager.are_at_war(_attacker_id, _defender_id),
		"防守方战争指数低于 50 时接受议和"
	)
	_check(
		record.offer_status == KingdomDiplomacyData.OfferStatus.ACCEPTED,
		"议和请求状态记录为接受"
	)
	_check(
		record.relation_state == KingdomDiplomacyData.RelationState.PEACE,
		"议和后外交记录处于和平状态"
	)
	_check(record.has_tribute(), "议和成功建立贡金协议")
	_check(
		record.tribute_payer_kingdom_id == _attacker_id
			and record.tribute_receiver_kingdom_id == _defender_id,
		"主动议和方为贡金支付方"
	)
	_check(
		record.tribute_daily_amount == 700,
		"贡金按 (40-5)×20 计算为 700"
	)
	_check(
		record.tribute_remaining_days == config.treaty_duration_days,
		"贡金协议持续 30 天"
	)
	_check(
		record.tribute_last_paid_day == 2,
		"议和当天不立即收取贡金"
	)


func _test_tribute_payment_and_shortfall() -> void:
	var diplomacy := _context.diplomacy_manager
	var record := diplomacy.get_relation(_attacker_id, _defender_id)
	if record == null or not record.has_tribute():
		return
	var family_economy := _context.family_economy_manager
	# 本日跳过家族税收，单独观察贡金金币流向。
	family_economy.initialize_last_day(3)
	var payer_lords: Array[NobleData] = \
		family_economy.get_valid_ai_lords_of_kingdom(_attacker_id)
	var receiver_lords: Array[NobleData] = \
		family_economy.get_valid_ai_lords_of_kingdom(_defender_id)
	_check(not payer_lords.is_empty(), "贡金支付方存在有效 AI 领主")
	_check(not receiver_lords.is_empty(), "贡金接收方存在有效 AI 领主")
	if payer_lords.is_empty() or receiver_lords.is_empty():
		return
	for noble: NobleData in payer_lords:
		var party := _context.party_manager.get_party(noble.party_id)
		if party != null:
			party.gold = 1000.0
	var payer_lords_before: int = _lords_total(payer_lords)
	var payer_before: int = _kingdom_funds(_attacker_id)
	var receiver_before: int = _kingdom_funds(_defender_id)
	diplomacy.settle_day(3)
	_check(
		diplomacy.last_tribute_paid == 700,
		"协议生效后的下一个游戏日支付首笔贡金"
	)
	_check(diplomacy.last_tribute_shortfall == 0, "资金充足时无短缺")
	_check(
		_payer_lord_total(_attacker_id) == payer_lords_before - 700,
		"贡金从支付方 AI 领主个人金币平均扣除"
	)
	_check(
		_kingdom_funds(_defender_id) == receiver_before + 700,
		"贡金发放给接收方 AI 领主且总额不丢失"
	)
	_check(
		record.tribute_remaining_days == 29,
		"支付后剩余天数减一"
	)
	var payer_after_first: int = _kingdom_funds(_attacker_id)
	_check(
		payer_after_first == payer_before - 700,
		"支付方王国资金总额恰好减少一笔贡金"
	)

	# 第 4 天：清空支付方金币，验证短缺记录与不负数。
	family_economy.initialize_last_day(4)
	var payer_treasury_before: float = _kingdom_treasury(_attacker_id)
	for noble: NobleData in payer_lords:
		var party := _context.party_manager.get_party(noble.party_id)
		if party != null:
			party.gold = 0.0
	diplomacy.settle_day(4)
	_check(diplomacy.last_tribute_paid == 0, "金币不足时实缴为 0")
	_check(diplomacy.last_tribute_shortfall == 700, "短缺金额被记录")
	_check(
		_payer_lord_total(_attacker_id) == 0,
		"资金不足不会产生负数金币"
	)
	_check(
		is_equal_approx(_kingdom_treasury(_attacker_id), payer_treasury_before),
		"支付方无金币时不动用超过现有财政的资金"
	)
	_check(
		record.has_tribute() and record.tribute_remaining_days == 28,
		"短缺不终止协议，剩余天数继续递减"
	)


func _test_family_tax() -> void:
	var family_economy := _context.family_economy_manager
	_tax_house_id = _pick_tax_house()
	_check(not _tax_house_id.is_empty(), "存在有税收的家族封地")
	if _tax_house_id.is_empty():
		return
	var house := _context.house_manager.get_house(_tax_house_id)
	# 注资保证驻军工资缺额可足额支付，从而独立验证“税后净额”确实进入家族。
	if house != null:
		house.treasury_gold = 100000.0
	for noble: NobleData in \
			family_economy.get_valid_ai_lords_of_house(_tax_house_id):
		var party := _context.party_manager.get_party(noble.party_id)
		if party != null:
			party.gold = 100000.0
	var expected_change: float = _house_expected_net_settlement(_tax_house_id)
	var before: float = _house_funds(_tax_house_id)
	# 第 4 天已跳过税收，直接结算第 5 天。
	_check(family_economy.last_settled_day == 4, "家族税收结算日已对齐")
	family_economy.settle_day(5)
	_check(
		is_equal_approx(_house_funds(_tax_house_id), GoldUtils.normalize(
			before + expected_change
		)),
		"家族税收先支付驻军工资后按净额进入 AI 领主或家族财政"
	)
	_check(
		family_economy.last_settled_day == 5,
		"家族税收结算日推进"
	)
	var before_repeat: float = _house_funds(_tax_house_id)
	family_economy.settle_day(5)
	_check(
		_house_funds(_tax_house_id) == before_repeat,
		"同一天重复结算不重复发放税收"
	)


func _test_save_roundtrip() -> void:
	var diplomacy := _context.diplomacy_manager
	var config := diplomacy.get_config()
	var record := diplomacy.get_relation(_attacker_id, _defender_id)
	if record == null or config == null:
		return
	# 保存一组非默认的双向指数，验证方向不会在序列化中互换。
	record.set_peace_index(_attacker_id, 37, config)
	record.set_peace_index(_defender_id, 64, config)
	var save := _context.to_save_data()
	_check(
		save.schema_version == SaveData.CURRENT_SCHEMA_VERSION,
		"存档版本为当前 Schema"
	)
	_check(not save.diplomacy.is_empty(), "存档包含外交容器")

	var loaded := SaveData.from_dict(save.to_dict())
	_check(loaded != null, "外交存档可解析")
	if loaded == null:
		return
	var second := WorldContext.new()
	second.name = "DiplomacyWarSecondContext"
	add_child(second)
	_check(second.load_from_save_data(loaded), "外交存档读档成功")
	if not second.is_valid_world():
		second.queue_free()
		return
	_check(
		second.diplomacy_manager.get_last_settled_day()
			== diplomacy.get_last_settled_day(),
		"读档恢复外交结算日"
	)
	_check(
		second.family_economy_manager.last_settled_day == 5,
		"读档恢复家族税收结算日"
	)
	_check(
		second.diplomacy_manager.get_peace_index(_attacker_id, _defender_id)
			== 37,
		"读档恢复 A→B 和平指数"
	)
	_check(
		second.diplomacy_manager.get_peace_index(_defender_id, _attacker_id)
			== 64,
		"读档恢复 B→A 和平指数"
	)
	var restored_info: Dictionary = second.diplomacy_manager.get_tribute_info(
		_attacker_id, _defender_id
	)
	_check(
		int(restored_info.get("daily_amount", -1)) == 700,
		"读档恢复贡金金额"
	)
	_check(
		int(restored_info.get("remaining_days", -1)) == 28,
		"读档恢复贡金剩余天数"
	)
	_check(
		str(restored_info.get("payer_kingdom_id", "")) == _attacker_id,
		"读档恢复贡金支付方"
	)
	_check(
		not second.kingdom_manager.are_at_war(_attacker_id, _defender_id),
		"读档不把和平协议恢复成战争"
	)
	second.queue_free()


# ---------------------------------------------------------------------------
# 查询辅助
# ---------------------------------------------------------------------------


func _first_house_of_kingdom(kingdom_id: String) -> String:
	for house: HouseData in _context.kingdom_manager.get_all_houses_of_kingdom(
		kingdom_id
	):
		if house != null and not house.house_id.is_empty():
			return house.house_id
	return ""


func _first_ai_noble_of_kingdom(kingdom_id: String) -> NobleData:
	for house: HouseData in _context.kingdom_manager.get_all_houses_of_kingdom(
		kingdom_id
	):
		for noble: NobleData in _context.house_manager.get_house_nobles(
			house.house_id, false
		):
			if noble == null or noble.is_player_lord or noble.party_id.is_empty():
				continue
			if _context.party_manager.get_party(noble.party_id) == null:
				continue
			return noble
	return null


func _first_ai_party_of_kingdom(kingdom_id: String) -> String:
	var noble := _first_ai_noble_of_kingdom(kingdom_id)
	return noble.party_id if noble != null else ""


func _first_transferable_settlement(kingdom_id: String) -> SettlementData:
	for settlement: SettlementData in \
			_context.kingdom_manager.get_kingdom_settlements(kingdom_id):
		if settlement == null or settlement.is_destroyed():
			continue
		if settlement.owner_house_id.is_empty():
			continue
		var kingdom := _context.kingdom_manager.get_kingdom_for_house(
			settlement.owner_house_id
		)
		if kingdom != null and kingdom.kingdom_id == kingdom_id:
			return settlement
	return null


func _pick_tax_house() -> String:
	for house: HouseData in _context.house_manager.get_all_houses():
		if house == null:
			continue
		if _house_expected_tax(house.house_id) > 0:
			return house.house_id
	return ""


func _house_expected_tax(house_id: String) -> float:
	var total: float = 0.0
	for settlement: SettlementData in \
			_context.house_manager.get_house_settlements(house_id):
		if settlement == null or settlement.is_destroyed():
			continue
		total += maxf(0.0, settlement.tax_income_per_day)
	return GoldUtils.normalize(total)


## 独立复算“税收先支付驻军工资、净额在成员与金库间平均分配”的家族净变化。
## 测试现场已为金库/成员注资，缺额必然足额支付；舍入差额按实际发放计入。
func _house_expected_net_settlement(house_id: String) -> float:
	var house := _context.house_manager.get_house(house_id)
	if house == null:
		return 0.0
	var member_count: int = _context.family_economy_manager \
		.get_valid_economic_lords_of_house(house_id).size()
	var total: float = 0.0
	for settlement: SettlementData in \
			_context.house_manager.get_house_settlements(house_id):
		if settlement == null or settlement.is_destroyed():
			continue
		if settlement.owner_house_id != house_id:
			continue
		var tax: float = GoldUtils.normalize(
			maxf(0.0, settlement.tax_income_per_day)
		)
		var wage: float = float(
			_context.garrison_manager.get_garrison_wage(
				settlement.settlement_id
			)
		)
		if tax <= 0.0 and wage <= 0.0:
			continue
		if member_count <= 0:
			if tax >= wage:
				total += GoldUtils.normalize(tax - wage)
			else:
				total -= GoldUtils.normalize(wage - tax)
			continue
		if tax >= wage:
			var share: float = GoldUtils.from_cents(roundi(
				float(GoldUtils.to_cents(tax - wage))
					/ float(member_count + 1)
			))
			total += GoldUtils.normalize(
				share * float(member_count + 1)
			)
		else:
			total -= GoldUtils.normalize(wage - tax)
	return float(roundi(total * 100.0)) / 100.0


func _lords_total(lords: Array[NobleData]) -> int:
	var total: int = 0
	for noble: NobleData in lords:
		var party := _context.party_manager.get_party(noble.party_id)
		if party != null:
			total += int(floor(party.gold))
	return total


func _payer_lord_total(kingdom_id: String) -> int:
	return _lords_total(
		_context.family_economy_manager.get_valid_ai_lords_of_kingdom(kingdom_id)
	)


func _kingdom_treasury(kingdom_id: String) -> float:
	var kingdom := _context.kingdom_manager.get_kingdom(kingdom_id)
	return kingdom.treasury_gold if kingdom != null else 0.0


func _kingdom_funds(kingdom_id: String) -> int:
	var total: int = _payer_lord_total(kingdom_id)
	var kingdom := _context.kingdom_manager.get_kingdom(kingdom_id)
	if kingdom != null:
		total += int(floor(kingdom.treasury_gold))
	return total


func _house_funds(house_id: String) -> float:
	var total: float = 0.0
	for noble: NobleData in \
			_context.family_economy_manager.get_valid_ai_lords_of_house(house_id):
		var party := _context.party_manager.get_party(noble.party_id)
		if party != null:
			total += maxf(0.0, party.gold)
	var house := _context.house_manager.get_house(house_id)
	if house != null:
		total += maxf(0.0, house.treasury_gold)
	return GoldUtils.normalize(total)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("[diplomacy] OK: %s" % label)
	else:
		_failed = true
		push_error("[diplomacy] FAIL: %s" % label)
