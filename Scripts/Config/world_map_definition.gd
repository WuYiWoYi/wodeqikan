class_name WorldMapDefinition
extends Resource
## 大地图静态定义（Data/WorldMap/world_map_definition.tres）。
##
## 只保存参考图像的像素级布局与换算比例，不保存运行时地点/部队状态。
## 世界坐标 = 参考像素坐标 × reference_scale；所有地点、边界、湖泊、
## 山脉与道路都使用同一套换算，避免多套坐标并存。
##
## 本资源是地图重建的唯一布局依据；运行时由 WorldContext 读取，
## WorldTerrain 据此建立不可通行区域，WorldInitializer 据此生成地点。

## 参考图像像素 → 世界坐标比例。5 表示 1 参考像素 = 5 世界像素。
@export var reference_scale: float = 5.0
## 参考图像尺寸（像素）。世界尺寸 = reference_size * reference_scale。
@export var reference_size: Vector2 = Vector2(1556.0, 1323.0)

## 地图外边界（参考像素，首尾不重复；运行时按闭合多边形处理）。
@export var boundary_points: PackedVector2Array = PackedVector2Array()
## 中央湖泊（参考像素，闭合多边形）。
@export var lake_points: PackedVector2Array = PackedVector2Array()
## 山脉椭圆：center(Vector2 参考像素)、semi_major、semi_minor、angle_deg。
@export var mountains: Array[Dictionary] = []

## 地点：key、name、type（SettlementData.SettlementType）、
## px（参考像素坐标）、family（视觉家族配置 ID，可为空）。
## 政治所有权不在这里配置；只有 WorldInitializer 明确指定的旧归属才写入。
@export var settlements: Array[Dictionary] = []
## 道路：每条为 PackedStringArray([起点 key, 终点 key])。
## 当前地图上每条道路都是一条村庄—城堡/城镇虚线，并作为村庄附属关系的
## 唯一静态依据；不要在运行时另行维护一份独立的附属连接表。
@export var roads: Array[PackedStringArray] = []

## 时间标定：参考图中最近的两个地点距离（像素）与期望旅行时间（游戏小时）。
@export var calibration_reference_distance: float = 86.2
## 1x 下 1 游戏小时 = 2 世界秒；移速基准调整为 30、玩家为 36 后，
## 最近地点对行程约 5.8 游戏小时。
@export var calibration_travel_hours: float = 5.8
## 大地图统一移动系数。由标定计算得出，供 WorldMapManager 与文档引用。
@export var world_map_speed_scale: float = 0.08

## 玩家圆形观测半径（世界像素）。只控制大地图部队图标可见性，
## 不影响 AI 视野、世界模拟或存档；<= 0 时使用 UI 默认值。
@export var observation_radius: float = 300.0


## 世界坐标尺寸（由参考尺寸与比例计算，不单独保存，避免不一致）。
func get_world_size() -> Vector2:
	return reference_size * reference_scale


func to_world(reference_position: Vector2) -> Vector2:
	return reference_position * reference_scale


func to_reference(world_position: Vector2) -> Vector2:
	if reference_scale <= 0.0:
		return world_position
	return world_position / reference_scale


func get_world_boundary() -> PackedVector2Array:
	return _scale_points(boundary_points)


func get_world_lake() -> PackedVector2Array:
	return _scale_points(lake_points)


## 世界坐标山脉：center/semi_major/semi_minor 已乘比例，angle_deg 不变。
func get_world_mountains() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for mountain: Dictionary in mountains:
		var center_value: Variant = mountain.get("center", Vector2.ZERO)
		var center: Vector2 = center_value if center_value is Vector2 else Vector2.ZERO
		result.append({
			"center": to_world(center),
			"semi_major": float(mountain.get("semi_major", 0.0)) * reference_scale,
			"semi_minor": float(mountain.get("semi_minor", 0.0)) * reference_scale,
			"angle_deg": float(mountain.get("angle_deg", 0.0)),
		})
	return result


## 地点定义的世界坐标副本，保留 key/name/type/family 字段。
func get_world_settlements() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for value: Dictionary in settlements:
		var px_value: Variant = value.get("px", Vector2.ZERO)
		var px: Vector2 = px_value if px_value is Vector2 else Vector2.ZERO
		result.append({
			"key": str(value.get("key", "")),
			"name": str(value.get("name", "")),
			"type": int(value.get("type", 0)),
			"world_position": to_world(px),
			"px": px,
			"family": str(value.get("family", "")),
		})
	return result


func get_settlement_definition(key: String) -> Dictionary:
	for value: Dictionary in settlements:
		if str(value.get("key", "")) == key:
			return value
	return {}


func get_settlement_world_position(key: String) -> Vector2:
	var value := get_settlement_definition(key)
	if value.is_empty():
		return Vector2.ZERO
	var px_value: Variant = value.get("px", Vector2.ZERO)
	var px: Vector2 = px_value if px_value is Vector2 else Vector2.ZERO
	return to_world(px)


## 道路端点解析为世界坐标折线（端点必须是已定义地点）。
func get_world_roads() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for road: PackedStringArray in roads:
		if road.size() < 2:
			continue
		var from_key: String = road[0]
		var to_key: String = road[1]
		if get_settlement_definition(from_key).is_empty() \
				or get_settlement_definition(to_key).is_empty():
			continue
		result.append({
			"from_key": from_key,
			"to_key": to_key,
			"from": get_settlement_world_position(from_key),
			"to": get_settlement_world_position(to_key),
		})
	return result


## 从 roads 推导唯一村庄附属关系，返回 { 村庄 key: 城堡/城镇 key }。
## 村庄必须恰好连接一个非村庄地点；连接 0 个或多个时不做猜测，
## 不放入结果，由 get_village_attachment_issues() 报告。
func get_village_parent_keys() -> Dictionary:
	var types := _settlement_type_by_key()
	var candidates := _village_parent_candidates(types)
	var result: Dictionary = {}
	for village_key: String in candidates:
		var parent_keys: Array = candidates[village_key] as Array
		if parent_keys.size() == 1:
			result[village_key] = str(parent_keys[0])
	return result


## 检查道路中的村庄附属连接是否存在非法或无法唯一确定的情况。
## 返回中文说明列表；空列表表示地图虚线可以一一映射为村庄附属关系。
func get_village_attachment_issues() -> Array[String]:
	var issues: Array[String] = []
	var types := _settlement_type_by_key()
	var candidates := _village_parent_candidates(types)
	for road: PackedStringArray in roads:
		if road.size() < 2:
			issues.append("道路端点不足两个")
			continue
		var from_key: String = road[0]
		var to_key: String = road[1]
		if from_key == to_key:
			issues.append("道路连接了同一地点: %s" % from_key)
			continue
		if not types.has(from_key) or not types.has(to_key):
			issues.append("道路端点不存在: %s - %s" % [from_key, to_key])
			continue
		var from_village: bool = int(types[from_key]) \
			== int(SettlementData.SettlementType.VILLAGE)
		var to_village: bool = int(types[to_key]) \
			== int(SettlementData.SettlementType.VILLAGE)
		if from_village and to_village:
			issues.append("村庄连接到村庄: %s - %s" % [from_key, to_key])
		elif not from_village and not to_village:
			issues.append(
				"城镇/城堡之间保留虚线，不属于村庄附属关系: %s - %s"
				% [from_key, to_key]
			)
	for value: Dictionary in settlements:
		if int(value.get("type", -1)) != int(SettlementData.SettlementType.VILLAGE):
			continue
		var key: String = str(value.get("key", ""))
		var parents: Array = candidates.get(key, []) as Array
		if parents.is_empty():
			issues.append("村庄没有任何附属虚线: %s" % key)
		elif parents.size() > 1:
			issues.append(
				"村庄连接了多个城堡/城镇，无法唯一确定归属: %s -> %s"
				% [key, ", ".join(PackedStringArray(parents))]
			)
	return issues


func _settlement_type_by_key() -> Dictionary:
	var types: Dictionary = {}
	for value: Dictionary in settlements:
		types[str(value.get("key", ""))] = int(value.get("type", -1))
	return types


## 收集村庄端点的非村庄邻居；仍保留原始道路对，供异常报告使用。
func _village_parent_candidates(types: Dictionary) -> Dictionary:
	var candidates: Dictionary = {}
	for road: PackedStringArray in roads:
		if road.size() < 2:
			continue
		var from_key: String = road[0]
		var to_key: String = road[1]
		if not types.has(from_key) or not types.has(to_key):
			continue
		var from_village: bool = int(types[from_key]) \
			== int(SettlementData.SettlementType.VILLAGE)
		var to_village: bool = int(types[to_key]) \
			== int(SettlementData.SettlementType.VILLAGE)
		if from_village and not to_village:
			_append_candidate(candidates, from_key, to_key)
		elif to_village and not from_village:
			_append_candidate(candidates, to_key, from_key)
	return candidates


static func _append_candidate(
	candidates: Dictionary, village_key: String, parent_key: String
) -> void:
	if not candidates.has(village_key):
		candidates[village_key] = [] as Array
	var parents: Array = candidates[village_key] as Array
	if not parents.has(parent_key):
		parents.append(parent_key)


func _scale_points(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	result.resize(points.size())
	for index: int in range(points.size()):
		result[index] = to_world(points[index])
	return result
