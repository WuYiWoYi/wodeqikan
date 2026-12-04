class_name CastleScene
extends SettlementSceneBase
## 独立城堡小场景。
##
## 结构：四方围墙、四角塔楼、南侧主城门、内部楼梯与可行走城墙顶部。
## 角色移动碰撞与箭矢阻挡是两套独立逻辑：
## - 地面移动被围墙/塔楼/关闭的城门阻挡；
## - 城墙上按独立可行走区域移动，通过楼梯切换层级；
## - 箭矢按实际线段与墙体矩形求交，不使用随机命中概率。
##
## 守军表现直接读取 GarrisonManager 的真实驻军单位，不创建第二套人数。
## 攻城器械、攻城塔/梯与登墙作战本次只预留数据接口。

## 城堡外圈围墙矩形（墙中心线外缘）。
const CASTLE_OUTER := Rect2(520.0, 220.0, 880.0, 620.0)
const WALL_THICKNESS: float = 64.0
const TOWER_SIZE: float = 120.0
const GATE_WIDTH: float = 180.0
const GATE_CENTER_X: float = 960.0
const GATE_MAX_DURABILITY: int = 600
## 城墙顶部弓箭手向城堡外射击的射程倍率；地面射箭不受影响。
const ARCHER_WALL_RANGE_MULTIPLIER: float = 1.35
## 场景内最多展示的守军数量；超出部分仍计入真实驻军人数。
const GUARD_DISPLAY_LIMIT: int = 12
## 内部主楼；第一版只作为简单的城堡建筑与障碍。
const KEEP_RECT := Rect2(820.0, 310.0, 280.0, 160.0)


func _configure_scene() -> void:
	# 外围空地明显扩大：城门南侧与两翼保留攻城军队/器械部署空间。
	world_size = Vector2(2800.0, 1900.0)
	player_start_position = Vector2(960.0, 1000.0)
	expected_settlement_type = SettlementData.SettlementType.CASTLE
	exit_zone = Rect2(760.0, 1840.0, 400.0, 40.0)
	exit_zone_label = "城堡"
	_build_structure()


func _build_structure() -> void:
	var outer := CASTLE_OUTER
	var thickness := WALL_THICKNESS
	var gate_left: float = GATE_CENTER_X - GATE_WIDTH * 0.5
	var gate_right: float = GATE_CENTER_X + GATE_WIDTH * 0.5
	var south_top: float = outer.end.y - thickness

	_walls = [
		# 北墙
		CastleWall.new(Rect2(outer.position.x, outer.position.y, outer.size.x, thickness)),
		# 南墙（城门左右两段，中间门洞由 CastleGate 控制）
		CastleWall.new(Rect2(
			outer.position.x, south_top, gate_left - outer.position.x, thickness
		)),
		CastleWall.new(Rect2(
			gate_right, south_top, outer.end.x - gate_right, thickness
		)),
		# 西墙、东墙
		CastleWall.new(Rect2(outer.position.x, outer.position.y, thickness, outer.size.y)),
		CastleWall.new(Rect2(
			outer.end.x - thickness, outer.position.y, thickness, outer.size.y
		)),
	]

	var half_tower: float = TOWER_SIZE * 0.5
	_towers = [
		CastleTower.new(Rect2(
			outer.position.x - half_tower, outer.position.y - half_tower,
			TOWER_SIZE, TOWER_SIZE
		)),
		CastleTower.new(Rect2(
			outer.end.x - half_tower, outer.position.y - half_tower,
			TOWER_SIZE, TOWER_SIZE
		)),
		CastleTower.new(Rect2(
			outer.position.x - half_tower, outer.end.y - half_tower,
			TOWER_SIZE, TOWER_SIZE
		)),
		CastleTower.new(Rect2(
			outer.end.x - half_tower, outer.end.y - half_tower,
			TOWER_SIZE, TOWER_SIZE
		)),
	]

	_gate = CastleGate.new(
		Rect2(gate_left, south_top, GATE_WIDTH, thickness), GATE_MAX_DURABILITY
	)
	# 和平状态默认打开；攻城状态在 _build_scene_content() 读取地点标志后同步。
	_gate.set_state(CastleGate.State.OPEN)

	# 两处楼梯：西墙与东墙各一处，顶部落点都在对应城墙通道内。
	_stairs = []
	_stairs.append(CastleStair.new(
		Rect2(600.0, 690.0, 90.0, 90.0),
		Rect2(outer.position.x, 690.0, thickness, 90.0),
		Vector2.LEFT
	))
	_stairs.append(CastleStair.new(
		Rect2(1238.0, 600.0, 90.0, 90.0),
		Rect2(outer.end.x - thickness, 600.0, thickness, 90.0),
		Vector2.RIGHT
	))


func _build_scene_content() -> void:
	_sync_gate_with_settlement()
	_setup_garrison_guards(_guard_slots(), GUARD_DISPLAY_LIMIT)


## 城堡驻军按城堡当前所有者家族显示罩袍；只影响本场景表现。
func _should_apply_owner_family_tabard() -> bool:
	return true


func _sync_gate_with_settlement() -> void:
	if _gate == null:
		return
	if _settlement != null and _settlement.is_under_siege:
		_gate.set_state(CastleGate.State.CLOSED)
	else:
		_gate.set_state(CastleGate.State.OPEN)


# ---------------------------------------------------------------------------
# 守军站位（表现由 SettlementSceneBase._setup_garrison_guards 统一创建）
# ---------------------------------------------------------------------------


## 守军站位：城门内侧、内部空地、城墙顶部与塔楼；部分守军沿轴巡逻。
func _guard_slots() -> Array[Dictionary]:
	return [
		{
			"position": Vector2(900.0, 700.0), "wall_top": false,
			"facing": 1.0, "patrol": true, "axis": Vector2.RIGHT,
			"range": 70.0, "speed": 0.55, "phase": 0.0,
		},
		{
			"position": Vector2(1020.0, 700.0), "wall_top": false,
			"facing": -1.0, "patrol": true, "axis": Vector2.RIGHT,
			"range": 55.0, "speed": 0.7, "phase": 1.6,
		},
		{"position": Vector2(760.0, 520.0), "wall_top": false, "facing": 1.0},
		{"position": Vector2(960.0, 520.0), "wall_top": false, "facing": 1.0},
		{"position": Vector2(1160.0, 520.0), "wall_top": false, "facing": -1.0},
		{"position": Vector2(820.0, 640.0), "wall_top": false, "facing": 1.0},
		{"position": Vector2(1100.0, 640.0), "wall_top": false, "facing": -1.0},
		{
			"position": Vector2(960.0, 252.0), "wall_top": true,
			"facing": -1.0, "patrol": true, "axis": Vector2.RIGHT,
			"range": 150.0, "speed": 0.4, "phase": 0.8,
		},
		{
			"position": Vector2(1368.0, 500.0), "wall_top": true,
			"facing": 1.0, "patrol": true, "axis": Vector2.UP,
			"range": 90.0, "speed": 0.45, "phase": 2.2,
		},
		{"position": Vector2(552.0, 360.0), "wall_top": true, "facing": 1.0},
		{"position": Vector2(1400.0, 220.0), "wall_top": true, "facing": -1.0},
		{"position": Vector2(520.0, 840.0), "wall_top": true, "facing": 1.0},
	]


## 除围墙/塔楼/城门外，主楼也阻挡地面移动。
func _extra_ground_solid_rects() -> Array[Rect2]:
	return [KEEP_RECT]


func _update_hint() -> void:
	if _hint_label == null:
		return
	for stair: CastleStair in _stairs:
		if stair.get_passage_rect().grow(40.0).has_point(_player_position):
			_hint_label.text = "沿楼梯走上/走下城墙　F 自由视角"
			return
	_hint_label.text = "WASD 移动　沿楼梯上下城墙　F 自由视角"


# ---------------------------------------------------------------------------
# 城门 / 城墙防御接口（供未来攻城系统）
# ---------------------------------------------------------------------------


func set_gate_state(state: CastleGate.State) -> void:
	if _gate == null:
		return
	_gate.set_state(state)
	queue_redraw()


## 对城门造成伤害；返回本次是否破坏。只有关闭的城门会承伤。
func take_gate_damage(amount: int) -> bool:
	if _gate == null:
		return false
	var destroyed: bool = _gate.take_damage(amount)
	queue_redraw()
	return destroyed


## 城墙顶部弓箭手向城堡外射击时获得射程加成；地面或向内射击为 1.0。
func get_archer_range_multiplier(
	attacker_position: Vector2, target_position: Vector2
) -> float:
	if not is_position_on_wall_top(attacker_position):
		return 1.0
	if CASTLE_OUTER.has_point(target_position):
		return 1.0
	return ARCHER_WALL_RANGE_MULTIPLIER


## 按实际弹道线段与墙体矩形求交，返回 { blocked, point, rect_index }。
## 站在城墙顶部向外射出的箭矢不会因为自身所在墙段被误判阻挡。
func get_arrow_block_result(from: Vector2, to: Vector2) -> Dictionary:
	var rects: Array[Rect2] = []
	for wall: CastleWall in _walls:
		if wall.blocks_arrows:
			rects.append(wall.rect)
	for tower: CastleTower in _towers:
		if tower.blocks_arrows:
			rects.append(tower.rect)
	if _gate != null and _gate.blocks_arrows():
		rects.append(_gate.rect)

	var best_point: Vector2 = to
	var best_index: int = -1
	var best_distance: float = INF
	var blocked: bool = false
	for index: int in range(rects.size()):
		var rect: Rect2 = rects[index]
		# 起点位于墙体内（城墙顶部射手）时跳过该墙段。
		if rect.grow(6.0).has_point(from):
			continue
		var hit: Variant = CastleWall.segment_intersection(from, to, rect)
		if hit == null:
			continue
		var point: Vector2 = hit
		var distance: float = from.distance_squared_to(point)
		if distance < best_distance:
			best_distance = distance
			best_point = point
			best_index = index
			blocked = true
	return {
		"blocked": blocked,
		"point": best_point,
		"rect_index": best_index,
	}


# ---------------------------------------------------------------------------
# 查询/测试接口
# ---------------------------------------------------------------------------


func are_guards_hostile_to_player() -> bool:
	# 第一版只提供阵营关系查询，守军不主动攻击；后续攻城系统可消费该结果。
	if _context == null or _settlement == null:
		return false
	var player_house := _context.get_player_house()
	var owner_house := _context.house_manager.get_house(_settlement.owner_house_id) \
		if not _settlement.owner_house_id.is_empty() else null
	if player_house == null or owner_house == null:
		return false
	if player_house.kingdom_id.is_empty() or owner_house.kingdom_id.is_empty():
		return false
	return _context.kingdom_manager.are_at_war(
		player_house.kingdom_id, owner_house.kingdom_id
	)


## 为未来攻城塔/攻城梯预留的登墙入口：返回城墙顶部可行走矩形。
func get_wall_top_access_rects() -> Array[Rect2]:
	return _wall_top_rects()


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------


func _draw_environment() -> void:
	# 草地与城墙外围的攻城部署空地（与城堡内部地面明显区分）。
	draw_rect(Rect2(Vector2.ZERO, world_size), Color("#4f6b3d"), true)
	draw_rect(Rect2(0.0, 0.0, world_size.x, 210.0), Color("#5b7a48"), true)
	draw_rect(
		Rect2(0.0, CASTLE_OUTER.end.y, world_size.x, world_size.y - CASTLE_OUTER.end.y),
		Color("#55663f"),
		true
	)
	# 城门外道路一直延伸到返回大地图的出口区域。
	draw_rect(
		Rect2(760.0, CASTLE_OUTER.end.y, 400.0, world_size.y - CASTLE_OUTER.end.y),
		Color("#8a7550"),
		true
	)
	# 外围空地仅做稀疏地面标记，为未来攻城部队留出完整部署空间。
	for index: int in range(8):
		var marker_x: float = 300.0 + float(index) * 300.0
		draw_rect(
			Rect2(marker_x, 1180.0 + float(index % 2) * 380.0, 46.0, 4.0),
			Color(0.0, 0.0, 0.0, 0.10),
			true
		)

	# 城堡内部地面。
	var thickness := WALL_THICKNESS
	var courtyard := Rect2(
		CASTLE_OUTER.position.x + thickness,
		CASTLE_OUTER.position.y + thickness,
		CASTLE_OUTER.size.x - thickness * 2.0,
		CASTLE_OUTER.size.y - thickness * 2.0
	)
	draw_rect(courtyard, Color("#6d6a5c"), true)
	draw_rect(courtyard, Color(0.0, 0.0, 0.0, 0.18), false, 3.0)
	_draw_keep()

	for wall: CastleWall in _walls:
		_draw_wall(wall.rect)
	for tower: CastleTower in _towers:
		_draw_tower(tower.rect)
	_draw_gate()
	_draw_stairs()

	# 出口提示（淡色矩形，不是硬墙）。
	draw_rect(exit_zone, Color(1.0, 1.0, 1.0, 0.08), true)
	draw_rect(exit_zone, Color(1.0, 1.0, 1.0, 0.18), false, 2.0)


func _draw_keep() -> void:
	draw_rect(KEEP_RECT, Color("#8b8375"), true)
	draw_rect(KEEP_RECT, Color(0.0, 0.0, 0.0, 0.25), false, 3.0)
	# 屋顶
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(KEEP_RECT.position.x - 16.0, KEEP_RECT.position.y),
			Vector2(KEEP_RECT.get_center().x, KEEP_RECT.position.y - 56.0),
			Vector2(KEEP_RECT.end.x + 16.0, KEEP_RECT.position.y),
		]),
		Color("#5b4636")
	)
	draw_rect(
		Rect2(KEEP_RECT.get_center().x - 24.0, KEEP_RECT.end.y - 58.0, 48.0, 58.0),
		Color("#3d2c20"),
		true
	)


