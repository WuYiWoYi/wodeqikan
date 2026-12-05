class_name MenuBattlefield
extends Node2D
## 开始菜单的装饰性战场背景。
##
## 纯表现层：只创建临时的 UnitData + UnitVisual 来展示士兵，
## 不注册 UnitManager、不创建 BattleSession/战斗队伍、不触发任何结算，
## 不读写存档、不接入 AI/时间/大地图，也不处理鼠标或键盘输入。
## 士兵没有碰撞体与可点击区域，因此背景不会阻挡开始菜单按钮。
##
## 离开开始菜单时本节点随主菜单场景一起释放；再次进入菜单会重新创建。

const UnitVisualScript = preload("res://Scripts/Systems/Combat/unit_visual.gd")
const SHIELD_TEXTURE_PATH: String = (
	"res://art/我的骑砍临时美术/测试玩家家族风格美术/测试玩家风格盾牌.png"
)

## 以 1920×1080 为设计基准；运行时按视口等比缩放，保证自适应窗口。
const DESIGN_SIZE := Vector2(1920.0, 1080.0)
const HORIZON_Y: float = 620.0
const GROUND_TOP: float = 690.0
## 士兵整体缩放：菜单没有战斗相机放大，适当放大才能接近战斗中的视觉尺寸。
const UNIT_SCALE: float = 1.5
## 背景根节点整体压到 -100，地形绘制在本节点 z 上。
## 角色层抬高 +100 后，UnitVisual 内部部件（相对 z -99～-10）最终落在
## 全局 -99～-10：高于地形 -100，又低于默认 z = 0 的菜单 UI 与遮罩。
## 因此无论士兵站在哪里，都不会盖住标题、按钮或打开的面板。
const FIELD_Z_INDEX: int = -100
const WARRIOR_LAYER_Z: int = 100

## 只用于绘制背景草的固定随机种子，保证每次进入菜单外观一致。
const GRASS_SEED: int = 20261205

var _warriors: Array[Dictionary] = []


func _ready() -> void:
	z_index = FIELD_Z_INDEX
	_fit_to_viewport()
	get_viewport().size_changed.connect(_fit_to_viewport)
	_build_warriors()
	queue_redraw()


func _process(delta: float) -> void:
	for entry: Dictionary in _warriors:
		var visual := entry["visual"] as UnitVisual
		if visual == null or not is_instance_valid(visual):
			continue
		if not bool(entry["patrol"]):
			visual.update_locomotion(delta, false)
			continue

		var wait: float = float(entry["wait"])
		if wait > 0.0:
			entry["wait"] = maxf(0.0, wait - delta)
			visual.update_locomotion(delta, false)
			continue

		var direction: float = float(entry["direction"])
		visual.position.x += direction * float(entry["speed"]) * delta
		var min_x: float = float(entry["min_x"])
		var max_x: float = float(entry["max_x"])
		var turned: bool = false
		if direction > 0.0 and visual.position.x >= max_x:
			visual.position.x = max_x
			entry["direction"] = -1.0
			entry["wait"] = float(entry["pause_time"])
			turned = true
		elif direction < 0.0 and visual.position.x <= min_x:
			visual.position.x = min_x
			entry["direction"] = 1.0
			entry["wait"] = float(entry["pause_time"])
			turned = true
		if turned:
			visual.set_facing(float(entry["direction"]))
			visual.update_locomotion(delta, false)
		else:
			visual.update_locomotion(delta, true)


## 视口尺寸变化时整体缩放；设计坐标全部保持不变。
func _fit_to_viewport() -> void:
	var viewport_size: Vector2 = get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	scale = Vector2(
		viewport_size.x / DESIGN_SIZE.x,
		viewport_size.y / DESIGN_SIZE.y
	)


# ---------------------------------------------------------------------------
# 装饰士兵
# ---------------------------------------------------------------------------


## 少量士兵：左右两侧各有一组，避开中央菜单列；包含步兵与骑兵。
## 位置使用设计坐标，脚底 y 越大越靠近镜头。
func _warrior_specs() -> Array[Dictionary]:
	return [
		{
			"id": "left_guard", "position": Vector2(250.0, 830.0), "facing": 1.0,
			"min_x": 0.0, "max_x": 0.0, "speed": 0.0, "pause": 0.0,
			"shield": false, "mounted": false, "coat": "", "saddle": "",
			"faction": "FACTION_PLAYER", "scale": UNIT_SCALE,
		},
		{
			"id": "left_spear_patrol", "position": Vector2(340.0, 890.0),
			"facing": 1.0, "min_x": 320.0, "max_x": 570.0, "speed": 26.0,
			"pause": 1.4, "shield": true, "mounted": false, "coat": "",
			"saddle": "", "faction": "FACTION_PLAYER", "scale": UNIT_SCALE,
		},
		{
			"id": "left_rear_guard", "position": Vector2(600.0, 758.0),
			"facing": 1.0, "min_x": 0.0, "max_x": 0.0, "speed": 0.0,
			"pause": 0.0, "shield": true, "mounted": false, "coat": "",
			"saddle": "", "faction": "FACTION_PLAYER", "scale": 1.3,
		},
		{
			"id": "left_cavalry", "position": Vector2(420.0, 995.0), "facing": 1.0,
			"min_x": 380.0, "max_x": 700.0, "speed": 34.0, "pause": 2.0,
			"shield": false, "mounted": true, "coat": "black",
			"saddle": "saddle_03", "faction": "FACTION_PLAYER",
			"scale": UNIT_SCALE,
		},
		{
			"id": "right_guard", "position": Vector2(1670.0, 832.0), "facing": -1.0,
			"min_x": 0.0, "max_x": 0.0, "speed": 0.0, "pause": 0.0,
			"shield": true, "mounted": false, "coat": "", "saddle": "",
			"faction": "FACTION_BANDIT", "scale": UNIT_SCALE,
		},
		{
			"id": "right_spear_patrol", "position": Vector2(1580.0, 898.0),
			"facing": -1.0, "min_x": 1330.0, "max_x": 1590.0, "speed": 24.0,
			"pause": 1.2, "shield": false, "mounted": false, "coat": "",
			"saddle": "", "faction": "FACTION_BANDIT", "scale": UNIT_SCALE,
		},
		{
			"id": "right_rear_guard", "position": Vector2(1330.0, 760.0),
			"facing": -1.0, "min_x": 0.0, "max_x": 0.0, "speed": 0.0,
			"pause": 0.0, "shield": false, "mounted": false, "coat": "",
			"saddle": "", "faction": "FACTION_BANDIT", "scale": 1.3,
		},
		{
			"id": "right_cavalry", "position": Vector2(1500.0, 1000.0),
			"facing": -1.0, "min_x": 1220.0, "max_x": 1540.0, "speed": 30.0,
			"pause": 2.2, "shield": false, "mounted": true, "coat": "brown",
			"saddle": "saddle_01", "faction": "FACTION_BANDIT",
			"scale": UNIT_SCALE,
		},
	]


func _build_warriors() -> void:
	var layer := Node2D.new()
	layer.name = "Warriors"
	layer.y_sort_enabled = true
	layer.z_index = WARRIOR_LAYER_Z
	add_child(layer)

	_warriors.clear()
	for spec: Dictionary in _warrior_specs():
		var unit := _make_unit_data(spec)
		var visual := UnitVisualScript.new()
		visual.name = "MenuWarrior_%s" % str(spec["id"])
		visual.position = spec["position"]
		visual.scale = Vector2.ONE * float(spec["scale"])
		layer.add_child(visual)
		visual.setup(unit, _make_equipment_configs(spec))
		visual.set_facing(float(spec["facing"]))
		visual.reset_locomotion()

		var min_x: float = float(spec["min_x"])
		var max_x: float = float(spec["max_x"])
		_warriors.append({
			"visual": visual,
			"patrol": max_x > min_x,
			"min_x": min_x,
			"max_x": max_x,
			"speed": float(spec["speed"]),
			"pause_time": float(spec["pause"]),
			"direction": 1.0 if float(spec["facing"]) > 0.0 else -1.0,
			"wait": 0.0,
		})


## 临时 UnitData：只填表现需要的外观/阵营/坐骑字段，完全不进入 UnitManager。
func _make_unit_data(spec: Dictionary) -> UnitData:
	var unit := UnitData.new()
	unit.unit_id = "menu_%s" % str(spec["id"])
	unit.display_name = ""
	unit.faction_id = str(spec["faction"])
	unit.level = 1
	if bool(spec["shield"]):
		unit.equipment["OFFHAND"] = "menu_shield_%s" % str(spec["id"])
	if bool(spec["mounted"]):
		unit.is_mounted = true
		unit.mount_instance = {
			"instance_id": "menu_mount_%s" % str(spec["id"]),
			"equipment_id": "mount_horse_01",
			"coat_style_id": str(spec["coat"]),
			"saddle_style_id": str(spec["saddle"]),
			"display_name": "",
		}
	return unit


## 运行时 EquipmentConfig：复用现有盾牌贴图与左手武器挂点，不修改 Data/。
func _make_equipment_configs(spec: Dictionary) -> Dictionary:
	var configs: Dictionary = {}
	if not bool(spec["shield"]):
		return configs
	var shield := EquipmentConfig.new()
	shield.equipment_id = "menu_shield_%s" % str(spec["id"])
	shield.display_name = "木盾"
	shield.slot = EquipmentConfig.Slot.OFFHAND
	shield.visual_texture_path = SHIELD_TEXTURE_PATH
	configs["OFFHAND"] = shield
	return configs


## 供测试/排查读取：当前装饰士兵数量（不包含正式战斗单位）。
func get_warrior_count() -> int:
	return _warriors.size()


# ---------------------------------------------------------------------------
# 背景绘制
# ---------------------------------------------------------------------------


func _draw() -> void:
	_draw_sky()
	_draw_hills()
	_draw_ground()
	_draw_grass()
	_draw_banners()


func _draw_sky() -> void:
	var bands: int = 16
	var top_color := Color("#232c36")
	var horizon_color := Color("#7a878d")
	var band_height: float = HORIZON_Y / float(bands)
	for index: int in range(bands):
		var t: float = float(index) / float(bands - 1)
		draw_rect(
			Rect2(0.0, float(index) * band_height, DESIGN_SIZE.x, band_height + 1.0),
			top_color.lerp(horizon_color, t)
		)
	# 远处低悬的日光，只提供柔和的空气感，不绘制明显光源。
	draw_circle(Vector2(1480.0, 220.0), 150.0, Color(0.95, 0.84, 0.62, 0.045))
	draw_circle(Vector2(1480.0, 220.0), 90.0, Color(0.98, 0.90, 0.70, 0.05))


func _draw_hills() -> void:
	var far_color := Color("#65705d")
	var near_color := Color("#59634f")
	var hills: Array[Dictionary] = [
		{"x": -80.0, "radius": 250.0, "color": far_color},
		{"x": 300.0, "radius": 220.0, "color": far_color},
		{"x": 760.0, "radius": 260.0, "color": near_color},
		{"x": 1240.0, "radius": 300.0, "color": far_color},
		{"x": 1720.0, "radius": 250.0, "color": near_color},
		{"x": 2000.0, "radius": 230.0, "color": far_color},
	]
	for hill: Dictionary in hills:
		draw_circle(
			Vector2(float(hill["x"]), HORIZON_Y + 40.0),
			float(hill["radius"]),
			hill["color"] as Color
		)


func _draw_ground() -> void:
	var size := DESIGN_SIZE
	draw_rect(
		Rect2(0.0, HORIZON_Y, size.x, size.y - HORIZON_Y),
		Color("#4b5535"),
		true
	)
	# 由远及近的草地色带，提供基本纵深。
	draw_rect(
		Rect2(0.0, GROUND_TOP, size.x, size.y - GROUND_TOP),
		Color("#414a2d"),
		true
	)
	draw_rect(Rect2(0.0, 820.0, size.x, size.y - 820.0), Color("#394127"), true)
	draw_rect(Rect2(0.0, 950.0, size.x, size.y - 950.0), Color("#313822"), true)
	# 地平线薄雾，弱化天空与地面的硬边。
	draw_line(
		Vector2(0.0, HORIZON_Y),
		Vector2(size.x, HORIZON_Y),
		Color(1.0, 1.0, 1.0, 0.05),
		2.0
	)
	# 一条被踩踏出的土路，横穿战场前景。
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(-40.0, 900.0),
			Vector2(size.x + 40.0, 948.0),
			Vector2(size.x + 40.0, 1006.0),
			Vector2(-40.0, 962.0),
		]),
		Color("#5a5336")
	)


func _draw_grass() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = GRASS_SEED
	for _index: int in range(72):
		var base := Vector2(
			rng.randf_range(0.0, DESIGN_SIZE.x),
			rng.randf_range(GROUND_TOP, DESIGN_SIZE.y - 12.0)
		)
		var length: float = rng.randf_range(6.0, 14.0)
		var sway: float = rng.randf_range(-4.0, 4.0)
		draw_line(
			base,
			base + Vector2(sway, -length),
			Color(0.30, 0.36, 0.20, 0.55),
			1.5
		)


func _draw_banners() -> void:
	_draw_banner(Vector2(150.0, 700.0), Color("#314f86"))
	_draw_banner(Vector2(1772.0, 700.0), Color("#8a3b32"))


## 简单军旗：一根木杆加一面三角旗，放在左右边缘，不进入菜单中央区域。
func _draw_banner(base: Vector2, color: Color) -> void:
	var top := base + Vector2(0.0, -122.0)
	draw_line(base, top, Color("#2b231a"), 5.0)
	draw_colored_polygon(
		PackedVector2Array([
			top,
			top + Vector2(46.0, 12.0),
			top + Vector2(0.0, 28.0),
		]),
		color
	)
