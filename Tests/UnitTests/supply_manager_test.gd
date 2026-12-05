extends Node
## 阶段 12 每日补给测试：
## - 士兵每天 1 面包、骑乘马每天 2 草料、背包马每天 1 草料；
## - 只在 WorldTime 跨日结算，同一天不会重复扣粮；
## - 一次性跨多天会按天补算；
## - 库存不足时只扣到 0，记录缺口，不产生负数；
## - 玩家与 NPC 使用同一套规则，但玩家读取 PlayerProfile，NPC 读取 PartyData。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/UnitTests/supply_manager_test.tscn

const MILITIA_PATH: String = "res://Data/Units/infantry_militia.tres"
const MOUNT_PATH: String = "res://Data/Equipment/mount_horse_01.tres"
const MOUNT_ID: String = "mount_horse_01"
const BREAD_ID: String = "bread"
const FODDER_ID: String = "fodder"
## 1x 下 2 世界秒 = 1 游戏小时，1 游戏日 = 48 世界秒。
const SECONDS_PER_DAY: float = 48.0

var _failed: bool = false
var _units: UnitManager = null
var _parties: PartyManager = null
var _profile: PlayerProfile = null
var _supply: SupplyManager = null
var _player_party: PartyData = null


func _ready() -> void:
	await _run()
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	if _failed:
		push_error("[supply] 测试失败")
		get_tree().quit(1)
	else:
		print("[supply] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	if not _setup_fixture():
		return
	_test_status_and_daily_consumption()
	_test_fodder_split_acceptance()
	_test_no_duplicate_settlement_same_day()
	_test_multi_day_catch_up()
	_test_shortage_never_negative()
	_test_npc_holder_and_purchase_needs()
	_test_food_empty_status_and_signal()
	_test_villager_fodder_only()


func _setup_fixture() -> bool:
	var ids := IdGenerator.new()
	_units = UnitManager.new()
	_units.setup(ids)
	_parties = PartyManager.new()
	_parties.setup(_units, ids)
	_profile = PlayerProfile.new()
	_supply = SupplyManager.new()

	var militia := load(MILITIA_PATH) as UnitConfig
	var mount := load(MOUNT_PATH) as EquipmentConfig
	_check(militia != null and mount != null, "加载兵种与马匹配置")
	if militia == null or mount == null:
		return false
	_units.register_equipment_config(mount)

	_player_party = _parties.create_party(
		"FACTION_PLAYER", Vector2.ZERO, "玩家部队", PartyData.PartyKind.PLAYER
	)
	if _player_party == null:
		_check(false, "创建玩家部队")
		return false
	_player_party.control_type = PartyData.ControlType.PLAYER
	for i: int in range(2):
		var unit := _units.create_unit(militia, "FACTION_PLAYER")
		_check(unit != null, "创建玩家士兵 %d" % (i + 1))
		if unit == null:
			return false
		_check(_parties.add_member(_player_party.party_id, unit.unit_id), "士兵加入部队")

	# 一匹已装备 + 一匹背包，验证草料按“全部马匹”计算。
	_profile.add_item(MOUNT_ID, 2)
	_check(
		_units.equip_mount(
			_player_party.member_unit_ids[0], MOUNT_ID, _profile
		),
		"第一名士兵装备一匹马"
	)
	_supply.setup(_parties, _units, _profile, _player_party.party_id)
	TimeManager.restore_world_time(0.0, TimeManager.SPEED_NORMAL)
	_supply.reset_settlement_day(0)
	return true


func _test_status_and_daily_consumption() -> void:
	_check(_supply.get_member_count(_player_party) == 2, "部队有效成员为 2")
	_check(_supply.get_equipped_mount_count(_player_party) == 1, "已装备 1 匹马")
	_check(_supply.get_total_mount_count(_player_party) == 2, "部队共有 2 匹马（含背包）")

	_profile.add_item(BREAD_ID, 10)
	_profile.add_item(FODDER_ID, 5)
	var status := _supply.get_status(_player_party)
	_check(status["daily_bread_consumption"] == 2, "每日消耗 2 份面包")
	_check(status["daily_fodder_consumption"] == 3, "每日消耗 3 份草料（骑乘 2 + 背包 1）")
	_check(is_equal_approx(status["food_days_remaining"], 5.0), "面包可支撑 5 天")
	_check(
		is_equal_approx(float(status["fodder_days_remaining"]), 5.0 / 3.0),
		"草料可支撑 5/3 天"
	)

	var food_items := _supply.get_food_items(_player_party)
	_check(food_items.size() == 1, "食物明细只包含实际参与消耗的物品")
	if not food_items.is_empty():
		_check(food_items[0]["item_id"] == BREAD_ID, "当前食物规则为面包")
		_check(int(food_items[0]["count"]) == 10, "食物明细读取真实背包数量")
	var fodder_breakdown := _supply.get_fodder_breakdown(_player_party)
	_check(int(fodder_breakdown["equipped_count"]) == 1, "拆分明细识别 1 匹骑乘马")
	_check(int(fodder_breakdown["backpack_count"]) == 1, "拆分明细识别 1 匹背包马")
	_check(int(fodder_breakdown["equipped_daily_consumption"]) == 2, "骑乘马每日消耗 2")
	_check(int(fodder_breakdown["backpack_daily_consumption"]) == 1, "背包马每日消耗 1")
	_check(int(fodder_breakdown["total_daily_consumption"]) == 3, "草料每日总消耗为 3")

	_supply.update_daily()
	_check(_profile.get_item_count(BREAD_ID) == 10, "同一天开始时不立即扣粮")
	_check(_profile.get_item_count(FODDER_ID) == 5, "草料同样未扣")

	_advance_days(1)
	_supply.update_daily()
	_check(_profile.get_item_count(BREAD_ID) == 8, "跨日后扣除 2 份面包")
	_check(_profile.get_item_count(FODDER_ID) == 2, "跨日后扣除 3 份草料")
	_check(_profile.get_item_count(BREAD_ID) >= 0, "面包数量不为负")


## 验收示例：5 匹部队使用马（10）+ 3 匹背包马（3）= 每日 13 草料。
func _test_fodder_split_acceptance() -> void:
	var militia := load(MILITIA_PATH) as UnitConfig
	var party := _parties.create_party(
		"FACTION_TEST", Vector2.ZERO, "草料验收部队", PartyData.PartyKind.GENERIC
	)
	for i: int in range(5):
		var unit := _units.create_unit(militia, party.faction_id)
		_parties.add_member(party.party_id, unit.unit_id)
		party.add_item(MOUNT_ID, 1)
		_units.equip_mount(unit.unit_id, MOUNT_ID, party)
	party.add_item(MOUNT_ID, 3)
	party.add_item(FODDER_ID, 13)
	var breakdown := _supply.get_fodder_breakdown(party)
	_check(int(breakdown["equipped_count"]) == 5, "验收部队 5 匹使用中的马")
	_check(int(breakdown["backpack_count"]) == 3, "验收部队 3 匹背包马")
	_check(
		int(breakdown["equipped_daily_consumption"]) == 10,
		"5 匹使用中的马每日消耗 10"
	)
	_check(
		int(breakdown["backpack_daily_consumption"]) == 3,
		"3 匹背包马每日消耗 3"
	)
	_check(
		int(breakdown["total_daily_consumption"]) == 13,
		"每日草料总消耗 13"
	)
	var result := _supply.settle_party(party)
	_check(int(result["fodder_consumed"]) == 13, "每日实际扣除 13 草料")
	_check(int(result["fodder_shortage"]) == 0, "足量草料不产生缺口")


func _test_no_duplicate_settlement_same_day() -> void:
	var bread_before: int = _profile.get_item_count(BREAD_ID)
	var fodder_before: int = _profile.get_item_count(FODDER_ID)
	_supply.update_daily()
	_supply.update_daily()
	_check(_profile.get_item_count(BREAD_ID) == bread_before, "同一天多次 tick 不重复扣面包")
	_check(_profile.get_item_count(FODDER_ID) == fodder_before, "同一天多次 tick 不重复扣草料")


func _test_multi_day_catch_up() -> void:
	_profile.add_item(BREAD_ID, 20)
	_profile.add_item(FODDER_ID, 20)
	var bread_before: int = _profile.get_item_count(BREAD_ID)
	var fodder_before: int = _profile.get_item_count(FODDER_ID)
	_advance_days(3)
	_supply.update_daily()
	_check(
		_profile.get_item_count(BREAD_ID) == bread_before - 6,
		"一次跨 3 天补算 3 天面包"
	)
	_check(
		_profile.get_item_count(FODDER_ID) == fodder_before - 9,
		"一次跨 3 天补算 3 天草料（3/天）"
	)


func _test_shortage_never_negative() -> void:
	# 把草料清空后跨日：草料保持 0，并记录缺口。
	var fodder: int = _profile.get_item_count(FODDER_ID)
	if fodder > 0:
		_profile.remove_item(FODDER_ID, fodder)
	_profile.add_item(BREAD_ID, 10)
	_advance_days(1)
	var result := _supply.settle_party(_player_party)
	_check(_profile.get_item_count(FODDER_ID) == 0, "缺草料时库存停在 0，不会变成负数")
	_check(int(result["fodder_shortage"]) == 3, "记录 3 份草料缺口")
	_check(_player_party.supply_fodder_shortage == 3, "缺口写入 PartyData 供 UI/AI 查询")
	_check(_profile.get_item_count(BREAD_ID) >= 0, "面包数量仍非负")


func _test_npc_holder_and_purchase_needs() -> void:
	var militia := load(MILITIA_PATH) as UnitConfig
	var npc := _parties.create_party(
		"FACTION_LOCAL", Vector2.ZERO, "NPC 部队", PartyData.PartyKind.GENERIC
	)
	_check(npc != null, "创建 NPC 部队")
	if npc == null:
		return
	for i: int in range(2):
		var unit := _units.create_unit(militia, "FACTION_LOCAL")
		if unit != null:
			_parties.add_member(npc.party_id, unit.unit_id)
	npc.add_item(MOUNT_ID, 1)
	_check(
		_units.equip_mount(npc.member_unit_ids[0], MOUNT_ID, npc),
		"NPC 士兵装备马匹"
	)
	npc.add_item(BREAD_ID, 4)
	npc.add_item(FODDER_ID, 1)
	npc.gold = 0

	var player_bread_before: int = _profile.get_item_count(BREAD_ID)
	var result := _supply.settle_party(npc)
	_check(_supply.get_holder(npc) == npc, "NPC 补给从 PartyData 背包扣除")
	_check(npc.get_item_count(BREAD_ID) == 2, "NPC 扣除 2 份面包")
	_check(npc.get_item_count(FODDER_ID) == 0, "NPC 草料扣到 0")
	_check(int(result["fodder_shortage"]) == 1, "NPC 记录 1 份草料缺口")
	_check(
		_profile.get_item_count(BREAD_ID) == player_bread_before,
		"NPC 结算不消耗玩家背包"
	)

	var needs := _supply.get_purchase_needs(npc)
	_check(int(needs.get(BREAD_ID, 0)) == 12, "目标储备 7 天，需补 12 份面包")
	_check(int(needs.get(FODDER_ID, 0)) == 14, "目标储备 7 天，需补 14 份草料（2/天）")
	_check(_supply.has_low_supply(npc), "低补给状态可被 AI 查询")


## 食物合计为 0 时才标记真正缺粮，并通过耗尽状态信号通知日志层。
func _test_food_empty_status_and_signal() -> void:
	var bread: int = _profile.get_item_count(BREAD_ID)
	if bread > 0:
		_profile.remove_item(BREAD_ID, bread)
	var events: Array = []
	var listener := func(
		party_id: String, food_empty: bool, _fodder_empty: bool
	) -> void:
		if party_id == _player_party.party_id:
			events.append(food_empty)
	EventBus.party_supply_changed.connect(listener)
	_advance_days(1)
	_supply.update_daily()
	EventBus.party_supply_changed.disconnect(listener)

	var status := _supply.get_status(_player_party)
	_check(int(status["food_count"]) == 0, "面包耗尽后食物合计为 0")
	_check(bool(status["is_food_empty"]), "食物合计为 0 时标记真正缺粮")
	var emitted_empty: bool = false
	for food_empty_value: Variant in events:
		if bool(food_empty_value):
			emitted_empty = true
	_check(emitted_empty, "食物耗尽时广播耗尽状态供日志层使用")


## 村民队伍保持“不消耗人员口粮”，但马匹草料与玩家/NPC 使用同一拆分规则。
func _test_villager_fodder_only() -> void:
	var militia := load(MILITIA_PATH) as UnitConfig
	var party := _parties.create_party(
		"FACTION_VILLAGE", Vector2.ZERO, "村民队伍", PartyData.PartyKind.VILLAGER
	)
	var unit := _units.create_unit(militia, party.faction_id)
	_parties.add_member(party.party_id, unit.unit_id)
	party.add_item(MOUNT_ID, 2)
	_units.equip_mount(unit.unit_id, MOUNT_ID, party)
	party.add_item(BREAD_ID, 5)
	party.add_item(FODDER_ID, 3)
	var result: Dictionary = _supply.settle_fodder(party)
	_check(int(result["fodder_consumed"]) == 3, "村民队伍骑乘马 2 + 背包马 1 = 3 草料")
	_check(party.get_item_count(BREAD_ID) == 5, "村民队伍不消耗人员面包")
	_check(party.get_item_count(FODDER_ID) == 0, "村民队伍草料按统一规则扣除")


func _advance_days(days: int) -> void:
	TimeManager.restore_world_time(
		TimeManager.world_elapsed_seconds + SECONDS_PER_DAY * float(days),
		TimeManager.SPEED_NORMAL
	)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[supply] OK: %s" % message)
	else:
		_failed = true
		push_error("[supply] FAIL: %s" % message)
