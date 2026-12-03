class_name CastleGate
extends RefCounted
## 城门数据实体（城堡小场景）。
##
## 只保存城门自身状态与耐久度，不持有世界数据；碰撞由城堡场景依据
## state/blocks_movement() 生成。和平状态默认打开，攻城系统后续只需
## 调用 set_state()/take_damage()，无需改动场景结构。

enum State {
	OPEN,
	CLOSED,
	DESTROYED,
}

## 城门在世界坐标中的碰撞/通行矩形。
var rect: Rect2 = Rect2()
var state: State = State.OPEN
var max_durability: int = 600
var durability: int = 600


func _init(gate_rect: Rect2 = Rect2(), max_hp: int = 600) -> void:
	rect = gate_rect
	max_durability = maxi(1, max_hp)
	durability = max_durability


func is_open() -> bool:
	return state == State.OPEN


func is_closed() -> bool:
	return state == State.CLOSED


func is_destroyed() -> bool:
	return state == State.DESTROYED


## 打开或破坏后都可以通行；只有关闭的城门阻挡角色。
func blocks_movement() -> bool:
	return state == State.CLOSED


## 关闭的城门阻挡箭矢；打开/破坏后箭矢可以通过门洞。
func blocks_arrows() -> bool:
	return state == State.CLOSED


func can_pass() -> bool:
	return not blocks_movement()


func set_state(value: State) -> void:
	state = value
	if state == State.DESTROYED:
		durability = 0
	elif state == State.CLOSED and durability <= 0:
		durability = max_durability


## 对关闭的城门造成伤害；返回本次是否被破坏。
## 打开状态不承伤，需要攻城方先把城门设为 CLOSED。
func take_damage(amount: int) -> bool:
	if state != State.CLOSED:
		return false
	durability = maxi(0, durability - maxi(0, amount))
	if durability <= 0:
		state = State.DESTROYED
		return true
	return false


func get_state_name() -> String:
	match state:
		State.OPEN:
			return "打开"
		State.CLOSED:
			return "关闭"
		State.DESTROYED:
			return "破坏"
		_:
			return "未知"
