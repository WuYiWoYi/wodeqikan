class_name KingdomDiplomacyData
extends RefCounted
## 两个王国之间唯一的一条双边外交记录。
##
## 每个方向独立保存和平指数与战争指数：
## - a_to_b / b_to_a 不是同一条数据；
## - 真正的战争/和平状态仍以 KingdomManager 的对称关系为权威，
##   relation_state 只记录本记录最近一次同步到的状态。
##
## 每对王国只允许一条记录，键由 DiplomacyManager 生成。

## 与 KingdomManager 的战争状态保持一致；不单独作为权威来源。
enum RelationState {
	PEACE,
	WAR,
}

enum OfferStatus {
	NONE,
	PENDING,
	ACCEPTED,
	REJECTED,
}

var kingdom_a_id: String = ""
var kingdom_b_id: String = ""
## 最近一次与 KingdomManager 同步到的关系状态。
var relation_state: RelationState = RelationState.PEACE

var a_peace_index: int = 100
var a_war_index: float = 0.0
var b_peace_index: int = 100
var b_war_index: float = 0.0

## 议和请求：提出方、接受方、状态与处理日期。
## 同一天不能重复处理同一条请求；被拒绝后下一天才能再次掷骰。
var offer_proposer_kingdom_id: String = ""
var offer_target_kingdom_id: String = ""
var offer_status: OfferStatus = OfferStatus.NONE
var offer_day: int = -1

## 和平协议（贡金）：从议和成功后的下一个游戏日开始支付。
var tribute_payer_kingdom_id: String = ""
var tribute_receiver_kingdom_id: String = ""
var tribute_daily_amount: int = 0
var tribute_remaining_days: int = 0
## 上一次实际完成贡金结算的游戏日；-1 表示尚未支付。
var tribute_last_paid_day: int = -1


static func make_key(kingdom_a: String, kingdom_b: String) -> String:
	if kingdom_a <= kingdom_b:
		return "%s|%s" % [kingdom_a, kingdom_b]
	return "%s|%s" % [kingdom_b, kingdom_a]


func setup_pair(
	first_kingdom_id: String,
	second_kingdom_id: String,
	config: DiplomacyConfig,
	at_war: bool = false
) -> void:
	if first_kingdom_id <= second_kingdom_id:
		kingdom_a_id = first_kingdom_id
		kingdom_b_id = second_kingdom_id
	else:
		kingdom_a_id = second_kingdom_id
		kingdom_b_id = first_kingdom_id
	var peace_initial: int = config.peace_index_initial if config != null else 100
	a_peace_index = peace_initial
	b_peace_index = peace_initial
	relation_state = RelationState.WAR if at_war else RelationState.PEACE
	var war_initial: float = config.war_index_initial if config != null else 100.0
	a_war_index = war_initial if at_war else 0.0
	b_war_index = war_initial if at_war else 0.0
	offer_proposer_kingdom_id = ""
	offer_target_kingdom_id = ""
	offer_status = OfferStatus.NONE
	offer_day = -1
	clear_tribute()


func has_kingdom(kingdom_id: String) -> bool:
	return kingdom_id == kingdom_a_id or kingdom_id == kingdom_b_id


func other_kingdom_id(kingdom_id: String) -> String:
	if kingdom_id == kingdom_a_id:
		return kingdom_b_id
	if kingdom_id == kingdom_b_id:
		return kingdom_a_id
	return ""


func get_peace_index(kingdom_id: String) -> int:
	return a_peace_index if kingdom_id == kingdom_a_id else b_peace_index


func set_peace_index(kingdom_id: String, value: int, config: DiplomacyConfig) -> void:
	var low: int = config.peace_index_min if config != null else 0
	var high: int = config.peace_index_max if config != null else 100
	var clamped: int = clampi(value, low, high)
	if kingdom_id == kingdom_a_id:
		a_peace_index = clamped
	elif kingdom_id == kingdom_b_id:
		b_peace_index = clamped


func get_war_index(kingdom_id: String) -> float:
	return a_war_index if kingdom_id == kingdom_a_id else b_war_index


func set_war_index(kingdom_id: String, value: float) -> void:
	var clamped: float = clampf(value, 0.0, 100.0)
	if kingdom_id == kingdom_a_id:
		a_war_index = clamped
	elif kingdom_id == kingdom_b_id:
		b_war_index = clamped


func add_war_index(kingdom_id: String, delta: float) -> void:
	set_war_index(kingdom_id, get_war_index(kingdom_id) + delta)


func reset_indexes_for_peace(config: DiplomacyConfig) -> void:
	var peace_initial: int = config.peace_index_initial if config != null else 100
	a_peace_index = peace_initial
	b_peace_index = peace_initial
	a_war_index = 0.0
	b_war_index = 0.0


func reset_indexes_for_war(config: DiplomacyConfig) -> void:
	var peace_initial: int = config.peace_index_initial if config != null else 100
	var war_initial: float = config.war_index_initial if config != null else 100.0
	a_peace_index = peace_initial
	b_peace_index = peace_initial
	a_war_index = war_initial
	b_war_index = war_initial


func clear_offer() -> void:
	offer_proposer_kingdom_id = ""
	offer_target_kingdom_id = ""
	offer_status = OfferStatus.NONE
	offer_day = -1


func is_offer_pending() -> bool:
	return offer_status == OfferStatus.PENDING


func has_tribute() -> bool:
	return (
		not tribute_payer_kingdom_id.is_empty()
		and not tribute_receiver_kingdom_id.is_empty()
		and tribute_remaining_days > 0
	)


func clear_tribute() -> void:
	tribute_payer_kingdom_id = ""
	tribute_receiver_kingdom_id = ""
	tribute_daily_amount = 0
	tribute_remaining_days = 0
	tribute_last_paid_day = -1


## 旧存档/异常数据收敛；不猜测缺失的历史状态。
func sanitize(config: DiplomacyConfig) -> void:
	var low: int = config.peace_index_min if config != null else 0
	var high: int = config.peace_index_max if config != null else 100
	a_peace_index = clampi(a_peace_index, low, high)
	b_peace_index = clampi(b_peace_index, low, high)
	a_war_index = clampf(a_war_index, 0.0, 100.0)
	b_war_index = clampf(b_war_index, 0.0, 100.0)
	if relation_state != RelationState.WAR:
		relation_state = RelationState.PEACE
	if offer_status < OfferStatus.NONE or offer_status > OfferStatus.REJECTED:
		offer_status = OfferStatus.NONE
	if offer_status == OfferStatus.PENDING:
		# 存档中的未处理请求恢复后不跨日补处理；保留状态供展示，下一天重新判定。
		pass
	tribute_daily_amount = maxi(0, tribute_daily_amount)
	tribute_remaining_days = maxi(0, tribute_remaining_days)
	if tribute_payer_kingdom_id.is_empty() \
			or tribute_receiver_kingdom_id.is_empty() \
			or tribute_payer_kingdom_id == tribute_receiver_kingdom_id:
		clear_tribute()


func to_dict() -> Dictionary:
	return {
		"kingdom_a_id": kingdom_a_id,
		"kingdom_b_id": kingdom_b_id,
		"relation_state": int(relation_state),
		"a_peace_index": a_peace_index,
		"a_war_index": a_war_index,
		"b_peace_index": b_peace_index,
		"b_war_index": b_war_index,
		"offer_proposer_kingdom_id": offer_proposer_kingdom_id,
		"offer_target_kingdom_id": offer_target_kingdom_id,
		"offer_status": int(offer_status),
		"offer_day": offer_day,
		"tribute_payer_kingdom_id": tribute_payer_kingdom_id,
		"tribute_receiver_kingdom_id": tribute_receiver_kingdom_id,
		"tribute_daily_amount": tribute_daily_amount,
		"tribute_remaining_days": tribute_remaining_days,
		"tribute_last_paid_day": tribute_last_paid_day,
	}


static func from_dict(data: Dictionary, config: DiplomacyConfig) -> KingdomDiplomacyData:
	var record := KingdomDiplomacyData.new()
	var first: String = str(data.get("kingdom_a_id", ""))
	var second: String = str(data.get("kingdom_b_id", ""))
	var state_value: int = int(data.get("relation_state", RelationState.PEACE))
	record.kingdom_a_id = first
	record.kingdom_b_id = second
	record.a_peace_index = int(data.get("a_peace_index", 100))
	record.a_war_index = float(data.get("a_war_index", 0.0))
	record.b_peace_index = int(data.get("b_peace_index", 100))
	record.b_war_index = float(data.get("b_war_index", 0.0))
	record.relation_state = (
		RelationState.WAR if state_value == int(RelationState.WAR)
		else RelationState.PEACE
	)
	record.offer_proposer_kingdom_id = str(
		data.get("offer_proposer_kingdom_id", "")
	)
	record.offer_target_kingdom_id = str(data.get("offer_target_kingdom_id", ""))
	record.offer_status = int(
		data.get("offer_status", int(OfferStatus.NONE))
	) as OfferStatus
	record.offer_day = int(data.get("offer_day", -1))
	record.tribute_payer_kingdom_id = str(
		data.get("tribute_payer_kingdom_id", "")
	)
	record.tribute_receiver_kingdom_id = str(
		data.get("tribute_receiver_kingdom_id", "")
	)
	record.tribute_daily_amount = maxi(
		0, int(data.get("tribute_daily_amount", 0))
	)
	record.tribute_remaining_days = maxi(
		0, int(data.get("tribute_remaining_days", 0))
	)
	record.tribute_last_paid_day = int(data.get("tribute_last_paid_day", -1))

	# 旧数据可能以相反顺序保存；统一成字典序并交换两个方向的指数。
	if record.kingdom_a_id > record.kingdom_b_id:
		var old_a: String = record.kingdom_a_id
		record.kingdom_a_id = record.kingdom_b_id
		record.kingdom_b_id = old_a
		var old_peace: int = record.a_peace_index
		record.a_peace_index = record.b_peace_index
		record.b_peace_index = old_peace
		var old_war: float = record.a_war_index
		record.a_war_index = record.b_war_index
		record.b_war_index = old_war
	record.sanitize(config)
	return record
