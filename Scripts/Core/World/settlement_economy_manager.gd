class_name SettlementEconomyManager
extends RefCounted
## 城镇/城堡存粮、户数与繁荣度的每日结算唯一入口。
##
## 职责边界：
## - 只结算 SettlementData 上的经济字段，不修改所有权、驻军成员或市场商品归属；
## - 村庄没有存粮，只参与户数/繁荣度动态与税收缓存；
## - 村民队伍的粮食到达通过 record_caravan_delivery() 即时入库并计入当日明细；
## - 采邑征召等外部变化通过 record_household_change()/record_prosperity_change()
##   追加到“上次结算以来”的明细，UI 不自行拼凑来源。
##
## 每日顺序（每个地点一次）：生产 → 市场采购 → 驻军消耗 → 繁荣度消耗 →
## 缺粮损失 → 盈余转繁荣度 → 户数变化 → 应用并记录。

var _settlement_manager: SettlementManager = null
var _market_manager: MarketManager = null
var _garrison_manager: GarrisonManager = null
var _world_log_manager: WorldLogManager = null
var _config: SettlementEconomyConfig = null

func setup(
	settlement_manager: SettlementManager,
	market_manager: MarketManager,
	garrison_manager: GarrisonManager,
	config: SettlementEconomyConfig
) -> void:
	_settlement_manager = settlement_manager
	_market_manager = market_manager
	_garrison_manager = garrison_manager
	_config = config


func set_world_log_manager(world_log_manager: WorldLogManager) -> void:
	_world_log_manager = world_log_manager


func get_config() -> SettlementEconomyConfig:
	return _config


## 读档/新世界初始化：补齐存粮容量与“已结算日”默认值。
## 旧存档缺省存粮已在 SettlementData.from_dict 中按城镇/城堡满库存迁移。
func ensure_initialized() -> void:
	if _settlement_manager == null:
		return
	var current_day: int = _current_day()
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement == null:
			continue
		var capacity: float = _config.food_stock_capacity if _config != null else 500.0
		if settlement.food_stock_capacity <= 0.0:
			settlement.food_stock_capacity = capacity
		if settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
			settlement.food_stock = clampf(
				settlement.food_stock, 0.0, settlement.food_stock_capacity
			)
		else:
			settlement.food_stock = 0.0
			settlement.food_procurement_active = false
		# 旧存档没有结算日：以载入当天为起点，避免读档瞬间补算一次。
		if settlement.last_food_settled_day < 0:
			settlement.last_food_settled_day = current_day
		if settlement.tax_income_per_day <= 0.0:
			settlement.tax_income_per_day = TaxCalculator.compute_daily_tax(
				settlement.prosperity,
				_config.tax_per_prosperity_per_day if _config != null else 0.1
			)


## 由 WorldSimulation 每个世界 tick 调用；内部按地点去重，一天只结算一次。
func update_daily() -> void:
	if _settlement_manager == null or _config == null:
		return
	var day: int = _current_day()
	var average_prosperity: float = _average_prosperity()
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement == null or settlement.is_destroyed():
			continue
		if settlement.last_food_settled_day == day:
			continue
		_settle_settlement(settlement, average_prosperity, day)


## 村民队伍粮食到达：1:1 入库（不超过容量），返回实际入库量。
## 已入库的数量同时记入当日明细，daily_change 不再重复加。
## 明细优先按稳定 village_id 记录，避免重名村庄合并；旧调用仍可按名称记录。
func record_caravan_delivery(
	settlement_id: String, village_name: String, amount: float,
	village_id: String = ""
) -> float:
	if _settlement_manager == null or amount <= 0.0:
		return 0.0
	var settlement := _settlement_manager.get_settlement(settlement_id)
	if settlement == null or settlement.is_destroyed() \
			or settlement.settlement_type == SettlementData.SettlementType.VILLAGE:
		return 0.0
	var capacity: float = maxf(settlement.food_stock_capacity, 1.0)
	# 商品数量是整数，入库量也向下取整，避免容量余量带小数时凭空产生粮食。
	var delivered: float = floorf(
		minf(amount, maxf(0.0, capacity - settlement.food_stock))
	)
	if delivered <= 0.0:
		return 0.0
	settlement.food_stock += delivered
	var details: Dictionary = settlement.pending_caravan_deliveries
	var detail_key: String = village_id
	if detail_key.is_empty():
		detail_key = village_name if not village_name.is_empty() else "村民队伍"
	details[detail_key] = float(details.get(detail_key, 0.0)) + delivered
	settlement.pending_caravan_deliveries = details
	_event(settlement_id)
	return delivered


## 立即扣除村庄户数（村民队伍重建消耗）。返回实际扣除量。
## 只由经济管理器写入 households，保证户数单一写者。
func consume_households(
	settlement: SettlementData, source: String, amount: int
) -> int:
	if settlement == null or amount <= 0:
		return 0
	var applied: int = mini(amount, maxi(0, settlement.households))
	if applied <= 0:
		return 0
	settlement.households = maxi(0, settlement.households - applied)
	settlement.pending_household_changes[source] = int(
		settlement.pending_household_changes.get(source, 0)
	) - applied
	_event(settlement.settlement_id)
	return applied


## 采邑征召/袭击等外部变化统一从这里追加，保持单一写入者。
## 只写“待结算”明细，等到下一次日结算再并入日报，
## 避免把上一次结算结果当成新一天的外部变化重复累计。
func record_household_change(
	settlement: SettlementData, source: String, delta: int
) -> void:
	if settlement == null or delta == 0:
		return
	settlement.pending_household_changes[source] = int(
		settlement.pending_household_changes.get(source, 0)
	) + delta
	_event(settlement.settlement_id)


func record_prosperity_change(
	settlement: SettlementData, source: String, delta: float
) -> void:
	if settlement == null or is_zero_approx(delta):
		return
	settlement.pending_prosperity_changes[source] = GoldUtils.normalize(
		float(settlement.pending_prosperity_changes.get(source, 0.0)) + delta
	)
	_event(settlement.settlement_id)


func get_last_food_report(settlement: SettlementData) -> Dictionary:
	if settlement == null:
		return {}
	return settlement.food_report


func _settle_settlement(
	settlement: SettlementData, average_prosperity: float, day: int
) -> void:
	var is_village: bool = (
		settlement.settlement_type == SettlementData.SettlementType.VILLAGE
	)
	var stock_before: float = settlement.food_stock
	var food_report: Dictionary = {
		"household_production": 0.0,
		"caravan": 0.0,
		"caravan_detail": {},
		"market_purchase": 0.0,
		"garrison_consumption": 0.0,
		"prosperity_consumption": 0.0,
		"shortage_households": 0,
		"surplus_to_prosperity": 0.0,
		"overflow": 0.0,
	}
	# 只并入“上次结算以来”由采邑征召等外部系统追加的待结算明细；
	# 上次结算的 daily_change/report 不能再次计入。
	var household_report: Dictionary = \
		settlement.pending_household_changes.duplicate(true)
	var external_household: int = 0
	for value: Variant in household_report.values():
		external_household += int(value)
	var prosperity_report: Dictionary = \
		settlement.pending_prosperity_changes.duplicate(true)
	var external_prosperity: float = 0.0
	for value: Variant in prosperity_report.values():
		external_prosperity += float(value)
	var overflow: float = 0.0

	if not is_village:
		overflow = _apply_food_settlement(settlement, food_report)
		# 村民队伍明细清空：下一日重新累计。
		settlement.pending_caravan_deliveries.clear()

	# 顺序遵循设计：缺粮/盈余先转繁荣度，再由更新后的繁荣度决定户数变化。
	var surplus_gain: float = _apply_prosperity_surplus(
		settlement, overflow, food_report, prosperity_report
	)
	var dynamic_household: int = _apply_household_dynamics(
		settlement,
		average_prosperity,
		household_report,
		int(food_report.get("shortage_households", 0))
	)
	settlement.household_daily_change = external_household + dynamic_household
	settlement.prosperity_daily_change = GoldUtils.normalize(
		external_prosperity + surplus_gain
	)
	settlement.pending_household_changes.clear()
	settlement.pending_prosperity_changes.clear()

	settlement.food_stock_daily_change = 0.0
	if not is_village:
		# stock_before 已包含当天较早到达的村民队伍粮食；补回实际入库量，
		# 面板“（+N）”才是完整日净变化。
		var caravan_added: float = float(
			food_report.get("caravan", 0.0)
		)
		settlement.food_stock_daily_change = (
			settlement.food_stock - stock_before + caravan_added
		)
	food_report["net_change"] = settlement.food_stock_daily_change
	settlement.food_report = food_report
	settlement.household_report = household_report
	settlement.prosperity_report = prosperity_report
	settlement.tax_income_per_day = TaxCalculator.compute_daily_tax(
		settlement.prosperity, _config.tax_per_prosperity_per_day
	)
	settlement.last_food_settled_day = day
	_event(settlement.settlement_id)


func _apply_food_settlement(
	settlement: SettlementData, report: Dictionary
) -> float:
	var capacity: float = maxf(settlement.food_stock_capacity, 1.0)
	var production: float = maxf(
		0.0, float(settlement.households) * _config.food_per_household_per_day
	)
	var caravan_details: Dictionary = settlement.pending_caravan_deliveries
	var caravan_total: float = 0.0
	for value: Variant in caravan_details.values():
		caravan_total += float(value)
	# 采购先于消耗、在当日产出之后判断；采购量已即时写入 food_stock，
	# 因此下面计算可用量时不能再次加 purchase，避免重复计数。
	var purchase: float = _settle_market_purchase(
		settlement, capacity, production
	)
	var garrison_count: int = 0
	if _garrison_manager != null:
		garrison_count = _garrison_manager.get_garrison_count(
			settlement.settlement_id
		)
	var garrison_burn: float = compute_garrison_food_consumption(
		garrison_count, _config
	)
	var prosperity_burn: float = maxf(
		0.0, settlement.prosperity * _config.food_per_prosperity_per_day
	)
	var available: float = settlement.food_stock + production
	var consumption: float = garrison_burn + prosperity_burn
	var net_before_clamp: float = available - consumption
	var shortage: bool = net_before_clamp < 0.0
	settlement.food_stock = clampf(net_before_clamp, 0.0, capacity)

	report["household_production"] = production
	report["caravan"] = caravan_total
	report["caravan_detail"] = caravan_details.duplicate(true)
	report["market_purchase"] = purchase
	report["garrison_consumption"] = garrison_burn
	report["prosperity_consumption"] = prosperity_burn

	if shortage:
		settlement.food_shortage_days += 1
		var loss: int = maxi(
			1, roundi(
				float(settlement.households)
					* _config.food_shortage_household_loss_ratio
			)
		)
		loss = mini(loss, settlement.households)
		# 只记录缺口，由 _apply_household_dynamics 统一应用，
		# 避免在食物结算与户数结算中重复扣减。
		if loss > 0:
			report["shortage_households"] = -loss
	else:
		settlement.food_shortage_days = 0
	# 超出容量的部分不保留，只用于当日“盈余转繁荣度”。
	var overflow: float = maxf(0.0, net_before_clamp - capacity)
	report["overflow"] = overflow
	return overflow


## 只对城镇执行；城堡永远不采购。返回本次从市场实际买入的粮食。
func _settle_market_purchase(
	settlement: SettlementData, capacity: float, production: float
) -> float:
	settlement.food_procurement_active = false
	if settlement.settlement_type != SettlementData.SettlementType.TOWN \
			or _market_manager == null:
		return 0.0
	# 使用“当前库存 + 当日农户产出”判断短缺，符合生产先于采购的结算顺序。
	var projected_stock: float = settlement.food_stock + maxf(0.0, production)
	if projected_stock < _config.food_shortage_threshold:
		settlement.food_procurement_active = true
	if not settlement.food_procurement_active:
		return 0.0
	var wanted: float = minf(
		_config.food_purchase_per_day,
		maxf(0.0, capacity - projected_stock)
	)
	if wanted <= 0.0:
		return 0.0
	var available: int = _market_manager.get_stock(
		settlement.settlement_id, SupplyManager.BREAD_ID
	)
	var amount: int = mini(int(floor(wanted)), maxi(0, available))
	if amount <= 0:
		# 市场暂时无货：保持采购状态，次日继续尝试。
		settlement.food_procurement_active = true
		return 0.0
	if not _market_manager.remove_village_stock(
		settlement.settlement_id, SupplyManager.BREAD_ID, amount
	):
		settlement.food_procurement_active = true
		return 0.0
	settlement.food_stock += float(amount)
	if projected_stock + float(amount) >= capacity:
		settlement.food_procurement_active = false
	return float(amount)


func _apply_household_dynamics(
	settlement: SettlementData,
	average_prosperity: float,
	report: Dictionary,
	shortage_loss: int
) -> int:
	var dynamic_change: int = 0
	if settlement.settlement_type == SettlementData.SettlementType.TOWN \
			or settlement.settlement_type == SettlementData.SettlementType.CASTLE:
		# 城镇/城堡：保留“繁荣度相对当前户数”的偏差增减，
		# 并在同一日结算中追加与村庄一致的自然增长 +1。
		# 自然增长记录独立来源，UI 明细与实际户数使用同一份结算结果。
		var growth: int = _config.household_natural_growth
		var prosperity_dynamic: int = compute_prosperity_household_change(settlement)
		dynamic_change = prosperity_dynamic + growth
		if prosperity_dynamic != 0:
			report["prosperity_dynamic"] = int(
				report.get("prosperity_dynamic", 0)
			) + prosperity_dynamic
		if growth != 0:
			report["natural_growth"] = int(
				report.get("natural_growth", 0)
			) + growth
	else:
		# 村庄保持原有规则：自然增长 + 低繁荣额外流失。
		var growth: int = 0
		var low_loss: int = 0
		var high_prosperity: bool = average_prosperity > 0.0 and (
			settlement.prosperity
				> average_prosperity * _config.household_high_prosperity_factor
		)
		var low_prosperity: bool = average_prosperity > 0.0 and (
			settlement.prosperity
				< average_prosperity * _config.household_low_prosperity_factor
		)
		if not settlement.is_under_siege and not high_prosperity:
			growth = _config.household_natural_growth
		if not settlement.is_under_siege and low_prosperity:
			low_loss = maxi(
				1, roundi(
					float(settlement.households)
						* _config.household_low_prosperity_loss_ratio
				)
			)
			low_loss = mini(low_loss, settlement.households)
		dynamic_change = growth - low_loss
		if growth != 0:
			report["natural_growth"] = int(
				report.get("natural_growth", 0)
			) + growth
		if low_loss > 0:
			report["low_prosperity"] = int(
				report.get("low_prosperity", 0)
			) - low_loss
	var delta: int = dynamic_change + shortage_loss
	if shortage_loss != 0:
		report["shortage"] = int(report.get("shortage", 0)) + shortage_loss
	settlement.households = maxi(0, settlement.households + delta)
	return delta


## 驻军每日粮食消耗：驻军人数 × 每名驻军每天消耗量（默认 1）。
## 城堡与城镇共用；村庄没有驻军，调用方不应传入非零人数。
static func compute_garrison_food_consumption(
	garrison_count: int, config: SettlementEconomyConfig
) -> float:
	if config == null or garrison_count <= 0:
		return 0.0
	return float(garrison_count) * maxf(0.0, config.food_per_garrison_per_day)


## 城镇/城堡每日户数变化：繁荣度高于户数时增长，低于户数时流失。
## 区间为 (0,20%] ±1、(20%,50%] ±2、(50%,100%] ±3、>100% ±5。
## 用交叉相乘比较边界，避免浮点百分比把 20/50/100% 误判到下一档。
static func compute_prosperity_household_change(
	settlement: SettlementData
) -> int:
	if settlement == null:
		return 0
	var households: int = settlement.households
	var prosperity: float = settlement.prosperity
	if households <= 0:
		# 户数为 0 时不能做除法；有繁荣度按最高增长档处理，否则不变。
		return 5 if prosperity > 0.0 else 0
	var difference: float = prosperity - float(households)
	if is_zero_approx(difference):
		return 0
	var magnitude: float = absf(difference) * 100.0
	var household_limit: float = float(households)
	var step: int = 1
	if magnitude > household_limit * 100.0:
		step = 5
	elif magnitude > household_limit * 50.0:
		step = 3
	elif magnitude > household_limit * 20.0:
		step = 2
	return step if difference > 0.0 else -step


func _apply_prosperity_surplus(
	settlement: SettlementData,
	overflow: float,
	food_report: Dictionary,
	prosperity_report: Dictionary
) -> float:
	var gain: float = 0.0
	if overflow > 0.0:
		# 设计口径为一位小数；UI 也按一位小数展示。
		gain = snappedf(
			overflow / _config.food_surplus_prosperity_divisor, 0.1
		)
		settlement.prosperity = clampf(
			settlement.prosperity + gain,
			float(_config.prosperity_min),
			_config.prosperity_max
		)
		food_report["surplus_to_prosperity"] = gain
		prosperity_report["surplus"] = float(
			prosperity_report.get("surplus", 0.0)
		) + gain
	return gain


func _average_prosperity() -> float:
	if _settlement_manager == null:
		return 0.0
	var total: float = 0.0
	var count: int = 0
	for settlement: SettlementData in _settlement_manager.get_all_settlements():
		if settlement == null:
			continue
		total += settlement.prosperity
		count += 1
	return total / float(count) if count > 0 else 0.0


func _current_day() -> int:
	return int(TimeManager.get_date_parts().get("total_days", 0))


func _event(settlement_id: String) -> void:
	EventBus.settlement_economy_settled.emit(settlement_id)
