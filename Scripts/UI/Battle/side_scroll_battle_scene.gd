class_name SideScrollBattleScene
extends BattleScene
## 横板卷轴战斗场景。
##
## 复用 BattleScene 的 BattleSession 读取、单位生成、战斗驱动与结算流程，
## 只替换战场尺寸、初始横向部署、战前镜头和战前编队/布阵。
##
## 阶段范围：
## - 横向加宽战场，友方在左、敌方在右；
## - 战前 8 个编队槽位、按兵种自动创建最小编队、真实成员转移与人数重分配；
## - 数字键 1–8 / 点击编队 UI 选择编队，点击战场部署；
## - AI 部队按兵种自动编队并部署；
## - 正式战斗开始时锁定编队与部署位置，继续使用原有战斗数值与结算。
##
## 不复制 UnitData，不修改装备/经验/生命值，不改变伤害与战后结算规则。

const SIDE_SCROLL_BATTLEFIELD_SIZE := Vector2(3600.0, 1080.0)
## 士兵脚底所在的横向地面高度；纵向仍保留一小段纵深用于站位与遮挡排序。
const GROUND_Y: float = 840.0
## 双方初始部署区距离战场边缘的水平距离。
const DEPLOY_MARGIN_X: float = 300.0
## 同一横排内的纵深间距；每排最多容纳的单位数。
const LATERAL_SPACING: float = 34.0
const UNITS_PER_RANK: int = 6
## 后排（更靠近己方边缘）与前排之间的水平间距。
const RANK_SPACING: float = 30.0
const PREBATTLE_HINT: String = (
	"战前：WASD 移动镜头　滚轮缩放　1–8 选择编队　点击左侧部署　点击“开始战斗”"
)

## 编队槽位与部署参数。
const SLOT_COUNT: int = 8
const FORMATION_MIN_SPACING: float = 170.0
const DEPLOY_BOUNDS_MARGIN: float = 70.0
const PLAYER_HALF_GAP: float = 120.0
const FORMATION_UNITS_PER_ROW: int = 6
const FORMATION_LATERAL_SPACING: float = 32.0
const FORMATION_RANK_SPACING: float = 26.0
const MIXED_INFANTRY_FORWARD_OFFSET: float = 30.0
const MIXED_RANGED_REAR_OFFSET: float = 70.0
const MARKER_SIZE := Vector2(210.0, 24.0)
const MARKER_SCREEN_OFFSET := Vector2(0.0, -96.0)
const MARKER_REFRESH_INTERVAL: float = 0.12

var _prebattle: bool = true
var _prebattle_panel: PanelContainer = null
var _prebattle_status_label: Label = null
var _start_battle_button: Button = null
var _formation_slot_panel: Control = null

## side_index -> SideScrollFormationModel
var _formation_models: Dictionary = {}
var _player_formation_model: SideScrollFormationModel = null
var _selected_slot: int = -1

## 8 个槽位的 UI 控件。
var _slot_panels: Array[PanelContainer] = []
var _slot_headers: Array[Button] = []
var _slot_infos: Array[Label] = []
var _slot_sliders: Array[Dictionary] = []
var _slot_create_buttons: Array[Button] = []
var _create_menu: PopupMenu = null
var _create_menu_slot: int = -1
var _refreshing_ui: bool = false

## "side:slot" -> Button（战场上方编队 UI）。
var _formation_markers: Dictionary = {}
var _marker_timer: float = 0.0


func _ready() -> void:
	# BattleScene._ready() 会使用这两个字段生成战场、控制器边界与摄像机。
	# 子类可关闭横板布局，复用同一套战前编队流程与旧战场坐标。
	if _uses_side_scroll_layout():
		battlefield_size = SIDE_SCROLL_BATTLEFIELD_SIZE
		camera_follow_offset = Vector2(0.0, -40.0)
	super._ready()
	if _session == null or _context == null:
		return
	_setup_prebattle()


## 是否使用横板战场布局。为 false 时沿用 BattleScene 的战场尺寸、
## 出生点、绘制与 AI 索敌范围，只保留战前编队/部署流程。
func _uses_side_scroll_layout() -> bool:
	return true


## 战前镜头初始中心。
func _get_prebattle_camera_center() -> Vector2:
	return Vector2(DEPLOY_MARGIN_X + 180.0, battlefield_size.y * 0.5)


## 角色脚底/阵型中心所在的纵向基准线。
func _get_ground_y() -> float:
	return GROUND_Y


## 玩家点击部署时允许的纵向范围。
func _get_deploy_y_bounds() -> Vector2:
	return Vector2(GROUND_Y - 110.0, GROUND_Y + 80.0)


## 编队成员摆放时允许的纵向范围。
func _get_formation_y_bounds() -> Vector2:
	return Vector2(GROUND_Y - 120.0, GROUND_Y + 90.0)


## 战前状态：单位已生成但战斗逻辑暂停，镜头可自由浏览整个战场。
func _setup_prebattle() -> void:
	_prebattle = true
	_scene_paused = true
	_widen_ai_acquisition()
	if _camera_rig != null:
		_camera_rig.snap_to(_get_prebattle_camera_center())
		_camera_rig.set_free_mode(true)
		_camera_rig.set_zoom_factor(1.0)
	_setup_formation_models()
	_build_prebattle_ui()
	_build_formation_slot_ui()
	_build_formation_markers()
	_refresh_all_formation_ui()
	_update_prebattle_status()
	queue_redraw()


## 横板战场横向距离远大于旧战场，按宽度扩大 AI 索敌半径，
## 否则双方初始距离超过默认范围，会在原地等待。
func _widen_ai_acquisition() -> void:
	if not _uses_side_scroll_layout():
		return
	var acquire_range: float = maxf(
		UnitController.AUTO_ACQUIRE_RANGE, battlefield_size.x
	)
	for controller_value: Variant in _controllers.values():
		var controller := controller_value as UnitController
		if controller != null:
			controller.auto_acquire_range = acquire_range


## 增援单位同样需要横板战场的索敌范围，否则会在远处原地等待。
func _spawn_reinforcement_party(party_id: String, side_index: int) -> void:
	super._spawn_reinforcement_party(party_id, side_index)
	_widen_ai_acquisition()


func _setup_formation_models() -> void:
	_formation_models.clear()
	for side_index: int in _side_order:
		var model := SideScrollFormationModel.new()
		model.setup(
			side_index,
			_session.get_side_unit_ids(side_index),
			_context.unit_manager
		)
		_formation_models[side_index] = model
		if side_index == _player_side:
			_player_formation_model = model
		else:
			_auto_deploy_ai_formations(model)


## AI 部队简单布阵：步兵在前、远程在后、骑兵在侧翼/后方。
func _auto_deploy_ai_formations(model: SideScrollFormationModel) -> void:
	var side_index: int = model.side_index
	var forward_sign: float = 1.0 if side_index == 0 else -1.0
	var front_x: float = DEPLOY_MARGIN_X + 300.0 if side_index == 0 \
		else battlefield_size.x - DEPLOY_MARGIN_X - 300.0
	var rear_x: float = front_x - forward_sign * 180.0
	var flank_x: float = front_x - forward_sign * 300.0
	var ground_y: float = _get_ground_y()
	for formation: BattleFormationData in model.get_active_formations():
		if not formation.has_members():
			continue
		var center := Vector2(front_x, ground_y)
		match formation.formation_type:
			BattleFormationData.FormationType.RANGED:
				center = Vector2(rear_x, ground_y)
			BattleFormationData.FormationType.CAVALRY:
				center = Vector2(flank_x, ground_y + 70.0)
			BattleFormationData.FormationType.MIXED:
				center = Vector2(rear_x, ground_y)
		center.x = clampf(
			center.x,
			DEPLOY_BOUNDS_MARGIN,
			battlefield_size.x - DEPLOY_BOUNDS_MARGIN
		)
		model.deploy_formation(formation.slot_index, center)
		_apply_formation_positions(model, formation)


func _build_prebattle_ui() -> void:
	if _ui_root == null:
		return
	_prebattle_panel = PanelContainer.new()
	_prebattle_panel.name = "PrebattlePanel"
	_prebattle_panel.anchor_left = 0.5
	_prebattle_panel.anchor_right = 0.5
	_prebattle_panel.anchor_top = 1.0
	_prebattle_panel.anchor_bottom = 1.0
	_prebattle_panel.offset_left = -430.0
	_prebattle_panel.offset_right = 430.0
	_prebattle_panel.offset_top = -186.0
	_prebattle_panel.offset_bottom = -54.0
	_ui_root.add_child(_prebattle_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_prebattle_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	var hint := _make_label(PREBATTLE_HINT, 14)
	hint.name = "PrebattleHintLabel"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)

	_prebattle_status_label = _make_label("", 13)
	_prebattle_status_label.name = "PrebattleStatusLabel"
	_prebattle_status_label.modulate = Color(1.0, 0.86, 0.55)
	_prebattle_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_prebattle_status_label)

	_start_battle_button = _make_button("开始战斗", "BattleStartButton")
	_start_battle_button.custom_minimum_size = Vector2(0.0, 42.0)
	_start_battle_button.pressed.connect(start_battle_phase)
	column.add_child(_start_battle_button)


# ---------------------------------------------------------------------------
# 战前编队槽位 UI
# ---------------------------------------------------------------------------


func _build_formation_slot_ui() -> void:
	if _ui_root == null:
		return
	_formation_slot_panel = Control.new()
	_formation_slot_panel.name = "FormationSlotUI"
	_formation_slot_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_full_rect(_formation_slot_panel)
	_ui_root.add_child(_formation_slot_panel)

	_create_menu = PopupMenu.new()
	_create_menu.name = "FormationCreateMenu"
	_create_menu.add_item("步兵编队", BattleFormationData.FormationType.INFANTRY)
	_create_menu.add_item("远程编队", BattleFormationData.FormationType.RANGED)
	_create_menu.add_item("骑兵编队", BattleFormationData.FormationType.CAVALRY)
	_create_menu.add_item("混合编队（步兵+远程）", BattleFormationData.FormationType.MIXED)
	_create_menu.id_pressed.connect(_on_create_type_selected)
	_ui_root.add_child(_create_menu)

	_slot_panels.clear()
	_slot_headers.clear()
	_slot_infos.clear()
	_slot_sliders.clear()
	_slot_create_buttons.clear()
	for slot_index: int in range(SLOT_COUNT):
		var panel := PanelContainer.new()
		panel.name = "FormationSlot_%d" % slot_index
		panel.custom_minimum_size = Vector2(270.0, 118.0)
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		var on_left: bool = slot_index < 4
		var row_index: int = slot_index if on_left else slot_index - 4
		if on_left:
			panel.position = Vector2(18.0, 120.0 + float(row_index) * 128.0)
		else:
			panel.anchor_left = 1.0
			panel.anchor_right = 1.0
			panel.offset_left = -288.0
			panel.offset_right = -18.0
			panel.offset_top = 120.0 + float(row_index) * 128.0
			panel.offset_bottom = panel.offset_top + 118.0
		_formation_slot_panel.add_child(panel)
		_slot_panels.append(panel)

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 10)
		margin.add_theme_constant_override("margin_right", 10)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_bottom", 6)
		panel.add_child(margin)

		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 2)
		margin.add_child(column)

		var header := Button.new()
		header.name = "FormationSlotHeader_%d" % slot_index
		header.alignment = HORIZONTAL_ALIGNMENT_LEFT
		header.focus_mode = Control.FOCUS_NONE
		header.custom_minimum_size = Vector2(0.0, 30.0)
		header.pressed.connect(_on_slot_header_pressed.bind(slot_index))
		column.add_child(header)
		_slot_headers.append(header)

		var info := _make_label("", 12)
		info.name = "FormationSlotInfo_%d" % slot_index
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(info)
		_slot_infos.append(info)

		var sliders: Dictionary = {}
		for role: int in [
			BattleFormationData.Role.INFANTRY,
			BattleFormationData.Role.RANGED,
			BattleFormationData.Role.CAVALRY,
		]:
			sliders[role] = _build_role_slider_row(column, slot_index, role)
		_slot_sliders.append(sliders)

		var create_button := _make_button("新增编队", "FormationCreate_%d" % slot_index)
		create_button.custom_minimum_size = Vector2(0.0, 28.0)
		create_button.pressed.connect(_on_create_pressed.bind(slot_index))
		column.add_child(create_button)
		_slot_create_buttons.append(create_button)

	_refresh_all_formation_ui()


func _build_role_slider_row(
	column: VBoxContainer, slot_index: int, role: int
) -> Dictionary:
	var row := HBoxContainer.new()
	row.name = "FormationRoleRow_%d_%d" % [slot_index, role]
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)

	var label := _make_label("", 11)
	label.custom_minimum_size = Vector2(82.0, 18.0)
	row.add_child(label)

	var slider := HSlider.new()
	slider.name = "FormationSlider_%d_%d" % [slot_index, role]
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 1.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(0.0, 18.0)
	slider.value_changed.connect(_on_role_slider_changed.bind(slot_index, role))
	row.add_child(slider)
	return {"row": row, "label": label, "slider": slider}


func _on_slot_header_pressed(slot_index: int) -> void:
	if not _prebattle:
		return
	_select_slot(slot_index)


func _on_role_slider_changed(value: float, slot_index: int, role: int) -> void:
	if _refreshing_ui or not _prebattle or _player_formation_model == null:
		return
	if not _player_formation_model.set_role_count(slot_index, role, int(value)):
		return
	_refresh_all_formation_ui()
	_apply_selected_or_all_player_positions()
	_update_prebattle_status()


func _on_create_pressed(slot_index: int) -> void:
	if not _prebattle or _player_formation_model == null:
		return
	_create_menu_slot = slot_index
	_create_menu.position = Vector2i(
		int(get_viewport().get_mouse_position().x),
		int(get_viewport().get_mouse_position().y)
	)
	_create_menu.popup()


func _on_create_type_selected(id: int) -> void:
	if not _prebattle or _player_formation_model == null:
		return
	if not _player_formation_model.create_formation(_create_menu_slot, id):
		if _prebattle_status_label != null:
			_prebattle_status_label.text = "当前没有可分配的对应兵种，无法创建该编队。"
		return
	_selected_slot = _create_menu_slot
	_refresh_all_formation_ui()
	_update_prebattle_status()


func _select_slot(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		return
	_selected_slot = slot_index
	_refresh_all_formation_ui()
	_update_prebattle_status()


func _refresh_all_formation_ui() -> void:
	if _player_formation_model == null:
		return
	_refreshing_ui = true
	for slot_index: int in range(SLOT_COUNT):
		var formation := _player_formation_model.formation_at(slot_index)
		var header := _slot_headers[slot_index]
		var info := _slot_infos[slot_index]
		var create_button := _slot_create_buttons[slot_index]
		var sliders := _slot_sliders[slot_index] as Dictionary
		_slot_panels[slot_index].add_theme_stylebox_override(
			"panel", _make_slot_style(slot_index == _selected_slot)
		)

		if formation == null:
			header.text = "槽位 %d · 空" % (slot_index + 1)
			info.text = "尚未创建编队"
			create_button.visible = true
			for role_value: Variant in sliders.keys():
				var empty_row_data := sliders[role_value] as Dictionary
				var empty_row := empty_row_data["row"] as HBoxContainer
				empty_row.visible = false
			continue

		create_button.visible = false
		header.text = "%d · %s · %d人" % [
			slot_index + 1, formation.display_name, formation.total_count()
		]
		info.text = "%s　%s" % [
			formation.type_display_name(), formation.composition_text()
		]
		for role_value: Variant in sliders.keys():
			var role: int = int(role_value)
			var row_data := sliders[role] as Dictionary
			var row := row_data["row"] as HBoxContainer
			var accepted: bool = formation.accepts_role(role)
			row.visible = accepted
			if not accepted:
				continue
			var slider := row_data["slider"] as HSlider
			var label := row_data["label"] as Label
			var total: int = _player_formation_model.role_total(role)
			slider.max_value = float(maxi(0, total))
			slider.editable = not _player_formation_model.locked
			slider.value = float(formation.get_role_count(role))
			label.text = "%s %d/%d" % [
				BattleFormationData.role_display_name(role),
				formation.get_role_count(role),
				total,
			]
	_refreshing_ui = false


func _make_slot_style(selected: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.1, 0.94)
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_color = Color(1.0, 0.82, 0.35, 0.95) if selected \
		else Color(0.45, 0.45, 0.45, 0.6)
	return style


func _update_prebattle_status() -> void:
	if _prebattle_status_label == null or _player_formation_model == null:
		return
	var undeployed: int = _player_formation_model.undeployed_member_count()
	if undeployed > 0:
		_prebattle_status_label.text = "还有 %d 个编队尚未部署：点击战场左侧放置。" % undeployed
	elif _selected_slot >= 0:
		_prebattle_status_label.text = "已选择槽位 %d，点击左侧部署。" % (
			_selected_slot + 1
		)
	else:
		_prebattle_status_label.text = "所有编队已部署，可以开始战斗。"


# ---------------------------------------------------------------------------
# 战场上方编队 UI（选择/存活人数）
# ---------------------------------------------------------------------------


func _build_formation_markers() -> void:
	_formation_markers.clear()
	for side_index: int in _formation_models.keys():
		var model := _formation_models[side_index] as SideScrollFormationModel
		for formation: BattleFormationData in model.get_active_formations():
			var marker := Button.new()
			marker.name = "FormationMarker_%d_%d" % [side_index, formation.slot_index]
			marker.focus_mode = Control.FOCUS_NONE
			marker.flat = true
			marker.mouse_filter = Control.MOUSE_FILTER_STOP
			marker.custom_minimum_size = MARKER_SIZE
			marker.size = MARKER_SIZE
			marker.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(11))
			marker.add_theme_color_override(
				"font_color",
				Color("#9fd4ff") if side_index == _player_side else Color("#ff9d92")
			)
			marker.add_theme_color_override(
				"font_shadow_color", Color(0.0, 0.0, 0.0, 0.9)
			)
			marker.add_theme_constant_override("shadow_offset_x", 1)
			marker.add_theme_constant_override("shadow_offset_y", 1)
			marker.pressed.connect(
				_on_marker_pressed.bind(side_index, formation.slot_index)
			)
			_ui_root.add_child(marker)
			_formation_markers["%d:%d" % [side_index, formation.slot_index]] = marker
	_update_formation_markers()


func _on_marker_pressed(side_index: int, slot_index: int) -> void:
	if not _prebattle or side_index != _player_side:
		return
	_select_slot(slot_index)


func _update_formation_markers() -> void:
	if _ui_root == null:
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var canvas_transform := get_viewport().get_canvas_transform()
	for side_index: int in _formation_models.keys():
		var model := _formation_models[side_index] as SideScrollFormationModel
		for formation: BattleFormationData in model.get_active_formations():
			var marker := _formation_markers.get(
				"%d:%d" % [side_index, formation.slot_index]
			) as Button
			if marker == null:
				continue
			if not formation.deployed or not formation.has_members():
				marker.visible = false
				continue
			var alive_count: int = 0
			var center := Vector2.ZERO
			for unit_id: String in formation.member_unit_ids():
				var controller := _controllers.get(unit_id) as UnitController
				if controller != null and controller.is_alive():
					alive_count += 1
					center += controller.get_position()
			if alive_count <= 0:
				marker.visible = false
				continue
			center /= float(alive_count)
			var screen_position: Vector2 = canvas_transform * center + MARKER_SCREEN_OFFSET
			marker.visible = (
				screen_position.x > -MARKER_SIZE.x
				and screen_position.x < viewport_size.x + MARKER_SIZE.x
				and screen_position.y > -MARKER_SIZE.y
				and screen_position.y < viewport_size.y + MARKER_SIZE.y
			)
			marker.position = screen_position - Vector2(MARKER_SIZE.x * 0.5, 0.0)
			marker.text = "%s　%d/%d" % [
				formation.display_name, alive_count, formation.total_count()
			]
			marker.disabled = not _prebattle or side_index != _player_side
			marker.mouse_filter = (
				Control.MOUSE_FILTER_STOP if not marker.disabled
				else Control.MOUSE_FILTER_IGNORE
			)


# ---------------------------------------------------------------------------
# 输入、部署与开始战斗
# ---------------------------------------------------------------------------


func _physics_process(delta: float) -> void:
	if _prebattle:
		# 战前只更新自由镜头；不推进单位、箭矢、索敌或胜负判定。
		if _camera_rig != null:
			_camera_rig.update(
				delta, _get_camera_follow_position(), false, true
			)
		return
	super._physics_process(delta)


func _process(delta: float) -> void:
	super._process(delta)
	_marker_timer = maxf(0.0, _marker_timer - delta)
	if _marker_timer <= 0.0:
		_marker_timer = MARKER_REFRESH_INTERVAL
		_update_formation_markers()


func _unhandled_input(event: InputEvent) -> void:
	if _prebattle:
		if event is InputEventKey:
			var key_event := event as InputEventKey
			if key_event.pressed and not key_event.echo:
				var keycode: int = key_event.keycode
				if keycode >= KEY_1 and keycode <= KEY_8:
					_select_slot(keycode - KEY_1)
					get_viewport().set_input_as_handled()
					return
				if keycode == KEY_ESCAPE:
					_selected_slot = -1
					_refresh_all_formation_ui()
					_update_prebattle_status()
					get_viewport().set_input_as_handled()
					return
		if event is InputEventMouseButton:
			var mouse_event := event as InputEventMouseButton
			if mouse_event.pressed:
				if mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP:
					zoom_camera_steps(1)
					get_viewport().set_input_as_handled()
					return
				if mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					zoom_camera_steps(-1)
					get_viewport().set_input_as_handled()
					return
				if mouse_event.button_index == MOUSE_BUTTON_LEFT:
					try_deploy_selected_at(get_global_mouse_position())
					get_viewport().set_input_as_handled()
					return
		# 战前 WASD 属于镜头，不响应攻击/F 切换跟随。
		return
	super._unhandled_input(event)


## 点击战场部署当前选中编队；非法位置不改变原位置。
func try_deploy_selected_at(world_position: Vector2) -> bool:
	if not _prebattle or _player_formation_model == null:
		return false
	if _selected_slot < 0:
		_set_prebattle_message("请先按 1–8 或点击编队 UI 选择编队。")
		return false
	var formation := _player_formation_model.formation_at(_selected_slot)
	if formation == null:
		_set_prebattle_message("该槽位尚未创建编队。")
		return false
	if not formation.has_members():
		_set_prebattle_message("空编队没有可部署的士兵。")
		return false

	var deploy_y_bounds := _get_deploy_y_bounds()
	var point := Vector2(
		world_position.x, clampf(
			world_position.y, deploy_y_bounds.x, deploy_y_bounds.y
		)
	)
	if point.x < DEPLOY_BOUNDS_MARGIN \
			or point.x > battlefield_size.x - DEPLOY_BOUNDS_MARGIN:
		_set_prebattle_message("部署位置超出战场范围。")
		return false
	if _player_side == 0:
		if point.x > battlefield_size.x * 0.5 - PLAYER_HALF_GAP:
			_set_prebattle_message("友方编队只能部署在战场左侧。")
			return false
	else:
		if point.x < battlefield_size.x * 0.5 + PLAYER_HALF_GAP:
			_set_prebattle_message("友方编队只能部署在战场右侧。")
			return false

	for other: BattleFormationData in _player_formation_model.get_active_formations():
		if other.slot_index == formation.slot_index or not other.deployed:
			continue
		if other.center.distance_to(point) < FORMATION_MIN_SPACING:
			_set_prebattle_message("与其他编队距离太近，请选择更空的位置。")
			return false

	_player_formation_model.deploy_formation(formation.slot_index, point)
	_apply_formation_positions(_player_formation_model, formation)
	_refresh_all_formation_ui()
	_update_prebattle_status()
	_update_formation_markers()
	return true


func _set_prebattle_message(message: String) -> void:
	if _prebattle_status_label != null:
		_prebattle_status_label.text = message


func start_battle_phase() -> bool:
	if not _prebattle or _battle_over or _session == null:
		return false
	if _player_formation_model == null:
		return false
	if not _player_formation_model.all_member_formations_deployed():
		var undeployed: int = _player_formation_model.undeployed_member_count()
		_set_prebattle_message(
			"还有 %d 个编队未部署，无法开始战斗。" % undeployed
		)
		return false

	for model_value: Variant in _formation_models.values():
		var model := model_value as SideScrollFormationModel
		if model != null:
			model.lock()
	_selected_slot = -1
	if _formation_slot_panel != null:
		_formation_slot_panel.visible = false
	if _prebattle_panel != null:
		_prebattle_panel.visible = false
	if _create_menu != null:
		_create_menu.hide()

	# 战前单位已生成，只需解除暂停并恢复正常战斗驱动。
	_prebattle = false
	_scene_paused = false
	if _camera_rig != null:
		# 从战前自由视角平滑聚焦到当前玩家操控角色，最终恢复默认战斗视野。
		_camera_rig.begin_focus_transition(1.0, 1.0)
	_update_formations()
	_update_formation_markers()
	queue_redraw()
	return true


func is_prebattle() -> bool:
	return _prebattle


func zoom_camera_steps(steps: int) -> void:
	if _camera_rig != null:
		_camera_rig.zoom_by_steps(steps)


func set_test_prebattle_camera_input(
	direction: Vector2, active: bool = true
) -> void:
	if _camera_rig != null:
		_camera_rig.set_test_free_input(direction, active)


func get_start_battle_button() -> Button:
	return _start_battle_button


func get_formation_model(side_index: int) -> SideScrollFormationModel:
	return _formation_models.get(side_index) as SideScrollFormationModel


func get_player_formation_model() -> SideScrollFormationModel:
	return _player_formation_model


func get_selected_slot() -> int:
	return _selected_slot


func select_slot(slot_index: int) -> void:
	if _prebattle:
		_select_slot(slot_index)


# ---------------------------------------------------------------------------
# 编队位置与战斗队形
# ---------------------------------------------------------------------------


## 把编队成员放成横板队列：纵向展开、后排沿后退方向排列。
## 只写 BattleUnitState.battle_position，不修改 UnitData。
func _apply_formation_positions(
	model: SideScrollFormationModel, formation: BattleFormationData
) -> void:
	if formation == null or not formation.has_members() or not formation.deployed:
		return
	var forward := Vector2(1.0, 0.0) if model.side_index == 0 \
		else Vector2(-1.0, 0.0)
	match formation.formation_type:
		BattleFormationData.FormationType.MIXED:
			var infantry_center: Vector2 = (
				formation.center + forward * MIXED_INFANTRY_FORWARD_OFFSET
			)
			var ranged_center: Vector2 = (
				formation.center - forward * MIXED_RANGED_REAR_OFFSET
			)
			_place_group(
				formation.infantry_unit_ids, infantry_center, forward,
				FORMATION_UNITS_PER_ROW, FORMATION_LATERAL_SPACING,
				FORMATION_RANK_SPACING
			)
			_place_group(
				formation.ranged_unit_ids, ranged_center, forward,
				7, 28.0, 24.0
			)
		BattleFormationData.FormationType.RANGED:
			_place_group(
				formation.ranged_unit_ids, formation.center, forward,
				7, 28.0, 24.0
			)
		BattleFormationData.FormationType.CAVALRY:
			_place_group(
				formation.cavalry_unit_ids, formation.center, forward,
				4, 44.0, 34.0
			)
		_:
			_place_group(
				formation.infantry_unit_ids, formation.center, forward,
				FORMATION_UNITS_PER_ROW, FORMATION_LATERAL_SPACING,
				FORMATION_RANK_SPACING
			)


func _place_group(
	unit_ids: Array[String],
	center: Vector2,
	forward: Vector2,
	per_row: int,
	lateral_spacing: float,
	rank_spacing: float
) -> void:
	if unit_ids.is_empty():
		return
	var columns: int = maxi(1, per_row)
	for index: int in range(unit_ids.size()):
		@warning_ignore("integer_division")
		var rank: int = index / columns
		var column: int = index % columns
		var lateral: float = (
			float(column) - (float(columns) - 1.0) * 0.5
		) * lateral_spacing
		var position := center \
			+ Vector2(0.0, lateral) \
			- forward * float(rank) * rank_spacing
		var y_bounds := _get_formation_y_bounds()
		position.x = clampf(
			position.x, 40.0, battlefield_size.x - 40.0
		)
		position.y = clampf(
			position.y, y_bounds.x, y_bounds.y
		)
		var state := _session.get_unit_state(unit_ids[index])
		if state != null and state.alive:
			state.battle_position = position


## 战斗中的编队队形：按编队中心与朝向分配槽位，保留部署位置。
func _update_formations() -> void:
	if _formation_models.is_empty():
		return
	for side_value: Variant in _formation_models.keys():
		var side_index: int = int(side_value)
		var model := _formation_models[side_index] as SideScrollFormationModel
		if model == null:
			continue
		var forward := Vector2(1.0, 0.0) if side_index == 0 \
			else Vector2(-1.0, 0.0)
		for formation: BattleFormationData in model.get_active_formations():
			if not formation.has_members() or not formation.deployed:
				continue
			var controllers: Array[UnitController] = []
			for unit_id: String in formation.member_unit_ids():
				var controller := _controllers.get(unit_id) as UnitController
				if controller != null and controller.is_alive():
					controllers.append(controller)
			if controllers.is_empty():
				continue
			var spacing: float = FORMATION_SPACING
			for controller: UnitController in controllers:
				if controller.unit_data != null and controller.unit_data.is_mounted:
					spacing = FORMATION_SPACING_MOUNTED
					break
			var slots := _formation_manager.compute_slots(
				_formation_slot_type(formation.formation_type),
				controllers.size(),
				spacing
			)
			var ordered: Array[UnitController] = _order_controllers_for_slots(controllers)
			var count: int = mini(ordered.size(), slots.size())
			for index: int in range(count):
				var local: Vector2 = slots[index]
				ordered[index].set_formation_slot(
					formation.center + forward * local.x + Vector2(0.0, local.y)
				)


func _formation_slot_type(
	formation_type: int
) -> FormationManager.FormationType:
	match formation_type:
		BattleFormationData.FormationType.RANGED:
			return FormationManager.FormationType.ARCHER_LINE
		BattleFormationData.FormationType.CAVALRY:
			return FormationManager.FormationType.CAVALRY_WEDGE
		_:
			return FormationManager.FormationType.INFANTRY_LINE


func _apply_selected_or_all_player_positions() -> void:
	if _player_formation_model == null:
		return
	for formation: BattleFormationData in _player_formation_model.get_active_formations():
		if formation.deployed:
			_apply_formation_positions(_player_formation_model, formation)


## 横板初始部署：友方从左向右、敌方从右向左，沿横向展开并在纵向上错开，
## 避免所有单位落在同一条直线上。多方战斗继续沿用原场景的区域锚点。
func _spawn_position(
	index: int, total: int, side_index: int, side_count: int
) -> Vector2:
	if not _uses_side_scroll_layout() or side_count > 2:
		return super._spawn_position(index, total, side_index, side_count)
	@warning_ignore("integer_division")
	var rank: int = index / UNITS_PER_RANK
	var slot: int = index % UNITS_PER_RANK
	var is_attacker: bool = side_index == 0
	var direction: float = 1.0 if is_attacker else -1.0
	var base_x: float = DEPLOY_MARGIN_X if is_attacker \
		else battlefield_size.x - DEPLOY_MARGIN_X
	var x: float = base_x + direction * float(rank) * RANK_SPACING
	var y: float = GROUND_Y \
		+ (float(slot) - (float(UNITS_PER_RANK) - 1.0) * 0.5) * LATERAL_SPACING
	return Vector2(
		clampf(x, 40.0, battlefield_size.x - 40.0),
		clampf(y, GROUND_Y - 90.0, GROUND_Y + 70.0)
	)


func _draw() -> void:
	if not _uses_side_scroll_layout():
		super._draw()
		return
	# 横板远景：天空、丘陵、地面与双方部署区。后续阶段可替换为正式战场美术。
	var size := battlefield_size
	draw_rect(Rect2(Vector2.ZERO, size), Color("#7c8f9b"), true)
	var horizon: float = GROUND_Y - 150.0
	draw_rect(
		Rect2(0.0, horizon, size.x, size.y - horizon),
		Color("#6c7d54"),
		true
	)
	for index: int in range(9):
		var hill_x: float = float(index) * 520.0 - 120.0
		draw_circle(
			Vector2(hill_x, horizon + 20.0), 220.0, Color("#66785a")
		)
	draw_rect(
		Rect2(0.0, GROUND_Y - 90.0, size.x, size.y - (GROUND_Y - 90.0)),
		Color("#5d6b45"),
		true
	)
	draw_line(
		Vector2(0.0, GROUND_Y + 8.0),
		Vector2(size.x, GROUND_Y + 8.0),
		Color(0.18, 0.16, 0.1, 0.35),
		3.0
	)
	draw_line(
		Vector2(size.x * 0.5, horizon),
		Vector2(size.x * 0.5, size.y),
		Color(1.0, 1.0, 1.0, 0.08),
		2.0
	)
	draw_rect(
		Rect2(0.0, horizon, DEPLOY_MARGIN_X + 420.0, size.y - horizon),
		Color(0.3, 0.55, 0.9, 0.07),
		true
	)
	draw_rect(
		Rect2(
			size.x - DEPLOY_MARGIN_X - 420.0,
			horizon,
			DEPLOY_MARGIN_X + 420.0,
			size.y - horizon
		),
		Color(0.9, 0.35, 0.3, 0.07),
		true
	)
