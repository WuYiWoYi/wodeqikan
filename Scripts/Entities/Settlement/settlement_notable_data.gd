class_name SettlementNotableData
extends RefCounted
## 城镇要人的持久化人物数据（商人 / 铁匠）。
##
## 商人与铁匠是城镇中的独立人物身份，不是地点本身，也不属于贵族体系。
## 姓名与文化在首次初始化时写入，之后随存档读取，不因场景重建或百科刷新重新随机。
## 本文件只提供数据与序列化，不负责创建、命名或 UI。

enum Role {
	MERCHANT,
	BLACKSMITH,
}

var notable_id: String = ""
var role: Role = Role.MERCHANT
var display_name: String = ""
## 所属城镇的 SettlementData.settlement_id；空字符串仅用于异常数据兜底。
var settlement_id: String = ""
## 人物文化 ID；与所属城镇文化一致，持久化。
var culture_id: String = ""
var alive: bool = true


func is_merchant() -> bool:
	return role == Role.MERCHANT


func get_role_text() -> String:
	return "城镇商人" if role == Role.MERCHANT else "城镇铁匠"


func to_dict() -> Dictionary:
	return {
		"notable_id": notable_id,
		"role": int(role),
		"display_name": display_name,
		"settlement_id": settlement_id,
		"culture_id": culture_id,
		"alive": alive,
	}


static func from_dict(data: Dictionary) -> SettlementNotableData:
	var notable := SettlementNotableData.new()
	notable.notable_id = str(data.get("notable_id", ""))
	var role_value: int = int(data.get("role", int(Role.MERCHANT)))
	notable.role = Role.BLACKSMITH if role_value == int(Role.BLACKSMITH) \
		else Role.MERCHANT
	notable.display_name = str(data.get("display_name", ""))
	notable.settlement_id = str(data.get("settlement_id", ""))
	notable.culture_id = str(data.get("culture_id", ""))
	notable.alive = bool(data.get("alive", true))
	return notable
