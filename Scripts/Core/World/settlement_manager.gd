class_name SettlementManager
extends RefCounted
## 地点数据仓储与序列化。
##
## 只管理 SettlementData，不负责场景标记、交互面板或地点模拟。

var _settlements: Dictionary = {}
var _id_generator: IdGenerator = null


func setup(id_generator: IdGenerator) -> void:
	_id_generator = id_generator


func create_settlement(
	display_name: String,
	settlement_type: SettlementData.SettlementType,
	world_position: Vector2,
	faction_id: String = "",
	population: int = 0,
	prosperity: int = 0,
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
	return settlement


func add_settlement(settlement: SettlementData) -> String:
	if settlement == null:
		return ""
	if settlement.settlement_id.is_empty():
		if _id_generator == null:
			push_error("SettlementManager 无法为无 ID 地点分配 ID")
			return ""
		settlement.settlement_id = _id_generator.next_id(IdGenerator.SETTLEMENT)
	_settlements[settlement.settlement_id] = settlement
	return settlement.settlement_id


func get_settlement(settlement_id: String) -> SettlementData:
	return _settlements.get(settlement_id) as SettlementData


func has_settlement(settlement_id: String) -> bool:
	return _settlements.has(settlement_id)


func remove_settlement(settlement_id: String) -> void:
	_settlements.erase(settlement_id)


func get_all_settlements() -> Array[SettlementData]:
	var result: Array[SettlementData] = []
	for value: Variant in _settlements.values():
		var settlement := value as SettlementData
		if settlement != null:
			result.append(settlement)
	return result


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
	for settlement_id: Variant in payload:
		var value: Variant = payload[settlement_id]
		if not value is Dictionary:
			continue
		var settlement := SettlementData.from_dict(value)
		if not settlement.settlement_id.is_empty():
			_settlements[settlement.settlement_id] = settlement
