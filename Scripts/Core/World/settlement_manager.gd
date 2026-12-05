class_name SettlementManager
extends RefCounted
## 地点数据仓储与序列化。
##
## 只管理 SettlementData，不负责场景标记、交互面板或地点模拟。

const CultureCatalogScript = preload("res://Scripts/Config/culture_catalog.gd")

var _settlements: Dictionary = {}
var _id_generator: IdGenerator = null
## 地点集合变更版本号：新增/删除/读档时递增。
## 供世界地图的“部队是否位于建筑内”空间索引判断是否需要重建；
## 地点坐标本身创建后不再变化，因此只在地点集合成员变化时更新。
var _revision: int = 0


func setup(id_generator: IdGenerator) -> void:
	_id_generator = id_generator


## 当前地点集合版本；只读，不进入存档。
func get_revision() -> int:
	return _revision


func create_settlement(
	display_name: String,
	settlement_type: SettlementData.SettlementType,
	world_position: Vector2,
	faction_id: String = "",
	population: int = 0,
	prosperity: float = 0.0,
	map_key: String = ""
) -> SettlementData:
	if _id_generator == null:
		push_error("SettlementManager 尚未初始化 IdGenerator")
		return null

	var settlement := SettlementData.new()
	settlement.settlement_id = _id_generator.next_id(IdGenerator.SETTLEMENT)
	settlement.display_name = display_name
	settlement.map_key = map_key
	settlement.settlement_type = settlement_type
	settlement.world_position = world_position
	settlement.faction_id = faction_id
	settlement.population = population
	settlement.prosperity = prosperity
	# 户数暂以人口作为占位默认值，后续地图/地点配置可直接覆盖该字段。
	settlement.households = maxi(0, population)
	_settlements[settlement.settlement_id] = settlement
	_revision += 1
	return settlement


## 新世界：按地点类型与配置范围生成一次户数，并标记为已初始化。
## 返回生成结果；坏配置时回退为 0。
func roll_households(
	settlement: SettlementData,
	config: SettlementEconomyConfig,
	rng: RandomNumberGenerator
) -> int:
	if settlement == null or config == null or rng == null:
		return 0
	var range_min: int = config.village_households_min
	var range_max: int = config.village_households_max
	match settlement.settlement_type:
		SettlementData.SettlementType.TOWN:
			range_min = config.town_households_min
			range_max = config.town_households_max
		SettlementData.SettlementType.CASTLE:
			range_min = config.castle_households_min
			range_max = config.castle_households_max
	settlement.households = rng.randi_range(range_min, range_max)
	settlement.households_initialized = true
	return settlement.households


## 读档/旧档补齐：只处理未初始化且没有户数的地点。
## 已有户数但没有标记的旧存档视为已初始化，不重新随机。
func ensure_households(config: SettlementEconomyConfig) -> void:
	if config == null:
		return
	for value: Variant in _settlements.values():
		var settlement := value as SettlementData
		if settlement == null or settlement.households_initialized:
			continue
		if settlement.households <= 0:
			# 稳定种子：同一地点在保存前重复读档得到同一结果。
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(settlement.settlement_id + "|households")
			roll_households(settlement, config, rng)
		else:
			settlement.households_initialized = true


func add_settlement(settlement: SettlementData) -> String:
	if settlement == null:
		return ""
	if settlement.settlement_id.is_empty():
		if _id_generator == null:
			push_error("SettlementManager 无法为无 ID 地点分配 ID")
			return ""
		settlement.settlement_id = _id_generator.next_id(IdGenerator.SETTLEMENT)
	_settlements[settlement.settlement_id] = settlement
	_revision += 1
	return settlement.settlement_id


func get_settlement(settlement_id: String) -> SettlementData:
	return _settlements.get(settlement_id) as SettlementData


func has_settlement(settlement_id: String) -> bool:
	return _settlements.has(settlement_id)


func remove_settlement(settlement_id: String) -> void:
	_settlements.erase(settlement_id)
	_revision += 1


func get_all_settlements() -> Array[SettlementData]:
	var result: Array[SettlementData] = []
	for value: Variant in _settlements.values():
		var settlement := value as SettlementData
		if settlement != null:
			result.append(settlement)
	return result


## 为每个村庄补齐唯一头人人物数据。
## 只创建缺失/无效的记录；已有头人（含旧存档）原样保留，不覆盖关系与身份。
## 调用方：新世界初始化、读档恢复。百科等 UI 不得调用本方法。
func ensure_village_elders(id_generator: IdGenerator) -> void:
	if id_generator == null:
		return
	# 第一遍只收集已有有效 ID，生成新 ID 时必须避开全部已有 ID，
	# 避免旧档计数器缺失/落后时把新头人写成与已有头人相同的 ID。
	var existing_ids: Dictionary = {}
	for settlement: SettlementData in get_all_settlements():
		if settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
			continue
		var elder := settlement.village_elder
		if elder != null and not elder.elder_id.is_empty():
			existing_ids[elder.elder_id] = true

	# 已分配姓名按文化收集，新增/补齐姓名时优先避开重复。
	var used_names: Dictionary = _collect_used_names()
	var claimed_ids: Dictionary = {}
	for settlement: SettlementData in get_all_settlements():
		if settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
			continue
		var elder := settlement.village_elder
		if elder != null and not elder.elder_id.is_empty() \
				and not claimed_ids.has(elder.elder_id):
			claimed_ids[elder.elder_id] = true
			if elder.village_id.is_empty():
				elder.village_id = settlement.settlement_id
			# 旧存档头人没有文化：按所属村庄补齐一次，不覆盖已有文化。
			if elder.culture_id.is_empty():
				elder.culture_id = settlement.culture_id
			# 旧存档只有“XX头人”占位名：首次加载时按文化姓名池补齐并持久化。
			if _needs_elder_name(elder, settlement):
				elder.display_name = _assign_name(
					elder.culture_id,
					elder.elder_id,
					used_names,
					_default_elder_name(settlement)
				)
			_claim_name(used_names, elder.culture_id, elder.display_name)
			continue
		var new_id: String = id_generator.next_id(IdGenerator.ELDER)
		while existing_ids.has(new_id):
			new_id = id_generator.next_id(IdGenerator.ELDER)
		elder = VillageElderData.new()
		elder.elder_id = new_id
		elder.village_id = settlement.settlement_id
		elder.culture_id = settlement.culture_id
		elder.display_name = _assign_name(
			elder.culture_id,
			new_id,
			used_names,
			_default_elder_name(settlement)
		)
		settlement.village_elder = elder
		existing_ids[new_id] = true
		claimed_ids[new_id] = true
		_claim_name(used_names, elder.culture_id, elder.display_name)


## 旧存档地点文化为空时，按视觉家族静态配置补齐一次。
## 新世界由 WorldInitializer 在创建地点时直接写入；本方法只补缺失值。
## 无视觉家族的地点（两个未确定文化的城堡）保持空文化。
func ensure_cultures(family_registry: FamilyRegistry) -> void:
	if family_registry == null:
		return
	for settlement: SettlementData in get_all_settlements():
		if not settlement.culture_id.is_empty():
			continue
		if settlement.family_id.is_empty():
			continue
		var family := family_registry.get_config(settlement.family_id)
		if family != null:
			settlement.culture_id = family.culture_id


## 为每个城镇补齐商人与铁匠两个持久化人物身份。
## 已有有效记录原样保留；新记录使用 IdGenerator，姓名按城镇文化姓名池分配。
## 文化为空的城镇保留占位姓名，不借用其他文化姓名池。
func ensure_town_notables(id_generator: IdGenerator) -> void:
	if id_generator == null:
		return
	var used_names: Dictionary = _collect_used_names()
	for settlement: SettlementData in get_all_settlements():
		if settlement.settlement_type != SettlementData.SettlementType.TOWN:
			continue
		settlement.town_merchant = _ensure_notable(
			settlement,
			SettlementNotableData.Role.MERCHANT,
			id_generator,
			used_names
		)
		settlement.town_blacksmith = _ensure_notable(
			settlement,
			SettlementNotableData.Role.BLACKSMITH,
			id_generator,
			used_names
		)


func _ensure_notable(
	settlement: SettlementData,
	role: SettlementNotableData.Role,
	id_generator: IdGenerator,
	used_names: Dictionary
) -> SettlementNotableData:
	var notable: SettlementNotableData = settlement.town_merchant \
		if role == SettlementNotableData.Role.MERCHANT \
		else settlement.town_blacksmith
	if notable == null or notable.notable_id.is_empty():
		notable = SettlementNotableData.new()
		notable.notable_id = id_generator.next_id(IdGenerator.NOTABLE)
		notable.role = role
	notable.role = role
	if notable.settlement_id.is_empty():
		notable.settlement_id = settlement.settlement_id
	if notable.culture_id.is_empty():
		notable.culture_id = settlement.culture_id
	var fallback_name: String = notable.get_role_text()
	if notable.display_name.strip_edges().is_empty() \
			or notable.display_name == fallback_name:
		notable.display_name = _assign_name(
			notable.culture_id,
			notable.notable_id,
			used_names,
			fallback_name
		)
	_claim_name(used_names, notable.culture_id, notable.display_name)
	return notable


func _needs_elder_name(
	elder: VillageElderData, settlement: SettlementData
) -> bool:
	var current: String = elder.display_name.strip_edges()
	return current.is_empty() or current == _default_elder_name(settlement)


## { culture_id: { display_name: true } }；只读取已有人物，不产生新数据。
func _collect_used_names() -> Dictionary:
	var used: Dictionary = {}
	for settlement: SettlementData in get_all_settlements():
		if settlement.village_elder != null:
			var elder := settlement.village_elder
			_claim_name(used, elder.culture_id, elder.display_name)
		_claim_name_for_notable(used, settlement.town_merchant)
		_claim_name_for_notable(used, settlement.town_blacksmith)
	return used


func _claim_name_for_notable(
	used: Dictionary, notable: SettlementNotableData
) -> void:
	if notable == null:
		return
	_claim_name(used, notable.culture_id, notable.display_name)


func _claim_name(
	used: Dictionary, culture_id: String, display_name: String
) -> void:
	var name: String = display_name.strip_edges()
	if culture_id.is_empty() or name.is_empty():
		return
	var bucket: Dictionary = used.get(culture_id, {})
	bucket[name] = true
	used[culture_id] = bucket


## 按文化姓名池选择一个尚未使用的姓名；池不足时允许重复。
## 随机种子来自人物稳定 ID，未保存前重复读档也能得到同一结果。
func _assign_name(
	culture_id: String, seed_key: String, used_names: Dictionary, fallback: String
) -> String:
	if culture_id.is_empty():
		return fallback
	var pool: PackedStringArray = CultureCatalogScript.shared().get_name_pool(
		culture_id
	)
	if pool.is_empty():
		return fallback
	var bucket: Dictionary = used_names.get(culture_id, {})
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%s" % [culture_id, seed_key])
	var start: int = rng.randi_range(0, pool.size() - 1)
	for offset: int in range(pool.size()):
		var candidate: String = pool[(start + offset) % pool.size()]
		if not bucket.has(candidate):
			return candidate
	return pool[start]


func get_village_elder(elder_id: String) -> VillageElderData:
	if elder_id.is_empty():
		return null
	for settlement: SettlementData in get_all_settlements():
		var elder := settlement.village_elder
		if elder != null and elder.elder_id == elder_id:
			return elder
	return null


func get_village_elder_for_village(village_id: String) -> VillageElderData:
	var settlement := get_settlement(village_id)
	return settlement.village_elder if settlement != null else null


## 全部头人的只读视图；每个头人只出现一次。
func get_all_village_elders() -> Array[VillageElderData]:
	var result: Array[VillageElderData] = []
	var seen: Dictionary = {}
	for settlement: SettlementData in get_all_settlements():
		var elder := settlement.village_elder
		if elder == null or elder.elder_id.is_empty() or seen.has(elder.elder_id):
			continue
		seen[elder.elder_id] = true
		result.append(elder)
	return result


func _default_elder_name(settlement: SettlementData) -> String:
	var village_name: String = settlement.display_name.strip_edges()
	if village_name.is_empty():
		village_name = "村庄"
	return "%s头人" % village_name


## 村庄破坏状态接口：状态由 SettlementData 持有，UI 不直接改。
## 本阶段只提供写入与查询，不实现具体破坏事件。
func set_settlement_destroyed(settlement_id: String, destroyed: bool) -> bool:
	var settlement := get_settlement(settlement_id)
	if settlement == null:
		return false
	if settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
		return false
	settlement.set_destroyed(destroyed)
	return true


func is_settlement_destroyed(settlement_id: String) -> bool:
	var settlement := get_settlement(settlement_id)
	return settlement != null and settlement.is_destroyed()


## 依据世界地图定义中剩余的 Village—Town/Castle 虚线，重建村庄附属关系。
## 道路是虚线绘制与附属关系的同一静态来源；每个村庄只接受唯一非村庄端点。
## 0 个或多个端点视为无法确定，保持空归属，由 validate 接口报告，绝不猜测。
## 可重复调用：每次先清空村庄归属，再按地图配置写入，保证读档与配置一致。
func apply_village_attachments(definition: WorldMapDefinition) -> void:
	for settlement: SettlementData in get_all_settlements():
		settlement.parent_settlement_id = ""
	if definition == null:
		return
	var by_map_key: Dictionary = {}
	for settlement: SettlementData in get_all_settlements():
		if not settlement.map_key.is_empty():
			by_map_key[settlement.map_key] = settlement
	var parent_keys: Dictionary = definition.get_village_parent_keys()
	for village_key: String in parent_keys:
		var village := by_map_key.get(village_key) as SettlementData
		var parent := by_map_key.get(str(parent_keys[village_key])) as SettlementData
		if village == null or parent == null:
			continue
		if village.settlement_type != SettlementData.SettlementType.VILLAGE:
			continue
		if parent.settlement_type == SettlementData.SettlementType.VILLAGE:
			continue
		village.parent_settlement_id = parent.settlement_id


## 村庄的所属城堡/城镇；非村庄、空归属或目标不存在时返回 null。
func get_parent_settlement(village_id: String) -> SettlementData:
	var village := get_settlement(village_id)
	if village == null \
			or village.settlement_type != SettlementData.SettlementType.VILLAGE:
		return null
	return get_settlement(village.parent_settlement_id)


## 某城堡/城镇的附属村庄；没有附属村庄时返回空数组（允许空置）。
func get_villages_of(settlement_id: String) -> Array[SettlementData]:
	var result: Array[SettlementData] = []
	for settlement: SettlementData in get_all_settlements():
		if settlement.settlement_type == SettlementData.SettlementType.VILLAGE \
				and settlement.parent_settlement_id == settlement_id:
			result.append(settlement)
	return result


## 村庄附属关系完整性检查；返回中文错误列表，空列表表示通过。
func validate_village_attachments() -> Array[String]:
	var errors: Array[String] = []
	for settlement: SettlementData in get_all_settlements():
		if settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
			if not settlement.parent_settlement_id.is_empty():
				errors.append(
					"非村庄地点 %s 带有附属关系 %s"
					% [settlement.display_name, settlement.parent_settlement_id]
				)
			continue
		if settlement.parent_settlement_id.is_empty():
			errors.append("村庄 %s 没有附属城堡/城镇" % settlement.display_name)
			continue
		var parent := get_settlement(settlement.parent_settlement_id)
		if parent == null:
			errors.append(
				"村庄 %s 的附属地点不存在: %s"
				% [settlement.display_name, settlement.parent_settlement_id]
			)
		elif parent.settlement_type == SettlementData.SettlementType.VILLAGE:
			errors.append(
				"村庄 %s 归属于村庄 %s，类型非法"
				% [settlement.display_name, parent.display_name]
			)
	return errors


## 调试/测试用的只读关系报告。
func build_village_attachment_report() -> Dictionary:
	var villages: Dictionary = {}
	var childless: Array[String] = []
	for settlement: SettlementData in get_all_settlements():
		if settlement.settlement_type == SettlementData.SettlementType.VILLAGE:
			var parent := get_parent_settlement(settlement.settlement_id)
			villages[settlement.display_name] = (
				parent.display_name if parent != null else ""
			)
		elif get_villages_of(settlement.settlement_id).is_empty():
			childless.append(settlement.display_name)
	return {
		"villages": villages,
		"parents_without_villages": childless,
		"errors": validate_village_attachments(),
	}


func to_dict() -> Dictionary:
	var payload: Dictionary = {}
	for settlement_id: String in _settlements:
		var settlement := _settlements[settlement_id] as SettlementData
		if settlement != null:
			payload[settlement_id] = settlement.to_dict()
	return payload


func load_from_dict(payload: Dictionary) -> void:
	_settlements.clear()
	_revision += 1
	for settlement_id: Variant in payload:
		var value: Variant = payload[settlement_id]
		if not value is Dictionary:
			continue
		var settlement := SettlementData.from_dict(value)
		if not settlement.settlement_id.is_empty():
			_settlements[settlement.settlement_id] = settlement
