class_name CharacterDiscoveryManager
extends RefCounted
## 百科人物发现状态与首次发现事件。
##
## 发现状态是玩家存档中的百科解锁进度，不写入人物真实身份数据。
## 统一入口 discover_character() 负责幂等判定、写日志与广播屏幕提示；
## 对话入口只调用该入口，不各自维护发现逻辑。
##
## 只读取现有贵族/头人/要人数据生成称谓，不修改任何人物或政治字段。

var _context: WorldContext = null
## { 稳定人物 ID: true }；玩家本人不写入该集合，由 is_discovered() 直接视为已发现。
var _discovered: Dictionary = {}


func setup(context: WorldContext) -> void:
	_context = context


## 玩家本人始终视为已发现，且不参与首次对话发现判定。
func is_player_character(person_id: String) -> bool:
	return _context != null and not _context.player_lord_id.is_empty() \
		and person_id == _context.player_lord_id


func is_discovered(person_id: String) -> bool:
	var character_id: String = person_id.strip_edges()
	if character_id.is_empty():
		return false
	if is_player_character(character_id):
		return true
	return _discovered.has(character_id)


## 首次发现统一入口。只有可识别的百科人物才会成功：
## 已发现、玩家本人、未知 ID 与未存活的 NPC 都返回 false，不产生日志或提示。
## 返回 true 表示本次调用真正完成了首次发现。
func discover_character(person_id: String) -> bool:
	var character_id: String = person_id.strip_edges()
	if character_id.is_empty() or _context == null:
		return false
	if is_player_character(character_id):
		return false
	if _discovered.has(character_id):
		return false
	var info: Dictionary = _resolve_character(character_id)
	if info.is_empty():
		return false
	# 先更新状态，再写日志与广播；重复入口在状态写入后立即返回，保证幂等。
	_discovered[character_id] = true
	var log_text: String = build_discovery_log_text(character_id)
	if not log_text.is_empty() and _context.world_log_manager != null:
		_context.world_log_manager.add_event(
			WorldLogEntry.EventType.CHARACTER_DISCOVERED,
			log_text,
			{"character_id": character_id}
		)
	EventBus.character_discovered.emit(character_id)
	return true


## 发现日志文本；身份与所属关系按当前数据动态生成。
func build_discovery_log_text(person_id: String) -> String:
	var info: Dictionary = _resolve_character(person_id.strip_edges())
	if info.is_empty():
		return ""
	var title: String = _character_title(info)
	return "你新结识了%s" % title if not title.is_empty() else ""


func get_discovered_ids() -> Array:
	var ids: Array[String] = []
	for key: Variant in _discovered.keys():
		ids.append(str(key))
	ids.sort()
	return ids


func to_dict() -> Dictionary:
	return {"discovered_ids": get_discovered_ids()}


## 读取存档发现集合；缺失字段时保持空集合，旧存档全部按未发现处理。
func load_from_dict(data: Variant) -> void:
	_discovered.clear()
	var ids: Array = []
	if data is Dictionary:
		var value: Variant = (data as Dictionary).get("discovered_ids", [])
		if value is Array:
			ids = value as Array
	elif data is Array:
		ids = data as Array
	for value: Variant in ids:
		var character_id: String = str(value).strip_edges()
		if not character_id.is_empty():
			_discovered[character_id] = true


## 解析当前可识别的百科人物；玩家本人、死亡人物与未知 ID 不进入发现流程。
func _resolve_character(person_id: String) -> Dictionary:
	if _context == null or person_id.is_empty():
		return {}
	if _context.noble_manager != null:
		var noble := _context.noble_manager.get_noble(person_id)
		if noble != null and noble.alive and not noble.is_player_lord:
			return {"kind": "noble", "noble": noble}
	if _context.settlement_manager != null:
		var elder := _context.settlement_manager.get_village_elder(person_id)
		if elder != null and elder.alive:
			return {
				"kind": "elder",
				"elder": elder,
				"settlement": _context.settlement_manager.get_settlement(
					elder.village_id
				),
			}
		for settlement: SettlementData in \
				_context.settlement_manager.get_all_settlements():
			for notable: SettlementNotableData in [
				settlement.town_merchant, settlement.town_blacksmith
			]:
				if notable != null and notable.alive \
						and notable.notable_id == person_id:
					return {
						"kind": "notable",
						"notable": notable,
						"settlement": settlement,
					}
	return {}


func _character_title(info: Dictionary) -> String:
	match str(info.get("kind", "")):
		"noble":
			return _noble_title(info.get("noble") as NobleData)
		"elder":
			return _elder_title(
				info.get("elder") as VillageElderData,
				info.get("settlement") as SettlementData
			)
		"notable":
			return _notable_title(
				info.get("notable") as SettlementNotableData,
				info.get("settlement") as SettlementData
			)
	return ""


func _noble_title(noble: NobleData) -> String:
	if noble == null:
		return ""
	var noble_name: String = noble.display_name
	var house := _house_for_noble(noble)
	var kingdom := _kingdom_for_house(house)
	if noble.is_king and kingdom != null:
		return "%s的国王%s" % [kingdom.kingdom_name, noble_name]
	if kingdom != null:
		return "%s的封臣%s" % [kingdom.kingdom_name, noble_name]
	if house == null:
		return noble_name
	# 运行时家族名通常已含“家族”后缀，避免显示为“XX家族家族的领袖”。
	var house_label: String = house.house_name
	if not house_label.ends_with("家族"):
		house_label += "家族"
	var is_leader: bool = noble.is_house_leader \
		or house.leader_noble_id == noble.lord_id
	return "%s的%s%s" % [
		house_label, "领袖" if is_leader else "成员", noble_name,
	]


func _elder_title(
	elder: VillageElderData, settlement: SettlementData
) -> String:
	if elder == null:
		return ""
	var elder_name: String = elder.display_name
	if settlement != null and not settlement.display_name.strip_edges().is_empty():
		return "%s的头人%s" % [settlement.display_name, elder_name]
	return "村庄头人%s" % elder_name


func _notable_title(
	notable: SettlementNotableData, settlement: SettlementData
) -> String:
	if notable == null:
		return ""
	var role_text: String = "商人" if notable.is_merchant() else "铁匠"
	var notable_name: String = notable.display_name
	if settlement != null and not settlement.display_name.strip_edges().is_empty():
		return "%s的%s%s" % [settlement.display_name, role_text, notable_name]
	return "城镇%s%s" % [role_text, notable_name]


func _house_for_noble(noble: NobleData) -> HouseData:
	if noble == null or noble.house_id.is_empty() or _context == null \
			or _context.house_manager == null:
		return null
	return _context.house_manager.get_house(noble.house_id)


func _kingdom_for_house(house: HouseData) -> KingdomData:
	if house == null or _context == null or _context.kingdom_manager == null:
		return null
	return _context.kingdom_manager.get_kingdom_for_house(house.house_id)
