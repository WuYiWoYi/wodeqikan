class_name VillageElderData
extends RefCounted
## 村庄头人的持久化运行时数据。
##
## 头人是村庄中的独立人物身份，不是 SettlementData 本身，也不属于贵族体系。
## 关系度与贵族个人关系使用同一范围；键为关系另一端的人物稳定 ID。
## 本文件只提供数据与序列化，不负责创建、关系结算或 UI。

var elder_id: String = ""
var display_name: String = ""
## 所属村庄的 SettlementData.settlement_id；空字符串仅用于异常数据兜底。
var village_id: String = ""
## 头人文化 ID；与所属村庄文化一致，持久化，不按当前位置临时推断。
var culture_id: String = ""
## 可选家族归属；当前世界配置默认为空，不从村庄所有权推断个人家族。
var house_id: String = ""
var alive: bool = true

## 与其他人物（包括玩家）的个人关系：{ person_id: -100..100 }
var relationships: Dictionary = {}


func get_relationship(other_person_id: String) -> int:
	return int(relationships.get(other_person_id, 0))


func set_relationship(other_person_id: String, value: int) -> void:
	relationships[other_person_id] = clampi(value, -100, 100)


func to_dict() -> Dictionary:
	return {
		"elder_id": elder_id,
		"display_name": display_name,
		"village_id": village_id,
		"culture_id": culture_id,
		"house_id": house_id,
		"alive": alive,
		"relationships": relationships.duplicate(true),
	}


static func from_dict(data: Dictionary) -> VillageElderData:
	var elder := VillageElderData.new()
	elder.elder_id = str(data.get("elder_id", ""))
	elder.display_name = str(data.get("display_name", ""))
	elder.village_id = str(data.get("village_id", ""))
	elder.culture_id = str(data.get("culture_id", ""))
	elder.house_id = str(data.get("house_id", ""))
	elder.alive = bool(data.get("alive", true))
	var relationships_value: Variant = data.get("relationships", {})
	if relationships_value is Dictionary:
		elder.relationships = (relationships_value as Dictionary).duplicate(true)
	return elder
