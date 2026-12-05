class_name SettlementSceneBase
extends Node2D
## 城堡/城镇小场景共享基类。
##
## 只负责：读取 WorldContext 的权威数据、玩家表现与移动、镜头、通用 UI、
## 场景出口和简单的选项对话。具体地形、NPC 与交互由子类实现。
##
## 不创建第二套玩家角色/部队数据；不修改 UnitData、装备或存档；
## 场景节点只做表现，世界在 small_scene 暂停原因下保持暂停。

signal exit_requested

const UnitVisualScript = preload("res://Scripts/Systems/Combat/unit_visual.gd")
const CharacterDepthSortScript = preload(
	"res://Scripts/Systems/Combat/character_depth_sort.gd"
)
const DialoguePanelScript = preload(
	"res://Scripts/UI/Dialogue/dialogue_panel.gd"
)
const WORLD_MAP_SCENE: String = "res://Scenes/WorldMap/world_map.tscn"
## 场景内移动表现速度倍率；不修改 UnitData.move_speed。
const MOVE_SPEED_MULTIPLIER: float = 2.0
## 所有和平小场景（村庄/城镇/城堡）统一的边缘返回等待时间。
## 村庄与基类引用同一常量，避免各场景保留不同的硬编码时间。
const PEACEFUL_EXIT_COUNTDOWN_SECONDS: float = 3.0
## 站在出口区域并连续停留该秒数后返回大地图；四个场景边缘共用同一定时逻辑。
const EXIT_COUNTDOWN_SECONDS: float = PEACEFUL_EXIT_COUNTDOWN_SECONDS
## 长按 TAB 返回大地图的触发时长（秒），与横板村庄既有设计一致。
const TAB_EXIT_HOLD_SECONDS: float = 1.0
## 距场景边缘多近即视为出口区域。
const EXIT_EDGE_DISTANCE: float = 40.0
const PLAYER_COLLISION_RADIUS: float = 14.0
## 城镇要人（商人/铁匠/奴隶贩子）对话左侧人物贴图统一上移像素数。
## 只移动画框内角色，画框尺寸、对话框布局与其他场景对话保持不变。
const NOTABLE_PORTRAIT_OFFSET_Y: float = -100.0
## 城墙顶部可行走区域的向内收缩量，避免角色悬空。
const WALL_TOP_INSET: float = 10.0
const WALL_LEVEL_GROUND: int = 0
const WALL_LEVEL_TOP: int = 1

## 子类在 _configure_scene() 中设置。
var world_size: Vector2 = Vector2(1920.0, 1080.0)
var player_start_position: Vector2 = Vector2(960.0, 900.0)
var expected_settlement_type: SettlementData.SettlementType = \
	SettlementData.SettlementType.VILLAGE
## 进入该矩形并停留后返回大地图；空矩形表示不使用出口区域。
var exit_zone: Rect2 = Rect2()
var exit_zone_label: String = "地点"

var _context: WorldContext = null
var _settlement: SettlementData = null
var _player_unit: UnitData = null
var _player_visual: UnitVisual = null
var _player_position: Vector2 = Vector2.ZERO
var _moving: bool = false
var _facing: float = 1.0
var _returning: bool = false
var _exit_timer: float = 0.0
var _auto_return_enabled: bool = true

var _camera: Camera2D = null
var _camera_rig: SceneCameraRig = null

var _ui_root: Control = null
var _title_label: Label = null
var _hint_label: Label = null
var _status_label: Label = null
var _exit_panel: PanelContainer = null
var _exit_label: Label = null
## 长按 TAB 返回大地图：不要求站在场景边缘，松开立即取消。
var _tab_hold_time: float = 0.0
var _test_tab_hold: bool = false
var _tab_panel: PanelContainer = null
var _tab_progress: ProgressBar = null
var _tab_label: Label = null
var _world_log_panel: WorldLogPanel = null

var _dialogue_panel: PanelContainer = null
## 当前对话的可选项；选项动作仍是原有业务 Callable，不在公共面板里执行。
var _active_dialogue_options: Array = []
var _dialogue_open: bool = false
var _dialogue_pause_active: bool = false

var _test_input: Vector2 = Vector2.ZERO
var _has_test_input: bool = false

## 城堡/城镇共用的围墙结构。子类在 _build_structure() 中填充；
## 基类据此生成移动阻挡、城墙顶部通行区域与绘制。
var _walls: Array[CastleWall] = []
var _towers: Array[CastleTower] = []
var _gate: CastleGate = null
var _stairs: Array[CastleStair] = []
var _wall_level: int = WALL_LEVEL_GROUND

## 角色整体排序：独立影子层 + 每个角色一个影子锚点。
## 非影子部件全部留在 UnitVisual 子树内，随角色根节点整体排序。
var _shadow_layer: Node2D = null
var _shadow_anchors: Dictionary = {}

var _garrison_all_units: Array[UnitData] = []
var _garrison_guard_visuals: Array[UnitVisual] = []
var _garrison_patrol_visuals: Array[UnitVisual] = []
var _garrison_idle_visuals: Array[UnitVisual] = []
var _garrison_patrol_data: Dictionary = {}
var _garrison_time: float = 0.0
var _garrison_summary_text: String = ""


func _ready() -> void:
	_configure_scene()
	_base_ready()


func _exit_tree() -> void:
	if _dialogue_pause_active:
		TimeManager.pop_pause(GameManager.PAUSE_REASON_WORLD_DIALOGUE)
		_dialogue_pause_active = false
	_release_extra_pauses()
	TimeManager.pop_pause(GameManager.PAUSE_REASON_SMALL_SCENE)


# ---------------------------------------------------------------------------
# 子类钩子
# ---------------------------------------------------------------------------


## 设置场景尺寸、出生点、地点类型、出口区域；可创建静态地形数据。
func _configure_scene() -> void:
	pass


## 构建场景专属表现（NPC、守军、可交互物件）。
func _build_scene_content() -> void:
	pass


## 子类返回 true 时，展示的驻军按地点当前所有者家族显示罩袍（仅表现层）。
## 目前只有城堡启用；城镇/村庄等场景保持原有外观。
func _should_apply_owner_family_tabard() -> bool:
	return false


## 构建场景专属 UI 覆盖层（如市场、俘虏交易）。
func _after_scene_ui_built() -> void:
	pass


## 每物理帧更新场景专属表现；不修改权威数据。
func _tick_scene_content(_delta: float) -> void:
	pass


## 绘制场景地形/建筑；由基类 _draw() 调用。
func _draw_environment() -> void:
	pass


## 玩家移动：有楼梯时使用连续的“地面—楼梯—城墙顶部”通道，
## 否则只按场景边界钳制。移动速度与基础倍率不因上下城改变。
func _move_player(input: Vector2, speed: float, delta: float) -> void:
	if _stairs.is_empty():
		_player_position += input * speed * delta
		_clamp_player_to_world()
		return
	var displacement := input * speed * delta
	# 进入楼梯墙体前先确认当前层级，离开楼梯落地后立即恢复地面层级。
	# 层级切换不修改坐标，玩家始终沿同一条连续通道移动。
	_refresh_wall_level()
	if _wall_level == WALL_LEVEL_TOP:
		_move_on_wall(displacement)
	else:
		_move_on_ground(displacement)
	_refresh_wall_level()


## 子类除围墙/塔楼/城门外额外需要阻挡的地面矩形（建筑、摊位、主楼等）。
func _extra_ground_solid_rects() -> Array[Rect2]:
	return []


## 返回 true 表示本次按键已被场景处理。
func _handle_interact_key() -> bool:
	return false


## 左键点击世界坐标；返回 true 表示已处理。
func _handle_click(_world_position: Vector2) -> bool:
	return false


## 交互提示文本；每帧刷新。
func _update_hint() -> void:
	if _hint_label != null:
		_hint_label.text = "WASD 移动　F 自由视角"


## 模态覆盖层（市场/俘虏交易）打开时禁止移动与场景点击。
func _is_modal_overlay_open() -> bool:
	return false


## 场景出口之外的额外暂停原因释放（如市场面板的 UI 暂停）。
func _release_extra_pauses() -> void:
	pass


func _scene_title() -> String:
	return "地点：%s" % get_settlement_name()


func _scene_hint_default() -> String:
	return "WASD 移动　F 自由视角"


# ---------------------------------------------------------------------------
# 基础搭建
# ---------------------------------------------------------------------------


func _base_ready() -> void:
	_context = GameManager.world_context
	if _context == null:
		push_error("小场景缺少 WorldContext")
		call_deferred("_abort_to_world_map")
		return

	_settlement = _resolve_settlement()
	_player_unit = _resolve_player_unit()
	if _player_unit == null:
		push_error("小场景找不到玩家角色")
		call_deferred("_abort_to_world_map")
		return

	_player_position = player_start_position
	_build_character_shadow_layer()
	_build_camera()
	_build_player_visual()
	_build_scene_content()
	_build_ui()
	_after_scene_ui_built()
	if _status_label != null and not _garrison_summary_text.is_empty():
		_status_label.text = _garrison_summary_text
	_update_header()
	queue_redraw()


func _resolve_settlement() -> SettlementData:
	var settlement_id: String = GameManager.current_settlement_id
	if not settlement_id.is_empty():
		var settlement := _context.settlement_manager.get_settlement(settlement_id)
		if settlement != null and settlement.settlement_type == expected_settlement_type:
			return settlement
	# 直接启动场景时退化到同类型的第一处地点，便于调试与测试。
	for candidate: SettlementData in _context.settlement_manager.get_all_settlements():
		if candidate.settlement_type == expected_settlement_type:
			return candidate
	return null


func _resolve_player_unit() -> UnitData:
	var party := _context.get_player_party()
	if party == null:
		return null
	for unit_id: String in party.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit != null and unit.is_player_character:
			return unit
	for unit_id: String in party.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit != null:
			return unit
	return null


func _build_camera() -> void:
	_camera = Camera2D.new()
	_camera.name = "Camera2D"
	_camera.enabled = true
	add_child(_camera)
	_camera.make_current()

	_camera_rig = SceneCameraRig.new()
	_camera_rig.setup(_camera, Rect2(Vector2.ZERO, world_size))
	_camera_rig.snap_to(_player_position)


func _build_player_visual() -> void:
	_player_visual = UnitVisualScript.new()
	_player_visual.name = "PlayerVisual"
	_player_visual.position = _player_position
	add_child(_player_visual)
	_player_visual.setup(_player_unit, _visual_equipment_configs(_player_unit))
	# 只隐藏本次场景的武器表现；UnitData.equipment 不修改。
	_player_visual.set_weapon_visible(false)
	_player_visual.set_facing(_facing)
	_player_visual.reset_locomotion()


## 小场景的独立影子层：所有角色影子集中到地形之上、角色波段之下。
## 影子不参与角色整体排序，因此任一角色的影子都不会覆盖其他角色的身体。
func _build_character_shadow_layer() -> void:
	_shadow_layer = Node2D.new()
	_shadow_layer.name = "CharacterShadows"
	_shadow_layer.z_index = CharacterDepthSortScript.SHADOW_LAYER_Z
	add_child(_shadow_layer)


func _visual_equipment_configs(unit: UnitData) -> Dictionary:
	var configs: Dictionary = {}
	if unit == null or _context == null:
		return configs
	for slot_key_value: Variant in unit.equipment.keys():
		var slot_key: String = str(slot_key_value)
		var equipment_id: String = str(unit.equipment.get(slot_key_value, ""))
		var equipment := _context.unit_manager.get_equipment_config(equipment_id)
		if equipment != null:
			configs[slot_key] = equipment
	return configs


# ---------------------------------------------------------------------------
# 真实驻军守军表现（城堡/城镇共用）
# ---------------------------------------------------------------------------


## 从 GarrisonManager 读取当前地点的真实驻军单位，按槽位创建表现节点。
## 场景不会创建额外士兵；骑兵只在本场景下马（表现层），UnitData 与马匹不变。
func _setup_garrison_guards(
	slots: Array[Dictionary], display_limit: int
) -> void:
	_garrison_guard_visuals.clear()
	_garrison_patrol_visuals.clear()
	_garrison_idle_visuals.clear()
	_garrison_patrol_data.clear()
	_garrison_all_units.clear()
	_garrison_summary_text = ""
	if _context == null or get_settlement_id().is_empty() or slots.is_empty():
		return
	_garrison_all_units = _context.garrison_manager.get_garrison_units(
		get_settlement_id()
	)
	# 城堡驻军按真实所有者家族显示罩袍；无主/家族缺失时保留单位自身外观。
	var owner_family: FamilyConfig = null
	if _should_apply_owner_family_tabard():
		owner_family = _get_owner_family_config()
	var selected := _select_display_guards(_garrison_all_units, display_limit)
	for index: int in range(selected.size()):
		var unit: UnitData = selected[index]
		if unit == null:
			continue
		var slot: Dictionary = slots[index % slots.size()]
		var slot_position: Vector2 = slot["position"]
		var visual := UnitVisualScript.new()
		visual.name = "GarrisonVisual_%s" % unit.unit_id
		visual.position = slot_position
		add_child(visual)
		if owner_family != null:
			_apply_owner_family_tabard_override(visual, unit, owner_family)
		visual.setup(unit, _visual_equipment_configs(unit))
		# 和平场景中骑兵以步行状态出现；只改本次表现，不修改装备/坐骑归属。
		if unit.is_mounted:
			visual.set_mounted(false)
		visual.set_facing(float(slot.get("facing", 1.0)))
		visual.reset_locomotion()
		_garrison_guard_visuals.append(visual)

		if bool(slot.get("patrol", false)):
			var axis: Vector2 = slot.get("axis", Vector2.RIGHT)
			_garrison_patrol_visuals.append(visual)
			_garrison_patrol_data[visual.get_instance_id()] = {
				"origin": slot_position,
				"axis": axis,
				"range": float(slot.get("range", 50.0)),
				"speed": float(slot.get("speed", 0.7)),
				"phase": float(slot.get("phase", 0.0)),
			}
		else:
			_garrison_idle_visuals.append(visual)

	_garrison_summary_text = "驻军 %d 人，场景展示 %d 人。" % [
		_garrison_all_units.size(), selected.size()
	]


## 地点真实所有者家族 → 家族外观配置。
## 权威链路：SettlementData.owner_house_id → HouseData.banner_id → FamilyRegistry。
## 不使用地点名称、坐标或 family_id 推断；无主或配置缺失时返回 null。
func _get_owner_family_config() -> FamilyConfig:
	if _context == null or _settlement == null:
		return null
	if _settlement.owner_house_id.is_empty():
		return null
	if _context.house_manager == null or _context.family_registry == null:
		return null
	var house := _context.house_manager.get_house(_settlement.owner_house_id)
	if house == null or house.banner_id.is_empty():
		return null
	return _context.family_registry.get_config(house.banner_id)


## 只替换本次场景中驻军罩袍的家族贴图与回退色；保留单位原有的主/副罩袍
## 差异，不修改 UnitData.appearance、family_id、装备、属性或驻军归属。
func _apply_owner_family_tabard_override(
	visual: UnitVisual, unit: UnitData, family: FamilyConfig
) -> void:
	if visual == null or unit == null or family == null:
		return
	var use_primary: bool = UnitAppearance.get_tabard_variant(unit) != "SECONDARY"
	visual.set_family_tabard_override(
		family.get_tabard_texture_path(use_primary),
		family.get_tabard_color(use_primary)
	)


## 优先展示骑兵（用于呈现下马状态），其余按真实驻军顺序补足。
func _select_display_guards(
	units: Array[UnitData], limit: int
) -> Array[UnitData]:
	var selected: Array[UnitData] = []
	var clamped: int = maxi(0, limit)
	for unit: UnitData in units:
		if selected.size() >= clamped:
			break
		if unit != null and unit.is_mounted and not selected.has(unit):
			selected.append(unit)
	for unit: UnitData in units:
		if selected.size() >= clamped:
			break
		if unit != null and not selected.has(unit):
			selected.append(unit)
	return selected


## 守军巡逻/待机表现；不写回 UnitData，也不影响真实驻军数量。
func _tick_garrison_guards(delta: float) -> void:
	_garrison_time += delta
	for visual: UnitVisual in _garrison_idle_visuals:
		if is_instance_valid(visual):
			visual.update_locomotion(delta, false)
	for visual: UnitVisual in _garrison_patrol_visuals:
		if not is_instance_valid(visual):
			continue
		var data: Dictionary = _garrison_patrol_data.get(
			visual.get_instance_id(), {}
		)
		if data.is_empty():
			visual.update_locomotion(delta, false)
			continue
		var origin: Vector2 = data["origin"]
		var axis: Vector2 = data["axis"]
		var range_value: float = data["range"]
		var speed: float = data["speed"]
		var phase: float = data["phase"]
		var offset: float = sin(_garrison_time * speed + phase) * range_value
		var velocity_sign: float = cos(_garrison_time * speed + phase)
		visual.position = origin + axis * offset
		if absf(axis.x) > 0.01:
			visual.set_facing(1.0 if velocity_sign * axis.x >= 0.0 else -1.0)
		visual.update_locomotion(delta, true)


# ---------------------------------------------------------------------------
# 围墙与楼梯导航（城堡/城镇共用）
# ---------------------------------------------------------------------------


## 层级只由脚下位置决定：
## - 地面进入楼梯对应的墙段矩形时，视为已经走上城墙；
## - 城墙顶部走进楼梯在地面的基座矩形时，视为已经回到地面。
## 两种情况都不修改坐标，因此没有传送或跳变。
func _refresh_wall_level() -> void:
	if _stairs.is_empty():
		return
	if _wall_level == WALL_LEVEL_TOP:
		for stair: CastleStair in _stairs:
			if stair.base_rect.has_point(_player_position):
				_wall_level = WALL_LEVEL_GROUND
				return
		return
	for stair: CastleStair in _stairs:
		if stair.top_rect.has_point(_player_position):
			_wall_level = WALL_LEVEL_TOP
			return


## 围墙、塔楼与城门构成的移动阻挡。
func _structure_solid_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for wall: CastleWall in _walls:
		if wall.blocks_movement:
			rects.append(wall.rect)
	for tower: CastleTower in _towers:
		if tower.blocks_movement:
			rects.append(tower.rect)
	if _gate != null and _gate.blocks_movement():
		rects.append(_gate.rect)
	return rects


## 地面阻挡 = 围墙结构 + 场景专属障碍 - 楼梯在墙体上的开口。
## 只挖掉楼梯实际经过的一小段墙体，其余墙段仍然阻挡，不能借楼梯穿墙。
func _ground_solid_rects() -> Array[Rect2]:
	var rects := _structure_solid_rects()
	rects.append_array(_extra_ground_solid_rects())
	return _subtract_stair_openings(rects)


func _subtract_stair_openings(rects: Array[Rect2]) -> Array[Rect2]:
	if _stairs.is_empty():
		return rects
	var result: Array[Rect2] = []
	for rect: Rect2 in rects:
		var pieces: Array[Rect2] = [rect]
		for stair: CastleStair in _stairs:
			var opening: Rect2 = stair.get_ground_opening_rect()
			var next_pieces: Array[Rect2] = []
			for piece: Rect2 in pieces:
				next_pieces.append_array(_subtract_rect(piece, opening))
			pieces = next_pieces
		result.append_array(pieces)
	return result


## 从 rect 中挖掉 cut；返回的矩形正好覆盖 rect - cut。
func _subtract_rect(rect: Rect2, cut: Rect2) -> Array[Rect2]:
	if not rect.intersects(cut):
		return [rect]
	var overlap := rect.intersection(cut)
	var pieces: Array[Rect2] = []
	if overlap.position.x > rect.position.x:
		pieces.append(Rect2(
			rect.position,
			Vector2(overlap.position.x - rect.position.x, rect.size.y)
		))
	if overlap.end.x < rect.end.x:
		pieces.append(Rect2(
			Vector2(overlap.end.x, rect.position.y),
			Vector2(rect.end.x - overlap.end.x, rect.size.y)
		))
	if overlap.position.y > rect.position.y:
		pieces.append(Rect2(
			Vector2(overlap.position.x, rect.position.y),
			Vector2(overlap.size.x, overlap.position.y - rect.position.y)
		))
	if overlap.end.y < rect.end.y:
		pieces.append(Rect2(
			Vector2(overlap.position.x, overlap.end.y),
			Vector2(overlap.size.x, rect.end.y - overlap.end.y)
		))
	return pieces


## 城墙顶部可行走矩形：四面墙、门楼顶部与塔楼。
func _wall_top_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for wall: CastleWall in _walls:
		if wall.walkable_top:
			rects.append(wall.rect)
	if _gate != null:
		# 门楼顶部始终与两侧城墙连通；城门开关只影响地面通行。
		rects.append(_gate.rect)
	for tower: CastleTower in _towers:
		if tower.walkable_top:
			rects.append(tower.rect)
	return rects


func _move_on_ground(displacement: Vector2) -> void:
	var solids := _ground_solid_rects()
	var next_position := _player_position
	var candidate := next_position + Vector2(displacement.x, 0.0)
	if not _position_blocked(candidate, solids):
		next_position = candidate
	candidate = next_position + Vector2(0.0, displacement.y)
	if not _position_blocked(candidate, solids):
		next_position = candidate
	_player_position = next_position
	_clamp_player_to_world()


## 城墙顶部移动：墙顶矩形 + 楼梯通道整体作为连续可行走区域。
## 离开墙顶时不会瞬移，而是沿楼梯走回地面基座。
func _move_on_wall(displacement: Vector2) -> void:
	var rects := _wall_top_rects()
	for stair: CastleStair in _stairs:
		rects.append(stair.get_passage_rect())
	var next_position := _player_position
	var candidate := next_position + Vector2(displacement.x, 0.0)
	if _point_on_walkable_top(candidate, rects):
		next_position = candidate
	candidate = next_position + Vector2(0.0, displacement.y)
	if _point_on_walkable_top(candidate, rects):
		next_position = candidate
	_player_position = next_position


func _point_on_walkable_top(point: Vector2, rects: Array[Rect2]) -> bool:
	for rect: Rect2 in rects:
		if rect.grow(-WALL_TOP_INSET).has_point(point):
			return true
	return false


func _position_blocked(point: Vector2, solids: Array[Rect2]) -> bool:
	for rect: Rect2 in solids:
		if _circle_hits_rect(point, PLAYER_COLLISION_RADIUS, rect):
			return true
	return false


func _clamp_player_to_world() -> void:
	_player_position.x = clampf(
		_player_position.x,
		PLAYER_COLLISION_RADIUS,
		world_size.x - PLAYER_COLLISION_RADIUS
	)
	_player_position.y = clampf(
		_player_position.y,
		PLAYER_COLLISION_RADIUS,
		world_size.y - PLAYER_COLLISION_RADIUS
	)


# ---------------------------------------------------------------------------
# 角色整体深度排序（城堡/城镇共用 CharacterDepthSort）
# ---------------------------------------------------------------------------


## 每个非影子部件都留在 UnitVisual 子树内；这里只按脚底 Y 给整个角色
## 分配波段，并把影子放到独立影子层。角色移动、转向、巡逻、待机时每帧同步。
func _update_character_sorting() -> void:
	_prune_shadow_anchors()
	var visuals: Array[UnitVisual] = []
	for child: Node in get_children():
		if child is UnitVisual:
			var visual := child as UnitVisual
			visuals.append(visual)
			_ensure_character_shadow_anchor(visual)
	CharacterDepthSortScript.apply_to_visuals(visuals)
	for visual: UnitVisual in visuals:
		_sync_character_shadow_anchor(visual)


## 每个角色一个影子锚点：UnitVisual 只把影子 Sprite 移入该锚点，
## 锚点跟随角色脚底位置与朝向，因此影子仍是同一个节点、同一套动画。
func _ensure_character_shadow_anchor(visual: UnitVisual) -> void:
	if _shadow_layer == null or visual == null:
		return
	var visual_id: int = visual.get_instance_id()
	if _shadow_anchors.has(visual_id):
		var existing := _shadow_anchors[visual_id] as Node2D
		if is_instance_valid(existing):
			return
		_shadow_anchors.erase(visual_id)
	var anchor := Node2D.new()
	anchor.name = "ShadowAnchor_%s" % visual.name
	anchor.position = visual.position
	anchor.scale.x = visual.get_facing()
	_shadow_layer.add_child(anchor)
	_shadow_anchors[visual_id] = anchor
	visual.set_shadow_layer(anchor)


func _sync_character_shadow_anchor(visual: UnitVisual) -> void:
	if visual == null:
		return
	var anchor := _shadow_anchors.get(visual.get_instance_id()) as Node2D
	if anchor == null or not is_instance_valid(anchor):
		return
	anchor.position = visual.position
	anchor.scale.x = visual.get_facing()


func _prune_shadow_anchors() -> void:
	for visual_id_value: Variant in _shadow_anchors.keys():
		var visual_id: int = int(visual_id_value)
		if is_instance_id_valid(visual_id):
			continue
		var anchor := _shadow_anchors[visual_id] as Node2D
		if anchor != null and is_instance_valid(anchor):
			anchor.queue_free()
		_shadow_anchors.erase(visual_id)


# ---------------------------------------------------------------------------
# 每帧更新
# ---------------------------------------------------------------------------


func _physics_process(delta: float) -> void:
	if _returning:
		return

	_tick_scene_content(delta)
	_tick_garrison_guards(delta)

	var camera_free: bool = _camera_rig != null and _camera_rig.is_free_mode()
	var blocked: bool = _dialogue_open or _is_modal_overlay_open()
	var input := Vector2.ZERO if camera_free else _read_input()
	_moving = input != Vector2.ZERO and not blocked and not camera_free
	if _moving:
		var speed: float = maxf(_player_unit.move_speed, 1.0) \
			* MOVE_SPEED_MULTIPLIER
		_move_player(input, speed, delta)
		if absf(input.x) > 0.01:
			_facing = 1.0 if input.x > 0.0 else -1.0
			_player_visual.set_facing(_facing)
		_player_visual.position = _player_position

	if is_instance_valid(_player_visual):
		_player_visual.update_locomotion(delta, _moving)
	if _camera_rig != null:
		_camera_rig.update(delta, _player_position, true, not blocked)

	_update_character_sorting()
	_update_exit_state(delta)
	_update_tab_exit(delta)
	_update_hint()


func _read_input() -> Vector2:
	if _has_test_input:
		return _test_input
	var direction := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A):
		direction.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		direction.x += 1.0
	if Input.is_physical_key_pressed(KEY_W):
		direction.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		direction.y += 1.0
	if direction.length_squared() > 1.0:
		direction = direction.normalized()
	return direction


func _unhandled_input(event: InputEvent) -> void:
	if _returning or _dialogue_open or _is_modal_overlay_open():
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		if key_event.keycode == KEY_F:
			toggle_camera_free_mode()
			get_viewport().set_input_as_handled()
			return
		if key_event.keycode == KEY_E:
			if _handle_interact_key():
				get_viewport().set_input_as_handled()
			return
	if not event is InputEventMouseButton:
		return
	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _handle_click(get_global_mouse_position()):
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# 出口
# ---------------------------------------------------------------------------


func _update_exit_state(delta: float) -> void:
	if _returning:
		return
	var inside: bool = _is_inside_exit_area(_player_position)
	if not inside:
		# 离开出口区域立即取消倒计时；四个边缘共用同一状态。
		if _exit_timer > 0.0:
			_exit_timer = 0.0
			if _exit_panel != null:
				_exit_panel.visible = false
		return

	_exit_timer += delta
	if _exit_panel != null:
		_exit_panel.visible = true
	if _exit_label != null:
		var remaining: float = maxf(0.0, EXIT_COUNTDOWN_SECONDS - _exit_timer)
		_exit_label.text = "离开%s：%.1f 秒" % [exit_zone_label, remaining]
	if _exit_timer >= EXIT_COUNTDOWN_SECONDS:
		_request_exit()


## 和平状态下四个场景边缘都是出口区域；城墙/城门位于场景内部，
## 与边缘带不重叠，因此不会被误判为出口。旧 exit_zone 保留为明确的
## 道路出口高亮，与边缘判定共用同一个倒计时。
func _is_inside_exit_area(point: Vector2) -> bool:
	if point.x <= EXIT_EDGE_DISTANCE \
			or point.x >= world_size.x - EXIT_EDGE_DISTANCE:
		return true
	if point.y <= EXIT_EDGE_DISTANCE \
			or point.y >= world_size.y - EXIT_EDGE_DISTANCE:
		return true
	return exit_zone.has_area() and exit_zone.has_point(point)


func is_inside_exit_area(point: Vector2) -> bool:
	return _is_inside_exit_area(point)


func _request_exit() -> void:
	if _returning:
		return
	_returning = true
	if _exit_panel != null:
		_exit_panel.visible = false
	exit_requested.emit()

	if _dialogue_open:
		_close_dialogue()
	var settlement_id: String = _settlement.settlement_id if _settlement != null else ""
	if not _auto_return_enabled:
		return
	GameManager.pending_settlement_latch_id = settlement_id
	TimeManager.set_base_world_speed(GameManager.small_scene_return_base_speed)
	TimeManager.pop_pause(GameManager.PAUSE_REASON_SMALL_SCENE)
	var error: Error = SceneManager.change_scene(WORLD_MAP_SCENE)
	if error != OK:
		push_error("无法返回大地图（错误码 %s）" % error)
		TimeManager.push_pause(GameManager.PAUSE_REASON_SMALL_SCENE)
		_returning = false
		return
	EventBus.settlement_exited.emit(settlement_id, _context.player_party_id)


func _abort_to_world_map() -> void:
	TimeManager.pop_pause(GameManager.PAUSE_REASON_SMALL_SCENE)
	SceneManager.change_scene(WORLD_MAP_SCENE)


# ---------------------------------------------------------------------------
# 通用 UI
# ---------------------------------------------------------------------------


func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "UI"
	add_child(canvas)

	_ui_root = Control.new()
	_ui_root.name = "SettlementSceneUI"
	_ui_root.theme = UiTheme.create()
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_full_rect(_ui_root)
	canvas.add_child(_ui_root)

	_build_header()
	_build_exit_countdown()
	_build_tab_exit_ui()
	_build_world_log_panel()
	_build_dialogue_panel()
	# 重要事件提示最后加入，保证城镇/城堡场景同样能显示屏幕上方 TIPS。
	ImportantEventBanner.mount(_ui_root, _context)


func _build_header() -> void:
	var panel := PanelContainer.new()
	panel.name = "SettlementHeader"
	panel.position = Vector2(18.0, 14.0)
	panel.custom_minimum_size = Vector2(620.0, 84.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(panel)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)

	_title_label = _make_label("", 20)
	_title_label.name = "SettlementTitleLabel"
	column.add_child(_title_label)

	_hint_label = _make_label(_scene_hint_default(), 14)
	_hint_label.name = "SettlementHintLabel"
	_hint_label.modulate = Color(0.92, 0.9, 0.82)
	column.add_child(_hint_label)

	_status_label = _make_label("", 13)
	_status_label.name = "SettlementStatusLabel"
	_status_label.modulate = Color(1.0, 0.86, 0.55)
	column.add_child(_status_label)


func _build_exit_countdown() -> void:
	_exit_panel = PanelContainer.new()
	_exit_panel.name = "SettlementExitPanel"
	_exit_panel.visible = false
	_exit_panel.anchor_left = 0.5
	_exit_panel.anchor_right = 0.5
	_exit_panel.anchor_top = 1.0
	_exit_panel.anchor_bottom = 1.0
	_exit_panel.offset_left = -240.0
	_exit_panel.offset_right = 240.0
	_exit_panel.offset_top = -360.0
	_exit_panel.offset_bottom = -300.0
	_exit_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_exit_panel)

	_exit_label = _make_label("", 20)
	_exit_label.name = "SettlementExitLabel"
	_exit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_exit_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_exit_label.modulate = Color(1.0, 0.72, 0.6)
	_exit_panel.add_child(_exit_label)


## 长按 TAB 的进度提示；与边缘倒计时是两条独立返回路径。
func _build_tab_exit_ui() -> void:
	_tab_panel = PanelContainer.new()
	_tab_panel.name = "SettlementTabExitPanel"
	_tab_panel.visible = false
	_tab_panel.anchor_left = 0.5
	_tab_panel.anchor_right = 0.5
	_tab_panel.anchor_top = 1.0
	_tab_panel.anchor_bottom = 1.0
	_tab_panel.offset_left = -220.0
	_tab_panel.offset_right = 220.0
	_tab_panel.offset_top = -250.0
	_tab_panel.offset_bottom = -196.0
	_tab_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_tab_panel)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_tab_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)

	_tab_label = _make_label("按住 TAB 返回大地图", 14)
	_tab_label.name = "SettlementTabExitLabel"
	_tab_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_tab_label)

	_tab_progress = ProgressBar.new()
	_tab_progress.name = "SettlementTabExitProgress"
	_tab_progress.show_percentage = false
	_tab_progress.custom_minimum_size = Vector2(0.0, 12.0)
	_tab_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_tab_progress)


## 按当前场景类型返回提示中的地点名称；不改变数据与返回流程。
func _tab_exit_hint_text() -> String:
	return "按住 TAB 返回大地图"


## 长按 TAB 返回：持续满触发时长后复用 _request_exit()；松开立即取消。
func _update_tab_exit(delta: float) -> void:
	if _tab_panel == null or _returning:
		return
	var blocked: bool = _dialogue_open or _is_modal_overlay_open()
	var holding: bool = not blocked and (
		_test_tab_hold or Input.is_physical_key_pressed(KEY_TAB)
	)
	if not holding:
		_tab_hold_time = 0.0
		_tab_panel.visible = false
		return

	_tab_hold_time = minf(
		TAB_EXIT_HOLD_SECONDS, _tab_hold_time + maxf(0.0, delta)
	)
	_tab_panel.visible = true
	if _tab_progress != null:
		_tab_progress.value = (
			_tab_hold_time / TAB_EXIT_HOLD_SECONDS * 100.0
		)
	if _tab_label != null:
		_tab_label.text = "%s：%.1f / %.1f 秒" % [
			_tab_exit_hint_text(),
			_tab_hold_time,
			TAB_EXIT_HOLD_SECONDS,
		]
	if _tab_hold_time >= TAB_EXIT_HOLD_SECONDS:
		_tab_hold_time = 0.0
		_tab_panel.visible = false
		_request_exit()


func _build_world_log_panel() -> void:
	_world_log_panel = WorldLogPanel.new()
	_ui_root.add_child(_world_log_panel)
	# 与大地图共用同一位置、尺寸、折叠规则和数据源；小场景只禁用鼠标交互。
	_world_log_panel.setup(_context.world_log_manager)
	_world_log_panel.set_collapsible(true)
	_world_log_panel.set_interaction_enabled(false)


func _build_dialogue_panel() -> void:
	_dialogue_panel = DialoguePanelScript.new()
	_dialogue_panel.name = "SettlementDialoguePanel"
	# 与大地图遭遇/村庄头人对话共用同一套布局、头像与按钮分组。
	_dialogue_panel.setup(_context.unit_manager, {
		"panel_width": 1240.0,
		"panel_height": 276.0,
		"bottom_margin": 24.0,
		"portrait_name": "SettlementDialoguePortrait",
		"portrait_size": Vector2(180.0, 220.0),
		"half_body": true,
		"hide_weapon": true,
		"hide_mount": true,
		"name_prefix": "Settlement",
		"choice_name_prefix": "SettlementDialogueChoice",
		"text_min_height": 40.0,
	})
	_dialogue_panel.choice_selected.connect(_on_dialogue_choice_id)
	_ui_root.add_child(_dialogue_panel)


## 显示一组选项对话；每个选项为 { "text": String, "action": Callable }。
## identity_text / portrait_unit 为可选的身份行与左侧人物贴图；
## 不传时保持原有纯文本行为，不影响既有调用方。
func show_dialogue(
	speaker: String,
	text: String,
	options: Array,
	identity_text: String = "",
	portrait_unit: UnitData = null,
	speaker_person_id: String = ""
) -> bool:
	if _dialogue_open or _dialogue_panel == null:
		return false
	_dialogue_open = true
	_active_dialogue_options = options.duplicate()
	var state_choices: Array = []
	for index: int in range(options.size()):
		var option: Variant = options[index]
		if not option is Dictionary:
			continue
		state_choices.append({
			"id": str(index),
			"text": str((option as Dictionary).get("text", "确定")),
		})
	_dialogue_panel.apply_state({
		"speaker_name": speaker,
		"identity_text": identity_text,
		"meta_lines": [],
		"text": text,
		"status": "",
		"choices": state_choices,
		"continue_hint": "",
		"portrait_unit": portrait_unit,
		"portrait_offset_y": NOTABLE_PORTRAIT_OFFSET_Y,
	})
	if not _dialogue_pause_active:
		TimeManager.push_pause(GameManager.PAUSE_REASON_WORLD_DIALOGUE)
		_dialogue_pause_active = true
	# 对话面板已成功显示后才解锁人物；距离不足/面板占用等提前返回不会触发。
	if _context != null and _context.character_discovery_manager != null:
		_context.character_discovery_manager.discover_character(speaker_person_id)
	return true


func _on_dialogue_choice_id(choice_id: String) -> void:
	var index: int = int(choice_id)
	if index < 0 or index >= _active_dialogue_options.size():
		_close_dialogue()
		return
	var option: Variant = _active_dialogue_options[index]
	var action: Callable = Callable()
	if option is Dictionary:
		action = (option as Dictionary).get("action", Callable())
	_on_dialogue_action(action)


func _on_dialogue_action(action: Callable) -> void:
	_close_dialogue()
	if action.is_valid():
		action.call()


func _close_dialogue() -> void:
	if not _dialogue_open:
		return
	_dialogue_open = false
	if _dialogue_panel != null:
		_dialogue_panel.visible = false
	if _dialogue_pause_active:
		TimeManager.pop_pause(GameManager.PAUSE_REASON_WORLD_DIALOGUE)
		_dialogue_pause_active = false


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------


func _draw() -> void:
	_draw_environment()
	_draw_exit_edges()


## 四个边缘出口的淡色提示；不代表城墙或城门。
func _draw_exit_edges() -> void:
	if world_size.x <= EXIT_EDGE_DISTANCE * 2.0 \
			or world_size.y <= EXIT_EDGE_DISTANCE * 2.0:
		return
	var fill := Color(1.0, 1.0, 1.0, 0.05)
	var edge := Color(1.0, 1.0, 1.0, 0.14)
	var bands: Array[Rect2] = [
		Rect2(0.0, 0.0, world_size.x, EXIT_EDGE_DISTANCE),
		Rect2(0.0, world_size.y - EXIT_EDGE_DISTANCE,
			world_size.x, EXIT_EDGE_DISTANCE),
		Rect2(0.0, 0.0, EXIT_EDGE_DISTANCE, world_size.y),
		Rect2(world_size.x - EXIT_EDGE_DISTANCE, 0.0,
			EXIT_EDGE_DISTANCE, world_size.y),
	]
	for band: Rect2 in bands:
		draw_rect(band, fill, true)
		draw_rect(band, edge, false, 2.0)


## 围墙绘制（城堡/城镇共用）；子类只需在 _draw_environment 中调用。
func _draw_wall(rect: Rect2) -> void:
	draw_rect(rect, Color("#7b7568"), true)
	draw_rect(rect, Color("#3c3a34"), false, 2.0)
	var line_color := Color(0.0, 0.0, 0.0, 0.18)
	var x: float = rect.position.x + 20.0
	while x < rect.end.x:
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), line_color, 1.0)
		x += 34.0
	var y: float = rect.position.y + 16.0
	while y < rect.end.y:
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), line_color, 1.0)
		y += 18.0
	_draw_crenellations(rect)


func _draw_crenellations(rect: Rect2) -> void:
	var block := 16.0
	var gap := 16.0
	var x: float = rect.position.x
	while x < rect.end.x:
		draw_rect(Rect2(x, rect.position.y - 8.0, block, 10.0), Color("#686357"), true)
		x += block + gap


func _draw_tower(rect: Rect2) -> void:
	draw_rect(rect, Color("#6d675b"), true)
	draw_rect(rect, Color("#33312c"), false, 3.0)
	draw_rect(rect.grow(-14.0), Color("#817a6b"), true)
	var block := 18.0
	var x: float = rect.position.x
	while x < rect.end.x - 4.0:
		draw_rect(Rect2(x, rect.position.y - 10.0, block, 12.0), Color("#5a554b"), true)
		x += block + 10.0


func _draw_gate() -> void:
	if _gate == null:
		return
	var rect := _gate.rect
	draw_rect(rect, Color("#4a3b2b"), true)
	match _gate.state:
		CastleGate.State.OPEN:
			draw_rect(
				Rect2(rect.position.x - 24.0, rect.position.y + 4.0, 24.0, rect.size.y - 8.0),
				Color("#6b4a2c"), true
			)
			draw_rect(
				Rect2(rect.end.x, rect.position.y + 4.0, 24.0, rect.size.y - 8.0),
				Color("#6b4a2c"), true
			)
			draw_line(
				Vector2(rect.position.x, rect.position.y + 3.0),
				Vector2(rect.end.x, rect.position.y + 3.0),
				Color("#3c2c1e"), 3.0
			)
		CastleGate.State.CLOSED:
			draw_rect(rect, Color("#6b4a2c"), true)
			draw_rect(rect, Color("#2f2116"), false, 3.0)
			var x: float = rect.position.x + 18.0
			while x < rect.end.x:
				draw_line(
					Vector2(x, rect.position.y),
					Vector2(x, rect.end.y),
					Color(0.0, 0.0, 0.0, 0.28),
					2.0
				)
				x += 22.0
			_draw_gate_durability(rect)
		CastleGate.State.DESTROYED:
			draw_rect(rect, Color("#3f342a"), true)
			for index: int in range(6):
				var px: float = rect.position.x + 14.0 + float(index) * 26.0
				draw_rect(
					Rect2(px, rect.position.y + 10.0 + float(index % 3) * 8.0,
						18.0, 6.0),
					Color("#6b4a2c"), true
				)


func _draw_gate_durability(rect: Rect2) -> void:
	var ratio: float = float(_gate.durability) / float(maxi(1, _gate.max_durability))
	var bar := Rect2(rect.position.x + 12.0, rect.end.y + 6.0, rect.size.x - 24.0, 5.0)
	draw_rect(bar, Color(0.0, 0.0, 0.0, 0.35), true)
	draw_rect(
		Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)),
		Color("#c46b3a"), true
	)


## 楼梯绘制：地面台阶、穿过墙体的通道与顶部落点。
func _draw_stairs() -> void:
	for stair: CastleStair in _stairs:
		var base := stair.base_rect
		draw_rect(base, Color("#8d8778"), true)
		var steps: int = 6
		for index: int in range(steps):
			var inset: float = float(index) * 5.0
			draw_rect(
				Rect2(
					base.position.x + inset,
					base.end.y - float(index + 1) * (base.size.y / float(steps)),
					base.size.x - inset * 2.0,
					base.size.y / float(steps) - 2.0
				),
				Color("#a29b8a"),
				true
			)
		draw_rect(base, Color(0.0, 0.0, 0.0, 0.3), false, 2.0)
		draw_rect(stair.get_passage_rect(), Color(1.0, 1.0, 1.0, 0.06), true)
		draw_rect(stair.top_rect, Color(1.0, 1.0, 1.0, 0.12), true)
		draw_rect(stair.top_rect, Color(1.0, 1.0, 1.0, 0.22), false, 2.0)


# ---------------------------------------------------------------------------
# 公共查询/测试接口
# ---------------------------------------------------------------------------


func get_player_position() -> Vector2:
	return _player_position


func set_player_position(value: Vector2) -> void:
	_player_position = value
	if is_instance_valid(_player_visual):
		_player_visual.position = value


func get_player_visual() -> UnitVisual:
	return _player_visual


func get_gate() -> CastleGate:
	return _gate


func get_walls() -> Array[CastleWall]:
	return _walls.duplicate()


func get_towers() -> Array[CastleTower]:
	return _towers.duplicate()


func get_stairs() -> Array[CastleStair]:
	return _stairs.duplicate()


func get_wall_level() -> int:
	return _wall_level


func is_position_on_wall_top(point: Vector2) -> bool:
	return _point_on_walkable_top(point, _wall_top_rects())


## 场景展示的真实驻军总数（不受显示上限影响）。
func get_real_garrison_count() -> int:
	return _garrison_all_units.size()


func get_displayed_guard_count() -> int:
	return _garrison_guard_visuals.size()


func get_guard_visuals() -> Array[UnitVisual]:
	return _garrison_guard_visuals.duplicate()


func get_guard_summary_text() -> String:
	return _garrison_summary_text


func get_camera_rig() -> SceneCameraRig:
	return _camera_rig


func get_settlement_name() -> String:
	return _settlement.display_name if _settlement != null else "地点"


func get_settlement_id() -> String:
	return _settlement.settlement_id if _settlement != null else ""


## 玩家家族是否就是当前地点的所有者家族。
## 只比较家族所有权，不使用王国、战争、友好度或个人关系。
func player_owns_settlement() -> bool:
	if _context == null or _settlement == null:
		return false
	var player_house_id: String = _context.player_house_id.strip_edges()
	return not player_house_id.is_empty() \
		and player_house_id == _settlement.owner_house_id


func is_dialogue_open() -> bool:
	return _dialogue_open


func is_returning_to_world() -> bool:
	return _returning


func get_exit_countdown() -> float:
	return _exit_timer


func set_auto_return_enabled(enabled: bool) -> void:
	_auto_return_enabled = enabled


func advance_exit_countdown(delta: float) -> void:
	_update_exit_state(delta)


## 测试接口：模拟按住/松开 TAB 并推进长按计时。
func set_test_tab_hold(active: bool) -> void:
	_test_tab_hold = active


func get_tab_hold_progress() -> float:
	return _tab_hold_time / TAB_EXIT_HOLD_SECONDS


func advance_tab_exit(delta: float) -> void:
	_update_tab_exit(delta)


func set_test_input(direction: Vector2, active: bool = true) -> void:
	_test_input = direction.limit_length(1.0)
	_has_test_input = active


func toggle_camera_free_mode() -> bool:
	if _camera_rig == null:
		return false
	var active: bool = _camera_rig.toggle_free_mode()
	_moving = false
	if is_instance_valid(_player_visual):
		_player_visual.update_locomotion(0.0, false)
	return active


func set_camera_free_mode(active: bool) -> void:
	if _camera_rig != null:
		_camera_rig.set_free_mode(active)


func is_camera_free_mode() -> bool:
	return _camera_rig != null and _camera_rig.is_free_mode()


func get_camera_position() -> Vector2:
	return _camera_rig.get_camera_position() if _camera_rig != null else Vector2.ZERO


func set_test_free_camera_input(direction: Vector2, active: bool = true) -> void:
	if _camera_rig != null:
		_camera_rig.set_test_free_input(direction, active)


func get_dialogue_panel() -> PanelContainer:
	return _dialogue_panel


func get_world_log_panel() -> WorldLogPanel:
	return _world_log_panel


func get_status_text() -> String:
	return _status_label.text if _status_label != null else ""


func set_status_text(text: String) -> void:
	if _status_label != null:
		_status_label.text = text


# ---------------------------------------------------------------------------
# 工具
# ---------------------------------------------------------------------------


func _update_header() -> void:
	if _title_label != null:
		_title_label.text = _scene_title()


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(font_size))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_button(text: String, node_name: String = "") -> Button:
	var button := Button.new()
	button.text = text
	if not node_name.is_empty():
		button.name = node_name
	button.focus_mode = Control.FOCUS_NONE
	return button


func _set_full_rect(control: Control) -> void:
	control.anchor_left = 0.0
	control.anchor_top = 0.0
	control.anchor_right = 1.0
	control.anchor_bottom = 1.0
	control.offset_left = 0.0
	control.offset_top = 0.0
	control.offset_right = 0.0
	control.offset_bottom = 0.0


## 角色圆形与矩形是否相交；供子类做地形碰撞。
func _circle_hits_rect(center: Vector2, radius: float, rect: Rect2) -> bool:
	var closest := Vector2(
		clampf(center.x, rect.position.x, rect.end.x),
		clampf(center.y, rect.position.y, rect.end.y)
	)
	return center.distance_squared_to(closest) < radius * radius
