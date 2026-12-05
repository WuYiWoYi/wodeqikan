class_name SaveData
extends RefCounted
## 单个存档的完整持久化容器。
##
## 只保存数据，不保存场景节点。各实体以 ID 为键保存。
## Schema v3 增加世界日志；v4 增加领主、封地所有权、村庄人口/繁荣度、
## 采邑储备、冒险者候选人与玩家领主/玩家角色 ID。
## v5 增加贵族、家族与王国数据；旧存档的 lords 会迁移为 nobles。
## 阶段 11 增加 markets 字段（可选，缺失时按商品配置初始化），不提升 Schema。
## v6（阶段 12）增加独立马匹实例、村庄市场、NPC 背包/资金与每日补给结算日。
## v7（阶段 13）增加伤兵状态、部队俘虏列表、俘虏归属与伤兵治疗结算小时。
## v8 增加战斗经验五级制（旧 1–10 级折算）与 NPC 领主赎回记录。
## v9 增加全地图雇佣兵池、酒馆驻留/流动状态与雇佣兵身份字段。
## v10 增加玩家被俘状态、押送部队、俘虏恢复/逃脱计时与逃脱保护期。
## v11 增加村庄特产/户数/地图 key/破坏状态、非堆叠商品实例与小数金币。
## v12 增加王国双边外交（双向指数、议和、贡金）与家族/王国财政兜底。
## v13 增加玩家与 AI 贵族的个人声望（prestige）。
## v14 增加城堡人口初始化标记与驻军初始化标记；驻军成员仍由
## SettlementData.garrison_unit_ids 保存，士兵数据沿用全局 units。
## v15 增加村庄头人人物数据与玩家-头人个人关系；旧档缺失时由
## SettlementManager 为每个村庄补齐一次，不覆盖已有头人与关系。
## v16 增加士兵履历累计统计（参战场次、击杀数），随 units 保存；
## 旧档缺失时默认为 0，不推断或伪造历史。
## v17 增加地点户数初始化标记与家族金库记录；户数仍沿用 settlements.households，
## 金库余额沿用 houses.treasury_gold。
## v18 增加地点存粮/户数与繁荣度日变化明细、村民队伍阶段与目的地；
## 旧档缺存粮时城镇/城堡按满库存迁移，商队由读档流程按村庄补建。
## v19 增加领主战死后待生成的逃兵队伍记录与村民队伍重建排期；
## 旧档缺失时为空/未排期，不伪造战死或重建历史。
## v20 增加玩家已发现的百科人物 ID 集合；旧档缺失时为空，全部按未发现处理。
## 读取时保留 v1 → v20 的浅迁移入口，缺失字段按安全默认值恢复。

const CURRENT_SCHEMA_VERSION: int = 20
## 战斗经验等级上限；与 CombatExperience.MAX_LEVEL 保持一致。
const MAX_COMBAT_LEVEL: int = 5

var schema_version: int = CURRENT_SCHEMA_VERSION
var project_version: String = "0.2.0"
var saved_at: String = ""

var world_id: String = ""
var world_created_at: String = ""
var world_size: Vector2 = Vector2.ZERO

var world_elapsed_seconds: float = 0.0
var world_base_speed: float = 1.0
var id_counters: Dictionary = {}
## 上一次完成补给结算的游戏日（TimeManager total_days）。
## -1 表示旧存档尚未结算过，读档后以当前日作为起点。
var supply_last_settled_day: int = -1
## 阶段 13：上一次完成伤兵治疗结算的游戏小时（累计小时）。
## -1 表示旧存档/新世界尚未初始化，读档后以当前小时为起点，不补发历史治疗。
var healing_last_settled_hour: int = -1

var player_party_id: String = ""
var player: Dictionary = {}
var world_state: Dictionary = {}
var scene_state: Dictionary = {}
## 世界日志：战斗结果、部队覆灭与遭遇历史。
var world_log: Dictionary = {}

## 以下均为 { 实体 ID: 实体数据字典 }。
var units: Dictionary = {}
var parties: Dictionary = {}
## 贵族数据（v5 权威字段）。
var nobles: Dictionary = {}
## 兼容 v4：旧存档只有 lords；读取时回退到 nobles。
var lords: Dictionary = {}
var houses: Dictionary = {}
var kingdoms: Dictionary = {}
## 王国双边外交：{ last_settled_day, tax_last_settled_day, relations: { key: {...} } }。
## 旧存档缺失时为空，由 DiplomacyManager 以存档时刻为起点初始化。
var diplomacy: Dictionary = {}
var settlements: Dictionary = {}
## 村庄/城镇市场库存：{ settlement_id: { stock, mount_instances, item_instances,
## initialized_items, daily_production_day } }。
## 旧存档缺失时由 MarketManager 按当前商品配置初始化一次。
var markets: Dictionary = {}
## NPC 领主赎回记录：{ ransom_id: { noble_id, status, due_world_seconds, ... } }。
var ransoms: Dictionary = {}
## 全地图雇佣兵池：{ initialized, timers, records: [...] }。
## 旧存档缺失时由 MercenaryManager 首次初始化，只生成一次。
var mercenaries: Dictionary = {}
## 玩家被俘与逃脱状态：{ is_player_captive, captor_party_id, timers, protection }。
## v10 之前的存档缺失时视为未被俘，计时以读档时刻为起点。
var captivity: Dictionary = {}
## 领主战死后待生成的逃兵记录：{ pending: [...], processed: [...] }。
## 记录保存稳定 battle_id + 原部队 ID，重复结算/读档不会重复生成。
var deserters: Dictionary = {}
var factions: Dictionary = {}
var quests: Dictionary = {}
## 玩家当前存档已发现的百科人物稳定 ID；旧存档缺失时为空（全部未发现）。
var discovered_characters: Array = []


func to_dict() -> Dictionary:
	var player_payload: Dictionary = player.duplicate(true)
	player_payload["party_id"] = player_party_id

	return {
		"schema_version": schema_version,
		"project_version": project_version,
		"saved_at": Time.get_datetime_string_from_system(),
		"world": {
			"world_id": world_id,
			"created_at": world_created_at,
			"size": [world_size.x, world_size.y],
		},
		"time": {
			"world_elapsed_seconds": world_elapsed_seconds,
			"world_base_speed": world_base_speed,
			"supply_last_settled_day": supply_last_settled_day,
			"healing_last_settled_hour": healing_last_settled_hour,
		},
		"id_counters": id_counters.duplicate(true),
		"player": player_payload,
		"world_state": world_state.duplicate(true),
		"scene_state": scene_state.duplicate(true),
		"world_log": world_log.duplicate(true),
		"units": units.duplicate(true),
		"parties": parties.duplicate(true),
		"nobles": nobles.duplicate(true),
		"lords": lords.duplicate(true),
		"houses": houses.duplicate(true),
		"kingdoms": kingdoms.duplicate(true),
		"diplomacy": diplomacy.duplicate(true),
		"settlements": settlements.duplicate(true),
		"markets": markets.duplicate(true),
		"ransoms": ransoms.duplicate(true),
		"mercenaries": mercenaries.duplicate(true),
		"captivity": captivity.duplicate(true),
		"deserters": deserters.duplicate(true),
		"factions": factions.duplicate(true),
		"quests": quests.duplicate(true),
		"discovered_characters": discovered_characters.duplicate(true),
	}


## 读取失败（版本不兼容或坏数据）返回 null。
static func from_dict(payload: Dictionary) -> SaveData:
	var save := SaveData.new()
	save.schema_version = int(payload.get("schema_version", 0))
	save.project_version = str(payload.get("project_version", ""))

	if save.schema_version <= 0 or save.schema_version > CURRENT_SCHEMA_VERSION:
		push_error(
			"存档版本 %s 不受支持（当前支持 1..%s）"
			% [save.schema_version, CURRENT_SCHEMA_VERSION]
		)
		return null

	save.saved_at = str(payload.get("saved_at", ""))

	var world_block: Dictionary = _as_dict(payload.get("world", {}))
	save.world_id = str(world_block.get("world_id", ""))
	save.world_created_at = str(world_block.get("created_at", ""))
	save.world_size = _read_vector2(world_block.get("size", []), Vector2.ZERO)

	var time_block: Dictionary = _as_dict(payload.get("time", {}))
	save.world_elapsed_seconds = maxf(0.0, float(time_block.get("world_elapsed_seconds", 0.0)))
	save.world_base_speed = float(time_block.get("world_base_speed", 1.0))
	save.supply_last_settled_day = int(
		time_block.get("supply_last_settled_day", -1)
	)
	save.healing_last_settled_hour = int(
		time_block.get("healing_last_settled_hour", -1)
	)

	save.id_counters = _as_dict(payload.get("id_counters", {}))
	save.player = _as_dict(payload.get("player", {}))
	save.player_party_id = str(payload.get("player_party_id", save.player.get("party_id", "")))
	save.world_state = _as_dict(payload.get("world_state", {}))
	save.scene_state = _as_dict(payload.get("scene_state", {}))
	save.world_log = _as_dict(payload.get("world_log", {}))
	save.units = _as_dict(payload.get("units", {}))
	save.parties = _as_dict(payload.get("parties", {}))
	save.nobles = _as_dict(payload.get("nobles", {}))
	save.lords = _as_dict(payload.get("lords", {}))
	save.houses = _as_dict(payload.get("houses", {}))
	save.kingdoms = _as_dict(payload.get("kingdoms", {}))
	save.diplomacy = _as_dict(payload.get("diplomacy", {}))
	save.settlements = _as_dict(payload.get("settlements", {}))
	save.markets = _as_dict(payload.get("markets", {}))
	save.ransoms = _as_dict(payload.get("ransoms", {}))
	save.mercenaries = _as_dict(payload.get("mercenaries", {}))
	save.captivity = _as_dict(payload.get("captivity", {}))
	save.deserters = _as_dict(payload.get("deserters", {}))
	save.factions = _as_dict(payload.get("factions", {}))
	save.quests = _as_dict(payload.get("quests", {}))
	save.discovered_characters = _as_array(
		payload.get("discovered_characters", [])
	)

	# Schema v1 -> v2 迁移：旧存档缺少 world 字段，保留原始 player 数据。
	if save.schema_version < 2:
		save.schema_version = 2
	# v6 -> v7：缺失的伤兵/俘虏字段由 UnitData/PartyData 的默认值补齐；
	# 归属双向校正由 PartyManager.sanitize_prisoner_ownership() 幂等完成。
	if save.schema_version < 7:
		save.schema_version = 7
	# v7 -> v8：旧存档的 1–10 级战斗经验折算为 5 级制；
	# 赎回记录缺失时为空，旧存档不需要伪造历史出售记录。
	if save.schema_version < 8:
		_migrate_legacy_unit_levels(save.units)
		save.schema_version = 8
	# v8 -> v9：雇佣兵池缺失时保持空载荷，由 WorldContext 首次初始化；
	# 已在部队中的旧单位由 UnitData.from_dict 回填非雇佣兵身份。
	if save.schema_version < 9:
		save.schema_version = 9
	# v9 -> v10：旧存档没有玩家被俘状态；按“未被俘”恢复，
	# 俘虏恢复/逃脱计时由 CaptivityManager 在加载时以读档时刻初始化。
	if save.schema_version < 10:
		save.schema_version = 10
	# v10 -> v11：金币改为小数（JSON 数字兼容读取）；地点缺失的 map_key/
	# 特产/户数/经济状态、市场缺失的商品实例与每日补货日期由
	# VillageSpecialtyConfig / SettlementData / MarketData 的默认值补齐。
	if save.schema_version < 11:
		save.schema_version = 11
	# v11 -> v12：旧存档没有 diplomacy 容器；以存档时刻作为每日结算起点，
	# 已有战争/和平关系由 KingdomManager 继承，不在此伪造指数或贡金。
	if save.schema_version < 12:
		save.schema_version = 12
	# v12 -> v13：旧存档没有玩家/AI 贵族 prestige 字段；实体解析时保留 -1，
	# 由 WorldContext 按声望配置初始化一次，已有队伍/金币/关系不受影响。
	if save.schema_version < 13:
		save.schema_version = 13
	# v13 -> v14：旧存档没有城堡人口/驻军初始化标记；SettlementData 默认 false，
	# 由 GarrisonManager 读档后只补一次，已有驻军列表视为已初始化。
	if save.schema_version < 14:
		save.schema_version = 14
	# v14 -> v15：旧存档地点没有 village_elder；SettlementData 默认 null，
	# 由 WorldContext 读档后为每个村庄补齐一次，关系默认 0。
	if save.schema_version < 15:
		save.schema_version = 15
	# v15 -> v16：旧存档单位没有履历统计；UnitData 默认 0，不伪造参战/击杀。
	if save.schema_version < 16:
		save.schema_version = 16
	# v16 -> v17：旧存档没有地点户数初始化标记与家族金库记录；
	# SettlementData/HouseData 读取时按安全默认值补齐，由管理器读档后只补一次。
	if save.schema_version < 17:
		save.schema_version = 17
	# v17 -> v18：旧存档没有存粮/户数动态/村民队伍字段；
	# SettlementData 默认满存粮迁移，PartyData 默认无商队字段，
	# 读档后由 VillageCaravanManager 为每个村庄补建一支，不伪造历史运货记录。
	if save.schema_version < 18:
		save.schema_version = 18
	# v18 -> v19：旧存档没有逃兵待生成记录与村民队伍重建排期；
	# 空记录/默认未排期即可安全加载，不补造历史战死或重建。
	if save.schema_version < 19:
		save.schema_version = 19
	# v19 -> v20：旧存档没有百科人物发现记录；保持空集合，全部按未发现处理，
	# 不推测、也不自动把任何 NPC 标记为已发现。
	if save.schema_version < 20:
		save.schema_version = 20
	# v4 -> v5：旧存档只有 lords，没有独立 nobles/houses/kingdoms；
	# 具体政治数据由 WorldContext 在加载后迁移，不在这里伪造实体。
	return save


## 旧存档的 1–10 级战斗经验按 ceil(level / 2) 折算为 5 级；
## 溢出经验保留，由 UnitManager 在加载后按新阈值补升级。
## 已经是 5 级内的存档不改变等级，重复调用安全。
static func _migrate_legacy_unit_levels(units_payload: Dictionary) -> void:
	for unit_id: Variant in units_payload:
		var value: Variant = units_payload[unit_id]
		if not value is Dictionary:
			continue
		var data := value as Dictionary
		var old_level: int = int(data.get("level", 1))
		if old_level > MAX_COMBAT_LEVEL:
			var new_level: int = int(ceil(float(old_level) / 2.0))
			data["level"] = clampi(new_level, 1, MAX_COMBAT_LEVEL)
		data["exp"] = maxi(0, int(data.get("exp", 0)))
		units_payload[unit_id] = data


static func _as_dict(value: Variant) -> Dictionary:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	return {}


static func _as_array(value: Variant) -> Array:
	if value is Array:
		return (value as Array).duplicate(true)
	return []


static func _read_vector2(value: Variant, fallback: Vector2) -> Vector2:
	if value is Array and (value as Array).size() >= 2:
		var values: Array = value
		return Vector2(float(values[0]), float(values[1]))
	return fallback
