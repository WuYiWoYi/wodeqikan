extends Node
## 城堡/城镇独立场景测试：
## 场景类型映射、城堡围墙/城门/两处楼梯/城墙顶部、守军与驻军一致、
## 骑兵在场景中下马但保留马匹数据、城镇城墙/城门/外围空地、
## 摊位与水池碰撞收缩、商人/奴隶贩子复用现有系统、市民表现与出口返回。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . res://Tests/SystemTests/settlement_scenes_test.tscn

const CharacterDepthSortScript = preload(
	"res://Scripts/Systems/Combat/character_depth_sort.gd"
)

var _failed: bool = false
var _context: WorldContext = null
var _castle_data: SettlementData = null
var _town_data: SettlementData = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[settlement_scenes] 测试失败")
		get_tree().quit(1)
	else:
		print("[settlement_scenes] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)

	_context = WorldContext.new()
	_context.name = "SettlementScenesTestContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id

	_castle_data = _find_castle_for_guard_test()
	_town_data = _find_settlement(SettlementData.SettlementType.TOWN)
	_check(_castle_data != null, "存在城堡")
	_check(_town_data != null, "存在城镇")
	if _castle_data == null or _town_data == null:
		return
	_check(
		_castle_data.scene_path == SceneManager.CASTLE_SCENE,
		"城堡关联独立城堡场景"
	)
	_check(
		_town_data.scene_path == SceneManager.TOWN_SCENE,
		"城镇关联独立城镇场景"
	)

	await _test_castle()
	await _test_town()
	await _test_empty_town_garrison()


# ---------------------------------------------------------------------------
# 城堡
# ---------------------------------------------------------------------------


func _test_castle() -> void:
	GameManager.current_settlement_id = _castle_data.settlement_id
	var packed := load(SceneManager.CASTLE_SCENE) as PackedScene
	var castle := packed.instantiate() as CastleScene
	_check(castle != null, "实例化城堡场景")
	if castle == null:
		return
	add_child(castle)
	await get_tree().process_frame
	await get_tree().process_frame

	await _test_small_scene_log(castle, "城堡")
	_check(castle.get_settlement_name() == _castle_data.display_name,
		"城堡名称来自地点数据")
	_check(castle.world_size.x >= 2800.0 and castle.world_size.y >= 1900.0,
		"城堡外围空间扩大")
	_check(castle.exit_zone.position.y >= 1800.0, "城堡出口位于外围空地边缘")
	_check(castle.get_walls().size() == 5, "四方围墙共五段（南墙为城门留洞）")
	_check(castle.get_towers().size() == 4, "四角各一座塔楼")
	_check(castle.get_gate() != null and castle.get_gate().is_open(),
		"和平状态城门打开")
	_check(castle.get_gate().can_pass(), "打开城门允许通行")
	_check(castle.get_stairs().size() == 2, "城堡内部有两处楼梯")

	# 守军表现必须来自真实驻军，数量不超过展示上限。
	var real_count: int = _context.garrison_manager.get_garrison_count(
		_castle_data.settlement_id
	)
	_check(castle.get_real_garrison_count() == real_count,
		"场景守军人数对应真实驻军")
	_check(
		castle.get_displayed_guard_count()
			== mini(real_count, CastleScene.GUARD_DISPLAY_LIMIT),
		"守军展示数量受上限限制但来自真实驻军"
	)
	_check(castle.get_guard_summary_text().contains("驻军"),
		"状态栏说明真实驻军与展示人数")

	# 骑兵守军：场景显示步行，但真实骑乘数据与马匹实例保持不变。
	var expected_mounted_ids: Array[String] = []
	for unit: UnitData in _context.garrison_manager.get_garrison_units(
		_castle_data.settlement_id
	):
		if unit != null and unit.is_mounted:
			expected_mounted_ids.append(unit.unit_id)
	var displayed_mounted: int = 0
	var all_guards_dismounted: bool = true
	for visual: UnitVisual in castle.get_guard_visuals():
		if visual == null:
			continue
		if visual.is_mounted_visual():
			all_guards_dismounted = false
		var unit: UnitData = visual.unit_data
		if unit == null or not expected_mounted_ids.has(unit.unit_id):
			continue
		displayed_mounted += 1
		_check(unit.is_mounted, "下马不修改真实骑乘状态")
		_check(unit.get_mount_instance_data() != null, "下马保留马匹实例数据")
	_check(all_guards_dismounted, "场景守军不显示骑乘状态")
	_check(
		expected_mounted_ids.is_empty() or displayed_mounted > 0,
		"真实驻军中的骑兵进入守军展示列表"
	)

	# 城门通行：从门外沿门洞向北走可以进入城堡内部。
	castle.set_player_position(Vector2(960.0, 900.0))
	castle.set_test_input(Vector2.UP, true)
	await _wait_physics_frames(80)
	castle.set_test_input(Vector2.ZERO, false)
	_check(castle.get_player_position().y < 800.0,
		"玩家可通过打开的城门进入城堡")

	# 围墙阻挡：从南墙实体段向北走不能穿墙。
	castle.set_player_position(Vector2(700.0, 900.0))
	castle.set_test_input(Vector2.UP, true)
	await _wait_physics_frames(60)
	castle.set_test_input(Vector2.ZERO, false)
	_check(castle.get_player_position().y >= 840.0,
		"玩家不能直接穿过围墙")

	# 两处楼梯：连续行走上下城，无坐标跳变、无传送。
	await _test_castle_stairs(castle)
	_test_character_sort_groups(castle, "城堡")

	# 城墙顶部移动不离开可行走区域（西墙与东墙各验证一次）。
	var stairs := castle.get_stairs()
	if stairs.size() >= 2:
		var west_stair: CastleStair = stairs[0]
		var east_stair: CastleStair = stairs[1]
		await _walk_to_castle_top(castle, west_stair)
		castle.set_test_input(Vector2.DOWN, true)
		await _wait_physics_frames(30)
		castle.set_test_input(Vector2.ZERO, false)
		_check(castle.is_position_on_wall_top(castle.get_player_position()),
			"西侧城墙顶部移动保持在通道内")
		_check(castle.get_wall_level() == SettlementSceneBase.WALL_LEVEL_TOP,
			"西侧城墙顶部保持墙顶层级")
		await _walk_to_castle_top(castle, east_stair)
		castle.set_test_input(Vector2.UP, true)
		await _wait_physics_frames(40)
		castle.set_test_input(Vector2.ZERO, false)
		_check(castle.is_position_on_wall_top(castle.get_player_position()),
			"东侧城墙顶部移动保持在通道内")
		_check(castle.get_wall_level() == SettlementSceneBase.WALL_LEVEL_TOP,
			"东侧城墙顶部保持墙顶层级")

	# 弓箭手射程加成只对城墙顶部朝外射击生效。
	_check(is_equal_approx(
		castle.get_archer_range_multiplier(Vector2(960.0, 252.0), Vector2(960.0, 100.0)),
		CastleScene.ARCHER_WALL_RANGE_MULTIPLIER
	), "城墙顶部向外射击获得射程加成")
	_check(is_equal_approx(
		castle.get_archer_range_multiplier(Vector2(960.0, 500.0), Vector2(960.0, 100.0)),
		1.0
	), "地面弓箭手不获得城墙射程加成")

	# 箭矢阻挡按实际弹道与墙体矩形求交。
	var through_gate: Dictionary = castle.get_arrow_block_result(
		Vector2(960.0, 1000.0), Vector2(960.0, 500.0)
	)
	_check(not bool(through_gate["blocked"]), "打开城门时箭矢可以穿过门洞")
	var through_wall: Dictionary = castle.get_arrow_block_result(
		Vector2(700.0, 1000.0), Vector2(700.0, 500.0)
	)
	_check(bool(through_wall["blocked"]), "箭矢被实体围墙阻挡")
	castle.get_gate().set_state(CastleGate.State.CLOSED)
	var through_closed_gate: Dictionary = castle.get_arrow_block_result(
		Vector2(960.0, 1000.0), Vector2(960.0, 500.0)
	)
	_check(bool(through_closed_gate["blocked"]), "关闭的城门阻挡箭矢")
	var wall_archer_shot: Dictionary = castle.get_arrow_block_result(
		Vector2(960.0, 252.0), Vector2(960.0, 100.0)
	)
	_check(not bool(wall_archer_shot["blocked"]),
		"城墙顶部向外射箭不会被自身墙段阻挡")

	# 城门耐久与破坏后通行。
	var destroyed: bool = castle.take_gate_damage(CastleScene.GATE_MAX_DURABILITY)
	_check(destroyed and castle.get_gate().is_destroyed(), "城门耐久归零后被破坏")
	_check(castle.get_gate().can_pass(), "城门破坏后恢复通行")

	# 长按 TAB 无需站在边缘：满触发时长返回，松开立即取消。
	var tab_castle := packed.instantiate() as CastleScene
	add_child(tab_castle)
	await get_tree().process_frame
	tab_castle.set_auto_return_enabled(false)
	tab_castle.set_test_tab_hold(true)
	tab_castle.advance_tab_exit(0.5)
	_check(
		tab_castle.get_tab_hold_progress() > 0.4
			and not tab_castle.is_returning_to_world(),
		"长按 TAB 显示进度且尚未返回"
	)
	tab_castle.set_test_tab_hold(false)
	tab_castle.advance_tab_exit(0.1)
	_check(
		is_zero_approx(tab_castle.get_tab_hold_progress()),
		"松开 TAB 立即取消返回"
	)
	tab_castle.set_test_tab_hold(true)
	tab_castle.advance_tab_exit(SettlementSceneBase.TAB_EXIT_HOLD_SECONDS + 0.1)
	_check(tab_castle.is_returning_to_world(), "长按 TAB 满时返回大地图")
	tab_castle.queue_free()
	await get_tree().process_frame

	# 四边出口：同一倒计时；城墙/城门不是出口；离开即取消。
	_check(castle.is_inside_exit_area(Vector2(10.0, 950.0)), "城堡左边缘是出口")
	_check(castle.is_inside_exit_area(Vector2(castle.world_size.x - 10.0, 950.0)),
		"城堡右边缘是出口")
	_check(castle.is_inside_exit_area(Vector2(1400.0, 10.0)), "城堡上边缘是出口")
	_check(not castle.is_inside_exit_area(castle.get_gate().rect.get_center()),
		"城堡城门不是出口")
	_check(not castle.is_inside_exit_area(Vector2(700.0, 840.0)),
		"城堡城墙不是出口")
	castle.set_auto_return_enabled(false)
	castle.set_player_position(Vector2(1400.0, 10.0))
	castle.advance_exit_countdown(1.0)
	_check(castle.get_exit_countdown() > 0.5, "城堡上边缘开始离开倒计时")
	castle.set_player_position(Vector2(1400.0, 1000.0))
	castle.advance_exit_countdown(0.1)
	_check(castle.get_exit_countdown() == 0.0, "离开城堡边缘立即取消倒计时")
	_check(not castle.is_returning_to_world(), "取消后不触发返回大地图")
	castle.set_player_position(Vector2(1400.0, castle.world_size.y - 10.0))
	castle.advance_exit_countdown(SettlementSceneBase.EXIT_COUNTDOWN_SECONDS + 0.1)
	_check(castle.is_returning_to_world(), "停留在城堡下边缘触发返回大地图")

	castle.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# 城堡楼梯：连续行走，无传送、无坐标跳变
# ---------------------------------------------------------------------------


func _test_castle_stairs(castle: CastleScene) -> void:
	_check(CharacterDepthSortScript.PART_SPAN < CharacterDepthSortScript.BAND_STRIDE,
		"角色内部层级跨度小于整体波段间隔")
	var stairs := castle.get_stairs()
	for index: int in range(stairs.size()):
		var stair: CastleStair = stairs[index]
		var label: String = "城堡楼梯%d" % (index + 1)
		castle.set_player_position(stair.get_base_center())
		var up_result: Dictionary = await _walk_and_record(
			castle, stair.up_direction, 180,
			func(point: Vector2) -> bool:
				return castle.get_wall_level() == SettlementSceneBase.WALL_LEVEL_TOP \
					and castle.is_position_on_wall_top(point)
		)
		_check(bool(up_result.get("reached", false)),
			"%s 可连续走上城墙顶部" % label)
		_check(
			float(up_result.get("max_step", 999.0)) <= 6.0,
			"%s 登城过程无坐标跳变（最大单帧 %.2f）"
				% [label, float(up_result.get("max_step", 0.0))]
		)
		var down_result: Dictionary = await _walk_and_record(
			castle, -stair.up_direction, 240,
			func(point: Vector2) -> bool:
				return castle.get_wall_level() == SettlementSceneBase.WALL_LEVEL_GROUND \
					and stair.base_rect.has_point(point)
		)
		_check(bool(down_result.get("reached", false)),
			"%s 可沿原路连续走回地面" % label)
		_check(
			float(down_result.get("max_step", 999.0)) <= 6.0,
			"%s 下城过程无坐标跳变（最大单帧 %.2f）"
				% [label, float(down_result.get("max_step", 0.0))]
		)

	# 楼梯之外的墙段仍然阻挡；城外不能从楼梯开口进入。
	var west_stair: CastleStair = stairs[0]
	castle.set_player_position(Vector2(620.0, 500.0))
	castle.set_test_input(Vector2.LEFT, true)
	await _wait_physics_frames(60)
	castle.set_test_input(Vector2.ZERO, false)
	_check(
		castle.get_player_position().x >= 590.0
			and castle.get_wall_level() == SettlementSceneBase.WALL_LEVEL_GROUND,
		"城堡楼梯之外的城墙仍然阻挡"
	)
	castle.set_player_position(Vector2(
		west_stair.top_rect.position.x - 30.0, west_stair.get_top_center().y
	))
	castle.set_test_input(Vector2.RIGHT, true)
	await _wait_physics_frames(60)
	castle.set_test_input(Vector2.ZERO, false)
	_check(castle.get_wall_level() == SettlementSceneBase.WALL_LEVEL_GROUND,
		"不能从城堡城外钻进楼梯")
	_check(castle.get_player_position().x < west_stair.top_rect.position.x,
		"楼梯外半段墙体阻止城外进入")


func _test_town_stairs(town: TownScene) -> void:
	var stairs := town.get_stairs()
	for index: int in range(stairs.size()):
		var stair: CastleStair = stairs[index]
		var label: String = "城镇楼梯%d" % (index + 1)
		town.set_player_position(stair.get_base_center())
		var up_result: Dictionary = await _walk_and_record(
			town, stair.up_direction, 180,
			func(point: Vector2) -> bool:
				return town.get_wall_level() == SettlementSceneBase.WALL_LEVEL_TOP \
					and town.is_position_on_wall_top(point)
		)
		_check(bool(up_result.get("reached", false)),
			"%s 可连续走上城墙顶部" % label)
		_check(
			float(up_result.get("max_step", 999.0)) <= 6.0,
			"%s 登城过程无坐标跳变（最大单帧 %.2f）"
				% [label, float(up_result.get("max_step", 0.0))]
		)
		var down_result: Dictionary = await _walk_and_record(
			town, -stair.up_direction, 240,
			func(point: Vector2) -> bool:
				return town.get_wall_level() == SettlementSceneBase.WALL_LEVEL_GROUND \
					and stair.base_rect.has_point(point)
		)
		_check(bool(down_result.get("reached", false)),
			"%s 可沿原路连续走回地面" % label)
		_check(
			float(down_result.get("max_step", 999.0)) <= 6.0,
			"%s 下城过程无坐标跳变（最大单帧 %.2f）"
				% [label, float(down_result.get("max_step", 0.0))]
		)

	var west_stair: CastleStair = stairs[0]
	town.set_player_position(Vector2(450.0, 1200.0))
	town.set_test_input(Vector2.LEFT, true)
	await _wait_physics_frames(60)
	town.set_test_input(Vector2.ZERO, false)
	_check(
		town.get_player_position().x >= 400.0
			and town.get_wall_level() == SettlementSceneBase.WALL_LEVEL_GROUND,
		"城镇楼梯之外的城墙仍然阻挡"
	)
	town.set_player_position(Vector2(
		west_stair.top_rect.position.x - 60.0, west_stair.get_top_center().y
	))
	town.set_test_input(Vector2.RIGHT, true)
	await _wait_physics_frames(60)
	town.set_test_input(Vector2.ZERO, false)
	_check(town.get_wall_level() == SettlementSceneBase.WALL_LEVEL_GROUND,
		"不能从城镇城外钻进楼梯")
	_check(town.get_player_position().x < west_stair.top_rect.position.x,
		"楼梯外半段墙体阻止城外进入")


## 城镇/城堡复用大地图日志面板：同位置、同折叠规则，但只显示不接收鼠标交互。
func _test_small_scene_log(scene: SettlementSceneBase, label: String) -> void:
	var panel := scene.get_world_log_panel()
	_check(panel != null, "%s创建共用的世界日志面板" % label)
	if panel == null:
		return
	_check(panel.is_collapsible(), "%s日志沿用大地图折叠规则" % label)
	_check(panel.is_collapsed(), "%s日志默认处于折叠状态" % label)
	_check(not panel.is_interaction_enabled(), "%s日志禁用鼠标交互" % label)
	_check(
		panel.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"%s日志面板本身不拦截鼠标" % label
	)
	_check(is_equal_approx(panel.anchor_left, 0.0), "%s日志锚定左侧" % label)
	_check(is_equal_approx(panel.anchor_top, 1.0), "%s日志锚定底部" % label)
	_check(
		is_equal_approx(
			panel.offset_right - panel.offset_left,
			WorldLogPanel.PANEL_WIDTH
		),
		"%s日志宽度与大地图一致" % label
	)
	_check(
		is_equal_approx(-panel.offset_bottom, WorldLogPanel.BOTTOM_MARGIN),
		"%s日志底边距与大地图一致" % label
	)
	var title := panel.find_child("WorldLogTitle", true, false) as Label
	var scroll := panel.find_child("WorldLogScroll", true, false) as ScrollContainer
	var collapsed := panel.find_child(
		"WorldLogCollapsedText", true, false
	) as Label
	_check(
		title != null and not title.visible
			and scroll != null and not scroll.visible
			and collapsed != null and collapsed.visible,
		"%s日志折叠态保留事件文本" % label
	)
	if collapsed != null:
		_check(
			collapsed.get_theme_font_size("font_size")
				== UiTheme.scaled_font_size(WorldLogPanel.COLLAPSED_FONT_SIZE),
			"%s日志折叠字体与大地图一致" % label
		)
		_check(
			collapsed.get_theme_color("font_color")
				== WorldLogPanel.TONE_NEUTRAL_COLOR,
			"%s日志事件颜色与大地图一致" % label
		)
	var all_ignore: bool = true
	for node: Node in panel.find_children("*", "Control", true, false):
		var control := node as Control
		if control != null and control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			all_ignore = false
			break
	_check(all_ignore, "%s日志所有子控件都不拦截鼠标" % label)

	var entry_text: String = "%s只读日志测试" % label
	_context.world_log_manager.add_event(WorldLogEntry.EventType.OTHER, entry_text)
	await get_tree().process_frame
	_check(
		panel.get_collapsed_text().contains(entry_text),
		"%s日志继续接收数据并显示最新文本" % label
	)


func _walk_to_castle_top(castle: CastleScene, stair: CastleStair) -> void:
	castle.set_player_position(stair.get_base_center())
	var result: Dictionary = await _walk_and_record(
		castle, stair.up_direction, 180,
		func(point: Vector2) -> bool:
			return castle.get_wall_level() == SettlementSceneBase.WALL_LEVEL_TOP \
				and castle.is_position_on_wall_top(point)
	)
	_check(bool(result.get("reached", false)), "城墙顶部移动测试前成功登上城墙")


## 记录逐帧位置变化；任何传送都会表现为异常大的单帧位移。
func _walk_and_record(
	scene: SettlementSceneBase,
	direction: Vector2,
	frames: int,
	stop: Callable
) -> Dictionary:
	var last: Vector2 = scene.get_player_position()
	var max_step: float = 0.0
	var reached: bool = false
	scene.set_test_input(direction, true)
	for _index: int in range(frames):
		await get_tree().physics_frame
		var current: Vector2 = scene.get_player_position()
		max_step = maxf(max_step, current.distance_to(last))
		last = current
		if stop.is_valid() and bool(stop.call(current)):
			reached = true
			break
	scene.set_test_input(Vector2.ZERO, false)
	return {"reached": reached, "max_step": max_step}


# ---------------------------------------------------------------------------
# 角色整体排序检查
# ---------------------------------------------------------------------------


func _test_character_sort_groups(scene: SettlementSceneBase, label: String) -> void:
	scene.call("_update_character_sorting")
	var visuals: Array[UnitVisual] = []
	for child: Node in scene.get_children():
		if child is UnitVisual:
			visuals.append(child as UnitVisual)
	_check(visuals.size() >= 2, "%s存在多个角色参与整体排序" % label)
	var shadows_detached: bool = true
	var parts_inside: bool = true
	for visual: UnitVisual in visuals:
		if visual.get_detached_shadow_count() <= 0:
			shadows_detached = false
		for part_name_value: Variant in visual.get_parts().keys():
			var part_name: String = str(part_name_value)
			if part_name == "FootShadow" or part_name == "MountShadow":
				continue
			var part: Sprite2D = visual.get_part(part_name)
			if part == null or not visual.is_ancestor_of(part):
				parts_inside = false
	_check(shadows_detached, "%s所有角色影子均独立于角色整体" % label)
	_check(parts_inside, "%s所有非影子部件仍属于角色整体" % label)

	visuals.sort_custom(_visual_sort_before)
	var bands_monotonic: bool = true
	for index: int in range(1, visuals.size()):
		if visuals[index].z_index <= visuals[index - 1].z_index:
			bands_monotonic = false
	_check(bands_monotonic, "%s角色 z 波段严格按脚底 Y 递增" % label)
	var ordering_ok: bool = true
	for index: int in range(1, visuals.size()):
		if not _all_visual_parts_above(visuals[index], visuals[index - 1]):
			ordering_ok = false
	_check(ordering_ok, "%s相邻角色全部非影子部件整体遮挡" % label)


func _visual_sort_before(a: UnitVisual, b: UnitVisual) -> bool:
	if not is_equal_approx(a.position.y, b.position.y):
		return a.position.y < b.position.y
	return String(a.name) < String(b.name)


func _all_visual_parts_above(above: UnitVisual, below: UnitVisual) -> bool:
	for above_part_value: Variant in above.get_parts().keys():
		var above_part: String = str(above_part_value)
		if above_part == "FootShadow" or above_part == "MountShadow":
			continue
		for below_part_value: Variant in below.get_parts().keys():
			var below_part: String = str(below_part_value)
			if below_part == "FootShadow" or below_part == "MountShadow":
				continue
			if _visual_part_canvas_z(above, above_part) \
					<= _visual_part_canvas_z(below, below_part):
				return false
	return true


func _visual_part_canvas_z(visual: UnitVisual, part_name: String) -> int:
	return visual.z_index + visual.get_part_effective_z(part_name)


# ---------------------------------------------------------------------------
# 城镇
# ---------------------------------------------------------------------------


func _test_town() -> void:
	GameManager.current_settlement_id = _town_data.settlement_id
	var garrison_before: Array[String] = _context.garrison_manager.get_garrison_unit_ids(
		_town_data.settlement_id
	)
	var units_before: int = _context.unit_manager.get_all_units().size()
	var packed := load(SceneManager.TOWN_SCENE) as PackedScene
	var town := packed.instantiate() as TownScene
	_check(town != null, "实例化城镇场景")
	if town == null:
		return
	add_child(town)
	await get_tree().process_frame
	await get_tree().process_frame

	var event_banner := town.find_child(
		"ImportantEventBanner", true, false
	) as ImportantEventBanner
	_check(event_banner != null, "城镇场景挂载重要事件 TIPS")

	await _test_small_scene_log(town, "城镇")
	_check(town.get_settlement_name() == _town_data.display_name,
		"城镇名称来自地点数据")
	_check(town.world_size.x >= 2600.0 and town.world_size.y >= 1800.0,
		"城镇外围空间扩大")
	_check(town.exit_zone.position.y >= 1700.0, "城镇出口位于外围空地边缘")
	_check(town.get_walls().size() == 5, "城镇有完整一圈城墙（城门留洞）")
	_check(town.get_towers().size() == 4, "城镇四角各一座塔楼")
	_check(town.get_stairs().size() == 2, "城镇城墙有两处可用楼梯")
	_check(town.get_gate() != null and town.get_gate().is_open(),
		"和平状态城镇城门打开")
	_check(town.get_gate().can_pass(), "打开的城镇城门允许通行")

	# 进入场景不会创建/增加真实驻军。
	_check(
		_context.garrison_manager.get_garrison_unit_ids(_town_data.settlement_id)
			== garrison_before,
		"进入城镇不增加真实驻军"
	)
	_check(_context.unit_manager.get_all_units().size() == units_before,
		"进入城镇不创建额外士兵单位")
	var real_count: int = _context.garrison_manager.get_garrison_count(
		_town_data.settlement_id
	)
	_check(real_count > 0, "城镇拥有真实驻军")
	_check(town.get_real_garrison_count() == real_count,
		"城镇守军人数对应真实驻军")
	_check(
		town.get_displayed_guard_count()
			== mini(real_count, TownScene.TOWN_GUARD_DISPLAY_LIMIT),
		"城镇守军展示数量受上限限制"
	)
	_check(town.get_displayed_guard_count() > 0, "城镇场景出现巡逻守军")
	var guard_visuals := town.get_guard_visuals()
	var all_dismounted: bool = true
	for visual: UnitVisual in guard_visuals:
		if visual != null and visual.is_mounted_visual():
			all_dismounted = false
	_check(all_dismounted, "城镇守军不显示骑乘状态")
	if not guard_visuals.is_empty():
		var patrol_visual: UnitVisual = guard_visuals[0]
		var start_position: Vector2 = patrol_visual.position
		await _wait_physics_frames(24)
		_check(patrol_visual.position.distance_to(start_position) > 0.5,
			"城镇守军执行巡逻/待机表现")

	_check(town.get_citizen_count() == TownScene.CITIZEN_COUNT,
		"生成市民 NPC 表现")
	var citizen_visuals: Array = town.get_citizen_visuals()
	if not citizen_visuals.is_empty():
		var citizen_unit: UnitData = (citizen_visuals[0] as UnitVisual).unit_data
		_check(
			citizen_unit != null
				and UnitAppearance.get_tabard_variant(citizen_unit) == "VILLAGER"
				and not UnitAppearance.get_texture_path(
					citizen_unit, "tabard_texture_path"
				).is_empty(),
			"城镇市民使用村民罩袍"
		)
	_check(town.find_child("TownMerchantVisual", true, false) != null,
		"存在商人 NPC")
	_check(town.find_child("TownSlaveTraderVisual", true, false) != null,
		"存在奴隶贩子 NPC")

	# 城门通行与城墙阻挡。
	town.set_player_position(Vector2(1300.0, 1360.0))
	town.set_test_input(Vector2.UP, true)
	await _wait_physics_frames(80)
	town.set_test_input(Vector2.ZERO, false)
	_check(town.get_player_position().y < 1244.0,
		"玩家可通过城门进入城镇")

	town.set_player_position(Vector2(800.0, 1360.0))
	town.set_test_input(Vector2.UP, true)
	await _wait_physics_frames(60)
	town.set_test_input(Vector2.ZERO, false)
	_check(town.get_player_position().y >= 1310.0,
		"玩家不能从城墙其他位置穿入城镇")

	# 城镇楼梯：连续上下城；楼梯之外的墙段仍阻挡；城外不能从开口进入。
	await _test_town_stairs(town)
	_test_character_sort_groups(town, "城镇")

	# 摊位只有柜台阻挡，顶棚区域可正常通行。
	var solids: Array[Rect2] = town.call("_solid_rects")
	_check(not bool(town.call("_position_blocked", Vector2(1525.0, 775.0), solids)),
		"摊位顶棚区域不再阻挡玩家")
	_check(bool(town.call("_position_blocked", Vector2(1525.0, 800.0), solids)),
		"摊位柜台仍保持合理阻挡")
	# 水池碰撞贴合实际池沿。
	_check(bool(town.call("_position_blocked", Vector2(1300.0, 630.0), solids)),
		"水池中心仍然阻挡")
	_check(not bool(town.call("_position_blocked", Vector2(1300.0, 540.0), solids)),
		"水池上方原过大的碰撞范围已缩小")
	# 大型建筑仍然阻挡。
	_check(bool(town.call("_position_blocked", Vector2(630.0, 700.0), solids)),
		"大型建筑仍保持阻挡")

	# 距离不足时不打开对话。
	town.set_player_position(Vector2(1300.0, 1180.0))
	_check(not town.try_talk_merchant(), "距离商人过远时不打开对话")
	_check(town.get_status_text().contains("距离太远"), "显示距离太远提示")

	# 接近商人 → 对话 → 打开现有市场。
	town.set_player_position(TownScene.MERCHANT_POSITION + Vector2(0.0, 90.0))
	var saved_house_id: String = _context.player_house_id
	_context.player_house_id = ""
	var merchant_data := _town_data.town_merchant
	_check(merchant_data != null, "城镇存在商人数据")
	if merchant_data != null:
		_check(
			not _context.character_discovery_manager.is_discovered(
				merchant_data.notable_id
			),
			"商人对话前尚未被发现"
		)
	_check(town.try_talk_merchant(), "接近商人后打开对话")
	_check(town.is_dialogue_open(), "商人对话已打开")
	if merchant_data != null:
		_check(
			_context.character_discovery_manager.is_discovered(
				merchant_data.notable_id
			),
			"商人对话后发现商人"
		)
		_check(
			event_banner != null
				and event_banner.get_display_text() == "发现新人物！",
			"商人首次对话显示发现 TIPS"
		)
		_check(
			_log_has_text(
				"你新结识了%s的商人%s"
					% [_town_data.display_name, merchant_data.display_name]
			),
			"首次发现写入商人身份日志"
		)
	var merchant_text := town.find_child(
		"SettlementDialogueTextLabel", true, false
	) as Label
	var merchant_identity := town.find_child(
		"SettlementDialogueIdentityLabel", true, false
	) as Label
	var merchant_portrait := town.find_child(
		"SettlementDialoguePortrait", true, false
	) as EncounterPortrait
	_check(
		merchant_text != null and merchant_text.text == "你好，要买些什么吗",
		"玩家家族不统治该镇时商人使用普通招呼"
	)
	_check(
		merchant_identity != null
			and merchant_identity.text == "%s的商人" % _town_data.display_name,
		"商人对话显示身份介绍"
	)
	_check(
		merchant_portrait != null and merchant_portrait.has_leader_visual(),
		"商人对话显示当前 NPC 人物贴图"
	)
	_check(
		merchant_portrait != null
			and is_equal_approx(merchant_portrait.get_content_offset_y(), -100.0),
		"商人对话人物贴图上移 40 像素"
	)
	if not _town_data.owner_house_id.is_empty():
		_context.player_house_id = _town_data.owner_house_id
		town.call("_close_dialogue")
		_check(town.try_talk_merchant(), "统治家族可再次打开商人对话")
		_check(
			merchant_text != null
				and merchant_text.text == "大人，我是%s的商人，有何吩咐"
					% _town_data.display_name,
			"玩家家族统治该镇时商人使用专属招呼"
		)
	_context.player_house_id = saved_house_id
	town.call("_close_dialogue")
	town.call("_open_market")
	_check(town.is_market_open(), "商人打开城镇市场")
	var market_panel := town.get_market_panel()
	_check(
		market_panel != null
			and market_panel.get_settlement_id() == _town_data.settlement_id,
		"市场使用当前城镇的真实数据"
	)
	if market_panel != null:
		market_panel.close()
	await get_tree().process_frame
	_check(not town.is_market_open(), "市场关闭后恢复场景")

	# 铁匠对话：普通招呼、身份行与人物贴图；统治家族切换专属招呼。
	town.set_player_position(TownScene.BLACKSMITH_POSITION + Vector2(0.0, 90.0))
	_context.player_house_id = ""
	var blacksmith_data := _town_data.town_blacksmith
	_check(blacksmith_data != null, "城镇存在铁匠数据")
	if blacksmith_data != null:
		_check(
			not _context.character_discovery_manager.is_discovered(
				blacksmith_data.notable_id
			),
			"铁匠对话前尚未被发现"
		)
	_check(town.try_talk_blacksmith(), "接近铁匠后打开对话")
	if blacksmith_data != null:
		_check(
			_context.character_discovery_manager.is_discovered(
				blacksmith_data.notable_id
			),
			"铁匠对话后发现铁匠"
		)
		_check(
			_log_has_text(
				"你新结识了%s的铁匠%s"
					% [_town_data.display_name, blacksmith_data.display_name]
			),
			"首次发现写入铁匠身份日志"
		)
	var smith_text := town.find_child(
		"SettlementDialogueTextLabel", true, false
	) as Label
	var smith_identity := town.find_child(
		"SettlementDialogueIdentityLabel", true, false
	) as Label
	var smith_portrait := town.find_child(
		"SettlementDialoguePortrait", true, false
	) as EncounterPortrait
	_check(
		smith_text != null and smith_text.text == "你好，来找我做什么",
		"玩家家族不统治该镇时铁匠使用普通招呼"
	)
	_check(
		smith_identity != null
			and smith_identity.text == "%s的铁匠" % _town_data.display_name,
		"铁匠对话显示身份介绍"
	)
	_check(
		smith_portrait != null and smith_portrait.has_leader_visual(),
		"铁匠对话显示当前 NPC 人物贴图"
	)
	_check(
		smith_portrait != null
			and is_equal_approx(smith_portrait.get_content_offset_y(), -100.0),
		"铁匠对话人物贴图上移 40 像素"
	)
	if not _town_data.owner_house_id.is_empty():
		_context.player_house_id = _town_data.owner_house_id
		town.call("_close_dialogue")
		_check(town.try_talk_blacksmith(), "统治家族可再次打开铁匠对话")
		_check(
			smith_text != null
				and smith_text.text == "大人，我是%s的铁匠，有何吩咐"
					% _town_data.display_name,
			"玩家家族统治该镇时铁匠使用专属招呼"
		)
	_context.player_house_id = saved_house_id
	town.call("_close_dialogue")

	# 接近奴隶贩子 → 复用现有俘虏出售界面。
	town.set_player_position(TownScene.SLAVE_TRADER_POSITION + Vector2(0.0, 90.0))
	_check(town.try_talk_slave_trader(), "接近奴隶贩子后打开对话")
	_check(town.is_dialogue_open(), "奴隶贩子对话已打开")
	var slave_portrait := town.find_child(
		"SettlementDialoguePortrait", true, false
	) as EncounterPortrait
	_check(
		slave_portrait != null
			and is_equal_approx(slave_portrait.get_content_offset_y(), -100.0),
		"奴隶贩子对话人物贴图上移 40 像素"
	)
	town.call("_close_dialogue")
	town.call("_open_slave_trade")
	_check(town.is_slave_trade_open(), "奴隶贩子打开现有俘虏系统")
	var tavern_panel := town.get_tavern_panel()
	_check(
		tavern_panel != null
			and tavern_panel.get_settlement_id() == _town_data.settlement_id
			and tavern_panel.is_sale_only(),
		"俘虏出售复用现有酒馆出售视图"
	)
	if tavern_panel != null:
		tavern_panel.close()
	await get_tree().process_frame

	# 建筑阻挡：从建筑下方向上走不能穿入建筑。
	town.set_player_position(Vector2(630.0, 850.0))
	town.set_test_input(Vector2.UP, true)
	await _wait_physics_frames(40)
	town.set_test_input(Vector2.ZERO, false)
	_check(town.get_player_position().y >= 830.0, "玩家不能穿入建筑")

	# 四边出口：同一倒计时；城墙/城门不是出口；离开即取消。
	_check(town.is_inside_exit_area(Vector2(10.0, 900.0)), "城镇左边缘是出口")
	_check(town.is_inside_exit_area(Vector2(town.world_size.x - 10.0, 900.0)),
		"城镇右边缘是出口")
	_check(town.is_inside_exit_area(Vector2(1300.0, 10.0)), "城镇上边缘是出口")
	_check(town.is_inside_exit_area(town.exit_zone.get_center()),
		"城镇旧道路出口仍属于下边缘")
	_check(not town.is_inside_exit_area(town.get_gate().rect.get_center()),
		"城镇城门不是出口")
	_check(not town.is_inside_exit_area(Vector2(800.0, 1300.0)),
		"城镇城墙不是出口")
	town.set_auto_return_enabled(false)
	town.set_player_position(Vector2(1300.0, 10.0))
	town.advance_exit_countdown(1.0)
	_check(town.get_exit_countdown() > 0.5, "城镇上边缘开始离开倒计时")
	town.set_player_position(Vector2(1300.0, 900.0))
	town.advance_exit_countdown(0.1)
	_check(town.get_exit_countdown() == 0.0, "离开城镇边缘立即取消倒计时")
	_check(not town.is_returning_to_world(), "取消后不触发返回大地图")
	town.set_player_position(Vector2(1300.0, town.world_size.y - 10.0))
	town.advance_exit_countdown(SettlementSceneBase.EXIT_COUNTDOWN_SECONDS + 0.1)
	_check(town.is_returning_to_world(), "停留在城镇下边缘触发返回大地图")
	town.queue_free()
	await get_tree().process_frame


## 真实驻军为空时，场景不得生成虚假守军。
func _test_empty_town_garrison() -> void:
	var saved_ids: Array[String] = _town_data.garrison_unit_ids.duplicate()
	_town_data.garrison_unit_ids = []
	GameManager.current_settlement_id = _town_data.settlement_id
	var packed := load(SceneManager.TOWN_SCENE) as PackedScene
	var town := packed.instantiate() as TownScene
	add_child(town)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(town.get_real_garrison_count() == 0, "无驻军城镇不生成真实守军")
	_check(town.get_displayed_guard_count() == 0, "无驻军城镇不生成虚假守军")
	town.queue_free()
	await get_tree().process_frame
	_town_data.garrison_unit_ids = saved_ids


# ---------------------------------------------------------------------------
# 工具
# ---------------------------------------------------------------------------


func _log_has_text(needle: String) -> bool:
	if _context == null:
		return false
	for entry: WorldLogEntry in _context.world_log_manager.get_entries():
		if entry != null and entry.text.contains(needle):
			return true
	return false


func _find_settlement(type: SettlementData.SettlementType) -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement.settlement_type == type:
			return settlement
	return null


## 优先选择驻军中含骑兵的城堡，用于验证下马表现。
func _find_castle_for_guard_test() -> SettlementData:
	var fallback: SettlementData = null
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement.settlement_type != SettlementData.SettlementType.CASTLE:
			continue
		if fallback == null:
			fallback = settlement
		for unit: UnitData in _context.garrison_manager.get_garrison_units(
			settlement.settlement_id
		):
			if unit != null and unit.is_mounted:
				return settlement
	return fallback


func _wait_physics_frames(count: int) -> void:
	for _index: int in range(count):
		await get_tree().physics_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[settlement_scenes] OK: %s" % message)
	else:
		_failed = true
		push_error("[settlement_scenes] FAIL: %s" % message)


func _cleanup() -> void:
	GameManager.world_context = null
	GameManager.player_party_id = ""
	GameManager.current_settlement_id = ""
	TimeManager.clear_pauses()
	if _context != null and is_instance_valid(_context):
		_context.queue_free()
