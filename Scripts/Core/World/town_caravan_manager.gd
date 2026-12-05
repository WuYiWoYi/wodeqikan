class_name TownCaravanManager
extends RefCounted
## 城镇要人商队：生成、阵营归属、生存逃离与跨城镇/城堡贸易 AI。
##
## 商队是普通 PartyData（PartyKind.CARAVAN），复用现有移动、视野、遭遇、
## 补给与存档架构；本管理器只负责低频贸易决策与买卖结算，不新建移动系统。
##
## 交易资金使用 PartyData.gold，与要人个人金币、玩家金币、家族金库完全分离；
## 贸易利润只累计记录到商队自身（通过 notable_id 关联），不发放给要人。

const UNIT_TIER_POWER: Dictionary = {1: 1.0, 2: 2.0, 3: 4.0}
const FIELD_POWER_ADVANTAGE: float = 8.0
const ARRIVAL_RADIUS: float = 26.0
## 目的地附近出现满足兵力差的敌军时，视为路线不安全。
const ROUTE_THREAT_RADIUS: float = 360.0
## 没有可用机会时的重新评估间隔（世界秒）。
const IDLE_RETRY_MIN_SECONDS: float = 20.0
const IDLE_RETRY_MAX_SECONDS: float = 45.0

var _party_manager: PartyManager = null
var _settlement_manager: SettlementManager = null
var _market_manager: MarketManager = null
var _world_map_manager: WorldMapManager = null
var _vision_manager: VisionManager = null
var _unit_manager: UnitManager = null
var _faction_manager: FactionManager = null
var _config: SettlementEconomyConfig = null
var _appearance_config: AppearanceConfig = null

## { party_id: threat_party_id }：当前逃离中的威胁，运行时状态。
var _flee_threat: Dictionary = {}
var _power_cache: Dictionary = {}
## { party_id: world_seconds }：下一次允许低频重评估的时间。
var _decision_due: Dictionary = {}
## { party_id: settlement_id }：本轮买入计划对应的预期售出地点（运行时）。
var _planned_destination: Dictionary = {}
## { party_id: int }：本轮买入计划数量（运行时）。
var _planned_quantity: Dictionary = {}
## { party_id: {village...} }：仅用于调试/测试的索引。
var _known_caravans: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func setup(
	party_manager: PartyManager,
	settlement_manager: SettlementManager,
	market_manager: MarketManager,
	world_map_manager: WorldMapManager,
	vision_manager: VisionManager,
	unit_manager: UnitManager,
	config: SettlementEconomyConfig,
	appearance_config: AppearanceConfig = null,
	faction_manager: FactionManager = null
) -> void:
	_party_manager = party_manager
	_settlement_manager = settlement_manager
	_market_manager = market_manager
	_world_map_manager = world_map_manager
	_vision_manager = vision_manager
	_unit_manager = unit_manager
	_faction_manager = faction_manager
	_config = config
	_appearance_config = appearance_config
	_rng.randomize()


## 新世界与读档后调用：为每名存活城镇要人补建一支商队。
## 已存在（按稳定 notable_id 关联）的商队保留位置、资金、货物与贸易状态，
## 不会因场景切换或重复初始化而重复生成。旧存档缺少商队时安全补建。
func ensure_caravans(_initial_new_game: bool = false) -> void:
	if _party_manager == null or _settlement_manager == null \
			or _config == null:
		return
	_known_caravans.clear()
	for party: PartyData in _party_manager.get_all_parties():
		if _is_caravan(party) and not party.caravan_owner_notable_id.is_empty():
			_known_caravans[party.party_id] = {
				"notable_id": party.caravan_owner_notable_id,
				"settlement_id": party.caravan_home_settlement_id,
			}
	for settlement: SettlementData in \
			_settlement_manager.get_all_settlements():
		if settlement == null or settlement.is_destroyed():
			continue
		if settlement.settlement_type != SettlementData.SettlementType.TOWN:
			continue
		for notable: SettlementNotableData in [
			settlement.town_merchant, settlement.town_blacksmith
		]:
			if notable == null or not notable.alive \
					or notable.notable_id.is_empty():
				continue
			if _find_caravan_for_notable(notable.notable_id) != null:
				continue
			_create_caravan(settlement, notable)


## 由 WorldSimulation 每个世界 tick 调用；只做低成本状态检查，
## 全量价格比较仅在到达/完成交易后的低频评估中发生。
func update(_world_delta: float) -> void:
	if _party_manager == null or _config == null:
		return
	_power_cache.clear()
	var now: float = TimeManager.world_elapsed_seconds
	for party: PartyData in _party_manager.get_all_parties():
		if not _is_caravan(party):
			continue
		if not party.is_available_for_world():
			continue
		_known_caravans[party.party_id] = {
			"notable_id": party.caravan_owner_notable_id,
			"settlement_id": party.caravan_home_settlement_id,
		}
		if _try_flee(party):
			continue
		_tick_caravan(party, now)


# ---------------------------------------------------------------------------
# 状态机
# ---------------------------------------------------------------------------


func _tick_caravan(party: PartyData, now: float) -> void:
	var target := _settlement(party.caravan_target_settlement_id)
	match party.caravan_phase:
		PartyData.CaravanPhase.TO_DESTINATION:
			if target == null:
				_abort_trip(party, now)
				return
			if _is_at(party, target):
				_arrive(party, target, now)
				return
			# 读档/被阻挡后恢复目标；不在每次更新时重新选点。
			if party.movement_state != PartyData.MovementState.MOVING:
				_send_to(party, target)
		PartyData.CaravanPhase.TRADING:
			# TRADING 不跨 tick 持久；读档遇到时按空闲重新评估。
			_abort_trip(party, now)
		_:
			# AT_VILLAGE / RETURNING 均视为待命：先卖出已有货物，再找下一趟。
			if _has_trade_cargo(party):
				if _choose_sale_destination(party):
					return
			if _decision_ready(party, now):
				_evaluate_new_trip(party, now)


func _arrive(party: PartyData, target: SettlementData, now: float) -> void:
	if _world_map_manager != null:
		_world_map_manager.stop_party(party.party_id)
	if party.caravan_trade_leg == PartyData.CaravanTradeLeg.BUY:
		_execute_buy(party, target, now)
	else:
		_execute_sell(party, target, now)


func _abort_trip(party: PartyData, now: float) -> void:
	party.caravan_phase = PartyData.CaravanPhase.AT_VILLAGE
	party.movement_state = PartyData.MovementState.IDLE
	party.caravan_target_settlement_id = ""
	if _world_map_manager != null:
		_world_map_manager.stop_party(party.party_id)
	_set_decision_delay(party, now)


func _evaluate_new_trip(party: PartyData, now: float) -> void:
	var best := _find_best_trade(party)
	if best.is_empty():
		_set_decision_delay(
			party, now, IDLE_RETRY_MIN_SECONDS, IDLE_RETRY_MAX_SECONDS
		)
		return
	var source := _settlement(str(best.get("source_id", "")))
	if source == null:
		_set_decision_delay(
			party, now, IDLE_RETRY_MIN_SECONDS, IDLE_RETRY_MAX_SECONDS
		)
		return
	party.caravan_target_item_id = str(best.get("item_id", ""))
	party.caravan_trade_leg = PartyData.CaravanTradeLeg.BUY
	party.caravan_target_settlement_id = source.settlement_id
	party.caravan_phase = PartyData.CaravanPhase.TO_DESTINATION
	_planned_destination[party.party_id] = str(best.get("dest_id", ""))
	_planned_quantity[party.party_id] = int(best.get("quantity", 0))
	if _is_at(party, source):
		if _world_map_manager != null:
			_world_map_manager.stop_party(party.party_id)
	else:
		_send_to(party, source)


func _execute_buy(
	party: PartyData, source: SettlementData, now: float
) -> void:
	var item_id: String = party.caravan_target_item_id
	var config := _market_manager.get_goods_config(item_id) \
		if _market_manager != null else null
	if config == null:
		_abort_trip(party, now)
		return
	var buy_price: float = _market_manager.get_buy_price(
		source.settlement_id, item_id
	)
	if buy_price <= 0.0:
		_abort_trip(party, now)
		return
	var quantity: int = _buyable_quantity(party, source, item_id, buy_price)
	if quantity <= 0:
		_abort_trip(party, now)
		return
	var result: Dictionary = _market_manager.execute_npc_trade(
		source.settlement_id, {item_id: quantity}, {}, party
	)
	if not bool(result.get("success", false)):
		_abort_trip(party, now)
		return
	var bought: int = int(
		(result.get("purchased_items", {}) as Dictionary).get(item_id, 0)
	)
	if bought <= 0:
		_abort_trip(party, now)
		return
	party.caravan_trip_cost = GoldUtils.normalize(
		float(result.get("purchase_total", 0.0))
	)
	party.caravan_total_purchase_cost = GoldUtils.normalize(
		party.caravan_total_purchase_cost + party.caravan_trip_cost
	)
	party.caravan_trade_amount = bought
	party.caravan_trade_leg = PartyData.CaravanTradeLeg.SELL
	# 战马等载具货物会持续消耗草料；购买后立刻补足自身安全储备。
	if MountInstanceData.is_mount_item(item_id):
		_ensure_fodder_reserve(party, source)
	if not _choose_sale_destination(party, source.settlement_id):
		# 暂时卖不出去：保留货物，稍后重试，不重复买入。
		party.caravan_phase = PartyData.CaravanPhase.AT_VILLAGE
		party.caravan_target_settlement_id = ""
		_set_decision_delay(
			party, now, IDLE_RETRY_MIN_SECONDS, IDLE_RETRY_MAX_SECONDS
		)


func _execute_sell(
	party: PartyData, destination: SettlementData, now: float
) -> void:
	var item_id: String = party.caravan_target_item_id
	if item_id.is_empty() or party.caravan_trade_amount <= 0:
		_abort_trip(party, now)
		return
	var config := _market_manager.get_goods_config(item_id) \
		if _market_manager != null else null
	if config == null:
		_abort_trip(party, now)
		return
	var sellable: int = mini(
		_sellable_count(party, item_id), _demand_at(destination, config)
	)
	if sellable <= 0:
		# 目的地已无需求；尝试其他地点，否则等待。
		if not _choose_sale_destination(party):
			party.caravan_phase = PartyData.CaravanPhase.AT_VILLAGE
			party.caravan_target_settlement_id = ""
			_set_decision_delay(
				party, now, IDLE_RETRY_MIN_SECONDS, IDLE_RETRY_MAX_SECONDS
			)
		return
	var amount_before: int = party.caravan_trade_amount
	var cost_before: float = party.caravan_trip_cost
	var result: Dictionary = _market_manager.execute_npc_trade(
		destination.settlement_id, {}, {item_id: sellable}, party,
		"", [], [], [], [], MarketManager.PriceProfile.CARAVAN
	)
	if not bool(result.get("success", false)):
		_abort_trip(party, now)
		return
	var sold: int = int(
		(result.get("sold_items", {}) as Dictionary).get(item_id, 0)
	)
	if sold <= 0:
		_abort_trip(party, now)
		return
	var sale_total: float = float(result.get("sale_total", 0.0))
	var cost_part: float = 0.0
	if amount_before > 0:
		cost_part = cost_before * float(sold) / float(amount_before)
	party.caravan_trip_cost = GoldUtils.normalize(
		maxf(0.0, cost_before - cost_part)
	)
	party.caravan_trade_amount = maxi(0, amount_before - sold)
	var profit: float = GoldUtils.normalize(sale_total - cost_part)
	# 只累计记录，不发放给要人个人金币；负数亏损同样如实记录。
	party.caravan_total_sales_revenue = GoldUtils.normalize(
		party.caravan_total_sales_revenue + sale_total
	)
	party.caravan_trade_profit = GoldUtils.normalize(
		party.caravan_trade_profit + profit
	)
	if party.caravan_trade_amount <= 0:
		party.caravan_target_item_id = ""
		party.caravan_trip_cost = 0.0
		party.caravan_trade_amount = 0
		party.caravan_phase = PartyData.CaravanPhase.AT_VILLAGE
		party.caravan_target_settlement_id = ""
		_set_decision_delay(party, now)
	elif not _choose_sale_destination(party):
		party.caravan_phase = PartyData.CaravanPhase.AT_VILLAGE
		party.caravan_target_settlement_id = ""
		_set_decision_delay(
			party, now, IDLE_RETRY_MIN_SECONDS, IDLE_RETRY_MAX_SECONDS
		)


# ---------------------------------------------------------------------------
# 贸易机会搜索
# ---------------------------------------------------------------------------


## 返回 {source_id, dest_id, item_id, quantity, profit}；没有合理机会时为空。
func _find_best_trade(party: PartyData) -> Dictionary:
	var best: Dictionary = {}
	var capacity_space: int = _capacity_space(party)
	if capacity_space <= 0:
		return best
	for source: SettlementData in _market_settlements():
		for config: MarketGoodsConfig in \
				_market_manager.get_goods_configs_for_settlement(
					source.settlement_id
				):
			var item_id: String = config.item_id
			if not _is_trade_item_allowed(party, source, config):
				continue
			var buy_price: float = _market_manager.get_buy_price(
				source.settlement_id, item_id
			)
			if buy_price <= 0.0:
				continue
			var source_stock: int = _market_manager.get_stock(
				source.settlement_id, item_id
			)
			if source_stock <= 0:
				continue
			var affordable: int = int(floor(float(party.gold) / buy_price))
			if affordable <= 0:
				continue
			var candidate := _best_destination_for(
				party, item_id, buy_price, source.settlement_id
			)
			if candidate.is_empty():
				continue
			var dest := _settlement(str(candidate.get("dest_id", "")))
			if dest == null:
				continue
			var quantity: int = mini(
				mini(source_stock, affordable),
				mini(capacity_space, int(candidate.get("capacity", 0)))
			)
			if quantity <= 0:
				continue
			var unit_profit: float = float(candidate.get("unit_price", 0.0)) \
				- buy_price
			if unit_profit < _config.town_caravan_min_unit_profit:
				continue
			var trip_profit: float = unit_profit * float(quantity)
			if trip_profit < _config.town_caravan_min_trip_profit:
				continue
			if best.is_empty() \
					or trip_profit > float(best.get("profit", -INF)):
				best = {
					"source_id": source.settlement_id,
					"dest_id": dest.settlement_id,
					"item_id": item_id,
					"quantity": quantity,
					"profit": trip_profit,
				}
	return best


## 在城镇/城堡中寻找该商品当前收购价最高且仍有需求的地点。
func _best_destination_for(
	party: PartyData, item_id: String, buy_price: float, source_id: String
) -> Dictionary:
	var best: Dictionary = {}
	for dest: SettlementData in _market_settlements():
		if dest.settlement_id == source_id:
			continue
		if dest.settlement_type != SettlementData.SettlementType.TOWN \
				and dest.settlement_type != SettlementData.SettlementType.CASTLE:
			continue
		var config := _market_manager.get_goods_config(item_id)
		if config == null \
				or not _market_manager.is_caravan_trade_destination(config, dest):
			continue
		var unit_price: float = _market_manager.get_caravan_sell_price(
			dest.settlement_id, item_id
		)
		if unit_price <= buy_price:
			continue
		var capacity: int = _demand_at(dest, config)
		if capacity <= 0:
			continue
		if _is_route_threatened(party, dest):
			continue
		if best.is_empty() or unit_price > float(best.get("unit_price", 0.0)):
			best = {
				"dest_id": dest.settlement_id,
				"unit_price": unit_price,
				"capacity": capacity,
			}
	return best


## 为当前已买入的货物选择售出地点；返回 true 表示已设置新目标。
func _choose_sale_destination(
	party: PartyData, exclude_settlement_id: String = ""
) -> bool:
	var item_id: String = party.caravan_target_item_id
	if item_id.is_empty():
		return false
	var best: Dictionary = {}
	for dest: SettlementData in _market_settlements():
		if dest.settlement_type != SettlementData.SettlementType.TOWN \
				and dest.settlement_type != SettlementData.SettlementType.CASTLE:
			continue
		# 刚买入的货源不能作为本轮售出点，避免原地买卖亏损或抖动。
		if not exclude_settlement_id.is_empty() \
				and dest.settlement_id == exclude_settlement_id:
			continue
		var config := _market_manager.get_goods_config(item_id)
		if config == null \
				or not _market_manager.is_caravan_trade_destination(config, dest):
			continue
		var capacity: int = _demand_at(dest, config)
		if capacity <= 0:
			continue
		var price: float = _market_manager.get_caravan_sell_price(
			dest.settlement_id, item_id
		)
		if price <= 0.0:
			continue
		if _is_route_threatened(party, dest):
			continue
		if best.is_empty() or price > float(best.get("price", 0.0)):
			best = {"dest_id": dest.settlement_id, "price": price}
	if best.is_empty():
		return false
	var destination := _settlement(str(best.get("dest_id", "")))
	if destination == null:
		return false
	party.caravan_trade_leg = PartyData.CaravanTradeLeg.SELL
	party.caravan_phase = PartyData.CaravanPhase.TO_DESTINATION
	party.caravan_target_settlement_id = destination.settlement_id
	if _is_at(party, destination):
		if _world_map_manager != null:
			_world_map_manager.stop_party(party.party_id)
	else:
		_send_to(party, destination)
	return true


func _buyable_quantity(
	party: PartyData, source: SettlementData, item_id: String, buy_price: float
) -> int:
	if buy_price <= 0.0:
		return 0
	var stock: int = _market_manager.get_stock(source.settlement_id, item_id)
	var affordable: int = int(floor(float(party.gold) / buy_price))
	var planned: int = int(_planned_quantity.get(party.party_id, 0))
	var quantity: int = mini(
		mini(stock, affordable), _capacity_space(party)
	)
	if planned > 0:
		quantity = mini(quantity, planned)
	return maxi(0, quantity)


func _is_trade_item_allowed(
	_party: PartyData, source: SettlementData, config: MarketGoodsConfig
) -> bool:
	if config == null or not config.is_tradeable:
		return false
	if not _is_food_or_fodder(config.item_id):
		return true
	# 食物/草料只有在货源特别充足时才允许贸易；商队自身储备由
	# _sellable_count() 在卖出时再次扣除，绝不卖掉维持生存的部分。
	var stock: int = _market_manager.get_stock(
		source.settlement_id, config.item_id
	)
	return stock >= _config.town_caravan_food_min_source_stock


func _is_food_or_fodder(item_id: String) -> bool:
	return item_id == SupplyManager.BREAD_ID \
		or item_id == SupplyManager.FODDER_ID


func _demand_at(
	settlement: SettlementData, config: MarketGoodsConfig
) -> int:
	if settlement == null or config == null or _market_manager == null:
		return 0
	var target: int = _market_manager.get_caravan_stock_target(
		settlement, config
	)
	var stock: int = _market_manager.get_stock(
		settlement.settlement_id, config.item_id
	)
	return maxi(0, target - stock)


func _capacity_space(party: PartyData) -> int:
	if _config == null:
		return 0
	return maxi(0, _config.town_caravan_capacity - _cargo_count(party))


func _cargo_count(party: PartyData) -> int:
	if party == null:
		return 0
	var total: int = 0
	for key: Variant in party.inventory_data.stackable_counts.keys():
		var item_id: String = str(key)
		if _is_food_or_fodder(item_id):
			continue
		total += maxi(0, int(
			party.inventory_data.stackable_counts.get(key, 0)
		))
	total += maxi(0, party.get_mount_count(""))
	total += maxi(0, party.inventory_data.get_item_instance_count(""))
	# 超出安全储备的食物/草料才计入货物容量。
	total += maxi(
		0,
		party.get_item_count(SupplyManager.BREAD_ID) - _bread_reserve(party)
	)
	total += maxi(
		0,
		party.get_item_count(SupplyManager.FODDER_ID) - _fodder_reserve(party)
	)
	return total


func _sellable_count(party: PartyData, item_id: String) -> int:
	var count: int = party.get_item_count(item_id) if party != null else 0
	if item_id == SupplyManager.BREAD_ID:
		return maxi(0, count - _bread_reserve(party))
	if item_id == SupplyManager.FODDER_ID:
		return maxi(0, count - _fodder_reserve(party))
	return maxi(0, count)


func _bread_reserve(party: PartyData) -> int:
	if party == null or _config == null:
		return 0
	return party.member_unit_ids.size() * _config.town_caravan_food_reserve_days


func _fodder_reserve(party: PartyData) -> int:
	if party == null or _config == null:
		return 0
	return party.get_mount_count("") \
		* _config.town_caravan_food_reserve_days


## 购买战马等载具货物后，从同一货源补足自身草料安全储备。
func _ensure_fodder_reserve(
	party: PartyData, source: SettlementData
) -> void:
	if _market_manager == null or party == null or source == null:
		return
	var needed: int = _fodder_reserve(party) \
		- party.get_item_count(SupplyManager.FODDER_ID)
	if needed <= 0:
		return
	var stock: int = _market_manager.get_stock(
		source.settlement_id, SupplyManager.FODDER_ID
	)
	var price: float = _market_manager.get_buy_price(
		source.settlement_id, SupplyManager.FODDER_ID
	)
	if stock <= 0 or price <= 0.0:
		return
	var affordable: int = int(floor(float(party.gold) / price))
	var quantity: int = mini(mini(needed, stock), affordable)
	if quantity <= 0:
		return
	_market_manager.execute_npc_trade(
		source.settlement_id, {SupplyManager.FODDER_ID: quantity}, {}, party
	)


func _has_trade_cargo(party: PartyData) -> bool:
	if party == null or party.caravan_target_item_id.is_empty():
		return false
	if _market_manager == null:
		return false
	if _market_manager.get_goods_config(party.caravan_target_item_id) == null:
		return false
	return _sellable_count(party, party.caravan_target_item_id) > 0


# ---------------------------------------------------------------------------
# 生存：逃离强敌
# ---------------------------------------------------------------------------


func _try_flee(party: PartyData) -> bool:
	if _vision_manager == null:
		return false
	var threat := _find_strongest_flee_threat(party)
	if threat == null:
		if _flee_threat.erase(party.party_id):
			_resume_target(party)
		return false
	var previous: String = str(_flee_threat.get(party.party_id, ""))
	if previous != threat.party_id \
			or party.movement_state != PartyData.MovementState.MOVING:
		var away: Vector2 = party.world_position - threat.world_position
		if away.length_squared() < 0.0001:
			away = Vector2.LEFT
		away = away.normalized()
		var flee_target: Vector2 = party.world_position + away * 260.0
		var home := _settlement(party.caravan_home_settlement_id)
		if _world_map_manager != null \
				and not _world_map_manager.is_passable_position(flee_target) \
				and home != null:
			flee_target = home.world_position
		if _world_map_manager != null:
			_world_map_manager.set_party_target(
				party.party_id, flee_target
			)
	_flee_threat[party.party_id] = threat.party_id
	return true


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
		var distance: float = party.world_position.distance_to(
			enemy.world_position
		)
		if power > best_power or (is_equal_approx(power, best_power) \
				and distance < best_distance):
			best = enemy
			best_power = power
			best_distance = distance
	return best


func _resume_target(party: PartyData) -> void:
	if party == null or _world_map_manager == null:
		return
	if party.caravan_phase != PartyData.CaravanPhase.TO_DESTINATION:
		return
	var target := _settlement(party.caravan_target_settlement_id)
	if target != null and not _is_at(party, target):
		_send_to(party, target)


## 复用现有加权兵力口径；商队不主动追击，只用于判断是否需要逃离。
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


## 只在决策阶段使用的粗略路线安全判断：目的地附近存在明显更强的敌军则跳过。
func _is_route_threatened(
	party: PartyData, destination: SettlementData
) -> bool:
	if party == null or destination == null or _party_manager == null:
		return false
	var own_power: float = _party_power(party)
	var faction_manager := _faction_manager
	for other: PartyData in _party_manager.get_all_parties():
		if other == null or other.party_id == party.party_id:
			continue
		if not other.is_available_for_world():
			continue
		if other.world_position.distance_to(destination.world_position) \
				> ROUTE_THREAT_RADIUS:
			continue
		if _party_power(other) < own_power + FIELD_POWER_ADVANTAGE:
			continue
		if faction_manager == null:
			continue
		if faction_manager.get_party_relation(
			party.party_id, other.party_id
		) == FactionManager.Relation.HOSTILE:
			return true
	return false


# ---------------------------------------------------------------------------
# 生成与查询
# ---------------------------------------------------------------------------


func _create_caravan(
	town: SettlementData, notable: SettlementNotableData
) -> void:
	var display: String = notable.display_name.strip_edges()
	if display.is_empty():
		display = "城镇要人"
	var party_name: String = "%s的商队" % display
	# 同城两支商队用微小偏移避免完全重叠，仍位于城镇内部判定半径内。
	var offset := Vector2(8.0, 0.0) if notable.is_merchant() \
		else Vector2(-8.0, 0.0)
	var party := _party_manager.create_party(
		FactionManager.LOCAL_FACTION_ID,
		town.world_position + offset,
		party_name,
		PartyData.PartyKind.CARAVAN
	)
	if party == null:
		return
	party.control_type = PartyData.ControlType.AI
	party.caravan_type = PartyData.CaravanType.TOWN_NOTABLE
	party.caravan_owner_notable_id = notable.notable_id
	party.caravan_home_settlement_id = town.settlement_id
	party.caravan_owner_family_id = ""
	party.caravan_target_item_id = ""
	party.caravan_trade_leg = PartyData.CaravanTradeLeg.BUY
	party.caravan_trip_cost = 0.0
	party.caravan_trade_amount = 0
	party.caravan_total_purchase_cost = 0.0
	party.caravan_total_sales_revenue = 0.0
	party.caravan_trade_profit = 0.0
	party.caravan_phase = PartyData.CaravanPhase.AT_VILLAGE
	party.caravan_target_settlement_id = ""
	party.movement_speed = _config.town_caravan_move_speed
	party.sight_range = _config.town_caravan_sight_range
	party.ai_type = PartyData.PartyAIType.NONE
	var initial_gold: float = GoldUtils.normalize(
		_config.town_caravan_initial_gold
	)
	party.gold = initial_gold
	party.caravan_initial_gold = initial_gold

	if _unit_manager != null:
		var unit_config := _unit_manager.get_unit_config(
			_config.caravan_unit_config_id
		)
		if unit_config != null:
			var count: int = _rng.randi_range(
				_config.town_caravan_member_min,
				_config.town_caravan_member_max
			)
			for _index: int in range(count):
				var unit := _unit_manager.create_unit(
					unit_config, party.faction_id, "商队成员"
				)
				if unit == null:
					continue
				UnitAppearance.ensure_villager_random(
					unit, _appearance_config
				)
				if _party_manager.add_member(
					party.party_id, unit.unit_id
				) and party.leader_unit_id.is_empty():
					party.leader_unit_id = unit.unit_id
	# 初始口粮按成员数预留安全天数；草料随后续载具货物动态补足。
	party.add_item(
		SupplyManager.BREAD_ID,
		party.member_unit_ids.size() * _config.town_caravan_food_reserve_days
	)
	party.add_item(
		SupplyManager.FODDER_ID,
		_config.town_caravan_food_reserve_days * 2
	)
	_known_caravans[party.party_id] = {
		"notable_id": notable.notable_id,
		"settlement_id": town.settlement_id,
	}
	_set_decision_delay(
		party, TimeManager.world_elapsed_seconds,
		0.0, _config.town_caravan_decision_max_seconds
	)


func _find_caravan_for_notable(notable_id: String) -> PartyData:
	if _party_manager == null or notable_id.is_empty():
		return null
	for party: PartyData in _party_manager.get_all_parties():
		if _is_caravan(party) \
				and party.caravan_owner_notable_id == notable_id:
			return party
	return null


func _is_caravan(party: PartyData) -> bool:
	return party != null and party.party_kind == PartyData.PartyKind.CARAVAN


func _market_settlements() -> Array[SettlementData]:
	var result: Array[SettlementData] = []
	if _settlement_manager == null or _market_manager == null:
		return result
	for settlement: SettlementData in \
			_settlement_manager.get_all_settlements():
		if settlement == null or settlement.is_destroyed():
			continue
		if not _market_manager.is_market_settlement(settlement):
			continue
		result.append(settlement)
	return result


func _settlement(settlement_id: String) -> SettlementData:
	if settlement_id.is_empty() or _settlement_manager == null:
		return null
	return _settlement_manager.get_settlement(settlement_id)


func _is_at(party: PartyData, settlement: SettlementData) -> bool:
	return party != null and settlement != null \
		and party.world_position.distance_to(
			settlement.world_position
		) <= ARRIVAL_RADIUS + 1.0


func _send_to(party: PartyData, settlement: SettlementData) -> void:
	if _world_map_manager == null or settlement == null:
		return
	_world_map_manager.set_party_target(
		party.party_id, settlement.world_position
	)


func _set_decision_delay(
	party: PartyData, now: float,
	min_seconds: float = -1.0, max_seconds: float = -1.0
) -> void:
	if party == null:
		return
	var lower: float = _config.town_caravan_decision_min_seconds \
		if min_seconds < 0.0 else min_seconds
	var upper: float = _config.town_caravan_decision_max_seconds \
		if max_seconds < 0.0 else max_seconds
	upper = maxf(lower, upper)
	_decision_due[party.party_id] = now + _rng.randf_range(lower, upper)


func _decision_ready(party: PartyData, now: float) -> bool:
	if party == null:
		return false
	return now >= float(_decision_due.get(party.party_id, 0.0))


## 只读查询：某要人通过其商队累计记录的贸易利润（不发放给个人）。
func get_accumulated_profit_for_notable(notable_id: String) -> float:
	var total: float = 0.0
	if _party_manager == null or notable_id.is_empty():
		return total
	for party: PartyData in _party_manager.get_all_parties():
		if _is_caravan(party) \
				and party.caravan_owner_notable_id == notable_id:
			total += party.caravan_trade_profit
	return GoldUtils.normalize(total)


func get_caravan_for_notable(notable_id: String) -> PartyData:
	return _find_caravan_for_notable(notable_id)


## 供测试/调试：当前是否有商队正在逃离。
func is_fleeing(party_id: String) -> bool:
	return _flee_threat.has(party_id)
