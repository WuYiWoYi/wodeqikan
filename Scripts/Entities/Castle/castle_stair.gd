class_name CastleStair
extends RefCounted
## 城堡/城镇楼梯实体。
##
## base_rect 位于场景内部地面，top_rect 位于对应城墙顶部的墙段。
## 楼梯是一条连续可行走的通道：地面基座 → 穿墙开口 → 墙顶。
## 场景只在玩家跨过墙体内缘/基座边界时切换“地面/墙顶”碰撞层级，
## 不修改角色坐标，也不使用交互传送。

var base_rect: Rect2 = Rect2()
var top_rect: Rect2 = Rect2()
## 从地面基座指向墙体的方向；用于绘制与说明。
var up_direction: Vector2 = Vector2.ZERO


func _init(
	base: Rect2 = Rect2(),
	top: Rect2 = Rect2(),
	direction: Vector2 = Vector2.ZERO
) -> void:
	base_rect = base
	top_rect = top
	up_direction = direction.normalized() if direction.length_squared() > 0.0 \
		else Vector2.ZERO


func get_base_center() -> Vector2:
	return base_rect.get_center()


func get_top_center() -> Vector2:
	return top_rect.get_center()


## 地面基座 + 墙顶墙段的完整通道矩形；墙顶移动时允许角色沿通道往返。
func get_passage_rect() -> Rect2:
	return base_rect.merge(top_rect)


## 地面碰撞只在墙体上挖掉靠近基座的一半，外墙一半仍保持阻挡：
## 城内可以沿楼梯进入墙体，城外不能从墙外钻进楼梯或由此登墙。
func get_ground_opening_rect() -> Rect2:
	if not top_rect.has_area():
		return Rect2()
	var opening := top_rect
	var half: Vector2 = top_rect.size * 0.5
	var base_center := get_base_center()
	var top_center := get_top_center()
	if base_center.x < top_center.x:
		opening.size.x = half.x
	elif base_center.x > top_center.x:
		opening.position.x = top_rect.position.x + half.x
		opening.size.x = half.x
	elif base_center.y < top_center.y:
		opening.size.y = half.y
	elif base_center.y > top_center.y:
		opening.position.y = top_rect.position.y + half.y
		opening.size.y = half.y
	return opening
