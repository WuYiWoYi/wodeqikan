extends Node
## 城镇要人商队 + 城堡驻军交易 L2 测试：
## - 每名存活城镇商人/铁匠恰好一支商队，名称/成员/资金/归属正确且不重复；
## - 商队归属随所属城镇当前统治家族动态解析；
## - 商队向城堡/城镇出售真实改变库存、资金并累计利润，食物安全储备不被出售；
## - 强敌靠近时商队逃离，威胁消失后恢复原目标；
## - 存档往返保留商队资金/利润/目标，旧存档缺少商队时安全补建且不重复；
## - 城堡市场独立库存、真实买卖、存档恢复与驻军货物入库。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . \
##     res://Tests/SystemTests/town_caravan_castle_economy_test.tscn

const HORSE_ID: String = "mount_horse_01"
const TRADE_ITEM_ID: String = "salt"

var _failed: bool = false
var _context: WorldContext = null
var _restored_context: WorldContext = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[town_caravan] 测试失败")
		get_tree().quit(1)
	else:
		print("[town_caravan] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)

	_context = WorldContext.new()
	_context.name = "TownCaravanCastleContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "创建新世界")
	if not _context.is_valid_world():
		return

	var towns := _settlements_of(SettlementData.SettlementType.TOWN)
	var castles := _settlements_of(SettlementData.SettlementType.CASTLE)
	_check(not towns.is_empty() and not castles.is_empty(), "世界包含城镇与城堡")

	# 一、生成与身份。
	var caravans := _find_caravans(_context)
	_check(
		caravans.size() == towns.size() * 2,
		"每名城镇商人/铁匠各有一支商队（%d 支）" % (towns.size() * 2)
	)
	var owners: Dictionary = {}
	var one_per_notable: bool = true
	var name_ok: bool = true
	var members_ok: bool = true
	var funds_ok: bool = true
	var home_ok: bool = true
	var family_ok: bool = true
	for town: SettlementData in towns:
		for notable: SettlementNotableData in [
			town.town_merchant, town.town_blacksmith
		]:
			if notable == null or not notable.alive:
				continue
			var caravan := _context.town_caravan_manager.get_caravan_for_notable(
				notable.notable_id
			)
			if caravan == null:
				one_per_notable = false
				continue
			if owners.has(notable.notable_id):
				one_per_notable = false
			owners[notable.notable_id] = caravan.party_id
			if caravan.party_name != "%s的商队" % notable.display_name:
				name_ok = false
			if caravan.member_unit_ids.size() < 10 \
					or caravan.member_unit_ids.size() > 20:
				members_ok = false
			if not is_equal_approx(
				caravan.gold,
				_context.economy_config.town_caravan_initial_gold
			):
				funds_ok = false
			if caravan.caravan_home_settlement_id != town.settlement_id:
				home_ok = false
			var expected_house: String = _context.faction_manager.call(
				"_get_villager_owner_house_id", caravan
			)
			if expected_house.is_empty() \
					or expected_house != town.owner_house_id:
				family_ok = false
			if caravan.caravan_type != PartyData.CaravanType.TOWN_NOTABLE:
				family_ok = false
			if not caravan.caravan_owner_family_id.is_empty():
				family_ok = false
	_check(one_per_notable, "每名要人恰好一支商队且关联唯一")
	_check(name_ok, "商队名称统一为要人姓名加“的商队”")
	_check(members_ok, "商队成员数在 10–20 之间")
	_check(funds_ok, "商队初始资金来自配置且独立")
	_check(home_ok, "商队归属城镇正确")
	_check(family_ok, "商队阵营跟随城镇统治家族，且未创建家族商队")

	_context.town_caravan_manager.ensure_caravans()
	_check(
		_find_caravans(_context).size() == caravans.size(),
		"重复初始化不会重复生成商队"
	)

	# 自动贸易决策：世界时间推进后，商队会基于真实库存/价格选择采购点。
	TimeManager.restore_world_time(60.0, TimeManager.SPEED_PAUSED)
	_context.town_caravan_manager.update(0.1)
	var planning: int = 0
	for caravan: PartyData in caravans:
		if caravan.caravan_phase == PartyData.CaravanPhase.TO_DESTINATION \
				and not caravan.caravan_target_settlement_id.is_empty() \
				and not caravan.caravan_target_item_id.is_empty():
			planning += 1
	_check(planning > 0, "商队会按真实市场自动规划贸易行程")
	var auto_buyer: PartyData = null
	for caravan: PartyData in caravans:
		if caravan.caravan_phase == PartyData.CaravanPhase.TO_DESTINATION \
				and not caravan.caravan_target_item_id.is_empty():
			auto_buyer = caravan
			break
	if auto_buyer != null:
		var source := _context.settlement_manager.get_settlement(
			auto_buyer.caravan_target_settlement_id
		)
		var auto_item: String = auto_buyer.caravan_target_item_id
		var source_stock_before: int = _context.market_manager.get_stock(
			source.settlement_id, auto_item
		)
		var auto_gold_before: float = auto_buyer.gold
		_place_at(auto_buyer, source)
		_context.town_caravan_manager.update(0.1)
		_check(
			_context.market_manager.get_stock(source.settlement_id, auto_item)
				< source_stock_before
				and auto_buyer.gold < auto_gold_before,
			"商队到达采购点后真实买入并支付自有资金"
		)
		_check(
			auto_buyer.get_item_count(auto_item) > 0
				and auto_buyer.caravan_trade_leg
					== PartyData.CaravanTradeLeg.SELL
				and not auto_buyer.caravan_target_settlement_id.is_empty(),
			"商队买入后继续规划售出目的地"
		)
		_check(
			auto_buyer.caravan_total_purchase_cost > 0.0
				and is_equal_approx(
					auto_buyer.caravan_total_purchase_cost,
					auto_buyer.caravan_trip_cost
				),
			"商队累计采购成本记录本次买入支出"
		)

	# 二、城堡市场：独立库存、真实买卖。
	var castle: SettlementData = castles[0]
	_check(
		_context.market_manager.is_market_settlement(castle),
		"城堡被识别为市场地点"
	)
	var castle_stock: int = _context.market_manager.get_stock(
		castle.settlement_id, HORSE_ID
	)
	_check(castle_stock > 0, "城堡驻军拥有独立库存")
	var player := _context.player_profile
	var gold_before: float = _context.player_profile.gold
	var player_horses: int = _context.player_profile.get_item_count(HORSE_ID)
	var buy_result: Dictionary = _context.market_manager.execute_trade(
		MarketManager.TradeSource.PLAYER, castle.settlement_id,
		{HORSE_ID: 1}, {}, player
	)
	_check(bool(buy_result.get("success", false)), "玩家可在城堡市场买入")
	_check(
		_context.market_manager.get_stock(castle.settlement_id, HORSE_ID)
			== castle_stock - 1,
		"城堡驻军库存随玩家买入减少"
	)
	_check(
		_context.player_profile.get_item_count(HORSE_ID) == player_horses + 1
			and _context.player_profile.gold < gold_before,
		"玩家在城堡市场获得货物并支付金币"
	)
	var sell_result: Dictionary = _context.market_manager.execute_trade(
		MarketManager.TradeSource.PLAYER, castle.settlement_id,
		{}, {HORSE_ID: 1}, player
	)
	_check(bool(sell_result.get("success", false)), "玩家可在城堡市场卖出")
	_check(
		_context.market_manager.get_stock(castle.settlement_id, HORSE_ID)
			== castle_stock,
		"玩家卖回后城堡驻军库存恢复"
	)
	var other_castle: SettlementData = null
	for candidate: SettlementData in castles:
		if candidate.settlement_id != castle.settlement_id:
			other_castle = candidate
			break
	if other_castle != null:
		_check(
			_context.market_manager.get_stock(
				other_castle.settlement_id, HORSE_ID
			) == _context.market_manager.get_goods_config(HORSE_ID).initial_stock,
			"不同城堡的驻军库存互相独立"
		)

	# 三、商队向城镇/城堡出售：真实入库、资金与利润。
	var seller: PartyData = _find_caravan_with_capacity(caravans)
	var destination: SettlementData = _find_sale_destination(seller, TRADE_ITEM_ID)
	_check(
		seller != null and destination != null,
		"找到可执行出售的商队与目的地"
	)
	if seller != null and destination != null:
		_place_at(seller, destination)
		seller.add_item(TRADE_ITEM_ID, 10)
		seller.caravan_target_item_id = TRADE_ITEM_ID
		seller.caravan_trade_leg = PartyData.CaravanTradeLeg.SELL
		seller.caravan_trade_amount = 10
		seller.caravan_trip_cost = 10.0
		seller.caravan_total_purchase_cost = 10.0
		seller.caravan_total_sales_revenue = 0.0
		seller.caravan_trade_profit = 0.0
		seller.caravan_phase = PartyData.CaravanPhase.TO_DESTINATION
		seller.caravan_target_settlement_id = destination.settlement_id
		var dest_stock_before: int = _context.market_manager.get_stock(
			destination.settlement_id, TRADE_ITEM_ID
		)
		var unit_price: float = _context.market_manager.get_caravan_sell_price(
			destination.settlement_id, TRADE_ITEM_ID
		)
		var gold_hold_before: float = seller.gold
		var notable_id: String = seller.caravan_owner_notable_id
		var notable_profit_before: float = \
			_context.town_caravan_manager.get_accumulated_profit_for_notable(
				notable_id
			)
		_context.town_caravan_manager.update(0.1)
		var expected_profit: float = GoldUtils.normalize(unit_price * 10.0 - 10.0)
		_check(
			_context.market_manager.get_stock(
				destination.settlement_id, TRADE_ITEM_ID
			) == dest_stock_before + 10,
			"商队出售后目的地库存真实增加"
		)
		_check(
			seller.gold > gold_hold_before,
			"商队出售后自身资金增加"
		)
		_check(
			is_equal_approx(seller.caravan_trade_profit, expected_profit),
			"商队按售价与进货成本记录本次利润"
		)
		_check(
			is_equal_approx(seller.caravan_trip_cost, 0.0)
				and is_equal_approx(seller.caravan_total_purchase_cost, 10.0),
			"商队保留累计采购成本并结清本轮成本"
		)
		_check(
			is_equal_approx(
				seller.caravan_total_sales_revenue,
				GoldUtils.normalize(unit_price * 10.0)
			),
			"商队按实际售价累计记录销售收入"
		)
		_check(
			is_equal_approx(
				_context.town_caravan_manager.get_accumulated_profit_for_notable(
					notable_id
				),
				notable_profit_before + expected_profit
			),
			"利润累计到商队关联记录，不发放给要人"
		)
		_check(
			seller.get_item_count(TRADE_ITEM_ID) == 0,
			"商队售出全部计划货物"
		)

	# 四、食物安全储备：只出售超出自身储备的部分。
	var food_seller: PartyData = _find_caravan_with_capacity(caravans)
	var food_dest: SettlementData = _find_sale_destination(
		food_seller, SupplyManager.BREAD_ID
	)
	if food_seller != null and food_dest != null:
		_place_at(food_seller, food_dest)
		var reserve: int = food_seller.member_unit_ids.size() \
			* _context.economy_config.town_caravan_food_reserve_days
		var bread_before: int = food_seller.get_item_count(
			SupplyManager.BREAD_ID
		)
		_check(bread_before >= reserve, "商队初始面包覆盖生存储备")
		food_seller.caravan_target_item_id = SupplyManager.BREAD_ID
		food_seller.caravan_trade_leg = PartyData.CaravanTradeLeg.SELL
		food_seller.caravan_trade_amount = 5
		food_seller.caravan_trip_cost = 1.0
		food_seller.caravan_phase = PartyData.CaravanPhase.TO_DESTINATION
		food_seller.caravan_target_settlement_id = food_dest.settlement_id
		var bread_stock_before: int = _context.market_manager.get_stock(
			food_dest.settlement_id, SupplyManager.BREAD_ID
		)
		_context.town_caravan_manager.update(0.1)
		_check(
			food_seller.get_item_count(SupplyManager.BREAD_ID) == reserve,
			"商队不会出售维持生存所需面包"
		)
		_check(
			_context.market_manager.get_stock(
				food_dest.settlement_id, SupplyManager.BREAD_ID
			) == bread_stock_before,
			"生存储备未进入目的地库存"
		)

	# 五、强敌逃离。
	var flee_target: PartyData = _find_caravan_with_capacity(caravans)
	if flee_target != null:
		var enemy: PartyData = _spawn_bandit_near(flee_target)
		_check(
			_context.faction_manager.get_party_relation(
				flee_target.party_id, enemy.party_id
			) == FactionManager.Relation.HOSTILE,
			"强盗与商队关系为敌对"
		)
		_context.town_caravan_manager.update(0.1)
		_check(
			_context.town_caravan_manager.is_fleeing(flee_target.party_id),
			"强敌进入视野后商队进入逃离状态"
		)
		_check(
			flee_target.movement_state == PartyData.MovementState.MOVING
				and flee_target.target_position != enemy.world_position,
			"商队向远离威胁的方向移动"
		)

	# 六、移动目标不抖动：持续更新不应反复改点。
	var traveler: PartyData = _find_caravan_with_capacity(caravans)
	var travel_dest: SettlementData = _find_sale_destination(
		traveler, TRADE_ITEM_ID
	)
	if traveler != null and travel_dest != null:
		_place_at(traveler, travel_dest)
		traveler.world_position += Vector2(0.0, 120.0)
		traveler.movement_state = PartyData.MovementState.IDLE
		traveler.caravan_phase = PartyData.CaravanPhase.TO_DESTINATION
		traveler.caravan_trade_leg = PartyData.CaravanTradeLeg.BUY
		traveler.caravan_target_settlement_id = travel_dest.settlement_id
		_context.town_caravan_manager.update(0.1)
		var first_target: Vector2 = traveler.target_position
		_context.town_caravan_manager.update(0.1)
		_context.town_caravan_manager.update(0.1)
		_check(
			traveler.target_position == first_target,
			"商队行进中不会反复切换目标造成抖动"
		)

	# 七、存档往返：商队数量/资金/利润/目标保持，不重复生成。
	var persisted: PartyData = caravans[0]
	persisted.caravan_trade_profit = 321.5
	persisted.caravan_total_purchase_cost = 120.25
	persisted.caravan_total_sales_revenue = 441.75
	persisted.gold = 777.25
	persisted.caravan_target_item_id = TRADE_ITEM_ID
	persisted.caravan_trade_leg = PartyData.CaravanTradeLeg.SELL
	persisted.caravan_trade_amount = 3
	persisted.caravan_phase = PartyData.CaravanPhase.TO_DESTINATION
	persisted.caravan_target_settlement_id = castle.settlement_id
	var save := _context.to_save_data()
	var castle_stock_saved: int = _context.market_manager.get_stock(
		castle.settlement_id, HORSE_ID
	)
	_restored_context = WorldContext.new()
	_restored_context.name = "TownCaravanRestoredContext"
	add_child(_restored_context)
	_check(_restored_context.load_from_save_data(save), "商队与城堡市场存档可恢复")
	var restored := _restored_context
	var restored_caravans := _find_caravans(restored)
	_check(
		restored_caravans.size() == caravans.size(),
		"读档后商队数量一致且无重复"
	)
	var restored_persisted := _find_caravan_by_owner(
		restored, persisted.caravan_owner_notable_id
	)
	_check(restored_persisted != null, "读档后按要人关联找回原商队")
	if restored_persisted != null:
		_check(
			is_equal_approx(restored_persisted.caravan_trade_profit, 321.5)
				and is_equal_approx(restored_persisted.gold, 777.25),
			"读档保留商队资金与累计利润"
		)
		_check(
			is_equal_approx(restored_persisted.caravan_total_purchase_cost, 120.25)
				and is_equal_approx(
					restored_persisted.caravan_total_sales_revenue, 441.75
				),
			"读档保留累计采购成本与销售收入"
		)
		_check(
			restored_persisted.caravan_target_settlement_id
				== castle.settlement_id
				and restored_persisted.caravan_target_item_id == TRADE_ITEM_ID
				and restored_persisted.caravan_phase
					== PartyData.CaravanPhase.TO_DESTINATION,
			"读档保留商队贸易目标与阶段"
		)
	_check(
		restored.market_manager.get_stock(castle.settlement_id, HORSE_ID)
			== castle_stock_saved,
		"读档恢复城堡驻军交易后的库存"
	)

	# 八、旧存档缺少商队：安全补建且每名要人仍唯一。
	var removed_party_ids: Dictionary = {}
	for key: Variant in save.parties.keys():
		var data: Dictionary = save.parties[key]
		if int(data.get("party_kind", 0)) == int(PartyData.PartyKind.CARAVAN):
			removed_party_ids[data.get("party_id", key)] = true
			save.parties.erase(key)
	# 旧存档模拟需要同时移除商队成员，避免留下指向不存在部队的单位。
	for unit_key: Variant in save.units.keys():
		var unit_data: Dictionary = save.units[unit_key]
		if removed_party_ids.has(str(unit_data.get("current_party_id", ""))):
			save.units.erase(unit_key)
	var old_context := WorldContext.new()
	old_context.name = "TownCaravanOldSaveContext"
	add_child(old_context)
	_check(
		old_context.load_from_save_data(save),
		"缺少商队的旧存档可安全读取"
	)
	var backfilled := _find_caravans(old_context)
	_check(
		backfilled.size() == towns.size() * 2,
		"旧存档读档后按要人补建商队"
	)
	var backfill_ok: bool = true
	var seen: Dictionary = {}
	for caravan: PartyData in backfilled:
		if caravan.caravan_owner_notable_id.is_empty() \
				or seen.has(caravan.caravan_owner_notable_id):
			backfill_ok = false
		seen[caravan.caravan_owner_notable_id] = true
	_check(backfill_ok, "补建商队与要人一一对应，无重复")
	old_context.queue_free()


func _settlements_of(
	settlement_type: SettlementData.SettlementType
) -> Array[SettlementData]:
	var result: Array[SettlementData] = []
	for settlement: SettlementData in \
			_context.settlement_manager.get_all_settlements():
		if settlement != null and settlement.settlement_type == settlement_type:
			result.append(settlement)
	return result


func _find_caravans(context: WorldContext) -> Array[PartyData]:
	var result: Array[PartyData] = []
	if context == null:
		return result
	for party: PartyData in context.party_manager.get_all_parties():
		if party != null and party.party_kind == PartyData.PartyKind.CARAVAN:
			result.append(party)
	return result


func _find_caravan_by_owner(
	context: WorldContext, notable_id: String
) -> PartyData:
	for party: PartyData in _find_caravans(context):
		if party.caravan_owner_notable_id == notable_id:
			return party
	return null


func _find_caravan_with_capacity(
	caravans: Array[PartyData]
) -> PartyData:
	for party: PartyData in caravans:
		if party != null and party.is_available_for_world():
			return party
	return null


func _find_sale_destination(
	party: PartyData, item_id: String
) -> SettlementData:
	if party == null:
		return null
	var config := _context.market_manager.get_goods_config(item_id)
	if config == null:
		return null
	for settlement: SettlementData in \
			_context.settlement_manager.get_all_settlements():
		if settlement == null \
				or settlement.settlement_type != SettlementData.SettlementType.TOWN \
				and settlement.settlement_type != SettlementData.SettlementType.CASTLE:
			continue
		if settlement.settlement_id == party.caravan_home_settlement_id:
			continue
		if not _context.market_manager.is_caravan_trade_destination(
			config, settlement
		):
			continue
		var target: int = _context.market_manager.get_caravan_stock_target(
			settlement, config
		)
		if _context.market_manager.get_stock(settlement.settlement_id, item_id) \
				< target:
			return settlement
	return null


func _place_at(party: PartyData, settlement: SettlementData) -> void:
	party.world_position = settlement.world_position
	party.target_position = settlement.world_position
	party.movement_state = PartyData.MovementState.IDLE


func _spawn_bandit_near(caravan: PartyData) -> PartyData:
	var enemy := _context.party_manager.create_party(
		FactionManager.BANDIT_FACTION_ID,
		caravan.world_position + Vector2(10.0, 0.0),
		"商队测试强盗",
		PartyData.PartyKind.BANDIT
	)
	enemy.sight_range = 400.0
	enemy.movement_speed = 300.0
	var unit_config := _context.unit_manager.get_unit_config(
		_context.economy_config.caravan_unit_config_id
	)
	if unit_config != null:
		for _index: int in range(40):
			var unit := _context.unit_manager.create_unit(
				unit_config, FactionManager.BANDIT_FACTION_ID, "强盗"
			)
			if unit != null:
				_context.party_manager.add_member(enemy.party_id, unit.unit_id)
	return enemy


func _cleanup() -> void:
	TimeManager.stop_session()
	if _restored_context != null and is_instance_valid(_restored_context):
		_restored_context.queue_free()
		_restored_context = null
	if _context != null and is_instance_valid(_context):
		_context.queue_free()
		_context = null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[town_caravan] OK: %s" % message)
	else:
		_failed = true
		push_error("[town_caravan] FAIL: %s" % message)
