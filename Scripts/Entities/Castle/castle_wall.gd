class_name CastleWall
extends RefCounted
## 城堡围墙/城墙顶部的矩形实体。
##
## 场景同时依据 rect 生成移动阻挡与箭矢阻挡；城墙顶部通行能力由
## walkable_top 决定。移动碰撞与箭矢阻挡仍是两套独立判断。

var rect: Rect2 = Rect2()
var blocks_movement: bool = true
var blocks_arrows: bool = true
## 顶部是否为可行走通道（四面围墙、塔楼与门楼顶部均为 true）。
var walkable_top: bool = true
## 门洞对应的墙段：地面移动完全由 CastleGate 状态决定。
var gate_segment: bool = false


func _init(wall_rect: Rect2 = Rect2()) -> void:
	rect = wall_rect


func contains_point(point: Vector2) -> bool:
	return rect.has_point(point)


## 线段与矩形是否相交；返回最近交点，未相交返回 null。
## 用于箭矢弹道阻挡，不使用随机命中概率替代实际碰撞。
static func segment_intersection(
	from: Vector2, to: Vector2, target: Rect2
) -> Variant:
	if not target.has_area():
		return null
	var delta := to - from
	var t_min: float = 0.0
	var t_max: float = 1.0
	for axis: int in range(2):
		var origin: float = from.x if axis == 0 else from.y
		var direction: float = delta.x if axis == 0 else delta.y
		var minimum: float = target.position.x if axis == 0 else target.position.y
		var maximum: float = target.end.x if axis == 0 else target.end.y
		if absf(direction) < 0.00001:
			if origin < minimum or origin > maximum:
				return null
			continue
		var t1: float = (minimum - origin) / direction
		var t2: float = (maximum - origin) / direction
		if t1 > t2:
			var swap: float = t1
			t1 = t2
			t2 = swap
		t_min = maxf(t_min, t1)
		t_max = minf(t_max, t2)
		if t_min > t_max:
			return null
	if t_min < 0.0 or t_min > 1.0:
		return null
	return from + delta * t_min
