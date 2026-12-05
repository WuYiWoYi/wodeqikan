class_name TownScene
extends SettlementSceneBase
## 独立城镇小场景。
##
## 布局：方形城墙包围主街、市场广场、奴隶交易区与北侧市民广场；
## 南侧主城门是城内与外围空地之间的唯一通道。
## 城墙之外保留大块空地，供未来攻城军队与器械部署。
## 商人 NPC 只作为现有 MarketPanel 的场景入口；奴隶贩子只作为现有
## TavernPanel 出售俘虏界面的入口，交易规则/库存/价格全部复用现有系统。
## 市民为纯表现 NPC；巡逻守军来自 GarrisonManager 的真实驻军数据。

const INTERACT_DISTANCE: float = 130.0
const NPC_CLICK_RADIUS: float = 46.0
const CITIZEN_COUNT: int = 7
const CITIZEN_MOVE_SPEED: float = 55.0
## 城镇场景最多展示的巡逻守军数量；超出部分仍计入真实驻军人数。
const TOWN_GUARD_DISPLAY_LIMIT: int = 6

## 城镇内部布局整体右移/下移，为城墙与外围空地留出空间。
const WALL_THICKNESS: float = 56.0
const TOWN_WALL_RECT := Rect2(340.0, 300.0, 1920.0, 1000.0)
const TOWER_SIZE: float = 110.0
const GATE_WIDTH: float = 180.0
const GATE_CENTER_X: float = 1300.0
const GATE_MAX_DURABILITY: int = 400

const MERCHANT_POSITION := Vector2(1590.0, 860.0)
const BLACKSMITH_POSITION := Vector2(1780.0, 880.0)
const SLAVE_TRADER_POSITION := Vector2(960.0, 845.0)

var _merchant_visual: UnitVisual = null
var _blacksmith_visual: UnitVisual = null
var _slave_trader_visual: UnitVisual = null
var _citizen_visuals: Array[UnitVisual] = []
var _citizen_data: Array[Dictionary] = []
var _citizen_rng := RandomNumberGenerator.new()
var _citizen_time: float = 0.0

var _market_panel: MarketPanel = null
var _tavern_panel: TavernPanel = null
var _market_pause_active: bool = false


func _configure_scene() -> void:
	# 外围空地：城墙与场景边界之间保留足够距离，城门南侧为部署区。
	world_size = Vector2(2600.0, 1800.0)
	player_start_position = Vector2(1300.0, 1180.0)
	expected_settlement_type = SettlementData.SettlementType.TOWN
	exit_zone = Rect2(1180.0, 1740.0, 240.0, 50.0)
	exit_zone_label = "城镇"
	_build_structure()


func _build_structure() -> void:
	var outer := TOWN_WALL_RECT
	var thickness := WALL_THICKNESS
	var gate_left: float = GATE_CENTER_X - GATE_WIDTH * 0.5
	var gate_right: float = GATE_CENTER_X + GATE_WIDTH * 0.5
	var south_top: float = outer.end.y - thickness

	_walls = [
		# 北墙
		CastleWall.new(Rect2(outer.position.x, outer.position.y, outer.size.x, thickness)),
		# 南墙（城门左右两段）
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
	_towers = []
	_towers.append(CastleTower.new(Rect2(
		outer.position.x - half_tower, outer.position.y - half_tower,
		TOWER_SIZE, TOWER_SIZE
	)))
	_towers.append(CastleTower.new(Rect2(
		outer.end.x - half_tower, outer.position.y - half_tower,
		TOWER_SIZE, TOWER_SIZE
	)))
	_towers.append(CastleTower.new(Rect2(
		outer.position.x - half_tower, outer.end.y - half_tower,
		TOWER_SIZE, TOWER_SIZE
	)))
	_towers.append(CastleTower.new(Rect2(
		outer.end.x - half_tower, outer.end.y - half_tower,
		TOWER_SIZE, TOWER_SIZE
	)))
	_gate = CastleGate.new(
		Rect2(gate_left, south_top, GATE_WIDTH, thickness), GATE_MAX_DURABILITY
	)
	_gate.set_state(CastleGate.State.OPEN)

	# 西墙与东墙各一处楼梯：基座在城内，通道穿过墙体，顶部连接城墙通道。
	_stairs = []
	_stairs.append(CastleStair.new(
		Rect2(outer.position.x + thickness, 960.0, 76.0, 90.0),
		Rect2(outer.position.x, 960.0, thickness, 90.0),
		Vector2.LEFT
	))
	_stairs.append(CastleStair.new(
		Rect2(outer.end.x - thickness - 76.0, 700.0, 76.0, 90.0),
		Rect2(outer.end.x - thickness, 700.0, thickness, 90.0),
		Vector2.RIGHT
	))


func _build_scene_content() -> void:
	_sync_gate_with_settlement()
	_build_town_npcs()
	_setup_garrison_guards(_guard_slots(), TOWN_GUARD_DISPLAY_LIMIT)


func _after_scene_ui_built() -> void:
	_build_market_panel()
	_build_tavern_panel()


func _sync_gate_with_settlement() -> void:
	if _gate == null:
		return
	if _settlement != null and _settlement.is_under_siege:
		_gate.set_state(CastleGate.State.CLOSED)
	else:
		_gate.set_state(CastleGate.State.OPEN)


# ---------------------------------------------------------------------------
# NPC 表现
# ---------------------------------------------------------------------------


func _build_town_npcs() -> void:
	var merchant := _settlement.town_merchant if _settlement != null else null
	_merchant_visual = _make_town_npc(
		"TownMerchantVisual", MERCHANT_POSITION, "#b5892f", -1.0, merchant
	)
	_add_npc_label(_notable_name(merchant, "商人"), MERCHANT_POSITION)
	var blacksmith := _settlement.town_blacksmith if _settlement != null else null
	_blacksmith_visual = _make_town_npc(
		"TownBlacksmithVisual", BLACKSMITH_POSITION, "#7b6a55", 1.0, blacksmith
	)
	_add_npc_label(_notable_name(blacksmith, "铁匠"), BLACKSMITH_POSITION)
	_slave_trader_visual = _make_town_npc(
		"TownSlaveTraderVisual", SLAVE_TRADER_POSITION, "#6a4b3a", 1.0, null
	)
	_add_npc_label("奴隶贩子", SLAVE_TRADER_POSITION)
	_build_citizens()


func _make_town_npc(
	node_name: String,
	position: Vector2,
	color_text: String,
	facing: float,
	notable: SettlementNotableData = null
) -> UnitVisual:
	var unit := UnitData.new()
	# 商人保留原有纯色罩袍外观；新增铁匠使用稳定 ID 的村民外观。
	# 要人的稳定 ID 与姓名来自持久化数据，不使用节点名作为身份。
	if notable != null:
		unit.unit_id = notable.notable_id
		unit.display_name = _notable_name(notable, node_name)
		if notable.is_merchant():
			unit.appearance = _town_appearance(color_text)
		else:
			unit.appearance = UnitAppearance.build_villager_appearance_for_key(
				_context.appearance_config if _context != null else null,
				notable.notable_id
			)
	else:
		unit.unit_id = "town_npc_%s" % node_name
		unit.display_name = node_name
		unit.appearance = _town_appearance(color_text)
	unit.faction_id = "FACTION_LOCAL"

	var visual := UnitVisualScript.new()
	visual.name = node_name
	visual.position = position
	add_child(visual)
	visual.setup(unit)
	visual.set_weapon_visible(false)
	visual.set_facing(facing)
	visual.reset_locomotion()
	return visual


## 要人显示名：优先使用持久化姓名；数据缺失时才回退到工种文本。
func _notable_name(notable: SettlementNotableData, fallback: String) -> String:
	if notable != null and not notable.display_name.strip_edges().is_empty():
		return notable.display_name
	return fallback


func _town_appearance(color_text: String) -> Dictionary:
	return {
		"version": 1,
		"family_id": "",
		"tabard_variant": "",
		"tabard_texture_path": "",
		"tabard_color": color_text,
		"helmet_texture_path": "",
		"plume_texture_path": "",
		"spear_texture_path": "",
	}


func _add_npc_label(text: String, position: Vector2) -> void:
	var label := _make_label(text, 14)
	label.name = "TownNpcLabel_%s" % text
	label.position = position + Vector2(-60.0, -80.0)
	label.size = Vector2(120.0, 20.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(label)


func _build_citizens() -> void:
	_citizen_rng.seed = 424242
	var points := _citizen_walk_points()
	for index: int in range(CITIZEN_COUNT):
		var start: Vector2 = points[index % points.size()]
		var unit := UnitData.new()
		unit.unit_id = "town_citizen_%d" % index
		unit.display_name = "市民"
		unit.faction_id = "FACTION_LOCAL"
		# 市民统一使用村民罩袍；以稳定 unit_id 为种子，重进场景外观不变。
		unit.appearance = UnitAppearance.build_villager_appearance_for_key(
			_context.appearance_config if _context != null else null,
			unit.unit_id
		)

		var visual := UnitVisualScript.new()
		visual.name = "TownCitizenVisual_%d" % index
		visual.position = start
		add_child(visual)
		visual.setup(unit)
		visual.set_weapon_visible(false)
		visual.set_facing(1.0 if index % 2 == 0 else -1.0)
		visual.reset_locomotion()
		_citizen_visuals.append(visual)
		_citizen_data.append({
			"visual": visual,
			"target": points[(index + 3) % points.size()],
			"wait": _citizen_rng.randf_range(0.4, 2.0),
			"facing": 1.0,
		})


func _citizen_walk_points() -> Array[Vector2]:
	return [
		Vector2(1300.0, 1220.0),
		Vector2(1240.0, 1080.0),
		Vector2(1370.0, 1020.0),
		Vector2(1300.0, 920.0),
		Vector2(1140.0, 860.0),
		Vector2(1460.0, 860.0),
		Vector2(1300.0, 770.0),
		Vector2(1100.0, 720.0),
		Vector2(1520.0, 720.0),
		Vector2(1040.0, 1020.0),
		Vector2(1560.0, 1060.0),
	]


## 巡逻守军站位：城门内侧、主街与广场；巡逻轴避开摊位、水池与建筑。
func _guard_slots() -> Array[Dictionary]:
	return [
		{
			"position": Vector2(1300.0, 1150.0), "facing": 1.0,
			"patrol": true, "axis": Vector2.DOWN, "range": 50.0,
			"speed": 0.55, "phase": 0.0,
		},
		{
			"position": Vector2(1240.0, 1150.0), "facing": 1.0,
			"patrol": true, "axis": Vector2.RIGHT, "range": 40.0,
			"speed": 0.65, "phase": 1.4,
		},
		{"position": Vector2(1300.0, 1000.0), "facing": 1.0},
		{
			"position": Vector2(1150.0, 860.0), "facing": 1.0,
			"patrol": true, "axis": Vector2.RIGHT, "range": 50.0,
			"speed": 0.5, "phase": 2.2,
		},
		{
			"position": Vector2(1450.0, 860.0), "facing": -1.0,
			"patrol": true, "axis": Vector2.RIGHT, "range": 50.0,
			"speed": 0.6, "phase": 0.7,
		},
		{"position": Vector2(1420.0, 720.0), "facing": -1.0},
	]


func _tick_scene_content(delta: float) -> void:
	_citizen_time += delta
	if is_instance_valid(_merchant_visual):
		_merchant_visual.update_locomotion(delta, false)
	if is_instance_valid(_slave_trader_visual):
		_slave_trader_visual.update_locomotion(delta, false)
	var points := _citizen_walk_points()
	for data: Dictionary in _citizen_data:
		var visual: UnitVisual = data["visual"] as UnitVisual
		if not is_instance_valid(visual):
			continue
		var wait: float = data["wait"]
		if wait > 0.0:
			data["wait"] = maxf(0.0, wait - delta)
			visual.update_locomotion(delta, false)
			continue
		var target: Vector2 = data["target"]
		var to_target: Vector2 = target - visual.position
		if to_target.length() <= 4.0:
			var next_index: int = _citizen_rng.randi_range(0, points.size() - 1)
			data["target"] = points[next_index]
			data["wait"] = _citizen_rng.randf_range(0.8, 2.6)
			visual.update_locomotion(delta, false)
			continue
		var direction := to_target.normalized()
		visual.position += direction * CITIZEN_MOVE_SPEED * delta
		var facing: float = 1.0 if direction.x >= 0.0 else -1.0
		if not is_equal_approx(facing, float(data["facing"])):
			data["facing"] = facing
			visual.set_facing(facing)
		visual.update_locomotion(delta, true)


# ---------------------------------------------------------------------------
# 市场 / 俘虏交易入口
# ---------------------------------------------------------------------------


func _build_market_panel() -> void:
	_market_panel = MarketPanel.new()
	_market_panel.name = "TownMarketPanel"
	_market_panel.visible = false
	_market_panel.closed.connect(_on_market_closed)
	_market_panel.traded.connect(_on_market_traded)
	_ui_root.add_child(_market_panel)
	_market_panel.setup(_context)


func _build_tavern_panel() -> void:
	_tavern_panel = TavernPanel.new()
	_tavern_panel.name = "TownPrisonerSalePanel"
	_tavern_panel.visible = false
	_tavern_panel.closed.connect(_on_tavern_closed)
	_tavern_panel.prisoners_sold.connect(_on_prisoners_sold)
	_ui_root.add_child(_tavern_panel)
	_tavern_panel.setup(_context, false)


func _open_market() -> void:
	if _market_panel == null or _settlement == null:
		return
	if not _market_panel.open(_settlement):
		set_status_text("该城镇暂无可用市场。")
		return
	if not _market_pause_active:
		TimeManager.push_pause(GameManager.PAUSE_REASON_UI_PANEL)
		_market_pause_active = true
	set_status_text("市场交易已打开。")


func _open_slave_trade() -> void:
	if _tavern_panel == null or _settlement == null:
		return
	if not _tavern_panel.open_sale(_settlement):
		set_status_text("该城镇暂无俘虏交易。")
		return
	if not _market_pause_active:
		TimeManager.push_pause(GameManager.PAUSE_REASON_UI_PANEL)
		_market_pause_active = true
	set_status_text("俘虏出售界面已打开。")


func _on_market_closed() -> void:
	_release_ui_pause()


func _on_market_traded(_result: Dictionary) -> void:
	set_status_text("交易已完成。")


func _on_tavern_closed() -> void:
	_release_ui_pause()


func _on_prisoners_sold(_result: Dictionary) -> void:
	set_status_text("俘虏交易已完成。")


func _release_ui_pause() -> void:
	if _market_pause_active:
		TimeManager.pop_pause(GameManager.PAUSE_REASON_UI_PANEL)
		_market_pause_active = false


func _release_extra_pauses() -> void:
	_release_ui_pause()


func _is_modal_overlay_open() -> bool:
	return (_market_panel != null and _market_panel.visible) \
		or (_tavern_panel != null and _tavern_panel.visible)


# ---------------------------------------------------------------------------
# 交互
# ---------------------------------------------------------------------------


func _handle_click(world_position: Vector2) -> bool:
	if is_instance_valid(_merchant_visual) \
			and world_position.distance_to(_merchant_visual.position) <= NPC_CLICK_RADIUS:
		try_talk_merchant()
		return true
	if is_instance_valid(_blacksmith_visual) \
			and world_position.distance_to(_blacksmith_visual.position) <= NPC_CLICK_RADIUS:
		try_talk_blacksmith()
		return true
	if is_instance_valid(_slave_trader_visual) \
			and world_position.distance_to(_slave_trader_visual.position) <= NPC_CLICK_RADIUS:
		try_talk_slave_trader()
		return true
	for visual: UnitVisual in _citizen_visuals:
		if is_instance_valid(visual) \
				and world_position.distance_to(visual.position) <= NPC_CLICK_RADIUS:
			if _player_position.distance_to(visual.position) > INTERACT_DISTANCE:
				set_status_text("距离太远，走近市民后再打招呼。")
			else:
				set_status_text("市民向你点头致意。")
			return true
	return false


func try_talk_merchant() -> bool:
	if _returning or _dialogue_open or _is_modal_overlay_open():
		return false
	if _player_position.distance_to(MERCHANT_POSITION) > INTERACT_DISTANCE:
		set_status_text("距离太远，走近商人后再交谈。")
		return false
	var merchant := _settlement.town_merchant if _settlement != null else null
	var town_name: String = get_settlement_name()
	var greeting: String = "你好，要买些什么吗"
	if player_owns_settlement():
		greeting = "大人，我是%s的商人，有何吩咐" % town_name
	return show_dialogue(
		_notable_name(merchant, "商人"),
		greeting,
		[
			{"text": "打开市场", "action": Callable(self, "_open_market")},
			{"text": "离开", "action": Callable()},
		],
		"%s的商人" % town_name,
		_merchant_visual.unit_data if _merchant_visual != null else null,
		merchant.notable_id if merchant != null else ""
	)


## 铁匠目前只作为城镇要人存在，不开放锻造/交易功能。
func try_talk_blacksmith() -> bool:
	if _returning or _dialogue_open or _is_modal_overlay_open():
		return false
	if _player_position.distance_to(BLACKSMITH_POSITION) > INTERACT_DISTANCE:
		set_status_text("距离太远，走近铁匠后再交谈。")
		return false
	var blacksmith := _settlement.town_blacksmith if _settlement != null else null
	var town_name: String = get_settlement_name()
	var greeting: String = "你好，来找我做什么"
	if player_owns_settlement():
		greeting = "大人，我是%s的铁匠，有何吩咐" % town_name
	return show_dialogue(
		_notable_name(blacksmith, "铁匠"),
		greeting,
		[
			{"text": "离开", "action": Callable()},
		],
		"%s的铁匠" % town_name,
		_blacksmith_visual.unit_data if _blacksmith_visual != null else null,
		blacksmith.notable_id if blacksmith != null else ""
	)


func try_talk_slave_trader() -> bool:
	if _returning or _dialogue_open or _is_modal_overlay_open():
		return false
	if _player_position.distance_to(SLAVE_TRADER_POSITION) > INTERACT_DISTANCE:
		set_status_text("距离太远，走近奴隶贩子后再交谈。")
		return false
	return show_dialogue(
		"奴隶贩子",
		"这些俘虏，我可以给你一个公道价。",
		[
			{"text": "出售俘虏", "action": Callable(self, "_open_slave_trade")},
			{"text": "离开", "action": Callable()},
		],
		"奴隶贩子",
		_slave_trader_visual.unit_data if _slave_trader_visual != null else null
	)


func _update_hint() -> void:
	if _hint_label == null:
		return
	if _player_position.distance_to(MERCHANT_POSITION) <= INTERACT_DISTANCE:
		_hint_label.text = "左键点击商人交易"
		return
	if _player_position.distance_to(BLACKSMITH_POSITION) <= INTERACT_DISTANCE:
		_hint_label.text = "左键点击铁匠交谈"
		return
	if _player_position.distance_to(SLAVE_TRADER_POSITION) <= INTERACT_DISTANCE:
		_hint_label.text = "左键点击奴隶贩子出售俘虏"
		return
	if _near_citizen():
		_hint_label.text = "左键点击市民打招呼"
		return
	for stair: CastleStair in _stairs:
		if stair.get_passage_rect().grow(40.0).has_point(_player_position):
			_hint_label.text = "沿楼梯走上/走下城墙"
			return
	_hint_label.text = "WASD 移动　左键与商人/铁匠/奴隶贩子/市民交互　F 自由视角"


func _near_citizen() -> bool:
	for visual: UnitVisual in _citizen_visuals:
		if is_instance_valid(visual) \
				and _player_position.distance_to(visual.position) <= INTERACT_DISTANCE:
			return true
	return false


# ---------------------------------------------------------------------------
# 移动与碰撞
# ---------------------------------------------------------------------------


## 城镇地面障碍：建筑、摊位柜台、奴隶围栏、水池；
## 围墙/塔楼/城门与楼梯开口由基类统一处理。
func _extra_ground_solid_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for spec: Dictionary in _building_specs():
		var building_rect: Rect2 = spec["rect"]
		rects.append(building_rect)
	rects.append_array(_stall_solid_rects())
	rects.append_array(_slave_pen_rects())
	rects.append_array(_fountain_rects())
	return rects


## 兼容旧测试/调用：返回当前地面阻挡（含楼梯开口处理后的围墙）。
func _solid_rects() -> Array[Rect2]:
	return _ground_solid_rects()


func _building_specs() -> Array[Dictionary]:
	return [
		{
			"rect": Rect2(480.0, 600.0, 300.0, 220.0),
			"wall": Color("#b9a27c"), "roof": Color("#7d4437"),
		},
		{
			"rect": Rect2(480.0, 950.0, 280.0, 190.0),
			"wall": Color("#c2ab7f"), "roof": Color("#6d3a30"),
		},
		{
			"rect": Rect2(1820.0, 600.0, 300.0, 220.0),
			"wall": Color("#b7a07a"), "roof": Color("#744235"),
		},
		{
			"rect": Rect2(1840.0, 950.0, 280.0, 190.0),
			"wall": Color("#c5ae82"), "roof": Color("#674138"),
		},
		{
			"rect": Rect2(720.0, 460.0, 250.0, 120.0),
			"wall": Color("#bfa87e"), "roof": Color("#7f4736"),
		},
		{
			"rect": Rect2(1630.0, 460.0, 250.0, 120.0),
			"wall": Color("#bfa87e"), "roof": Color("#7f4736"),
		},
	]


func _stall_rects() -> Array[Rect2]:
	return [
		Rect2(1470.0, 760.0, 110.0, 60.0),
		Rect2(1630.0, 760.0, 110.0, 60.0),
		Rect2(1470.0, 960.0, 110.0, 60.0),
		Rect2(1630.0, 960.0, 110.0, 60.0),
	]


## 摊位只有下方柜台实际占地；顶棚是可穿行的遮阳结构。
func _stall_solid_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for stall: Rect2 in _stall_rects():
		rects.append(Rect2(
			stall.position.x + 4.0, stall.end.y - 26.0, stall.size.x - 8.0, 26.0
		))
	return rects


func _slave_pen_rects() -> Array[Rect2]:
	return [Rect2(740.0, 790.0, 170.0, 100.0)]


## 水池按实际石砌池沿设置碰撞，不用整张贴图矩形。
func _fountain_rects() -> Array[Rect2]:
	return [Rect2(1246.0, 576.0, 108.0, 108.0)]


# ---------------------------------------------------------------------------
# 城门 / 城墙查询接口（供未来攻城系统）
# ---------------------------------------------------------------------------


func set_gate_state(state: CastleGate.State) -> void:
	if _gate == null:
		return
	_gate.set_state(state)
	queue_redraw()


func take_gate_damage(amount: int) -> bool:
	if _gate == null:
		return false
	var destroyed: bool = _gate.take_damage(amount)
	queue_redraw()
	return destroyed


# ---------------------------------------------------------------------------
# 查询/测试接口
# ---------------------------------------------------------------------------


func get_merchant_position() -> Vector2:
	return MERCHANT_POSITION


func get_slave_trader_position() -> Vector2:
	return SLAVE_TRADER_POSITION


func get_citizen_visuals() -> Array[UnitVisual]:
	return _citizen_visuals.duplicate()


func get_citizen_count() -> int:
	return _citizen_visuals.size()


func get_market_panel() -> MarketPanel:
	return _market_panel


func get_tavern_panel() -> TavernPanel:
	return _tavern_panel


func is_market_open() -> bool:
	return _market_panel != null and _market_panel.visible


func is_slave_trade_open() -> bool:
	return _tavern_panel != null and _tavern_panel.visible


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------


func _draw_environment() -> void:
	# 城外草地与攻城部署空地（与城内铺装明显区分）。
	draw_rect(Rect2(Vector2.ZERO, world_size), Color("#4f6b3d"), true)
	draw_rect(Rect2(0.0, 0.0, world_size.x, 260.0), Color("#5b7a48"), true)
	draw_rect(
		Rect2(TOWN_WALL_RECT.position.x, TOWN_WALL_RECT.end.y,
			TOWN_WALL_RECT.size.x, world_size.y - TOWN_WALL_RECT.end.y),
		Color("#55663f"),
		true
	)
	# 城门外道路延伸至返回大地图的出口区域。
	draw_rect(
		Rect2(1180.0, TOWN_WALL_RECT.end.y, 240.0,
			world_size.y - TOWN_WALL_RECT.end.y),
		Color("#8a7550"),
		true
	)

	# 城内地面。
	var thickness := WALL_THICKNESS
	draw_rect(
		Rect2(
			TOWN_WALL_RECT.position.x + thickness,
			TOWN_WALL_RECT.position.y + thickness,
			TOWN_WALL_RECT.size.x - thickness * 2.0,
			TOWN_WALL_RECT.size.y - thickness * 2.0
		),
		Color("#5f6f4a"),
		true
	)

	# 主街与横向街道。
	var road := Color("#8a7550")
	draw_rect(Rect2(1180.0, 540.0, 240.0, 704.0), road, true)
	draw_rect(Rect2(620.0, 770.0, 1360.0, 160.0), road, true)
	draw_line(Vector2(1300.0, 540.0), Vector2(1300.0, 1244.0), Color(0, 0, 0, 0.12), 3.0)

	# 市场广场、奴隶区与北侧市民广场铺石。
	draw_rect(Rect2(1420.0, 730.0, 420.0, 330.0), Color("#8d8778"), true)
	draw_rect(Rect2(700.0, 730.0, 380.0, 330.0), Color("#7e786b"), true)
	draw_rect(Rect2(1040.0, 530.0, 520.0, 210.0), Color("#8d8778"), true)

	_draw_fountain()
	for spec: Dictionary in _building_specs():
		var building_rect: Rect2 = spec["rect"]
		var wall_color: Color = spec["wall"]
		var roof_color: Color = spec["roof"]
		_draw_building(building_rect, wall_color, roof_color)
	for stall: Rect2 in _stall_rects():
		_draw_stall(stall)
	for part: Rect2 in _slave_pen_rects():
		_draw_slave_pen(part)
	for wall: CastleWall in _walls:
		_draw_wall(wall.rect)
	for tower: CastleTower in _towers:
		_draw_tower(tower.rect)
	_draw_gate()
	_draw_stairs()
	_draw_trees()

	# 出口提示。
	draw_rect(exit_zone, Color(1.0, 1.0, 1.0, 0.08), true)
	draw_rect(exit_zone, Color(1.0, 1.0, 1.0, 0.18), false, 2.0)


func _draw_building(rect: Rect2, wall: Color, roof: Color) -> void:
	draw_rect(rect, wall, true)
	draw_rect(rect, Color(0.0, 0.0, 0.0, 0.2), false, 2.0)
	# 双坡屋顶
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(rect.position.x - 18.0, rect.position.y),
			Vector2(rect.get_center().x, rect.position.y - 64.0),
			Vector2(rect.end.x + 18.0, rect.position.y),
		]),
		roof
	)
	# 门与窗
	draw_rect(
		Rect2(rect.get_center().x - 22.0, rect.end.y - 52.0, 44.0, 52.0),
		Color("#463322"), true
	)
	var window_y: float = rect.position.y + 48.0
	draw_rect(Rect2(rect.position.x + 34.0, window_y, 34.0, 26.0), Color("#3f4850"), true)
	draw_rect(Rect2(rect.end.x - 68.0, window_y, 34.0, 26.0), Color("#3f4850"), true)


func _draw_stall(rect: Rect2) -> void:
	draw_rect(Rect2(rect.position.x, rect.end.y - 26.0, rect.size.x, 26.0),
		Color("#7a5a38"), true)
	draw_rect(Rect2(rect.position.x - 4.0, rect.position.y, rect.size.x + 8.0, 18.0),
		Color("#a8453b"), true)
	draw_line(Vector2(rect.position.x, rect.end.y), Vector2(rect.position.x, rect.position.y),
		Color("#5a4029"), 3.0)
	draw_line(Vector2(rect.end.x, rect.end.y), Vector2(rect.end.x, rect.position.y),
		Color("#5a4029"), 3.0)


func _draw_slave_pen(rect: Rect2) -> void:
	draw_rect(rect, Color("#6e5a43"), true)
	draw_rect(rect, Color("#33271c"), false, 3.0)
	var x: float = rect.position.x + 12.0
	while x < rect.end.x:
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y),
			Color("#3a2b20"), 3.0)
		x += 16.0


func _draw_fountain() -> void:
	var center := Vector2(1300.0, 630.0)
	draw_circle(center, 54.0, Color("#8d8778"))
	draw_circle(center, 42.0, Color("#4f78a0"))
	draw_circle(center, 12.0, Color("#9aa7b0"))
	draw_circle(center, 24.0, Color(1.0, 1.0, 1.0, 0.12))


func _draw_trees() -> void:
	for position: Vector2 in [
		Vector2(620.0, 1180.0), Vector2(1980.0, 1180.0),
		Vector2(560.0, 520.0), Vector2(2040.0, 520.0),
	]:
		draw_rect(
			Rect2(position.x - 8.0, position.y - 56.0, 16.0, 60.0),
			Color("#5a4029"), true
		)
		draw_circle(position + Vector2(0.0, -78.0), 40.0, Color("#3f6a34"))
		draw_circle(position + Vector2(-16.0, -62.0), 26.0, Color("#4b7a3d"))
