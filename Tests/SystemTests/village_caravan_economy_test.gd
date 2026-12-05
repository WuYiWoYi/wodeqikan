extends Node
## 村民队伍与领地存粮 L2 测试：
## - 每村恰好一支稳定村民队伍，目的地为其所属城镇/城堡；
## - 城镇/城堡初始满存粮，村庄没有存粮；
## - 税收缓存 = 繁荣度 × 配置税率；
## - 早晨村民队伍从村庄实际库存装货并出发；
## - 存档往返保持村民队伍 ID、阶段与存粮。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . \
##     res://Tests/SystemTests/village_caravan_economy_test.tscn

var _failed: bool = false
var _context: WorldContext = null
var _restored_context: WorldContext = null
var _trade_tip_count: int = 0


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[caravan] 测试失败")
		get_tree().quit(1)
	else:
		print("[caravan] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	if not EventBus.villager_trade_completed.is_connected(
		_on_villager_trade_completed
	):
		EventBus.villager_trade_completed.connect(
			_on_villager_trade_completed
		)

	_context = WorldContext.new()
	_context.name = "VillageCaravanEconomyContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "创建新世界")

	var villages: Array[SettlementData] = []
	for settlement: SettlementData in \
			_context.settlement_manager.get_all_settlements():
		if settlement.settlement_type == SettlementData.SettlementType.VILLAGE:
			villages.append(settlement)
	_check(villages.size() == 36, "存在 36 个村庄")

	var caravans: Array[PartyData] = _find_caravans()
	_check(caravans.size() == villages.size(), "每村恰好一支村民队伍")
	var one_per_village: bool = true
	for village: SettlementData in villages:
		var matches: int = 0
		for caravan: PartyData in caravans:
			if caravan.village_id == village.settlement_id:
				matches += 1
		if matches != 1:
			one_per_village = false
	_check(one_per_village, "每支村民队伍的所属村庄唯一")

	var destination_ok: bool = true
	for caravan: PartyData in caravans:
		var village := _context.settlement_manager.get_settlement(
			caravan.village_id
		)
		if village == null or village.parent_settlement_id.is_empty() \
				or caravan.caravan_target_settlement_id \
					!= village.parent_settlement_id:
			destination_ok = false
	_check(destination_ok, "村民队伍目的地固定为村庄所属城镇/城堡")

	var food_init_ok: bool = true
	for settlement: SettlementData in \
			_context.settlement_manager.get_all_settlements():
		if settlement.settlement_type == SettlementData.SettlementType.VILLAGE:
			if not is_zero_approx(settlement.food_stock):
				food_init_ok = false
		else:
			if not is_equal_approx(
				settlement.food_stock, settlement.food_stock_capacity
			):
				food_init_ok = false
	_check(food_init_ok, "城镇/城堡初始满存粮，村庄无存粮")

	var tax_ok: bool = true
	for settlement: SettlementData in \
			_context.settlement_manager.get_all_settlements():
		var expected: float = TaxCalculator.compute_daily_tax(
			settlement.prosperity,
			_context.economy_config.tax_per_prosperity_per_day
		)
		if not is_equal_approx(settlement.tax_income_per_day, expected):
			tax_ok = false
	_check(tax_ok, "税收缓存按繁荣度与统一税率计算")

	# 早晨：村民队伍从村庄实际库存装货并进入前往阶段。
	# 1 游戏小时 = 2 世界秒，不能按现实 3600 秒换算。
	TimeManager.restore_world_time(
		8.0 * TimeManager.REAL_SECONDS_PER_GAME_HOUR,
		TimeManager.SPEED_PAUSED
	)
	_context.village_caravan_manager.update(0.1)
	var departed: int = 0
	for caravan: PartyData in caravans:
		if caravan.caravan_phase == PartyData.CaravanPhase.TO_DESTINATION:
			departed += 1
	_check(departed > 0, "早晨村民队伍出发前往所属城镇/城堡")
	var loaded_ok: bool = true
	for caravan: PartyData in caravans:
		if caravan.caravan_phase == PartyData.CaravanPhase.TO_DESTINATION \
				and _cargo_count(caravan) <= 0:
			loaded_ok = false
	_check(loaded_ok, "出发村民队伍已从村庄库存装货")

	var saved_ids: Array[String] = []
	for caravan: PartyData in caravans:
		saved_ids.append(caravan.party_id)
	saved_ids.sort()
	var sample_town: SettlementData = null
	for settlement: SettlementData in \
			_context.settlement_manager.get_all_settlements():
		if settlement.settlement_type == SettlementData.SettlementType.TOWN:
			sample_town = settlement
			break
	_check(sample_town != null, "存在用于存粮往返测试的城镇")
	var saved_food: float = sample_town.food_stock if sample_town != null else 0.0

	var save := _context.to_save_data()
	_restored_context = WorldContext.new()
	_restored_context.name = "VillageCaravanRestoredContext"
	add_child(_restored_context)
	_check(_restored_context.load_from_save_data(save), "存档可恢复")
	var restored: WorldContext = _restored_context

	var restored_caravans: Array[PartyData] = _find_caravans_of(restored)
	_check(restored_caravans.size() == saved_ids.size(),
		"读档后村民队伍数量一致")
	var restored_ids: Array[String] = []
	for caravan: PartyData in restored_caravans:
		restored_ids.append(caravan.party_id)
	restored_ids.sort()
	_check(restored_ids == saved_ids, "村民队伍 ID 往返稳定")
	if sample_town != null:
		var restored_town := restored.settlement_manager.get_settlement(
			sample_town.settlement_id
		)
		_check(
			restored_town != null
				and is_equal_approx(restored_town.food_stock, saved_food),
			"存粮往返一致"
		)

	# 地点停留与交易：抵达后先等待，不立即交易；离开不早于 15:00。
	if not caravans.is_empty():
		var caravan: PartyData = caravans[0]
		var destination := _context.settlement_manager.get_settlement(
			caravan.caravan_target_settlement_id
		)
		_check(destination != null, "村民队伍存在目标地点")
		if destination != null:
			destination.food_stock = 100.0
			caravan.inventory_data.add_item(SupplyManager.BREAD_ID, 20)
			caravan.world_position = destination.world_position
			caravan.target_position = destination.world_position
			caravan.movement_state = PartyData.MovementState.IDLE
			caravan.caravan_phase = PartyData.CaravanPhase.TO_DESTINATION
			_context.village_caravan_manager.update(0.1)
			var day: int = int(
				TimeManager.get_date_parts().get("total_days", 0)
			)
			_check(
				caravan.caravan_phase == PartyData.CaravanPhase.TRADING,
				"抵达后进入地点停留阶段"
			)
			_check(
				caravan.caravan_traded_day != day,
				"刚抵达时不会立即交易"
			)
			var earliest_depart: float = (
				float(day) * 24.0 + 15.0
			) * TimeManager.REAL_SECONDS_PER_GAME_HOUR
			_check(
				caravan.caravan_depart_seconds >= earliest_depart,
				"最早离开时间不早于 15:00"
			)
			var food_before: float = destination.food_stock
			TimeManager.restore_world_time(
				caravan.caravan_trade_seconds + 0.1,
				TimeManager.SPEED_PAUSED
			)
			_context.village_caravan_manager.update(0.1)
			_check(
				caravan.caravan_traded_day == day,
				"停留结束后只执行一次交易"
			)
			_check(
				destination.food_stock > food_before,
				"交易实际增加目标地点存粮"
			)
			_check(_trade_tip_count == 1, "实际交易触发一次村民 TIPS")
			TimeManager.restore_world_time(
				caravan.caravan_depart_seconds + 0.1,
				TimeManager.SPEED_PAUSED
			)
			_context.village_caravan_manager.update(0.1)
			_check(
				caravan.caravan_phase == PartyData.CaravanPhase.RETURNING,
				"停留结束后开始返村"
			)

	_test_trade_patrol_cycle(caravans)


## 贸易日/巡逻日按世界日期交替：连续 4 天应为 贸易-巡逻-贸易-巡逻，
## 每个傍晚都返回所属村庄；巡逻日不装货、不交易。
func _test_trade_patrol_cycle(caravans: Array[PartyData]) -> void:
	if caravans.size() < 2:
		_check(false, "存在用于巡逻周期测试的村民队伍")
		return
	var party: PartyData = caravans[1]
	var village := _context.settlement_manager.get_settlement(party.village_id)
	if village == null:
		_check(false, "巡逻周期测试村庄存在")
		return
	var destination := _context.settlement_manager.get_settlement(
		village.parent_settlement_id
	)
	if destination == null:
		_check(false, "巡逻周期测试目的地存在")
		return
	# 从自家村庄的清晨开始，阶段与出发日按真实存档字段重置。
	party.world_position = village.world_position
	party.target_position = village.world_position
	party.movement_state = PartyData.MovementState.IDLE
	party.caravan_phase = PartyData.CaravanPhase.AT_VILLAGE
	party.caravan_last_depart_day = -1
	party.caravan_loaded = false
	var hour_seconds: float = TimeManager.REAL_SECONDS_PER_GAME_HOUR
	for cycle_day: int in range(4):
		TimeManager.restore_world_time(
			(float(cycle_day) * 24.0 + 8.0) * hour_seconds,
			TimeManager.SPEED_PAUSED
		)
		var cargo_before: int = _cargo_count(party)
		var traded_before: int = party.caravan_traded_day
		_context.village_caravan_manager.call(
			"_tick_at_village", party, cycle_day,
			_context.economy_config.caravan_depart_hour
		)
		if cycle_day % 2 == 0:
			_check(
				party.caravan_phase == PartyData.CaravanPhase.TO_DESTINATION
					and party.caravan_target_settlement_id
						== destination.settlement_id,
				"第 %d 天贸易日前往所属城镇/城堡" % (cycle_day + 1)
			)
		else:
			_check(
				party.caravan_phase == PartyData.CaravanPhase.PATROLLING,
				"第 %d 天巡逻日在村庄附近巡逻" % (cycle_day + 1)
			)
			_check(
				party.target_position.distance_to(
					village.world_position
				) <= _context.economy_config.caravan_patrol_radius + 200.0,
				"第 %d 天巡逻点位于所属村庄附近" % (cycle_day + 1)
			)
			_check(
				_cargo_count(party) == cargo_before,
				"第 %d 天巡逻日不装货" % (cycle_day + 1)
			)
			_check(
				party.caravan_traded_day == traded_before,
				"第 %d 天巡逻日不交易" % (cycle_day + 1)
			)
			TimeManager.restore_world_time(
				(float(cycle_day) * 24.0 + 18.0) * hour_seconds,
				TimeManager.SPEED_PAUSED
			)
			_context.village_caravan_manager.call(
				"_tick_patrolling", party, cycle_day, 18
			)
			_check(
				party.caravan_phase == PartyData.CaravanPhase.RETURNING,
				"第 %d 天巡逻日傍晚返村" % (cycle_day + 1)
			)
		# 模拟结束当日行程回到村庄：阶段回到 AT_VILLAGE，夜间在村内停留。
		party.world_position = village.world_position
		party.target_position = village.world_position
		party.movement_state = PartyData.MovementState.IDLE
		party.caravan_phase = PartyData.CaravanPhase.RETURNING
		_context.village_caravan_manager.call("_tick_returning", party)
		_check(
			party.caravan_phase == PartyData.CaravanPhase.AT_VILLAGE,
			"第 %d 天夜间在所属村庄停留" % (cycle_day + 1)
		)


func _find_caravans() -> Array[PartyData]:
	return _find_caravans_of(_context)


func _find_caravans_of(context: WorldContext) -> Array[PartyData]:
	var result: Array[PartyData] = []
	if context == null:
		return result
	for party: PartyData in context.party_manager.get_all_parties():
		if party.party_kind == PartyData.PartyKind.VILLAGER:
			result.append(party)
	return result


func _cargo_count(party: PartyData) -> int:
	var total: int = 0
	for value: Variant in party.inventory_data.stackable_counts.values():
		total += maxi(0, int(value))
	return total


func _on_villager_trade_completed(
	_party_id: String,
	_settlement_id: String,
	_settlement_name: String,
	_food_delivered: int,
	_sold_items: Dictionary
) -> void:
	_trade_tip_count += 1


func _cleanup() -> void:
	if EventBus.villager_trade_completed.is_connected(
		_on_villager_trade_completed
	):
		EventBus.villager_trade_completed.disconnect(
			_on_villager_trade_completed
		)
	TimeManager.stop_session()
	if _restored_context != null and is_instance_valid(_restored_context):
		_restored_context.queue_free()
		_restored_context = null
	if _context != null and is_instance_valid(_context):
		_context.queue_free()
		_context = null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[caravan] OK: %s" % message)
	else:
		_failed = true
		push_error("[caravan] FAIL: %s" % message)
