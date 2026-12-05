class_name WorldLogEntry
extends RefCounted
## 世界日志中的单条记录。
##
## 只保存事件类型、发生时间与显示文本；不持有 UI、管理器或场景节点。

enum EventType {
	OTHER,
	BATTLE_STARTED,
	BATTLE_FINISHED,
	PARTY_ELIMINATED,
	PLAYER_ENCOUNTER,
	SETTLEMENT_ENTERED,
	SETTLEMENT_EXITED,
	FIEF_RECRUITED,
	ADVENTURER_RECRUITED,
	NOBLE_DIED,
	HOUSE_LEADER_CHANGED,
	KINGDOM_PENDING,
	## 玩家在村庄/城镇市场成功完成的交易；NPC 交易不写入世界日志。
	PLAYER_TRADE,
	## 王国外交状态与贡金协议的重要变化。
	DIPLOMACY_WAR_DECLARED,
	DIPLOMACY_PEACE_OFFERED,
	DIPLOMACY_PEACE_REJECTED,
	DIPLOMACY_PEACE_TREATY,
	DIPLOMACY_TRIBUTE_STARTED,
	DIPLOMACY_TRIBUTE_COMPLETED,
	DIPLOMACY_TRIBUTE_CANCELLED,
	DIPLOMACY_TRIBUTE_SHORTAGE,
	DIPLOMACY_LORD_CAPTURED,
	DIPLOMACY_SETTLEMENT_LOST,
	## 玩家部队补给不足；只在状态切换到不足时记录。
	PLAYER_SUPPLY_LOW,
	## 玩家本人被俘/逃脱（或被释放）。
	PLAYER_CAPTURED,
	PLAYER_ESCAPED,
	## 玩家所属王国启用的政策发生变化。
	KINGDOM_POLICY_CHANGED,
	## 玩家所属王国攻占敌方封地。
	KINGDOM_SETTLEMENT_CAPTURED,
	## 非王国玩家（独立家族或无家族个人）被目标王国宣战。
	## 新事件类型只能追加在末尾，避免旧存档持久化的整数值发生偏移。
	PLAYER_WAR_DECLARED,
	## 玩家家族或玩家所属王国的领地遭到敌对势力攻击。
	PLAYER_SETTLEMENT_UNDER_ATTACK,
	## 玩家首次与某位 NPC 成功对话并解锁其百科信息。
	CHARACTER_DISCOVERED,
}

## 日志分类决定“是否与玩家相关”，由产生事实的系统按玩家身份判定；
## UI 只读取分类，不按文本关键词推断。
enum Category {
	PUBLIC,
	PLAYER,
	FAMILY,
	KINGDOM,
}

## 事件性质决定字体颜色：普通（白）、有利（绿）、不利（红）。
enum Tone {
	NEUTRAL,
	POSITIVE,
	NEGATIVE,
}

const MAX_EVENT_TYPE: int = EventType.CHARACTER_DISCOVERED

var event_type: EventType = EventType.OTHER
var category: Category = Category.PUBLIC
var tone: Tone = Tone.NEUTRAL
var world_time_seconds: float = 0.0
var time_text: String = ""
var text: String = ""
var metadata: Dictionary = {}


## 旧存档缺少 category/tone 时按事件类型恢复默认分类与颜色。
static func default_category_for(type_value: EventType) -> Category:
	match type_value:
		EventType.BATTLE_STARTED, EventType.BATTLE_FINISHED, \
		EventType.PARTY_ELIMINATED, EventType.PLAYER_ENCOUNTER, \
		EventType.SETTLEMENT_ENTERED, EventType.SETTLEMENT_EXITED, \
		EventType.FIEF_RECRUITED, EventType.ADVENTURER_RECRUITED, \
		EventType.PLAYER_TRADE, EventType.PLAYER_SUPPLY_LOW, \
		EventType.PLAYER_CAPTURED, EventType.PLAYER_ESCAPED, \
		EventType.PLAYER_WAR_DECLARED, EventType.CHARACTER_DISCOVERED:
			return Category.PLAYER
		EventType.PLAYER_SETTLEMENT_UNDER_ATTACK:
			return Category.FAMILY
		EventType.NOBLE_DIED, EventType.HOUSE_LEADER_CHANGED, \
		EventType.DIPLOMACY_LORD_CAPTURED:
			return Category.FAMILY
		EventType.KINGDOM_PENDING, EventType.DIPLOMACY_SETTLEMENT_LOST, \
		EventType.KINGDOM_POLICY_CHANGED, EventType.KINGDOM_SETTLEMENT_CAPTURED:
			return Category.KINGDOM
		_:
			return Category.PUBLIC


static func default_tone_for(type_value: EventType) -> Tone:
	match type_value:
		EventType.NOBLE_DIED, EventType.DIPLOMACY_LORD_CAPTURED, \
		EventType.DIPLOMACY_SETTLEMENT_LOST, EventType.PLAYER_SUPPLY_LOW, \
		EventType.PLAYER_CAPTURED, EventType.PLAYER_WAR_DECLARED, \
		EventType.PLAYER_SETTLEMENT_UNDER_ATTACK:
			return Tone.NEGATIVE
		EventType.PLAYER_ESCAPED, EventType.KINGDOM_SETTLEMENT_CAPTURED:
			return Tone.POSITIVE
		_:
			return Tone.NEUTRAL


func to_dict() -> Dictionary:
	return {
		"event_type": int(event_type),
		"category": int(category),
		"tone": int(tone),
		"world_time_seconds": world_time_seconds,
		"time_text": time_text,
		"text": text,
		"metadata": metadata.duplicate(true),
	}


static func from_dict(data: Dictionary) -> WorldLogEntry:
	var entry := WorldLogEntry.new()
	var type_value: int = int(data.get("event_type", EventType.OTHER))
	if type_value < int(EventType.OTHER) or type_value > MAX_EVENT_TYPE:
		type_value = int(EventType.OTHER)
	entry.event_type = type_value as EventType
	var category_value: int = int(data.get(
		"category", int(default_category_for(entry.event_type))
	))
	if category_value < int(Category.PUBLIC) or category_value > int(Category.KINGDOM):
		category_value = int(default_category_for(entry.event_type))
	entry.category = category_value as Category
	var tone_value: int = int(data.get(
		"tone", int(default_tone_for(entry.event_type))
	))
	if tone_value < int(Tone.NEUTRAL) or tone_value > int(Tone.NEGATIVE):
		tone_value = int(default_tone_for(entry.event_type))
	entry.tone = tone_value as Tone
	entry.world_time_seconds = float(data.get("world_time_seconds", 0.0))
	entry.time_text = str(data.get("time_text", ""))
	entry.text = str(data.get("text", ""))
	var metadata_value: Variant = data.get("metadata", {})
	if metadata_value is Dictionary:
		entry.metadata = (metadata_value as Dictionary).duplicate(true)
	return entry
