extends Node
## 玩家政治身份经济接入与个人声望测试。
## 覆盖：家族税收/贡金支付/贡金收入中的玩家分摊、玩家金币唯一账户、
## 改换家族后不重复领取、AI 分配不受影响、玩家唯一领袖不重复计数、
## 玩家/NPC 声望独立、存档往返与旧存档一次性补齐。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/player_political_economy_test.tscn

const HOUSE_EKTOR: String = "HOUSE_EKTOR"
const HOUSE_DINDANI: String = "HOUSE_DINDANI"
const HOUSE_VAILA: String = "HOUSE_VAILA"
const KINGDOM_BURKNANIA: String = "KINGDOM_BURKNANIA"
const KINGDOM_FRANI: String = "KINGDOM_FRANI"

var _failed: bool = false


func _ready() -> void:
	_run()
	if _failed:
		push_error("[player-political] 测试失败")
		get_tree().quit(1)
	else:
		print("[player-political] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	TimeManager.world_elapsed_seconds = 0.0

	var ektor := _create_world("IDENTITY_EKTOR_SECOND_SON")
	if ektor != null:
		_test_ektor_economy(ektor)
		_test_prestige(ektor)
		_test_no_npc_house_tax(ektor)
		_destroy_world(ektor)
	var vaila := _create_world("IDENTITY_VAILA_LEADER")
	if vaila != null:
		_test_vaila_leader_economy(vaila)
		_test_independent_prestige(vaila)
		_destroy_world(vaila)


func _create_world(identity_id: String) -> WorldContext:
	var catalog := IdentityCatalog.load_default()
	var identity: IdentityDefinition = \
		catalog.get_identity(identity_id) if catalog != null else null
	if identity == null:
		_check(false, "身份配置存在: %s" % identity_id)
		return null
	var context := WorldContext.new()
	context.name = "PlayerPoliticalContext_%s" % identity_id
	add_child(context)
	if not WorldInitializer.create_new_world(context, identity):
		_check(false, "创建世界: %s" % identity_id)
		_destroy_world(context)
		return null
	_check(context.is_valid_world(), "世界有效: %s" % identity_id)
	return context


func _test_ektor_economy(context: WorldContext) -> void:
	var family := context.family_economy_manager
	var player_noble := context.get_player_noble()
	_check(player_noble != null, "埃克托次子拥有玩家贵族记录")
	if player_noble == null:
		return

	var house_lords: Array[NobleData] = \
		family.get_valid_economic_lords_of_house(HOUSE_EKTOR)
	_check(house_lords.size() == 4, "家族经济成员包含 3 名 NPC 与玩家")
	_check(_count_player(house_lords) == 1, "玩家在家族分摊中只计一次")
	_check(not _contains_player(family.get_valid_ai_lords_of_house(HOUSE_EKTOR)),
		"AI 专用查询仍不包含玩家")

	var frani_lords: Array[NobleData] = \
		family.get_valid_economic_lords_of_kingdom(KINGDOM_FRANI)
	_check(not _contains_player(frani_lords), "玩家不会从当前未加入的王国领取")

	# 家族税收平均分配：玩家与 NPC 同规则，整笔金额不增不减。
	for noble: NobleData in house_lords:
		if noble.is_player_lord:
			continue
		var party := context.party_manager.get_party(noble.party_id)
		if party != null:
			party.gold = 0.0
	context.player_profile.gold = 0.0
	var player_party_sentinel: float = 777.0
	context.get_player_party().gold = player_party_sentinel
	var distributed: float = family.distribute_to_house_lords(HOUSE_EKTOR, 101)
	_check(distributed == 101, "家族税收完整分配")
	_check(context.player_profile.gold > 0.0, "玩家参与家族税收并获得份额")
	_check(
		is_equal_approx(context.get_player_party().gold, player_party_sentinel),
		"玩家家族税收写入 PlayerProfile，不写玩家部队金币"
	)
	_check(
		_house_economic_total(context, HOUSE_EKTOR) == 101,
		"家族税收总额不因玩家加入而超发"
	)

	# 贡金支付：玩家与 AI 平均分摊，总额恰好扣除，玩家部队金币不变。
	var kingdom := context.get_player_kingdom()
	_check(kingdom != null, "玩家属于伯克纳王国")
	if kingdom == null:
		return
	var kingdom_lords: Array[NobleData] = \
		family.get_valid_economic_lords_of_kingdom(kingdom.kingdom_id)
	_check(_count_player(kingdom_lords) == 1, "玩家在王国分摊中只计一次")
	_check(kingdom_lords.size() > house_lords.size(), "王国成员包含多个家族")
	_fund_economic_lords(context, kingdom_lords, 1000)
	context.player_profile.gold = 1000.0
	context.get_player_party().gold = player_party_sentinel
	var before_total: float = _economic_total(context, kingdom_lords)
	var collection: Dictionary = family.collect_tribute_from_kingdom(
		kingdom.kingdom_id, 100
	)
	_check(int(collection.get("paid", 0)) == 100, "贡金支付方按成员平均足额缴纳")
	_check(int(collection.get("shortfall", 0)) == 0, "资金充足时无短缺")
	_check(context.player_profile.gold < 1000.0, "玩家承担贡金支付份额")
	_check(
		_economic_total(context, kingdom_lords) == before_total - 100,
		"贡金支付总额由玩家与 AI 共同分摊且不丢失"
	)
	_check(
		is_equal_approx(context.get_player_party().gold, player_party_sentinel),
		"贡金不从玩家部队金币扣除"
	)

	# 贡金收入：玩家与 AI 平均领取，总额等于实际收到金额。
	var before_income: float = _economic_total(context, kingdom_lords)
	var player_income_before: float = context.player_profile.gold
	family.distribute_to_kingdom_lords(kingdom.kingdom_id, 100)
	_check(
		_economic_total(context, kingdom_lords) == before_income + 100,
		"贡金收入完整发放给玩家与 AI"
	)
	_check(
		context.player_profile.gold > player_income_before,
		"玩家参与贡金收入分配"
	)

	# 玩家金币不足：最多扣到 0，不产生负数，也不扣物品。
	context.player_profile.gold = 3.0
	var short_collection: Dictionary = family.collect_tribute_from_kingdom(
		kingdom.kingdom_id, 100000
	)
	_check(context.player_profile.gold >= 0.0, "玩家金币不会被扣成负数")
	_check(
		int(short_collection.get("paid", 0))
			+ int(short_collection.get("shortfall", 0)) == 100000,
		"短缺金额与实缴金额之和等于请求贡金"
	)

	# 改换家族：只进入新家族/新王国，旧家族与旧王国立即不再分摊。
	var old_house_lords: int = family.get_valid_economic_lords_of_house(
		HOUSE_EKTOR
	).size()
	_check(context.house_manager.attach_noble(HOUSE_DINDANI, player_noble),
		"玩家可改换到丁达尼家族")
	var new_house_lords: Array[NobleData] = \
		family.get_valid_economic_lords_of_house(HOUSE_DINDANI)
	_check(_contains_player(new_house_lords), "玩家进入新家族经济成员")
	_check(
		not _contains_player(
			family.get_valid_economic_lords_of_house(HOUSE_EKTOR)
		),
		"玩家不再从旧家族领取"
	)
	_check(
		family.get_valid_economic_lords_of_house(HOUSE_EKTOR).size()
			== old_house_lords - 1,
		"旧家族只移除玩家一份份额"
	)
	_check(
		not _contains_player(
			family.get_valid_economic_lords_of_kingdom(KINGDOM_BURKNANIA)
		),
		"玩家离开旧王国后不再从旧王国分摊"
	)
	_check(
		_contains_player(
			family.get_valid_economic_lords_of_kingdom(KINGDOM_FRANI)
		),
		"玩家改换家族后自动加入新王国经济体系"
	)

	# AI 分配不受影响：无玩家的家族按原人数平均。
	var dindani_before: float = _house_economic_total(context, HOUSE_VAILA)
	family.distribute_to_house_lords(HOUSE_VAILA, 101)
	_check(
		_house_economic_total(context, HOUSE_VAILA) == dindani_before + 101,
		"玩家缺席的家族仍按 AI 成员完整分配"
	)
	# 恢复测试现场，后续声望/存档测试继续使用身份原始家族。
	context.house_manager.attach_noble(HOUSE_EKTOR, player_noble)


func _test_vaila_leader_economy(context: WorldContext) -> void:
	var family := context.family_economy_manager
	var player_noble := context.get_player_noble()
	_check(player_noble != null and player_noble.is_house_leader,
		"瓦伊拉身份玩家是真实家族领袖")
	var lords: Array[NobleData] = \
		family.get_valid_economic_lords_of_house(HOUSE_VAILA)
	_check(lords.size() == 2, "瓦伊拉家族为玩家 + 1 名 NPC")
	_check(_count_player(lords) == 1, "家族领袖玩家只计一次份额")
	var leader_count: int = 0
	for noble: NobleData in lords:
		if noble.is_house_leader:
			leader_count += 1
	_check(leader_count == 1, "经济成员中领袖唯一")

	var npc: NobleData = null
	for noble: NobleData in lords:
		if not noble.is_player_lord:
			npc = noble
	_check(npc != null, "保留瓦伊拉 NPC 成员")
	if npc == null:
		return
	var npc_party := context.party_manager.get_party(npc.party_id)
	if npc_party != null:
		npc_party.gold = 0.0
	context.player_profile.gold = 0.0
	context.get_player_party().gold = 888.0
	family.distribute_to_house_lords(HOUSE_VAILA, 101)
	_check(context.player_profile.gold > 0.0, "领袖玩家获得平均份额")
	_check(
		_house_economic_total(context, HOUSE_VAILA) == 101,
		"领袖玩家不会导致重复发放"
	)
	_check(
		is_equal_approx(context.get_player_party().gold, 888.0),
		"家族税收不写玩家部队金币"
	)

	# 真实每日税收路径同样覆盖玩家。本测试聚焦家族分配，
	# 将封地驻军工资清零以稳定构造“税收盈余”场景；工资结算由专项测试覆盖。
	for settlement: SettlementData in context.house_manager.get_house_settlements(
		HOUSE_VAILA
	):
		if settlement == null:
			continue
		for unit: UnitData in context.garrison_manager.get_garrison_units(
			settlement.settlement_id
		):
			unit.wage = 0
	var expected_tax: float = 0.0
	var expected_distributed: float = 0.0
	for settlement: SettlementData in context.house_manager.get_house_settlements(
		HOUSE_VAILA
	):
		if settlement == null or settlement.is_destroyed():
			continue
		var tax: float = GoldUtils.normalize(
			maxf(0.0, settlement.tax_income_per_day)
		)
		expected_tax += tax
		if tax <= 0.0:
			continue
		# 每个封地独立舍入：成员与金库各一份，舍入差额不补发。
		var share: float = GoldUtils.from_cents(roundi(
			float(GoldUtils.to_cents(tax)) / float(lords.size() + 1)
		))
		expected_distributed += GoldUtils.normalize(
			share * float(lords.size() + 1)
		)
	expected_tax = GoldUtils.normalize(expected_tax)
	expected_distributed = GoldUtils.normalize(expected_distributed)
	if expected_tax > 0.0:
		context.player_profile.gold = 0.0
		if npc_party != null:
			npc_party.gold = 0.0
		var house_treasury_before: float = context.house_manager.get_house(
			HOUSE_VAILA
		).treasury_gold
		family.initialize_last_day(4)
		family.settle_day(5)
		_check(context.player_profile.gold > 0.0, "每日家族税收计入玩家份额")
		_check(
			is_equal_approx(
				_house_economic_total(context, HOUSE_VAILA)
					+ (context.house_manager.get_house(HOUSE_VAILA).treasury_gold
						- house_treasury_before),
				expected_distributed
			),
			"每日净税收由玩家、NPC 与家族金库完整分摊"
		)


## 家族只有玩家一名经济成员：玩家与家族金库各得一份，玩家不会独吞全部税收。
func _test_no_npc_house_tax(context: WorldContext) -> void:
	var family := context.family_economy_manager
	var player_noble := context.get_player_noble()
	var house := context.house_manager.register_house(
		"HOUSE_TEST_NO_NPC", "无 NPC 税收测试家族"
	)
	var settlement: SettlementData = null
	for candidate: SettlementData in context.settlement_manager.get_all_settlements():
		if candidate != null and candidate.tax_income_per_day > 0.0:
			settlement = candidate
			break
	_check(house != null and settlement != null and player_noble != null,
		"准备无 NPC 家族税收现场")
	if house == null or settlement == null or player_noble == null:
		return
	var original_owner: String = settlement.owner_house_id
	settlement.owner_house_id = house.house_id
	# 本测试验证无 NPC 成员的兜底分配；清零该封地工资以隔离工资结算。
	for unit: UnitData in context.garrison_manager.get_garrison_units(
		settlement.settlement_id
	):
		unit.wage = 0
	_check(
		context.house_manager.attach_noble(house.house_id, player_noble),
		"玩家加入无 NPC 家族"
	)
	context.player_profile.gold = 0.0
	var day: int = int(TimeManager.get_date_parts()["total_days"]) + 20
	# 只有玩家一名经济成员时：净收入在玩家与家族金库之间各分一份。
	var expected_share: float = GoldUtils.from_cents(roundi(
		float(GoldUtils.to_cents(settlement.tax_income_per_day)) / 2.0
	))
	family.initialize_last_day(day)
	family.settle_day(day + 1)
	_check(
		is_equal_approx(house.treasury_gold, expected_share),
		"只有玩家成员时家族金库获得等额一份"
	)
	_check(
		is_equal_approx(context.player_profile.gold, expected_share),
		"玩家只获得与金库等额的一份税收"
	)
	_check(
		house.last_tax_settled_day == day + 1,
		"家族金库税收记录结算日"
	)
	# 同一游戏日重复结算不重复发放；下一游戏日正常再结算一次。
	var treasury_after_first_day: float = house.treasury_gold
	family.settle_day(day + 1)
	_check(
		is_equal_approx(house.treasury_gold, treasury_after_first_day),
		"同一游戏日重复结算不重复入金库"
	)
	family.settle_day(day + 2)
	_check(
		is_equal_approx(
			house.treasury_gold,
			GoldUtils.normalize(
				treasury_after_first_day + expected_share
			)
		),
		"下一游戏日重新结算一次"
	)
	# 恢复现场。
	settlement.owner_house_id = original_owner
	context.house_manager.attach_noble(HOUSE_EKTOR, player_noble)


func _test_prestige(context: WorldContext) -> void:
	var player_default: int = context.get_default_player_prestige()
	var npc_default: int = context.get_default_npc_prestige()
	_check(context.get_player_prestige() == player_default, "玩家初始声望来自配置")
	var probe: NobleData = null
	for noble: NobleData in context.noble_manager.get_all_nobles():
		if noble.is_player_lord:
			continue
		_check(noble.prestige == npc_default, "每名 AI 贵族独立初始化声望")
		probe = noble
		break
	_check(probe != null, "存在 AI 贵族用于声望测试")
	if probe == null:
		return

	# 玩家与 AI 声望互不影响。
	context.player_profile.prestige = 321
	probe.prestige = 77
	_check(probe.prestige == 77 and context.get_player_prestige() == 321,
		"玩家与 AI 声望独立存储")

	var save := context.to_save_data()
	var parsed := SaveData.from_dict(save.to_dict())
	var restored := _load_context(parsed)
	if restored == null:
		return
	_check(restored.get_player_prestige() == 321, "读档恢复玩家声望")
	var restored_noble := restored.noble_manager.get_noble(probe.lord_id)
	_check(
		restored_noble != null and restored_noble.prestige == 77,
		"读档恢复 AI 贵族声望"
	)
	_destroy_world(restored)

	# 旧存档完全没有声望字段：按配置补齐一次；再次读档不重复增加。
	var legacy_save := context.to_save_data()
	legacy_save.schema_version = 12
	legacy_save.player.erase("prestige")
	for noble_id: Variant in legacy_save.nobles:
		var payload: Variant = legacy_save.nobles[noble_id]
		if payload is Dictionary:
			(payload as Dictionary).erase("prestige")
	var legacy := _load_context(SaveData.from_dict(legacy_save.to_dict()))
	if legacy == null:
		return
	_check(legacy.get_player_prestige() == player_default,
		"旧存档玩家声望按配置补齐一次")
	var legacy_probe := legacy.noble_manager.get_noble(probe.lord_id)
	_check(
		legacy_probe != null and legacy_probe.prestige == npc_default,
		"旧存档 AI 声望按配置补齐一次"
	)
	legacy.player_profile.prestige = 55
	if legacy_probe != null:
		legacy_probe.prestige = 66
	var again := _load_context(SaveData.from_dict(legacy.to_save_data().to_dict()))
	if again != null:
		_check(again.get_player_prestige() == 55,
			"再次读档不重复发放玩家初始声望")
		var again_probe := again.noble_manager.get_noble(probe.lord_id)
		_check(
			again_probe != null and again_probe.prestige == 66,
			"再次读档不重复发放 AI 初始声望"
		)
		_destroy_world(again)
	_destroy_world(legacy)


func _test_independent_prestige(context: WorldContext) -> void:
	var player_before: int = context.get_player_prestige()
	var npc: NobleData = null
	for noble: NobleData in context.noble_manager.get_all_nobles():
		if not noble.is_player_lord:
			npc = noble
			break
	_check(npc != null, "瓦伊拉存在 AI 贵族")
	if npc == null:
		return
	context.player_profile.prestige = player_before + 10
	_check(
		npc.prestige != context.get_player_prestige(),
		"同家族玩家与 AI 声望仍是两份独立数据"
	)


# ---------------------------------------------------------------------------
# 查询与辅助
# ---------------------------------------------------------------------------


func _load_context(save: SaveData) -> WorldContext:
	if save == null:
		_check(false, "存档可解析")
		return null
	var context := WorldContext.new()
	context.name = "PlayerPoliticalLoaded"
	add_child(context)
	if not context.load_from_save_data(save):
		_check(false, "读档成功")
		_destroy_world(context)
		return null
	return context


func _fund_economic_lords(
	context: WorldContext, lords: Array[NobleData], amount: float
) -> void:
	for noble: NobleData in lords:
		if noble.is_player_lord:
			continue
		var party := context.party_manager.get_party(noble.party_id)
		if party != null:
			party.gold = amount


func _economic_total(
	context: WorldContext, lords: Array[NobleData]
) -> float:
	var total: float = 0.0
	for noble: NobleData in lords:
		if noble.is_player_lord:
			total += maxf(0.0, context.player_profile.gold)
		else:
			var party := context.party_manager.get_party(noble.party_id)
			if party != null:
				total += maxf(0.0, party.gold)
	return GoldUtils.normalize(total)


func _house_economic_total(context: WorldContext, house_id: String) -> float:
	return _economic_total(
		context,
		context.family_economy_manager.get_valid_economic_lords_of_house(house_id)
	)


func _contains_player(lords: Array[NobleData]) -> bool:
	return _count_player(lords) > 0


func _count_player(lords: Array[NobleData]) -> int:
	var count: int = 0
	for noble: NobleData in lords:
		if noble != null and noble.is_player_lord:
			count += 1
	return count


func _destroy_world(context: WorldContext) -> void:
	if context == null or not is_instance_valid(context):
		return
	if context.get_parent() == self:
		remove_child(context)
	context.free()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[player-political] OK: %s" % message)
	else:
		_failed = true
		push_error("[player-political] FAIL: %s" % message)
