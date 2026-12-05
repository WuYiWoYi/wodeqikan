extends Node
## 主地图信息栏与建筑信息面板交互测试。
## 覆盖：左上角生命值/荣誉/金币/移速/食物/草料实时显示与 ALT 明细、
##        村庄/城堡/城镇建筑面板打开时仍可使用百科/部队/背包/事件，
##        但世界时间控制保持禁用；关闭覆盖层不破坏建筑面板与暂停状态。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/main_map_info_test.tscn

const DayNightOverlayScript = preload(
	"res://Scripts/UI/WorldMap/day_night_overlay.gd"
)

var _failed: bool = false
var _context: WorldContext = null
var _map: Node = null
var _party: PartyData = null
var _settlement_panel: PanelContainer = null
var _encyclopedia_panel: PanelContainer = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[main_map_info] 测试失败")
		get_tree().quit(1)
	else:
		print("[main_map_info] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)

	_context = WorldContext.new()
	_context.name = "MainMapInfoTestContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id
	_party = _context.get_player_party()

	var packed := load("res://Scenes/WorldMap/world_map.tscn") as PackedScene
	_map = packed.instantiate()
	add_child(_map)
	await get_tree().process_frame
	await get_tree().process_frame

	_settlement_panel = _map.find_child("SettlementPanel", true, false) as PanelContainer
	_encyclopedia_panel = _map.find_child(
		"EncyclopediaPanel", true, false
	) as PanelContainer
	_check(_party != null and _settlement_panel != null, "找到玩家部队与地点面板")
	if _party == null or _settlement_panel == null:
		return

	await _test_time_centered()
	_test_top_info_icon_scale()
	await _test_player_info_panel()
	await _test_day_night_clock()
	await _test_money_display_and_tooltip()
	await _test_speed_display_and_tooltip()
	await _test_troop_display_and_tooltip()
	await _test_food_and_fodder_display_and_tooltip()
	await _test_vision_display_and_tooltip()
	await _test_settings_entry_and_esc()
	await _test_save_and_quit_failure_keeps_game()
	await _test_save_and_return_to_menu_failure_keeps_game()
	_test_building_panel_ui_permissions()


func _test_time_centered() -> void:
	# 无头模式启动时视口可能只有 64×64；按项目目标分辨率验证顶栏布局。
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	await get_tree().process_frame
	var time_label := _map.find_child("WorldTimeLabel", true, false) as Label
	var clock := _map.find_child("DayNightClock", true, false) as Control
	var top_bar := _map.find_child("TopBar", true, false) as Control
	var right := _map.find_child("TopBarRight", true, false) as Control
	var time_controls := _map.find_child("TimeControls", true, false) as Control
	var pause_tip := _map.find_child("WorldPausedTip", true, false) as Control
	var top_info_panel := _map.find_child("TopInfoPanel", true, false) as Control
	_check(
		time_label != null and clock != null and top_bar != null
			and right != null and time_controls != null and pause_tip != null
			and top_info_panel != null,
		"顶栏、时间控制、暂停提示与状态面板均存在"
	)
	if time_label == null or clock == null or top_bar == null \
			or right == null or time_controls == null or pause_tip == null \
			or top_info_panel == null:
		return
	var clock_rect := clock.get_global_rect()
	var viewport_center_x: float = _map.get_viewport_rect().size.x * 0.5
	_check(
		absf(clock_rect.size.x - clock_rect.size.y) <= 0.5,
		"昼夜窗口为正方形（%.1f×%.1f）" % [clock_rect.size.x, clock_rect.size.y]
	)
	_check(
		absf(clock_rect.get_center().x - viewport_center_x) <= 2.0,
		"昼夜窗口位于顶栏水平中心（%.1f vs %.1f）" % [
			clock_rect.get_center().x, viewport_center_x
		]
	)
	_check(
		clock_rect.position.y >= top_bar.get_global_rect().position.y - 0.5
			and clock_rect.end.y <= top_bar.get_global_rect().end.y + 0.5,
		"昼夜窗口完整位于顶栏内"
	)
	_check(clock.clip_contents, "昼夜窗口裁切超出遮罩的美术")
	_check(
		clock.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"昼夜美术使用最近邻采样"
	)
	_check(
		time_label.get_global_rect().end.x <= clock_rect.position.x,
		"世界时间位于昼夜窗口左侧且不重叠"
	)
	_check(
		clock_rect.end.x <= right.get_global_rect().position.x,
		"昼夜窗口不与右侧功能入口重叠"
	)
	var info_rect := top_info_panel.get_global_rect()
	_check(
		info_rect.position.y >= 0.0 and info_rect.position.y <= 12.0,
		"左上角状态面板紧贴屏幕顶部（y=%.1f）" % info_rect.position.y
	)
	_check(
		info_rect.position.x >= 0.0
			and info_rect.end.x <= _map.get_viewport_rect().size.x
			and info_rect.end.y <= _map.get_viewport_rect().size.y,
		"状态面板未被窗口边缘裁切"
	)

	# 时间控制：世界时间下方、暂停提示上方，整体水平居中。
	var controls_rect := time_controls.get_global_rect()
	_check(
		absf(controls_rect.get_center().x - viewport_center_x) <= 2.0,
		"时间控制按钮整体位于屏幕水平中心"
	)
	_check(
		controls_rect.position.y >= top_bar.get_global_rect().end.y,
		"时间控制按钮位于世界时间顶栏下方"
	)
	_check(
		controls_rect.end.y <= pause_tip.get_global_rect().position.y,
		"时间控制按钮位于暂停提示上方"
	)
	_check(
		top_info_panel.get_global_rect().end.x <= controls_rect.position.x
			and top_info_panel.get_global_rect().end.x
				<= pause_tip.get_global_rect().position.x,
		"左上角状态面板不与居中时间控制/暂停提示重叠"
	)
	# 三个时间按钮放大后仍保持原垂直中心（原 30 高、顶部 54）。
	_check(
		absf(controls_rect.get_center().y - 69.0) <= 0.5,
		"时间控制按钮组保持原垂直居中位置（中心 y=%.1f）"
			% controls_rect.get_center().y
	)
	for node_name: String in ["PauseButton", "SpeedOneButton", "SpeedTwoButton"]:
		var time_button := _map.find_child(node_name, true, false) as Button
		_check(
			time_button != null
				and time_button.custom_minimum_size.x >= 64.0
				and time_button.custom_minimum_size.y >= 34.0,
			"%s 尺寸已增大" % node_name
		)
	# 右上角功能入口同步放大，且彼此不重叠、不超出视口。
	var previous_end: float = -INF
	for node_name: String in [
		"EventCenterButton", "PartyButton", "FamilyButton", "KingdomButton",
		"InventoryButton", "EncyclopediaButton", "SettingsButton",
	]:
		var top_button := _map.find_child(node_name, true, false) as Button
		_check(
			top_button != null
				and top_button.custom_minimum_size.x >= 64.0
				and top_button.custom_minimum_size.y >= 34.0,
			"右上角 %s 尺寸已增大" % node_name
		)
		if top_button == null:
			continue
		var button_rect := top_button.get_global_rect()
		_check(
			button_rect.position.x >= previous_end - 0.5,
			"右上角 %s 不与前一按钮重叠" % node_name
		)
		_check(
			button_rect.end.x <= _map.get_viewport_rect().size.x + 0.5
				and button_rect.size.x > 0.0 and button_rect.size.y > 0.0,
			"右上角 %s 完整显示且不被裁切" % node_name
		)
		previous_end = button_rect.end.x

	# 1280 宽度：紧凑状态图标仍不与居中窗口/时间控制重叠。
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	await get_tree().process_frame
	clock_rect = clock.get_global_rect()
	controls_rect = time_controls.get_global_rect()
	_check(
		absf(
			clock_rect.get_center().x - _map.get_viewport_rect().size.x * 0.5
		) <= 2.0,
		"1280 宽度下昼夜窗口仍居中"
	)
	_check(
		absf(
			controls_rect.get_center().x - _map.get_viewport_rect().size.x * 0.5
		) <= 2.0,
		"1280 宽度下时间控制仍居中"
	)
	_check(
		time_label.get_global_rect().end.x <= clock_rect.position.x,
		"1280 宽度下时间不覆盖昼夜窗口"
	)
	_check(
		clock_rect.end.x <= right.get_global_rect().position.x,
		"1280 宽度下昼夜窗口不与右侧入口重叠"
	)
	_check(
		right.get_global_rect().size.x >= 400.0,
		"1280 宽度下右侧入口保持可容纳的宽度"
	)
	_check(
		top_info_panel.get_global_rect().end.x <= controls_rect.position.x,
		"1280 宽度下状态面板不与时间控制重叠"
	)
	_check(
		top_info_panel.get_global_rect().size.x > 0.0
			and top_info_panel.get_global_rect().size.y > 0.0,
		"1280 宽度下状态面板保持有效尺寸"
	)
	_check(
		top_info_panel.get_global_rect().position.y <= 12.0
			and top_info_panel.get_global_rect().end.y
				<= _map.get_viewport_rect().size.y,
		"1280 宽度下状态面板仍紧贴顶部且未被裁切"
	)
	var compact_icon := _map.find_child(
		"PlayerHpLabelIcon", true, false
	) as TextureRect
	_check(
		compact_icon != null
			and compact_icon.custom_minimum_size.is_equal_approx(
				Vector2(30.0, 30.0)
			),
		"1280 宽度下状态图标自动压缩为 30×30"
	)
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	await get_tree().process_frame


func _test_top_info_icon_scale() -> void:
	var panel := _map.find_child("TopInfoPanel", true, false) as Control
	for icon_name: String in [
		"MoneyLabelIcon", "PartySizeLabelIcon", "PartySpeedLabelIcon",
		"VisionLabelIcon", "FoodLabelIcon", "FodderLabelIcon",
		"PlayerPrestigeLabelIcon", "PlayerHpLabelIcon",
	]:
		var icon := _map.find_child(icon_name, true, false) as TextureRect
		_check(icon != null, "%s 存在" % icon_name)
		if icon == null:
			continue
		_check(
			icon.custom_minimum_size.is_equal_approx(Vector2(40.0, 40.0)),
			"%s 宽屏美术尺寸为 40×40" % icon_name
		)
		_check(
			icon.size.x >= 40.0 and icon.size.y >= 40.0,
			"%s 实际布局尺寸不小于 40×40" % icon_name
		)
		_check(
			icon.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
			"%s 保持等比缩放" % icon_name
		)
		_check(
			icon.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
			"%s 保持最近邻采样" % icon_name
		)
		if panel != null:
			_check(
				panel.get_global_rect().encloses(icon.get_global_rect()),
				"%s 完整位于左上角状态面板内，不被裁切" % icon_name
			)


## 左上角玩家状态：两行四列，第一行金币/士兵/移速/视野，
## 第二行食物/草料/声望/生命；数值仍读取真实数据并即时刷新。
func _test_player_info_panel() -> void:
	var panel := _map.find_child("TopInfoPanel", true, false) as Control
	var grid := _map.find_child("TopInfoGrid", true, false) as GridContainer
	_check(panel != null and grid != null, "左上角两行状态面板存在")
	if panel == null or grid == null:
		return
	_check(grid.columns == 4, "状态区固定为四列，禁止第三行")
	var expected_order: Array[String] = [
		"MoneyLabelEntry", "PartySizeLabelEntry", "PartySpeedLabelEntry",
		"VisionLabelEntry", "FoodLabelEntry", "FodderLabelEntry",
		"PlayerPrestigeLabelEntry", "PlayerHpLabelEntry",
	]
	var row_tops: Array[float] = []
	for index: int in range(expected_order.size()):
		var entry_name: String = expected_order[index]
		var entry := _map.find_child(entry_name, true, false) as Control
		_check(entry != null, "%s 存在" % entry_name)
		if entry == null:
			continue
		_check(entry.get_parent() == grid, "%s 位于统一四列网格" % entry_name)
		_check(
			grid.get_children().find(entry) == index,
			"%s 顺序正确" % entry_name
		)
		_check(
			panel.get_global_rect().encloses(entry.get_global_rect()),
			"%s 完整位于状态面板内" % entry_name
		)
		var top: float = entry.get_global_rect().position.y
		var seen_row: bool = false
		for value: float in row_tops:
			if absf(value - top) <= 1.0:
				seen_row = true
				break
		if not seen_row:
			row_tops.append(top)
	_check(row_tops.size() == 2, "八项状态恰好排列为两行（实际 %d 行）" % row_tops.size())

	for icon_name: String in [
		"PlayerHpLabelIcon", "PlayerPrestigeLabelIcon", "VisionLabelIcon"
	]:
		var icon := _map.find_child(icon_name, true, false) as TextureRect
		_check(icon != null, "%s 存在" % icon_name)
		if icon == null:
			continue
		_check(icon.texture != null, "%s 加载现有美术" % icon_name)
		_check(
			icon.custom_minimum_size.is_equal_approx(Vector2(40.0, 40.0)),
			"%s 使用统一 40×40 尺寸" % icon_name
		)
		_check(
			icon.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
			"%s 保持等比缩放" % icon_name
		)
		_check(
			icon.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
			"%s 保持最近邻采样" % icon_name
		)
		_check(
			icon.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"%s 不拦截鼠标" % icon_name
		)

	var hp_label := _map.find_child("PlayerHpLabel", true, false) as Label
	var unit := _context.get_player_unit()
	_check(hp_label != null and unit != null, "玩家生命值节点与真实单位存在")
	if hp_label != null and unit != null:
		_check(
			hp_label.text == "%d/%d" % [unit.current_hp, unit.max_hp],
			"生命值只显示图标+数值，不再带“生命”文字"
		)

	var prestige_label := _map.find_child(
		"PlayerPrestigeLabel", true, false
	) as Label
	_check(prestige_label != null, "声望数值节点存在")
	if prestige_label == null:
		return
	_check(
		prestige_label.text == str(_context.get_player_prestige()),
		"声望显示玩家个人声望"
	)
	var before: int = _context.player_profile.prestige
	_context.player_profile.prestige = before + 7
	await get_tree().process_frame
	_check(
		prestige_label.text == str(before + 7),
		"声望变化后立即刷新，无需重开面板"
	)
	_context.player_profile.prestige = before
	await get_tree().process_frame


## 昼夜滚动只由世界时间换算：验证正午/黄昏/午夜/黎明、跨午夜连续、
## 暂停停住、2 倍速同步与读档恢复后的位置。
func _test_day_night_clock() -> void:
	var clock := _map.find_child("DayNightClock", true, false) as Control
	if clock == null:
		return
	var overlay := _map.get_day_night_overlay() as ColorRect
	_check(overlay != null, "大地图存在昼夜暗色遮罩")
	if overlay != null:
		_check(
			overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"昼夜遮罩不阻挡地图点击"
		)
	var original_seconds: float = TimeManager.world_elapsed_seconds
	var original_speed: float = TimeManager.get_base_world_speed()

	# 暂停状态下逐点核对映射，避免测试等待期间时间推进影响精度。
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	await _check_clock_at_hour(clock, 12.0, 0.0, "12:00 完整显示白天")
	await _check_clock_at_hour(clock, 18.0, 24.0, "18:00 处于昼夜交接")
	await _check_clock_at_hour(clock, 24.0, 48.0, "00:00 完整显示黑夜")
	await _check_clock_at_hour(clock, 30.0, 72.0, "06:00 处于夜昼交接")
	await _check_clock_at_hour(clock, 36.0, 0.0, "次日 12:00 回到白天")
	await _check_clock_at_hour(clock, 23.5, 46.0, "午夜前滚动位置连续")
	await _check_clock_at_hour(clock, 24.5, 50.0, "跨午夜后滚动位置连续")

	# 昼夜遮罩同样只读世界时间：白天透明、黄昏过渡、夜晚固定暗度。
	if overlay != null:
		TimeManager.restore_world_time(
			12.0 * TimeManager.REAL_SECONDS_PER_GAME_HOUR, TimeManager.SPEED_PAUSED
		)
		await get_tree().process_frame
		_check(is_zero_approx(overlay.get_night_alpha()), "白天大地图遮罩完全透明")
		TimeManager.restore_world_time(
			18.0 * TimeManager.REAL_SECONDS_PER_GAME_HOUR, TimeManager.SPEED_PAUSED
		)
		await get_tree().process_frame
		var dusk_alpha: float = overlay.get_night_alpha()
		_check(
			dusk_alpha > 0.0 and dusk_alpha < DayNightOverlayScript.NIGHT_MAX_ALPHA,
			"黄昏遮罩处于平滑过渡（%.2f）" % dusk_alpha
		)
		TimeManager.restore_world_time(
			22.0 * TimeManager.REAL_SECONDS_PER_GAME_HOUR, TimeManager.SPEED_PAUSED
		)
		await get_tree().process_frame
		_check(
			is_equal_approx(
				overlay.get_night_alpha(), DayNightOverlayScript.NIGHT_MAX_ALPHA
			),
			"夜晚遮罩达到固定暗度"
		)

	# 暂停：世界时间不推进时偏移保持不变。
	TimeManager.restore_world_time(
		18.0 * TimeManager.REAL_SECONDS_PER_GAME_HOUR, TimeManager.SPEED_PAUSED
	)
	await get_tree().process_frame
	var paused_offset: float = clock.get_texture_offset_pixels()
	var paused_seconds: float = TimeManager.world_elapsed_seconds
	await get_tree().create_timer(0.2).timeout
	_check(
		is_equal_approx(TimeManager.world_elapsed_seconds, paused_seconds)
			and is_equal_approx(clock.get_texture_offset_pixels(), paused_offset),
		"世界暂停时昼夜滚动停止"
	)

	# 2 倍速：偏移始终等于当前世界时间的换算值，没有独立累加误差。
	TimeManager.restore_world_time(
		12.0 * TimeManager.REAL_SECONDS_PER_GAME_HOUR, TimeManager.SPEED_DOUBLE
	)
	await get_tree().create_timer(0.2).timeout
	var expected_phase: float = _expected_clock_phase(TimeManager.world_elapsed_seconds)
	_check(
		absf(clock.get_scroll_phase() - expected_phase) <= 0.002,
		"2 倍速下昼夜位置与世界时间同步（%.4f vs %.4f）" % [
			clock.get_scroll_phase(), expected_phase
		]
	)

	# 读档：restore_world_time 走与读档相同的接口，位置立即刷新。
	TimeManager.restore_world_time(
		18.0 * TimeManager.REAL_SECONDS_PER_GAME_HOUR, TimeManager.SPEED_PAUSED
	)
	await get_tree().process_frame
	_check(
		absf(clock.get_texture_offset_pixels() - 24.0) <= 0.01,
		"读档恢复时间后昼夜位置立即更新"
	)

	TimeManager.restore_world_time(original_seconds, original_speed)
	TimeManager.clear_pauses()
	await get_tree().process_frame


func _check_clock_at_hour(
	clock: Control, hour: float, expected_offset: float, message: String
) -> void:
	TimeManager.restore_world_time(
		hour * TimeManager.REAL_SECONDS_PER_GAME_HOUR, TimeManager.SPEED_PAUSED
	)
	await get_tree().process_frame
	_check(
		absf(clock.get_texture_offset_pixels() - expected_offset) <= 0.01,
		"%s（偏移 %.2f/%.2f）" % [
			message, clock.get_texture_offset_pixels(), expected_offset
		]
	)


func _expected_clock_phase(total_seconds: float) -> float:
	var day_length: float = (
		TimeManager.HOURS_PER_DAY * TimeManager.REAL_SECONDS_PER_GAME_HOUR
	)
	return fposmod(fposmod(total_seconds / day_length, 1.0) - 0.5, 1.0)


func _test_money_display_and_tooltip() -> void:
	var money_label := _map.find_child("MoneyLabel", true, false) as Label
	_check(money_label != null, "顶栏显示金币")
	if money_label == null:
		return
	var gold: int = _context.player_profile.gold
	_check(
		money_label.text == str(gold),
		"金币只显示数值（%s）" % money_label.text
	)
	_check(not money_label.text.contains("金币"), "金币不再显示文字前缀")
	_check(_map.find_child("MoneyLabelIcon", true, false) != null, "金币图标存在")
	_check(
		_map.find_child("MoneyLabelEntry", true, false) != null,
		"金币图标与数值属于同一悬浮条目"
	)

	_context.player_profile.gold = gold - 123
	await get_tree().process_frame
	_check(
		money_label.text == str(gold - 123),
		"金币变化后实时更新"
	)
	_context.player_profile.gold = gold
	await get_tree().process_frame

	# 普通悬浮即显示余额与预计每日收入/支出/净收支；ALT 追加分项明细。
	_map.call("set_top_info_hover_for_test", "MoneyLabel", true)
	var normal_text := str(_map.call("get_top_info_tooltip_text"))
	_check(normal_text.contains("金币："), "金币悬浮显示当前余额")
	_check(normal_text.contains("预计每日收入"), "金币悬浮显示每日收入")
	_check(normal_text.contains("预计每日支出"), "金币悬浮显示每日支出")
	_check(normal_text.contains("预计净收支"), "金币悬浮显示净收支")
	_check(
		normal_text.contains("按住 ALT 查看详细信息"),
		"金币普通提示显示 ALT 操作说明"
	)
	_check(bool(_map.call("is_top_info_tooltip_visible")), "金币提示正常显示")
	_map.call("set_alt_detail_active", true)
	await get_tree().process_frame
	var alt_text := str(_map.call("get_top_info_tooltip_text"))
	_check(
		not alt_text.contains("按住 ALT 查看详细信息"),
		"ALT 金币提示隐藏操作说明"
	)
	_check(alt_text.contains("预计每日收入"), "ALT 金币提示显示每日收入")
	_check(alt_text.contains("预计每日支出"), "ALT 金币提示显示每日支出")
	_check(alt_text.contains("预计净收支"), "ALT 金币提示显示净收支")
	_map.call("set_alt_detail_active", false)
	await get_tree().process_frame
	var restored_text := str(_map.call("get_top_info_tooltip_text"))
	_check(
		restored_text.contains("金币：")
		and restored_text.contains("预计每日收入"),
		"松开 ALT 仍保留金币收支概览"
	)
	_map.call("set_top_info_hover_for_test", "MoneyLabel", false)
	_check(not bool(_map.call("is_top_info_tooltip_visible")), "移出金币后关闭提示")


func _test_speed_display_and_tooltip() -> void:
	var speed_label := _map.find_child("PartySpeedLabel", true, false) as Label
	_check(speed_label != null, "顶栏显示部队移速")
	if speed_label == null:
		return
	var effective: float = _context.world_map_manager.get_effective_movement_speed(_party)
	_check(
		speed_label.text == "%.1f" % effective,
		"移速只显示数值（%s）" % speed_label.text
	)
	_check(not speed_label.text.contains("移速"), "移速不再显示文字前缀")
	_check(
		_map.find_child("PartySpeedLabelIcon", true, false) != null,
		"移速图标存在"
	)
	_check(
		_map.find_child("PartySpeedLabelEntry", true, false) != null,
		"移速图标与数值属于同一悬浮条目"
	)

	# 旧字段 movement_speed 不再参与实际移速，修改它不应改变显示。
	_party.movement_speed += 10.0
	await get_tree().process_frame
	_check(
		speed_label.text == "%.1f" % effective,
		"旧基础速度字段不再改变实际移速"
	)
	_party.movement_speed -= 10.0
	await get_tree().process_frame

	_map.call("set_top_info_hover_for_test", "PartySpeedLabel", true)
	_check(bool(_map.call("is_top_info_tooltip_visible")), "移速悬浮显示提示")
	var normal_text := str(_map.call("get_top_info_tooltip_text"))
	_check(normal_text.contains("当前部队移速：%.1f" % effective), "普通悬浮显示当前移速")
	_check(not normal_text.contains("最终移速"), "普通悬浮不显示明细")

	_map.call("set_alt_detail_active", true)
	await get_tree().process_frame
	var alt_text := str(_map.call("get_top_info_tooltip_text"))
	_check(alt_text.contains("基础移速"), "ALT 显示基础移速")
	_check(
		not alt_text.contains("大地图移动系数"),
		"ALT 不再暴露内部大地图移动系数"
	)
	_check(
		alt_text.contains("最终部队移速：%.1f" % effective),
		"ALT 最终移速与移动结算一致"
	)
	var breakdown: Dictionary = _context.world_map_manager.get_movement_speed_breakdown(
		_party
	)
	for item_value: Variant in breakdown.get("items", []):
		if item_value is Dictionary:
			_check(
				alt_text.contains(str((item_value as Dictionary).get("label", ""))),
				"ALT 移速因素来自实际分解"
			)

	_map.call("set_alt_detail_active", false)
	await get_tree().process_frame
	_check(
		str(_map.call("get_top_info_tooltip_text")).contains("当前部队移速："),
		"松开 ALT 恢复移速简述"
	)
	_map.call("set_top_info_hover_for_test", "PartySpeedLabel", false)
	_check(not bool(_map.call("is_top_info_tooltip_visible")), "移出移速后关闭提示")


func _test_troop_display_and_tooltip() -> void:
	var troop_label := _map.find_child("PartySizeLabel", true, false) as Label
	_check(troop_label != null, "顶栏显示部队人数")
	if troop_label == null:
		return
	var counts: Dictionary = _expected_party_counts()
	_check(
		troop_label.text == str(int(counts["combat"])),
		"部队人数显示当前可战斗成员数（%s）" % troop_label.text
	)
	var player_icon := _map.call("get_party_icon", _party.party_id) as PartyIcon
	_check(
		player_icon != null
			and player_icon.get_count_text() == str(int(counts["combat"])),
		"地图部队标记人数与顶栏使用同一可战斗口径"
	)
	_check(
		_map.find_child("PartySizeLabelIcon", true, false) != null,
		"部队人数图标存在"
	)
	var entry := _map.find_child("PartySizeLabelEntry", true, false) as HBoxContainer
	_check(entry != null, "部队人数图标与数值属于同一悬浮条目")
	if entry != null:
		var icon := entry.get_node_or_null("PartySizeLabelIcon") as Control
		var value := entry.get_node_or_null("PartySizeLabel") as Control
		_check(
			entry.mouse_filter == Control.MOUSE_FILTER_STOP,
			"条目容器接收悬浮事件"
		)
		_check(
			icon != null and icon.mouse_filter == Control.MOUSE_FILTER_IGNORE
				and value != null and value.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"图标与数值共同由条目容器触发悬浮"
		)

	_map.call("set_top_info_hover_for_test", "PartySizeLabel", true)
	var tooltip := str(_map.call("get_top_info_tooltip_text"))
	_check(bool(_map.call("is_top_info_tooltip_visible")), "部队人数悬浮显示提示")
	_check(tooltip.contains("部队"), "部队提示包含标题")
	_check(
		tooltip.contains("可战斗人数 %d" % int(counts["combat"])),
		"部队提示显示可战斗人数"
	)
	_check(
		tooltip.contains("伤员 %d" % int(counts["wounded"])),
		"部队提示显示伤员"
	)
	_check(
		tooltip.contains("俘虏 %d" % int(counts["prisoners"])),
		"部队提示显示俘虏"
	)

	# 伤兵：真实成员列表不变，但顶栏展示人数按可战斗口径减少。
	var wounded_unit: UnitData = null
	for unit_id: String in _party.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit != null and unit.is_alive() and not unit.is_player_character:
			wounded_unit = unit
			break
	if wounded_unit != null:
		wounded_unit.mark_wounded()
		await get_tree().process_frame
		counts = _expected_party_counts()
		_check(
			troop_label.text == str(int(counts["combat"])),
			"出现伤员后顶栏展示人数减少"
		)
		_check(
			player_icon != null
				and player_icon.get_count_text() == str(int(counts["combat"])),
			"出现伤员后地图标记人数同步减少"
		)
		tooltip = str(_map.call("get_top_info_tooltip_text"))
		_check(
			tooltip.contains("可战斗人数 %d" % int(counts["combat"])),
			"伤员不计入可战斗人数"
		)
		_check(
			tooltip.contains("伤员 %d" % int(counts["wounded"])),
			"伤员数量实时更新"
		)

	# 俘虏：由真实部队俘虏列表统计，不混入成员人数。
	var base_unit := _context.unit_manager.get_unit(_party.member_unit_ids[0])
	var member_config: UnitConfig = null
	if wounded_unit != null:
		member_config = _context.unit_manager.get_unit_config(wounded_unit.config_id)
	elif base_unit != null:
		member_config = _context.unit_manager.get_unit_config(base_unit.config_id)
	var prisoner: UnitData = null
	if member_config != null:
		prisoner = _context.unit_manager.create_unit(
			member_config, _party.faction_id
		)
	if prisoner != null:
		_check(
			_context.party_manager.add_member(_party.party_id, prisoner.unit_id),
			"准备俘虏：先加入部队"
		)
		_context.party_manager.remove_member(_party.party_id, prisoner.unit_id)
		prisoner.mark_wounded()
		_check(
			_context.party_manager.add_prisoner(_party.party_id, prisoner.unit_id),
			"准备俘虏：加入玩家俘虏列表"
		)
		await get_tree().process_frame
		counts = _expected_party_counts()
		tooltip = str(_map.call("get_top_info_tooltip_text"))
		_check(
			tooltip.contains("俘虏 %d" % int(counts["prisoners"])),
			"俘虏数量来自真实俘虏列表"
		)
		_check(
			troop_label.text == str(int(counts["combat"])),
			"俘虏不计入顶栏展示人数"
		)
		_context.party_manager.remove_prisoner(_party.party_id, prisoner.unit_id)

	# 恢复准备数据，避免影响后续建筑面板测试。
	if wounded_unit != null:
		wounded_unit.current_hp = wounded_unit.max_hp
		wounded_unit.clamp_hp()
	await get_tree().process_frame
	_map.call("set_top_info_hover_for_test", "PartySizeLabel", false)
	_check(not bool(_map.call("is_top_info_tooltip_visible")), "移出部队人数后关闭提示")
	_check(
		troop_label.text == str(int(_expected_party_counts()["combat"])),
		"恢复后部队人数显示可战斗成员数"
	)


func _expected_party_counts() -> Dictionary:
	var combat: int = 0
	var wounded: int = 0
	for unit_id: String in _party.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit == null:
			continue
		if unit.is_alive():
			combat += 1
		elif unit.is_wounded():
			wounded += 1
	return {
		"combat": combat,
		"wounded": wounded,
		"prisoners": _party.prisoner_unit_ids.size(),
		"total": combat + wounded,
	}


## 食物/草料只读取 SupplyManager：图标+数量、普通悬浮剩余天数、
## ALT 明细与总量，并与真实背包变化同步。
func _test_food_and_fodder_display_and_tooltip() -> void:
	var supply := _context.supply_manager
	var status: Dictionary = supply.get_status(_party)
	var food_total: int = 0
	for item: Dictionary in supply.get_food_items(_party):
		food_total += int(item.get("count", 0))
	var food_label := _map.find_child("FoodLabel", true, false) as Label
	var fodder_label := _map.find_child("FodderLabel", true, false) as Label
	_check(
		food_label != null and fodder_label != null,
		"左上角信息栏显示食物与草料数量"
	)
	if food_label == null or fodder_label == null:
		return
	var daily_food: int = int(status.get("daily_bread_consumption", 0))
	var daily_fodder: int = int(status.get(
		"daily_fodder_consumption", 0
	))
	_check(
		food_label.text == _expected_supply_text(food_total, daily_food),
		"食物显示真实库存与预计可维持天数"
	)
	_check(
		fodder_label.text == _expected_supply_text(
			int(status.get("fodder_count", 0)), daily_fodder
		),
		"草料显示真实库存与预计可维持天数"
	)
	_check(
		_map.find_child("FoodLabelIcon", true, false) != null
			and _map.find_child("FodderLabelIcon", true, false) != null,
		"食物与草料使用现有物品图标"
	)

	_context.player_profile.add_item("bread", 5)
	await get_tree().process_frame
	_check(
		food_label.text == _expected_supply_text(food_total + 5, daily_food),
		"背包食物变化后库存与天数实时刷新"
	)
	_context.player_profile.remove_item("bread", 5)

	_context.player_profile.add_item("fodder", 5)
	await get_tree().process_frame
	_check(
		fodder_label.text == _expected_supply_text(
			int(status.get("fodder_count", 0)) + 5, daily_fodder
		),
		"草料库存变化后库存与天数实时刷新"
	)
	_context.player_profile.remove_item("fodder", 5)
	await get_tree().process_frame

	_map.call("set_top_info_hover_for_test", "FoodLabel", true)
	var food_normal := str(_map.call("get_top_info_tooltip_text"))
	var expected_food := "没有食物"
	if food_total > 0 and daily_food > 0:
		var days: int = int(floor(float(food_total) / float(daily_food)))
		expected_food = "还有%d天的食物" % days if days > 0 else "剩余不足1天的食物"
	elif food_total > 0:
		expected_food = "暂无食物消耗"
	_check(
		food_normal.contains(expected_food),
		"食物普通悬浮显示剩余天数（%s）" % food_normal
	)
	_map.call("set_alt_detail_active", true)
	await get_tree().process_frame
	var food_alt := str(_map.call("get_top_info_tooltip_text"))
	_check(food_alt.contains("总计 %d" % food_total), "ALT 食物提示显示总量")
	_check(
		food_alt.contains("每日消耗：%d" % daily_food),
		"ALT 食物提示显示每日消耗"
	)
	if food_total > 0:
		_check(food_alt.contains("面包"), "ALT 食物提示按物品名称展示")
	_map.call("set_alt_detail_active", false)
	_map.call("set_top_info_hover_for_test", "FoodLabel", false)
	await get_tree().process_frame

	var breakdown: Dictionary = supply.get_fodder_breakdown(_party)
	var fodder_daily_breakdown: int = int(
		breakdown.get("total_daily_consumption", 0)
	)
	_map.call("set_top_info_hover_for_test", "FodderLabel", true)
	var fodder_normal := str(_map.call("get_top_info_tooltip_text"))
	var expected_fodder := "没有草料"
	if int(status.get("fodder_count", 0)) > 0 and fodder_daily_breakdown > 0:
		var days: int = int(
			floor(float(status.get("fodder_count", 0)) / float(fodder_daily_breakdown))
		)
		expected_fodder = "还剩%d天的草料" % days if days > 0 \
			else "剩余不足1天的草料"
	elif int(status.get("fodder_count", 0)) > 0:
		expected_fodder = "暂无草料消耗"
	_check(
		fodder_normal.contains(expected_fodder),
		"草料普通悬浮显示剩余天数（%s）" % fodder_normal
	)
	_map.call("set_alt_detail_active", true)
	await get_tree().process_frame
	var fodder_alt := str(_map.call("get_top_info_tooltip_text"))
	_check(fodder_alt.contains("草料："), "ALT 草料提示显示总量")
	_check(
		fodder_alt.contains("每日消耗 %d" % fodder_daily_breakdown),
		"ALT 草料提示显示每日总消耗"
	)
	_map.call("set_alt_detail_active", false)
	_map.call("set_top_info_hover_for_test", "FodderLabel", false)
	await get_tree().process_frame
	_check(not bool(_map.call("is_top_info_tooltip_visible")), "移出后关闭食物/草料提示")


## 视野：状态项数值、普通/ALT Tooltip、圆形边界显隐与跟随。
func _test_vision_display_and_tooltip() -> void:
	var vision_label := _map.find_child("VisionLabel", true, false) as Label
	_check(vision_label != null, "顶栏显示视野范围")
	if vision_label == null:
		return
	var radius: float = float(_map.call("get_observation_radius"))
	_check(
		is_equal_approx(radius, 600.0),
		"玩家实际观测半径已扩大为 600（原 300 的 2 倍）"
	)
	_check(
		vision_label.text == str(int(round(radius))),
		"视野状态项显示最终观测半径（%s）" % vision_label.text
	)
	var breakdown: Dictionary = _map.call("get_player_vision_breakdown")
	_check(
		is_equal_approx(float(breakdown.get("base", 0.0)), 600.0)
			and is_equal_approx(float(breakdown.get("scout", 0.0)), 0.0)
			and is_equal_approx(float(breakdown.get("total", 0.0)), 600.0),
		"视野分解：基础 600 + 斥候 0 = 总计 600"
	)

	_map.call("set_top_info_hover_for_test", "VisionLabel", true)
	var normal_text := str(_map.call("get_top_info_tooltip_text"))
	_check(
		normal_text.contains("视野范围：%d" % int(round(radius))),
		"视野普通悬浮显示当前实际视野"
	)
	_check(
		normal_text.contains("按住 ALT 查看详细信息"),
		"视野普通悬浮显示 ALT 操作说明"
	)
	_check(bool(_map.call("is_top_info_tooltip_visible")), "视野提示正常显示")
	_check(bool(_map.call("is_vision_circle_visible")), "悬浮视野 UI 时显示圆形边界")
	var indicator: Node2D = _map.get("_vision_radius_indicator")
	_check(
		indicator != null and is_equal_approx(float(indicator.position.x), _party.world_position.x)
			and is_equal_approx(float(indicator.position.y), _party.world_position.y),
		"圆形边界圆心为玩家部队真实位置"
	)
	_check(
		is_equal_approx(float(_map.call("get_vision_circle_radius")), radius),
		"圆形边界半径与实际观测半径一致"
	)
	_check(
		indicator != null
			and is_equal_approx(indicator.get_screen_line_width(), 1.5),
		"圆形边界描边略细于原 2 像素"
	)
	if indicator != null:
		indicator.set_camera_zoom(2.0)
		_check(
			is_equal_approx(indicator.get_world_line_width(), 0.75),
			"圆形边界线宽按相机缩放换算"
		)
		_check(
			is_equal_approx(indicator.get_radius(), radius),
			"缩放不改变圆形边界实际半径"
		)
		_map.call("_update_vision_radius_indicator")

	# 玩家移动后圆心跟随；半径仍为最终观测半径。
	_party.world_position += Vector2(40.0, -30.0)
	_map.call("_update_vision_radius_indicator")
	_check(
		is_equal_approx(float(indicator.position.x), _party.world_position.x)
			and is_equal_approx(float(indicator.position.y), _party.world_position.y),
		"圆形边界圆心跟随玩家部队移动"
	)
	_party.world_position -= Vector2(40.0, -30.0)
	_map.call("_update_vision_radius_indicator")

	_map.call("set_alt_detail_active", true)
	await get_tree().process_frame
	var alt_text := str(_map.call("get_top_info_tooltip_text"))
	_check(alt_text.contains("基本视野"), "ALT 视野提示显示基本视野")
	_check(alt_text.contains("斥候加成"), "ALT 视野提示显示斥候加成")
	_check(
		alt_text.contains("总计视野范围   %d" % int(round(radius))),
		"ALT 视野提示总计与实际观测一致"
	)
	_map.call("set_alt_detail_active", false)
	await get_tree().process_frame
	_check(
		str(_map.call("get_top_info_tooltip_text")).contains("视野范围："),
		"松开 ALT 立即恢复视野简述"
	)
	_map.call("set_top_info_hover_for_test", "VisionLabel", false)
	_check(not bool(_map.call("is_vision_circle_visible")), "移出视野 UI 后圆形边界消失")
	_check(not bool(_map.call("is_top_info_tooltip_visible")), "移出视野 UI 后关闭提示")


## 右上角设置入口、ESC 开关、流程选项与二次确认。
func _test_settings_entry_and_esc() -> void:
	var settings_button := _map.find_child("SettingsButton", true, false) as Button
	_check(settings_button != null, "右上角存在设置入口")
	_check(
		_map.find_child("SaveButton", true, false) == null
			and _map.find_child("MainMenuButton", true, false) == null,
		"右上角不再单独显示保存与主菜单入口"
	)
	_check(
		ResourceLoader.exists(SceneManager.GAME_SETTINGS_SCENE),
		"独立游戏设置场景资源存在"
	)
	if settings_button == null:
		return

	settings_button.pressed.emit()
	await get_tree().process_frame
	var panel := _map.find_child("SettingsPanel", true, false) as Control
	_check(panel != null and panel.visible, "点击设置弹出中央弹窗")
	_check(_time_buttons_disabled(), "设置弹窗打开时时间控制禁用")
	_check(
		is_zero_approx(TimeManager.get_effective_world_scale()),
		"设置弹窗打开时世界暂停"
	)
	var option_names: Array[String] = [
		"SettingsGameSettingsButton", "SettingsSaveButton",
		"SettingsSaveMenuButton", "SettingsSaveQuitButton",
		"SettingsQuitButton", "SettingsReturnGameButton",
	]
	var last_y: float = -INF
	for option_name: String in option_names:
		var option := _map.find_child(option_name, true, false) as Button
		_check(option != null, "%s 存在" % option_name)
		if option != null:
			_check(
				option.get_global_rect().position.y > last_y,
				"%s 按纵向顺序排列" % option_name
			)
			last_y = option.get_global_rect().position.y

	# 返回游戏：只关闭设置弹窗，不重载场景也不重置世界状态。
	var return_option := _map.find_child(
		"SettingsReturnGameButton", true, false
	) as Button
	var context_before: WorldContext = GameManager.world_context
	if return_option != null:
		return_option.pressed.emit()
		await get_tree().process_frame
	_check(panel == null or not panel.visible, "返回游戏关闭设置弹窗")
	_check(not _time_buttons_disabled(), "返回游戏后恢复时间控制")
	_check(
		GameManager.world_context == context_before,
		"返回游戏不重建世界上下文"
	)
	await _send_escape()
	_check(panel != null and panel.visible, "返回游戏后可再次打开设置弹窗")

	await _send_escape()
	_check(panel == null or not panel.visible, "ESC 关闭设置弹窗")
	_check(not _time_buttons_disabled(), "关闭设置弹窗后恢复时间控制")

	await _send_escape()
	_check(panel != null and panel.visible, "ESC 再次打开设置弹窗")

	# 保存选项复用现有保存面板。
	var save_option := _map.find_child("SettingsSaveButton", true, false) as Button
	if save_option != null:
		save_option.pressed.emit()
		await get_tree().process_frame
	var save_panel := _map.find_child("SavePanel", true, false) as PanelContainer
	_check(save_panel != null and save_panel.visible, "设置中的保存打开现有保存面板")
	_check(panel == null or not panel.visible, "打开保存面板后设置弹窗关闭")
	var close_save := _map.find_child("CloseSaveButton", true, false) as Button
	if close_save != null:
		close_save.pressed.emit()
		await get_tree().process_frame
	_check(save_panel == null or not save_panel.visible, "保存面板可关闭")

	# 不保存退出：先出现二次确认，取消后仍停留在设置弹窗。
	await _send_escape()
	var quit_option := _map.find_child("SettingsQuitButton", true, false) as Button
	if quit_option != null:
		quit_option.pressed.emit()
		await get_tree().process_frame
	var confirm := _map.find_child("SettingsQuitConfirmPanel", true, false) as Control
	_check(confirm != null and confirm.visible, "不保存退出显示二次确认")
	var cancel := _map.find_child("SettingsCancelQuitButton", true, false) as Button
	if cancel != null:
		cancel.pressed.emit()
		await get_tree().process_frame
	_check(confirm == null or not confirm.visible, "取消二次确认不退出游戏")
	_check(panel != null and panel.visible, "取消后设置弹窗保持打开")
	await _send_escape()
	_check(panel == null or not panel.visible, "清理测试设置弹窗")
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)


## 保存失败时绝不退出：临时移除世界上下文，让保存返回 ERR_UNCONFIGURED。
func _test_save_and_quit_failure_keeps_game() -> void:
	var real_context: WorldContext = GameManager.world_context
	GameManager.world_context = null
	_map.call("_on_settings_save_and_quit_requested")
	await get_tree().process_frame
	_check(
		GameManager.game_state != GameManager.GameState.EXITING,
		"保存失败时不退出游戏"
	)
	_check(
		not bool(_map.get("_save_and_quit_in_progress")),
		"保存失败后允许再次尝试"
	)
	var status := _map.find_child(
		"SettingsStatusLabel", true, false
	) as Label
	_check(
		status != null and status.text.contains("保存失败"),
		"保存失败时显示失败原因"
	)
	GameManager.world_context = real_context
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)


## 保存并且退回主菜单失败时同样留在游戏内，不切换场景。
func _test_save_and_return_to_menu_failure_keeps_game() -> void:
	var real_context: WorldContext = GameManager.world_context
	var state_before: GameManager.GameState = GameManager.game_state
	GameManager.world_context = null
	_map.call("_on_settings_save_and_return_to_menu_requested")
	await get_tree().process_frame
	_check(
		GameManager.game_state == state_before,
		"保存并且退回主菜单失败时保持当前游戏状态"
	)
	_check(
		not bool(_map.get("_save_and_return_to_menu_in_progress")),
		"退回主菜单保存失败后允许再次尝试"
	)
	var status := _map.find_child(
		"SettingsStatusLabel", true, false
	) as Label
	_check(
		status != null and status.text.contains("保存失败"),
		"退回主菜单保存失败时显示失败原因"
	)
	GameManager.world_context = real_context
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)


func _send_escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	_map.call("_unhandled_input", event)
	await get_tree().process_frame


func _test_building_panel_ui_permissions() -> void:
	var targets: Array[SettlementData] = [
		_find_settlement(WorldInitializer.BARI_VILLAGE_NAME),
		_find_settlement("灰石堡垒"),
		_find_settlement(WorldInitializer.BURKNANIA_TOWN_NAME),
	]
	for settlement: SettlementData in targets:
		_check(settlement != null, "找到建筑测试地点")
		if settlement == null:
			continue
		TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)
		_open_settlement_panel(settlement)
		_check(_settlement_panel.visible, "%s 建筑面板打开" % settlement.display_name)
		if not _settlement_panel.visible:
			continue
		var fief_label := _settlement_panel.find_child(
			"SettlementFiefLabel", true, false
		) as Label
		_check(
			fief_label != null and not fief_label.visible,
			"%s 不显示采邑储备行" % settlement.display_name
		)
		_check(
			fief_label == null or not fief_label.text.contains("采邑储备：不适用"),
			"%s 不显示“采邑储备：不适用”" % settlement.display_name
		)
		_check(_time_buttons_disabled(), "建筑面板打开时时间控制禁用")
		_check(
			is_zero_approx(TimeManager.get_effective_world_scale()),
			"建筑面板打开时世界暂停"
		)

		# 百科。
		_click("EncyclopediaButton")
		_check(
			_encyclopedia_panel != null and _encyclopedia_panel.visible,
			"建筑面板打开时可打开百科"
		)
		_check(_time_buttons_disabled(), "打开百科后时间控制仍禁用")
		_map.call("_on_close_encyclopedia_pressed")
		_check(_settlement_panel.visible, "关闭百科后建筑面板仍在")
		_check(_time_buttons_disabled(), "关闭百科后建筑面板仍锁定时间")

		# 部队。
		_check(bool(_map.call("open_party_panel")), "建筑面板打开时可打开部队")
		_check(_time_buttons_disabled(), "打开部队后时间控制仍禁用")
		_map.call("close_party_panel")
		_check(_settlement_panel.visible, "关闭部队后建筑面板仍在")
		_check(_time_buttons_disabled(), "关闭部队后建筑面板仍锁定时间")

		# 背包。
		_check(bool(_map.call("open_inventory")), "建筑面板打开时可打开背包")
		_check(_time_buttons_disabled(), "打开背包后时间控制仍禁用")
		_map.call("close_inventory")
		_check(_settlement_panel.visible, "关闭背包后建筑面板仍在")
		_check(_time_buttons_disabled(), "关闭背包后建筑面板仍锁定时间")

		# 事件。
		_check(bool(_map.call("open_event_center")), "建筑面板打开时可打开事件中心")
		_check(_time_buttons_disabled(), "打开事件中心后时间控制仍禁用")
		_map.call("close_event_center")
		_check(_settlement_panel.visible, "关闭事件中心后建筑面板仍在")
		_check(_time_buttons_disabled(), "关闭事件中心后建筑面板仍锁定时间")

		_map.call("_on_settlement_leave_pressed")
		_check(not _settlement_panel.visible, "%s 建筑面板已关闭" % settlement.display_name)
		_check(not _time_buttons_disabled(), "离开地点后恢复时间控制入口")
		var world_pause: bool = TimeManager.has_pause_reason(
			GameManager.PAUSE_REASON_UI_PANEL
		)
		_check(not world_pause, "离开地点后没有残留 UI 暂停")


func _open_settlement_panel(settlement: SettlementData) -> void:
	_party.focus_party_id = ""
	_party.current_order = PartyData.OrderType.NONE
	_party.current_target_id = ""
	_party.world_position = settlement.world_position
	_party.target_position = settlement.world_position
	_party.movement_state = PartyData.MovementState.IDLE
	_map.call("handle_left_click", settlement.world_position)


func _click(node_name: String) -> void:
	var button := _map.find_child(node_name, true, false) as Button
	if button != null:
		button.pressed.emit()


func _time_buttons_disabled() -> bool:
	for node_name: String in ["PauseButton", "SpeedOneButton", "SpeedTwoButton"]:
		var button := _map.find_child(node_name, true, false) as Button
		if button == null or not button.disabled:
			return false
	return true


func _find_settlement(display_name: String) -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement != null and settlement.display_name == display_name:
			return settlement
	return null


## 与大地图左上角显示保持一致：库存 + 预计可维持天数（零消耗不限制）。
func _expected_supply_text(total: int, daily: int) -> String:
	var days_text: String = "不受当前消耗限制"
	if daily > 0:
		days_text = "0天" if total <= 0 \
			else "%d天" % int(floor(float(total) / float(daily)))
	# 资源类型由图标区分，左上角数值前不再显示“食物：”“草料：”前缀。
	return "%d（%s）" % [total, days_text]


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[main_map_info] OK: %s" % message)
	else:
		_failed = true
		push_error("[main_map_info] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	if is_instance_valid(_map):
		_map.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
