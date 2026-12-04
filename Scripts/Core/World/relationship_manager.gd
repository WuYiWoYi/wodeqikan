class_name RelationshipManager
extends RefCounted
## 玩家与 NPC 领主个人关系度的唯一读取/分级入口。
##
## 关系度属于人物之间，而不是家族或王国整体关系：
## - 存储复用 NobleData.relationships（LordData 已提供钳制与序列化）；
## - 玩家作为关系一端时，优先使用玩家贵族 ID，其次使用玩家角色单位 ID；
## - 旧存档/新增 NPC 缺失关系时读取默认值 0。
##
## 除本文件外，其他系统不得自行编写关系区间判断。

const MIN_RELATIONSHIP: int = -100
const MAX_RELATIONSHIP: int = 100
const DEFAULT_RELATIONSHIP: int = 0

enum Tier {
	SEVERE_HOSTILE,
	UNFRIENDLY,
	NEUTRAL,
	FRIENDLY,
	VERY_FRIENDLY,
}

var _noble_manager: NobleManager = null
## WorldContext 由 node 持有；关系键在玩家身份建立/读档后动态解析。
var _world_context = null


func setup(noble_manager: NobleManager, world_context) -> void:
	_noble_manager = noble_manager
	_world_context = world_context


## 当前关系键：玩家贵族优先，平民使用玩家角色单位 ID。
func get_player_relation_key() -> String:
	if _world_context == null:
		return ""
	var lord_id: String = str(_world_context.player_lord_id)
	if not lord_id.strip_edges().is_empty():
		return lord_id
	var unit_id: String = str(_world_context.player_unit_id)
	if not unit_id.strip_edges().is_empty():
		return unit_id
	return ""


## 读取玩家与指定 NPC 领主的个人关系度；缺失数据一律返回 0。
func get_relationship(noble_id: String) -> int:
	var noble := _noble_manager.get_noble(noble_id) if _noble_manager != null else null
	if noble == null:
		return DEFAULT_RELATIONSHIP
	var key: String = get_player_relation_key()
	if key.is_empty():
		return DEFAULT_RELATIONSHIP
	return noble.get_relationship(key)


## 写入玩家与指定 NPC 领主的关系度；自动限制在 -100..100。
func set_relationship(noble_id: String, value: int) -> bool:
	var noble := _noble_manager.get_noble(noble_id) if _noble_manager != null else null
	if noble == null:
		return false
	var key: String = get_player_relation_key()
	if key.is_empty():
		return false
	noble.set_relationship(key, clampi(value, MIN_RELATIONSHIP, MAX_RELATIONSHIP))
	return true


## 读取玩家与指定村庄头人的个人关系度；缺失数据一律返回 0。
## 头人关系与贵族个人关系、家族关系完全独立，不使用家族关系回退。
func get_village_elder_relationship(elder_id: String) -> int:
	var elder := _get_village_elder(elder_id)
	if elder == null:
		return DEFAULT_RELATIONSHIP
	var key: String = get_player_relation_key()
	if key.is_empty():
		return DEFAULT_RELATIONSHIP
	return elder.get_relationship(key)


## 写入玩家与指定村庄头人的关系度；自动限制在 -100..100。
func set_village_elder_relationship(elder_id: String, value: int) -> bool:
	var elder := _get_village_elder(elder_id)
	if elder == null:
		return false
	var key: String = get_player_relation_key()
	if key.is_empty():
		return false
	elder.set_relationship(key, clampi(value, MIN_RELATIONSHIP, MAX_RELATIONSHIP))
	return true


## 按稳定人物 ID 读取个人关系：优先贵族，其次村庄头人。
## 仅用于百科等需要统一人物入口的界面；两类关系数据不会互相覆盖。
func get_person_relationship(person_id: String) -> int:
	if person_id.is_empty():
		return DEFAULT_RELATIONSHIP
	if _noble_manager != null and _noble_manager.get_noble(person_id) != null:
		return get_relationship(person_id)
	return get_village_elder_relationship(person_id)


func _get_village_elder(elder_id: String) -> VillageElderData:
	if _world_context == null or elder_id.is_empty():
		return null
	var settlement_manager = _world_context.settlement_manager
	if settlement_manager == null:
		return null
	return settlement_manager.get_village_elder(elder_id)


## 唯一的关系区间分级入口；边界互斥。
static func tier_for(value: int) -> Tier:
	var clamped: int = clampi(value, MIN_RELATIONSHIP, MAX_RELATIONSHIP)
	if clamped <= -30:
		return Tier.SEVERE_HOSTILE
	if clamped <= -10:
		return Tier.UNFRIENDLY
	if clamped <= 9:
		return Tier.NEUTRAL
	if clamped <= 29:
		return Tier.FRIENDLY
	return Tier.VERY_FRIENDLY


static func tier_key(value: int) -> String:
	match tier_for(value):
		Tier.SEVERE_HOSTILE:
			return "SEVERE_HOSTILE"
		Tier.UNFRIENDLY:
			return "UNFRIENDLY"
		Tier.FRIENDLY:
			return "FRIENDLY"
		Tier.VERY_FRIENDLY:
			return "VERY_FRIENDLY"
		_:
			return "NEUTRAL"


static func tier_text(value: int) -> String:
	match tier_for(value):
		Tier.SEVERE_HOSTILE:
			return "严重敌视"
		Tier.UNFRIENDLY:
			return "不友好"
		Tier.FRIENDLY:
			return "友好"
		Tier.VERY_FRIENDLY:
			return "非常友好"
		_:
			return "中立"
