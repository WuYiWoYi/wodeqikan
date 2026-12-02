class_name DiplomacyConfig
extends Resource
## 王国外交、和平/战争指数、议和贡金与家族税收分配的静态参数。
##
## 所有数值集中在本资源（Data/Kingdoms/diplomacy_config.tres），
## 每日结算与 UI 都不允许再写死另一套参数。

@export var peace_index_min: int = 0
@export var peace_index_max: int = 100
## 和平状态下的初始和平指数；宣战后也会重置为该值。
@export var peace_index_initial: int = 100
## 和平指数低于该值时进入主动宣战判定（严格小于）。
@export var peace_war_threshold: int = 10
@export var peace_index_daily_decrease_min: int = 1
@export var peace_index_daily_decrease_max: int = 3
## 设计目标均值；实际随机由 peace_decrease_weights 控制。
@export var peace_index_daily_decrease_average: float = 2.2
## 对应 min..max 每个整数的抽样权重；默认 [2,4,4] → 均值 2.2。
@export var peace_decrease_weights: PackedInt32Array = PackedInt32Array([2, 4, 4])

## 战争指数低于该值时，该王国每日有概率主动提出议和（严格小于）。
@export var war_index_offer_threshold: float = 10.0
## 每日只掷一次骰子；不是每帧、也不是每个 tick。
@export var peace_offer_daily_probability: float = 0.35
## 接受方自己的战争指数低于该值时接受议和（严格小于）。
@export var peace_accept_war_index_threshold: float = 50.0

@export var war_index_initial: float = 100.0
## 每损失 1 名士兵降低的战争指数；按真实阵亡人数累计，不按战斗场次固定扣除。
@export var war_index_troop_loss_factor: float = 0.05
## 每名 NPC 贵族领主被敌对王国俘虏时，其所属王国对敌方的战争指数损失。
@export var war_index_lord_captured_penalty: float = 15.0
## 每失去一处领地时，失去方对占领方的战争指数损失；本次所有类型同权重。
@export var war_index_settlement_lost_penalty: float = 25.0

## 贡金 = (接受方战争指数 - 主动方战争指数) × 该系数，向下取整且不低于 0。
@export var tribute_gold_per_war_index: int = 20
@export var treaty_duration_days: int = 30

## 政策预留：本次只实现 AVERAGE；后续可扩展为按财富/封地/身份等分配。
@export var tribute_payment_distribution_policy: String = "AVERAGE"
@export var tribute_income_distribution_policy: String = "AVERAGE"
@export var family_tax_distribution_policy: String = "AVERAGE"


func sanitize() -> void:
	peace_index_min = maxi(0, peace_index_min)
	peace_index_max = maxi(peace_index_min + 1, peace_index_max)
	peace_index_initial = clampi(
		peace_index_initial, peace_index_min, peace_index_max
	)
	peace_war_threshold = clampi(
		peace_war_threshold, peace_index_min + 1, peace_index_max
	)
	peace_index_daily_decrease_min = maxi(1, peace_index_daily_decrease_min)
	peace_index_daily_decrease_max = maxi(
		peace_index_daily_decrease_min, peace_index_daily_decrease_max
	)
	peace_index_daily_decrease_average = clampf(
		peace_index_daily_decrease_average,
		float(peace_index_daily_decrease_min),
		float(peace_index_daily_decrease_max)
	)
	var expected_weights: int = (
		peace_index_daily_decrease_max - peace_index_daily_decrease_min + 1
	)
	if peace_decrease_weights.size() != expected_weights:
		peace_decrease_weights = PackedInt32Array([2, 4, 4])
	var weight_total: int = 0
	for index: int in range(peace_decrease_weights.size()):
		peace_decrease_weights[index] = maxi(0, peace_decrease_weights[index])
		weight_total += peace_decrease_weights[index]
	if weight_total <= 0:
		peace_decrease_weights = PackedInt32Array([2, 4, 4])

	war_index_offer_threshold = maxf(0.0, war_index_offer_threshold)
	peace_offer_daily_probability = clampf(
		peace_offer_daily_probability, 0.0, 1.0
	)
	peace_accept_war_index_threshold = maxf(
		0.0, peace_accept_war_index_threshold
	)
	war_index_initial = maxf(0.0, war_index_initial)
	war_index_troop_loss_factor = maxf(0.0, war_index_troop_loss_factor)
	war_index_lord_captured_penalty = maxf(
		0.0, war_index_lord_captured_penalty
	)
	war_index_settlement_lost_penalty = maxf(
		0.0, war_index_settlement_lost_penalty
	)
	tribute_gold_per_war_index = maxi(0, tribute_gold_per_war_index)
	treaty_duration_days = maxi(0, treaty_duration_days)
	if tribute_payment_distribution_policy.strip_edges().is_empty():
		tribute_payment_distribution_policy = "AVERAGE"
	if tribute_income_distribution_policy.strip_edges().is_empty():
		tribute_income_distribution_policy = "AVERAGE"
	if family_tax_distribution_policy.strip_edges().is_empty():
		family_tax_distribution_policy = "AVERAGE"


## 每日和平指数下降值：按配置权重抽样；同一天的随机只在日结算时生成一次。
func draw_peace_decrease(rng: RandomNumberGenerator) -> int:
	if rng == null:
		return peace_index_daily_decrease_min
	var value_count: int = (
		peace_index_daily_decrease_max - peace_index_daily_decrease_min + 1
	)
	if peace_decrease_weights.size() != value_count:
		return rng.randi_range(
			peace_index_daily_decrease_min, peace_index_daily_decrease_max
		)
	var total: int = 0
	for weight: int in peace_decrease_weights:
		total += maxi(0, weight)
	if total <= 0:
		return peace_index_daily_decrease_min
	var roll: int = rng.randi_range(1, total)
	var cursor: int = 0
	for index: int in range(value_count):
		cursor += maxi(0, peace_decrease_weights[index])
		if roll <= cursor:
			return peace_index_daily_decrease_min + index
	return peace_index_daily_decrease_max
