class_name SettlementEconomyConfig
extends Resource
## 封地经济与征召参数集中配置（Data/Settlements/settlement_economy_config.tres）。
##
## 本资源只保存可调整的平衡参数，不保存任何单个地点的运行时状态。
## 采邑补充周期、人口/繁荣度成本、冒险者刷新与 AI 征召阈值都集中在这里，
## 避免散落在 SettlementManager / AIManager / UI 中。

@export_category("Fief Recruitment")
## 每组采邑固定人数（同时用于校验配置完整性）。
@export var fief_group_size: int = 6
@export var fief_max_stock: int = 4
@export var fief_initial_stock: int = 4
## 采邑骑乘单位使用的马匹装备配置 ID。
@export var fief_mount_equipment_id: String = "mount_horse_01"
## 成功征召一组后扣除的人口、户数与繁荣度。
## 户数是地点面板显示的人口口径；人口字段继续保留原有规则。
@export var fief_population_cost: int = 4
@export var fief_household_cost: int = 2
@export var fief_prosperity_cost: int = 2

@export_category("Population / Prosperity Bounds")
@export var population_min: int = 0
@export var prosperity_min: int = 0
## 繁荣度上限；繁荣度现在按小数累计，上限需明显高于旧版 0–100。
@export var prosperity_max: float = 5000.0

@export_category("Fief Refill")
## 基础补充周期（世界秒）。实际周期 = 基础周期 × 人口系数 × 繁荣度系数。
@export var refill_base_interval: float = 144.0
@export var refill_population_reference: float = 100.0
@export var refill_prosperity_reference: float = 40.0
## 人口系数 = clamp(reference / max(population, 1), min, max)。
@export var refill_population_factor_min: float = 0.5
@export var refill_population_factor_max: float = 4.0
## 繁荣度系数 = clamp(reference / max(prosperity, 1), min, max)。
@export var refill_prosperity_factor_min: float = 0.6
@export var refill_prosperity_factor_max: float = 3.0

@export_category("Adventurers")
@export var adventurer_max_candidates: int = 5
@export var adventurer_refresh_interval: float = 144.0
@export var adventurer_recruit_cost: int = 1
## 新游戏每个村庄初始生成的候选人数。
@export var adventurer_initial_count: int = 2
@export var adventurer_unit_config_id: String = "infantry_militia"
## 贵族冒险者固定使用三级士兵配置，并自带 fief_mount_equipment_id 对应战马。
@export var noble_adventurer_unit_config_id: String = "infantry_veteran"

@export_category("Households")
## 新世界地点初始户数范围（含上下限）。户数即地点人口统计口径。
@export var village_households_min: int = 100
@export var village_households_max: int = 300
@export var town_households_min: int = 1000
@export var town_households_max: int = 1500
@export var castle_households_min: int = 200
@export var castle_households_max: int = 400

@export_category("Initial Prosperity")
## 新世界城镇/城堡初始繁荣度范围（含上下限，整数）。
## 每座地点独立随机一次并持久化；村庄继续沿用与户数同数量级的公式。
@export var town_prosperity_min: int = 1000
@export var town_prosperity_max: int = 2000
@export var castle_prosperity_min: int = 200
@export var castle_prosperity_max: int = 400

@export_category("Tax / AI")
## 统一基础税率：每点繁荣度每天产生的金币。村庄/城镇/城堡共用。
@export var tax_per_prosperity_per_day: float = 0.1
## 旧版按户税率；保留字段以兼容旧资源配置，不再参与税收计算。
@export var tax_per_household_per_day: float = 0.1
## 旧版税收基数字段；保留以兼容旧存档，不再参与税收计算。
@export var default_tax_base: int = 20
## AI 领主部队人数低于该值时尝试前往自有村庄征召采邑。
@export var ai_lord_recruit_threshold: int = 12

@export_category("Food Stock")
## 城镇/城堡存粮容量。村庄没有存粮。
@export var food_stock_capacity: float = 500.0
## 每户每天产出的粮食。
@export var food_per_household_per_day: float = 0.15
## 每名驻军每天消耗的粮食；城堡与城镇使用同一规则。
@export var food_per_garrison_per_day: float = 1.0
## 每点繁荣度每天消耗的粮食。
@export var food_per_prosperity_per_day: float = 0.1
## 城镇存粮低于该值时启动市场短缺采购；城堡不采购。
@export var food_shortage_threshold: float = 100.0
## 短缺采购每天从城镇市场买入的粮食数量（约 4 天补满 500）。
@export var food_purchase_per_day: float = 125.0
## 缺粮时户数损失比例；实际损失 = max(1, round(户数 × 比例))。
@export var food_shortage_household_loss_ratio: float = 0.01
## 存粮超过容量时，每多少点盈余转化为 1 点繁荣度（不消耗存粮）。
@export var food_surplus_prosperity_divisor: float = 50.0

@export_category("Household Dynamics")
## 和平状态下每天自然增长的户数。
@export var household_natural_growth: int = 1
## 繁荣度高于全局平均值的该倍数时，自然增长归零。
@export var household_high_prosperity_factor: float = 1.5
## 繁荣度低于全局平均值的该倍数时，额外流失户数。
@export var household_low_prosperity_factor: float = 0.5
## 低繁荣度额外流失比例；实际流失 = max(1, round(户数 × 比例))。
@export var household_low_prosperity_loss_ratio: float = 0.005

@export_category("Village Caravan")
## 每次从村庄库存取货的比例。
@export var caravan_load_ratio: float = 0.3
## 村民队伍总载货量（件）。
@export var caravan_capacity: int = 120
## 村民队伍每天清晨出发的小时。
@export var caravan_depart_hour: int = 6
## 目标返村小时；短途队伍据此倒推离开时间，尽量接近该时刻回村。
@export var caravan_return_hour: int = 18
## 巡逻日围绕所属村庄活动的半径（世界像素）；巡逻点必须位于可通行区域。
@export var caravan_patrol_radius: float = 220.0
## 抵达目标地点后到开始交易的最短停留（游戏小时）。
@export var caravan_trade_delay_hours: float = 2.0
## 交易完成后到允许离开目标地点的最短停留（游戏小时），避免交易完立刻走。
@export var caravan_post_trade_stay_hours: float = 1.0
## 正常交易日最早离开目标地点的小时；上午不会提前返村。
@export var caravan_earliest_depart_hour: int = 15
## 村民队伍移动速度（世界像素/秒，未乘大地图统一倍率）。
## 独立于贵族/强盗/玩家部队；由 630 下调 50% 至 315。
@export var caravan_move_speed: float = 315.0
## 村民队伍识敌半径；发现敌对部队后优先逃离。
@export var caravan_sight_range: float = 320.0
## 村民队伍初始成员数量范围（含端点，按村庄随机一次并持久化）。
@export var caravan_member_min: int = 5
@export var caravan_member_max: int = 10
## 旧字段：仅作为缺失 min/max 时的回退值，新世界不再直接使用。
@export var caravan_member_count: int = 3
@export var caravan_unit_config_id: String = "villager_caravan"
## 村民队伍被消灭后，重建等待时间范围（游戏小时，含端点）。
@export var caravan_rebuild_delay_min_hours: int = 24
@export var caravan_rebuild_delay_max_hours: int = 48
## 重建时从村庄扣除的户数；不足时扣到 0。
@export var caravan_rebuild_household_cost: int = 4
## 新世界初始生成时，村民队伍围绕所属村庄散布的半径范围。
## 与贵族部队一致：必须生成在野外，不能直接落在村庄内。
@export var caravan_spawn_min_radius: float = 120.0
@export var caravan_spawn_max_radius: float = 320.0
## 初始位置与任意建筑中心的最小距离，避免落在建筑占用区域。
@export var caravan_spawn_settlement_clearance: float = 100.0
## 初始位置与其他部队的最小距离，避免明显重叠。
@export var caravan_spawn_min_spacing: float = 70.0

@export_category("Town Caravan")
## 城镇要人商队初始成员数量范围（含端点，按队伍随机一次并持久化）。
@export var town_caravan_member_min: int = 10
@export var town_caravan_member_max: int = 20
## 商队独立贸易启动资金；与要人个人金币、玩家金币、家族金库分离。
@export var town_caravan_initial_gold: float = 600.0
## 商队总载货量（件）；只统计可交易货物，不含口粮/草料储备。
@export var town_caravan_capacity: int = 80
## 商队移动速度与识敌半径；复用大地图现有移动接口。
@export var town_caravan_move_speed: float = 315.0
@export var town_caravan_sight_range: float = 320.0
## 商队自身需要预留的食物/草料天数，低于该储备时不出售。
@export var town_caravan_food_reserve_days: int = 7
## 只有货源库存达到该数量时，才允许把食物/草料作为贸易货物。
@export var town_caravan_food_min_source_stock: int = 150
## 单件最低利润与整趟最低利润，过滤无意义的频繁往返。
@export var town_caravan_min_unit_profit: float = 0.1
@export var town_caravan_min_trip_profit: float = 2.0
## 每次完成交易后的重新评估延迟（世界秒，含随机区间）。
@export var town_caravan_decision_min_seconds: float = 5.0
@export var town_caravan_decision_max_seconds: float = 15.0


func sanitize() -> void:
	fief_group_size = maxi(1, fief_group_size)
	fief_max_stock = maxi(1, fief_max_stock)
	fief_initial_stock = clampi(fief_initial_stock, 0, fief_max_stock)
	fief_population_cost = maxi(0, fief_population_cost)
	fief_household_cost = maxi(0, fief_household_cost)
	fief_prosperity_cost = maxi(0, fief_prosperity_cost)
	population_min = maxi(0, population_min)
	prosperity_min = maxi(0, prosperity_min)
	prosperity_max = maxf(float(prosperity_min), prosperity_max)
	refill_base_interval = maxf(1.0, refill_base_interval)
	refill_population_reference = maxf(1.0, refill_population_reference)
	refill_prosperity_reference = maxf(1.0, refill_prosperity_reference)
	refill_population_factor_min = maxf(0.01, refill_population_factor_min)
	refill_population_factor_max = maxf(
		refill_population_factor_min, refill_population_factor_max
	)
	refill_prosperity_factor_min = maxf(0.01, refill_prosperity_factor_min)
	refill_prosperity_factor_max = maxf(
		refill_prosperity_factor_min, refill_prosperity_factor_max
	)
	adventurer_max_candidates = maxi(0, adventurer_max_candidates)
	adventurer_refresh_interval = maxf(1.0, adventurer_refresh_interval)
	adventurer_recruit_cost = maxi(0, adventurer_recruit_cost)
	adventurer_initial_count = clampi(
		adventurer_initial_count, 0, adventurer_max_candidates
	)
	if adventurer_unit_config_id.strip_edges().is_empty():
		adventurer_unit_config_id = "infantry_militia"
	if noble_adventurer_unit_config_id.strip_edges().is_empty():
		noble_adventurer_unit_config_id = "infantry_veteran"
	default_tax_base = maxi(0, default_tax_base)
	village_households_min = maxi(0, village_households_min)
	village_households_max = maxi(village_households_min, village_households_max)
	town_households_min = maxi(0, town_households_min)
	town_households_max = maxi(town_households_min, town_households_max)
	castle_households_min = maxi(0, castle_households_min)
	castle_households_max = maxi(castle_households_min, castle_households_max)
	town_prosperity_min = maxi(0, town_prosperity_min)
	town_prosperity_max = maxi(town_prosperity_min, town_prosperity_max)
	castle_prosperity_min = maxi(0, castle_prosperity_min)
	castle_prosperity_max = maxi(castle_prosperity_min, castle_prosperity_max)
	tax_per_prosperity_per_day = maxf(0.0, tax_per_prosperity_per_day)
	tax_per_household_per_day = maxf(0.0, tax_per_household_per_day)
	ai_lord_recruit_threshold = maxi(1, ai_lord_recruit_threshold)
	food_stock_capacity = maxf(1.0, food_stock_capacity)
	food_per_household_per_day = maxf(0.0, food_per_household_per_day)
	food_per_garrison_per_day = maxf(0.0, food_per_garrison_per_day)
	food_per_prosperity_per_day = maxf(0.0, food_per_prosperity_per_day)
	food_shortage_threshold = clampf(
		food_shortage_threshold, 0.0, food_stock_capacity
	)
	food_purchase_per_day = maxf(0.0, food_purchase_per_day)
	food_shortage_household_loss_ratio = maxf(
		0.0, food_shortage_household_loss_ratio
	)
	food_surplus_prosperity_divisor = maxf(
		1.0, food_surplus_prosperity_divisor
	)
	household_natural_growth = maxi(0, household_natural_growth)
	household_high_prosperity_factor = maxf(
		1.0, household_high_prosperity_factor
	)
	household_low_prosperity_factor = clampf(
		household_low_prosperity_factor, 0.0, 1.0
	)
	household_low_prosperity_loss_ratio = maxf(
		0.0, household_low_prosperity_loss_ratio
	)
	caravan_load_ratio = clampf(caravan_load_ratio, 0.0, 1.0)
	caravan_capacity = maxi(0, caravan_capacity)
	caravan_depart_hour = clampi(caravan_depart_hour, 0, 23)
	caravan_return_hour = clampi(caravan_return_hour, 0, 23)
	caravan_patrol_radius = maxf(0.0, caravan_patrol_radius)
	caravan_trade_delay_hours = maxf(0.0, caravan_trade_delay_hours)
	caravan_post_trade_stay_hours = maxf(0.0, caravan_post_trade_stay_hours)
	caravan_earliest_depart_hour = clampi(caravan_earliest_depart_hour, 0, 23)
	caravan_move_speed = maxf(1.0, caravan_move_speed)
	caravan_sight_range = maxf(1.0, caravan_sight_range)
	caravan_member_min = maxi(1, caravan_member_min)
	caravan_member_max = maxi(caravan_member_min, caravan_member_max)
	caravan_member_count = maxi(1, caravan_member_count)
	caravan_rebuild_delay_min_hours = maxi(0, caravan_rebuild_delay_min_hours)
	caravan_rebuild_delay_max_hours = maxi(
		caravan_rebuild_delay_min_hours, caravan_rebuild_delay_max_hours
	)
	caravan_rebuild_household_cost = maxi(0, caravan_rebuild_household_cost)
	if caravan_unit_config_id.strip_edges().is_empty():
		caravan_unit_config_id = "villager_caravan"
	caravan_spawn_min_radius = maxf(0.0, caravan_spawn_min_radius)
	caravan_spawn_max_radius = maxf(
		caravan_spawn_min_radius, caravan_spawn_max_radius
	)
	caravan_spawn_settlement_clearance = maxf(
		0.0, caravan_spawn_settlement_clearance
	)
	caravan_spawn_min_spacing = maxf(0.0, caravan_spawn_min_spacing)
	town_caravan_member_min = maxi(1, town_caravan_member_min)
	town_caravan_member_max = maxi(town_caravan_member_min, town_caravan_member_max)
	town_caravan_initial_gold = maxf(0.0, town_caravan_initial_gold)
	town_caravan_capacity = maxi(1, town_caravan_capacity)
	town_caravan_move_speed = maxf(1.0, town_caravan_move_speed)
	town_caravan_sight_range = maxf(1.0, town_caravan_sight_range)
	town_caravan_food_reserve_days = maxi(0, town_caravan_food_reserve_days)
	town_caravan_food_min_source_stock = maxi(
		0, town_caravan_food_min_source_stock
	)
	town_caravan_min_unit_profit = maxf(0.0, town_caravan_min_unit_profit)
	town_caravan_min_trip_profit = maxf(0.0, town_caravan_min_trip_profit)
	town_caravan_decision_min_seconds = maxf(
		0.0, town_caravan_decision_min_seconds
	)
	town_caravan_decision_max_seconds = maxf(
		town_caravan_decision_min_seconds, town_caravan_decision_max_seconds
	)
