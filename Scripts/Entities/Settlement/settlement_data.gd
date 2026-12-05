class_name SettlementData
extends RefCounted
## 村庄、城镇、城堡的持久化运行时数据。
##
## 封地所有权、人口、繁荣度、采邑储备与冒险者候选人都属于权威数据；
## 场景节点只负责显示，不持有唯一的游戏状态。

enum SettlementType {
	VILLAGE,
	TOWN,
	CASTLE,
}

## 村庄经济状态。Destroyed 村庄暂停物资产出与每日补货，但保留现有库存。
enum EconomicState {
	NORMAL,
	DESTROYED,
}

var settlement_id: String = ""
var display_name: String = ""
## 大地图定义中的稳定 key；用于恢复特产配置，不参与位置/所有权判断。
var map_key: String = ""
var settlement_type: SettlementType = SettlementType.VILLAGE
## 村庄所属城堡/城镇的运行时 settlement_id；仅村庄使用，空表示未确定。
## 唯一写入者是 SettlementManager.apply_village_attachments()：依据
## WorldMapDefinition.roads 中剩余的村庄—城堡/城镇虚线推导，其他系统只读。
var parent_settlement_id: String = ""

var world_position: Vector2 = Vector2.ZERO
var faction_id: String = ""
## 地点文化 ID（CultureDefinition.culture_id）。初始地图初始化时确定并持久化；
## 不因领地所属家族或王国变化而重新计算。空字符串是合法状态。
var culture_id: String = ""
## 地点旗帜/外观家族（持久化），与 FamilyRegistry.family_id 对齐。
## 政治归属以下方的 owner_house_id 为权威；family_id 只负责视觉身份。
var family_id: String = ""
## 直接拥有该地点的家族（HouseData.house_id）；空字符串表示无主。
## 这是领地所有权的唯一权威来源；家族领袖、爵位或个人身份变化不影响它。
var owner_house_id: String = ""
## 旧存档迁移输入：Schema v10 之前的个人所有者字段（owner_noble_id / owner_lord_id）。
## 读档后由 WorldContext 解析为贵族所属家族并清空，不作为任何现行所有权依据。
var _legacy_owner_noble_id: String = ""

## 该地点对应的小场景路径。空字符串表示使用村庄/城镇/城堡的默认模板。
## 初期所有村庄共用同一个基础场景，后续可逐村替换。
var scene_path: String = ""

var population: int = 0
## 繁荣度保留小数：每日来源/消耗与盈余增长都可能产生小数。
var prosperity: float = 0.0

## 地点户数：决定村庄库存上限与每日基础税收。村庄/城镇/城堡统一使用。
## 0 表示尚未初始化；新游戏按地点类型随机生成并持久保存。
var households: int = 0
## 户数是否已完成一次性初始化。旧存档缺失时为 false，由 SettlementManager
## 补一次随机户数后置位，避免每次读档重新随机。
var households_initialized: bool = false
## 该村庄的特产物品 ID；为空表示没有特产。
## 特产决定该村庄生产并出售哪些商品；库存上限与价格来自商品配置。
var village_specialty_item_ids: Array[String] = []
## 村庄经济状态（持久化）。只有村庄使用；城镇/城堡保持 NORMAL。
var economic_state: EconomicState = EconomicState.NORMAL

## 封地经济参数与缓存。tax_income_per_day 必须由 TaxCalculator 计算；
## 不允许 UI 或场景节点自行维护另一套税收公式。
## tax_base 为旧版字段，仅保留存档兼容，不参与现行按户税收计算。
var tax_base: int = 20
## 每日基础税收；按繁荣度与统一税率计算，保留两位小数。
var tax_income_per_day: float = 0.0

## 城镇/城堡存粮。村庄没有存粮，粮食由村民队伍运往所属城镇/城堡。
var food_stock: float = 0.0
var food_stock_capacity: float = 500.0
## 最近一次日结算的净变化；用于地点面板“（+20）”显示。
var food_stock_daily_change: float = 0.0
## 最近一次日结算的逐项明细（来源/消耗/短缺/盈余等），JSON 可序列化。
var food_report: Dictionary = {}
## 已完成最近一次日结算的世界天数；同日不重复结算。
var last_food_settled_day: int = -1
## 连续缺粮天数；恢复供给后清零。用于报告与后续惩罚扩展。
var food_shortage_days: int = 0
## 城镇是否处于“短缺采购”状态；城堡永远不采购。
var food_procurement_active: bool = false
## 上次结算以来已入库的村民队伍粮食明细 {村庄名: 数量}。
## 粮食已即时写入 food_stock，这里只保存来源供 UI 与跨存档追溯。
var pending_caravan_deliveries: Dictionary = {}
## 最近一次日结算的户数净变化与其明细。
var household_daily_change: int = 0
var household_report: Dictionary = {}
## 上次结算以来由采邑征召等外部系统追加的户数变化 {来源: 数量}。
## 结算时并入 household_report 后清空，避免跨日累加。
var pending_household_changes: Dictionary = {}
## 最近一次日结算的繁荣度净变化与其明细。
var prosperity_daily_change: float = 0.0
var prosperity_report: Dictionary = {}
## 上次结算以来由外部系统追加的繁荣度变化 {来源: 数值}；
## 结算时并入 prosperity_report 后清空。
var pending_prosperity_changes: Dictionary = {}

## 村民队伍是否已被永久消灭并等待重建（仅村庄使用，持久化）。
## 置位后 ensure_caravans() 不会立即补建，避免读档重复生成。
var villager_caravan_eliminated: bool = false
## 预计重建完成的世界累计秒（TimeManager.world_elapsed_seconds）。
## > 0 表示已有重建排期；读档时原样恢复，不重新随机等待时间。
var villager_caravan_rebuild_at: float = 0.0

## 采邑储备以“组”为单位；1 组固定生成 6 名士兵。
var fief_recruitment_stock: int = 0
var fief_recruitment_capacity: int = 4
## 距离下一次采邑补充的累计世界时间（秒）。
var fief_recruitment_elapsed: float = 0.0

## 当前村庄的普通冒险者候选人与距离下一次刷新的累计世界时间。
var adventurer_candidates: Array[AdventurerCandidateData] = []
var adventurer_refresh_elapsed: float = 0.0
## 贵族冒险者：每村最多 1 名，作为独立特殊候选人，不占用普通候选人上限。
## 一旦生成即置位 noble_adventurer_spawned；被招募后不会因读档重新生成。
var noble_adventurer_candidate: AdventurerCandidateData = null
var noble_adventurer_spawned: bool = false

## 村庄头人的人物数据；只有村庄使用。头人是独立人物对象，不是地点本身。
## 由 SettlementManager.ensure_village_elders() 创建，百科/村庄场景只读取。
var village_elder: VillageElderData = null
## 城镇要人：商人与铁匠。只有城镇使用，由 SettlementManager.ensure_town_notables()
## 创建一次并持久化；城镇场景与百科只读取姓名/文化，不重新随机。
var town_merchant: SettlementNotableData = null
var town_blacksmith: SettlementNotableData = null

## 城堡驻军单位 ID；驻军单位仍由 UnitManager 持有，current_party_id 为空。
## 这是驻军成员关系的唯一权威列表，只能通过 GarrisonManager 修改。
var garrison_unit_ids: Array[String] = []
## 城堡人口是否已经初始化一次。旧存档缺失时为 false，由 GarrisonManager
## 补一次人口后置位，避免每次读档重新随机。
var population_initialized: bool = false
## 城堡驻军是否已经初始化一次。旧存档缺失时为 false；驻军被全部调走
## 后仍保持 true，不会因空列表重新生成。
var garrison_initialized: bool = false
var is_under_siege: bool = false


func get_available_candidates() -> Array[AdventurerCandidateData]:
	var result: Array[AdventurerCandidateData] = []
	for candidate: AdventurerCandidateData in adventurer_candidates:
		if candidate != null and candidate.is_available():
			result.append(candidate)
	return result


## 候选人查询同时覆盖普通候选人与贵族冒险者；贵族冒险者只有 1 名。
func get_candidate(candidate_id: String) -> AdventurerCandidateData:
	for candidate: AdventurerCandidateData in adventurer_candidates:
		if candidate != null and candidate.candidate_id == candidate_id:
			return candidate
	if noble_adventurer_candidate != null \
			and noble_adventurer_candidate.candidate_id == candidate_id:
		return noble_adventurer_candidate
	return null


## 返回贵族冒险者候选人；已招募/未生成时返回 null。
func get_noble_adventurer_candidate() -> AdventurerCandidateData:
	return noble_adventurer_candidate


## 普通候选人与贵族冒险者的合并只读视图；UI 用来统一生成表现。
func get_all_adventurer_candidates() -> Array[AdventurerCandidateData]:
	var result: Array[AdventurerCandidateData] = []
	for candidate: AdventurerCandidateData in adventurer_candidates:
		if candidate != null:
			result.append(candidate)
	if noble_adventurer_candidate != null:
		result.append(noble_adventurer_candidate)
	return result


func has_owner() -> bool:
	return not owner_house_id.is_empty()


func is_village_specialty(item_id: String) -> bool:
	return not item_id.is_empty() and village_specialty_item_ids.has(item_id)


func is_destroyed() -> bool:
	return economic_state == EconomicState.DESTROYED


func set_destroyed(destroyed: bool) -> void:
	economic_state = EconomicState.DESTROYED if destroyed \
		else EconomicState.NORMAL


func to_dict() -> Dictionary:
	var candidates: Array[Dictionary] = []
	for candidate: AdventurerCandidateData in adventurer_candidates:
		if candidate != null:
			candidates.append(candidate.to_dict())
	return {
		"settlement_id": settlement_id,
		"display_name": display_name,
		"map_key": map_key,
		"settlement_type": int(settlement_type),
		"parent_settlement_id": parent_settlement_id,
		"world_position": [world_position.x, world_position.y],
		"faction_id": faction_id,
		"culture_id": culture_id,
		"family_id": family_id,
		# 领地所有权只保存家族 ID；不再写出个人所有者字段。
		"owner_house_id": owner_house_id,
		"scene_path": scene_path,
		"population": population,
		"prosperity": prosperity,
		"households": households,
		"households_initialized": households_initialized,
		"village_specialty_item_ids": village_specialty_item_ids.duplicate(),
		"economic_state": int(economic_state),
		"tax_base": tax_base,
		"tax_income_per_day": tax_income_per_day,
		"food_stock": food_stock,
		"food_stock_capacity": food_stock_capacity,
		"food_stock_daily_change": food_stock_daily_change,
		"food_report": food_report.duplicate(true),
		"last_food_settled_day": last_food_settled_day,
		"food_shortage_days": food_shortage_days,
		"food_procurement_active": food_procurement_active,
		"pending_caravan_deliveries": pending_caravan_deliveries.duplicate(true),
		"household_daily_change": household_daily_change,
		"household_report": household_report.duplicate(true),
		"pending_household_changes": pending_household_changes.duplicate(true),
		"prosperity_daily_change": prosperity_daily_change,
		"prosperity_report": prosperity_report.duplicate(true),
		"pending_prosperity_changes": pending_prosperity_changes.duplicate(true),
		"villager_caravan_eliminated": villager_caravan_eliminated,
		"villager_caravan_rebuild_at": villager_caravan_rebuild_at,
		"fief_recruitment_stock": fief_recruitment_stock,
		"fief_recruitment_capacity": fief_recruitment_capacity,
		"fief_recruitment_elapsed": fief_recruitment_elapsed,
		"adventurer_candidates": candidates,
		"adventurer_refresh_elapsed": adventurer_refresh_elapsed,
		"noble_adventurer_candidate": (
			noble_adventurer_candidate.to_dict()
			if noble_adventurer_candidate != null else {}
		),
		"noble_adventurer_spawned": noble_adventurer_spawned,
		"village_elder": (
			village_elder.to_dict() if village_elder != null else {}
		),
		"town_merchant": (
			town_merchant.to_dict() if town_merchant != null else {}
		),
		"town_blacksmith": (
			town_blacksmith.to_dict() if town_blacksmith != null else {}
		),
		"garrison_unit_ids": garrison_unit_ids.duplicate(),
		"population_initialized": population_initialized,
		"garrison_initialized": garrison_initialized,
		"is_under_siege": is_under_siege,
	}


static func from_dict(data: Dictionary) -> SettlementData:
	var settlement := SettlementData.new()
	settlement.settlement_id = str(data.get("settlement_id", ""))
	settlement.display_name = str(data.get("display_name", ""))
	# 旧存档没有 map_key：保持为空，由 VillageSpecialtyConfig 按名称回填。
	settlement.map_key = str(data.get("map_key", ""))
	settlement.settlement_type = int(
		data.get("settlement_type", SettlementType.VILLAGE)
	) as SettlementType
	# 旧存档没有附属关系字段：保持为空，由 SettlementManager 依据地图配置回填。
	settlement.parent_settlement_id = str(data.get("parent_settlement_id", ""))
	settlement.world_position = _read_vector2(data.get("world_position", []))
	settlement.faction_id = str(data.get("faction_id", ""))
	# 旧存档没有文化字段：保持为空，由 WorldContext 按视觉家族配置补齐一次。
	settlement.culture_id = str(data.get("culture_id", ""))
	settlement.family_id = str(data.get("family_id", ""))
	settlement.owner_house_id = str(data.get("owner_house_id", ""))
	# 旧存档兼容：个人所有者只作为迁移输入，由 WorldContext 转成家族所有权。
	settlement._legacy_owner_noble_id = str(
		data.get("owner_noble_id", data.get("owner_lord_id", ""))
	)
	settlement.scene_path = str(data.get("scene_path", ""))
	settlement.population = maxi(0, int(data.get("population", 0)))
	settlement.prosperity = maxf(0.0, float(data.get("prosperity", 0.0)))
	# 旧存档没有户数字段：保持 0，由 SettlementManager 读档后按稳定种子补齐一次。
	settlement.households = maxi(0, int(data.get("households", 0)))
	# 旧存档没有初始化标记：只有明确存在户数字段且大于 0 才视为已初始化。
	settlement.households_initialized = bool(data.get(
		"households_initialized",
		data.has("households") and settlement.households > 0
	))
	# 旧存档没有经济状态：按正常村庄恢复；被破坏状态由后续接口写入。
	var state_value: int = int(data.get("economic_state", EconomicState.NORMAL))
	settlement.economic_state = EconomicState.DESTROYED \
		if state_value == int(EconomicState.DESTROYED) else EconomicState.NORMAL
	settlement.tax_base = maxi(0, int(data.get("tax_base", 20)))
	settlement.tax_income_per_day = GoldUtils.normalize(
		float(data.get("tax_income_per_day", 0.0))
	)
	# 旧存档没有存粮字段：城镇/城堡按满库存迁移，避免升级当天立即缺粮；
	# 村庄没有存粮，保持 0。
	settlement.food_stock_capacity = maxf(
		1.0, float(data.get("food_stock_capacity", 500.0))
	)
	if data.has("food_stock"):
		settlement.food_stock = clampf(
			float(data.get("food_stock", 0.0)),
			0.0,
			settlement.food_stock_capacity
		)
	elif settlement.settlement_type != SettlementType.VILLAGE:
		settlement.food_stock = settlement.food_stock_capacity
	settlement.food_stock_daily_change = float(
		data.get("food_stock_daily_change", 0.0)
	)
	settlement.last_food_settled_day = int(data.get("last_food_settled_day", -1))
	settlement.food_shortage_days = maxi(
		0, int(data.get("food_shortage_days", 0))
	)
	settlement.food_procurement_active = bool(
		data.get("food_procurement_active", false)
	)
	var caravan_delivery_value: Variant = data.get(
		"pending_caravan_deliveries", {}
	)
	if caravan_delivery_value is Dictionary:
		settlement.pending_caravan_deliveries = (
			caravan_delivery_value as Dictionary
		).duplicate(true)
	settlement.household_daily_change = int(
		data.get("household_daily_change", 0)
	)
	settlement.prosperity_daily_change = float(
		data.get("prosperity_daily_change", 0.0)
	)
	var food_report_value: Variant = data.get("food_report", {})
	if food_report_value is Dictionary:
		settlement.food_report = (food_report_value as Dictionary).duplicate(true)
	var household_report_value: Variant = data.get("household_report", {})
	if household_report_value is Dictionary:
		settlement.household_report = (
			household_report_value as Dictionary
		).duplicate(true)
	var pending_household_value: Variant = data.get("pending_household_changes", {})
	if pending_household_value is Dictionary:
		settlement.pending_household_changes = (
			pending_household_value as Dictionary
		).duplicate(true)
	var prosperity_report_value: Variant = data.get("prosperity_report", {})
	if prosperity_report_value is Dictionary:
		settlement.prosperity_report = (
			prosperity_report_value as Dictionary
		).duplicate(true)
	var pending_prosperity_value: Variant = data.get("pending_prosperity_changes", {})
	if pending_prosperity_value is Dictionary:
		settlement.pending_prosperity_changes = (
			pending_prosperity_value as Dictionary
		).duplicate(true)
	# 旧存档没有村民队伍重建字段：保持未排期，按现有村民队伍正常加载。
	settlement.villager_caravan_eliminated = bool(data.get(
		"villager_caravan_eliminated", false
	))
	settlement.villager_caravan_rebuild_at = maxf(
		0.0, float(data.get("villager_caravan_rebuild_at", 0.0))
	)
	settlement.fief_recruitment_capacity = maxi(
		0, int(data.get("fief_recruitment_capacity", 4))
	)
	settlement.fief_recruitment_stock = clampi(
		int(data.get("fief_recruitment_stock", 0)),
		0,
		settlement.fief_recruitment_capacity
	)
	settlement.fief_recruitment_elapsed = maxf(
		0.0, float(data.get("fief_recruitment_elapsed", 0.0))
	)
	settlement.adventurer_refresh_elapsed = maxf(
		0.0, float(data.get("adventurer_refresh_elapsed", 0.0))
	)
	settlement.is_under_siege = bool(data.get("is_under_siege", false))

	var candidate_values: Variant = data.get("adventurer_candidates", [])
	if candidate_values is Array:
		for value: Variant in candidate_values:
			if value is Dictionary:
				var candidate := AdventurerCandidateData.from_dict(value)
				if not candidate.candidate_id.is_empty():
					settlement.adventurer_candidates.append(candidate)

	# 旧存档没有贵族冒险者字段：保持未生成状态，由读档后的世界初始化补齐。
	var noble_value: Variant = data.get("noble_adventurer_candidate", {})
	if noble_value is Dictionary and not (noble_value as Dictionary).is_empty():
		var noble_candidate := AdventurerCandidateData.from_dict(
			noble_value as Dictionary
		)
		if not noble_candidate.candidate_id.is_empty():
			noble_candidate.is_noble = true
			settlement.noble_adventurer_candidate = noble_candidate
	settlement.noble_adventurer_spawned = bool(
		data.get(
			"noble_adventurer_spawned",
			settlement.noble_adventurer_candidate != null
		)
	)

	# 旧存档没有头人字段：保持 null，由 SettlementManager 读档后只补一次。
	var elder_value: Variant = data.get("village_elder", {})
	if elder_value is Dictionary and not (elder_value as Dictionary).is_empty():
		var elder := VillageElderData.from_dict(elder_value as Dictionary)
		if not elder.elder_id.is_empty():
			settlement.village_elder = elder

	# 旧存档没有城镇要人字段：保持 null，由 SettlementManager 读档后只补一次。
	var merchant_value: Variant = data.get("town_merchant", {})
	if merchant_value is Dictionary and not (merchant_value as Dictionary).is_empty():
		var merchant := SettlementNotableData.from_dict(
			merchant_value as Dictionary
		)
		merchant.role = SettlementNotableData.Role.MERCHANT
		if not merchant.notable_id.is_empty():
			settlement.town_merchant = merchant
	var blacksmith_value: Variant = data.get("town_blacksmith", {})
	if blacksmith_value is Dictionary \
			and not (blacksmith_value as Dictionary).is_empty():
		var blacksmith := SettlementNotableData.from_dict(
			blacksmith_value as Dictionary
		)
		blacksmith.role = SettlementNotableData.Role.BLACKSMITH
		if not blacksmith.notable_id.is_empty():
			settlement.town_blacksmith = blacksmith

	var specialty_values: Variant = data.get("village_specialty_item_ids", [])
	if specialty_values is Array:
		for value: Variant in specialty_values:
			var item_id: String = str(value)
			if not item_id.is_empty() \
					and not settlement.village_specialty_item_ids.has(item_id):
				settlement.village_specialty_item_ids.append(item_id)

	var garrison_values: Variant = data.get("garrison_unit_ids", [])
	if garrison_values is Array:
		for value: Variant in garrison_values:
			settlement.garrison_unit_ids.append(str(value))

	# 旧存档没有初始化标记：只要已经有人口/驻军数据就视为已初始化，
	# 避免升级时重复随机人口或重复生成驻军。
	settlement.population_initialized = bool(data.get(
		"population_initialized", settlement.population > 0
	))
	settlement.garrison_initialized = bool(data.get(
		"garrison_initialized", not settlement.garrison_unit_ids.is_empty()
	))

	return settlement


static func _read_vector2(value: Variant) -> Vector2:
	if value is Array and (value as Array).size() >= 2:
		var values: Array = value
		return Vector2(float(values[0]), float(values[1]))
	return Vector2.ZERO
