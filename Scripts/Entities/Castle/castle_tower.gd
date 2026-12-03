class_name CastleTower
extends RefCounted
## 城堡塔楼实体。
##
## 第一版塔楼与围墙共用移动/箭矢碰撞；顶部可行走，并作为未来防御
## 单位的驻守位置预留。塔楼不持有驻军数据，驻军仍由 GarrisonManager 管理。

var rect: Rect2 = Rect2()
var blocks_movement: bool = true
var blocks_arrows: bool = true
## 塔楼顶部与城墙顶部连通，可被角色行走。
var walkable_top: bool = true


func _init(tower_rect: Rect2 = Rect2()) -> void:
	rect = tower_rect


func get_center() -> Vector2:
	return rect.get_center()


func contains_point(point: Vector2) -> bool:
	return rect.has_point(point)
