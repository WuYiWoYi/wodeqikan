class_name KingdomData
extends RefCounted
## 王国的持久化运行时数据。
##
## 王国由统治家族与若干附庸家族组成：
## - ruling_house_id 是唯一统治家族；
## - king_noble_id 必须是统治家族的领袖；
## - vassal_house_ids 只保存附庸家族，统治家族不重复列入；
## - enemy_kingdom_ids 表示正在交战的王国。
##
## 本阶段只建立数据与查询接口，不实现建立王国的操作流程、宣战/停战 UI。

var kingdom_id: String = ""
var kingdom_name: String = ""
## 主体民族名称（如“多拉曼人”）。只用于百科与叙事展示，不产生机制。
var people_name: String = ""
## 王国文化 ID（CultureDefinition.culture_id）。初始值跟随统治家族文化；
## 只用于明确指定的展示位置，不参与外交、战争或天赋结算。
var culture_id: String = ""
var ruling_house_id: String = ""
var king_noble_id: String = ""
var vassal_house_ids: Array[String] = []
var enemy_kingdom_ids: Array[String] = []
var allied_kingdom_ids: Array[String] = []
## 王国政策启用状态：{ policy_id: bool }。
## 缺失的键表示尚未由玩家决策，展示时使用政策配置的默认状态。
var policy_states: Dictionary = {}
var kingdom_color: Color = Color.WHITE
## 失去有效统治家族/国王时置为 false，等待后续政治流程处理。
var is_active: bool = true
## 王国财政兜底账户：贡金收入无有效 AI 领主时暂存于此，
## 支付方无有效 AI 领主时也从此账户兜底。
## 只由 FamilyEconomyManager / DiplomacyManager 写入。
var treasury_gold: float = 0.0


func has_vassal(house_id: String) -> bool:
	return vassal_house_ids.has(house_id)


func is_at_war_with(other_kingdom_id: String) -> bool:
	return enemy_kingdom_ids.has(other_kingdom_id)


func is_allied_with(other_kingdom_id: String) -> bool:
	return allied_kingdom_ids.has(other_kingdom_id)


## 缺失键返回 default_enabled，让旧存档沿用政策配置的默认状态。
func is_policy_enabled(policy_id: String, default_enabled: bool) -> bool:
	var value: Variant = policy_states.get(policy_id)
	return bool(value) if value is bool else default_enabled


func get_all_house_ids() -> Array[String]:
	var result: Array[String] = []
	if not ruling_house_id.is_empty():
		result.append(ruling_house_id)
	for house_id: String in vassal_house_ids:
		if not result.has(house_id):
			result.append(house_id)
	return result


func to_dict() -> Dictionary:
	return {
		"kingdom_id": kingdom_id,
		"kingdom_name": kingdom_name,
		"people_name": people_name,
		"culture_id": culture_id,
		"ruling_house_id": ruling_house_id,
		"king_noble_id": king_noble_id,
		"vassal_house_ids": vassal_house_ids.duplicate(),
		"enemy_kingdom_ids": enemy_kingdom_ids.duplicate(),
		"allied_kingdom_ids": allied_kingdom_ids.duplicate(),
		"policy_states": policy_states.duplicate(),
		"kingdom_color": kingdom_color.to_html(true),
		"is_active": is_active,
		"treasury_gold": treasury_gold,
	}


static func from_dict(data: Dictionary) -> KingdomData:
	var kingdom := KingdomData.new()
	kingdom.kingdom_id = str(data.get("kingdom_id", ""))
	kingdom.kingdom_name = str(data.get("kingdom_name", ""))
	# 旧存档没有民族字段：保持为空，不伪造。
	kingdom.people_name = str(data.get("people_name", ""))
	# 旧存档没有文化字段：保持为空，由 WorldContext 按统治家族补齐一次。
	kingdom.culture_id = str(data.get("culture_id", ""))
	kingdom.ruling_house_id = str(data.get("ruling_house_id", ""))
	kingdom.king_noble_id = str(data.get("king_noble_id", ""))
	kingdom.kingdom_color = Color.from_string(
		str(data.get("kingdom_color", "#ffffffff")), Color.WHITE
	)
	kingdom.is_active = bool(data.get("is_active", true))
	# 旧存档没有王国财政字段：按 0 恢复，不补发历史贡金。
	kingdom.treasury_gold = GoldUtils.normalize(
		float(data.get("treasury_gold", 0.0))
	)

	var vassal_values: Variant = data.get("vassal_house_ids", [])
	if vassal_values is Array:
		for value: Variant in vassal_values:
			var house_id: String = str(value)
			if not house_id.is_empty() and not kingdom.vassal_house_ids.has(house_id):
				kingdom.vassal_house_ids.append(house_id)

	var enemy_values: Variant = data.get("enemy_kingdom_ids", [])
	if enemy_values is Array:
		for value: Variant in enemy_values:
			var enemy_id: String = str(value)
			if not enemy_id.is_empty() and not kingdom.enemy_kingdom_ids.has(enemy_id):
				kingdom.enemy_kingdom_ids.append(enemy_id)

	var allied_values: Variant = data.get("allied_kingdom_ids", [])
	if allied_values is Array:
		for value: Variant in allied_values:
			var allied_id: String = str(value)
			if not allied_id.is_empty() and not kingdom.allied_kingdom_ids.has(allied_id):
				kingdom.allied_kingdom_ids.append(allied_id)

	# 旧存档没有 policy_states：保持空表，读取时回退到政策配置默认值。
	var policy_values: Variant = data.get("policy_states", {})
	if policy_values is Dictionary:
		for policy_id: Variant in policy_values:
			var value: Variant = policy_values[policy_id]
			if value is bool:
				kingdom.policy_states[str(policy_id)] = value
	return kingdom
