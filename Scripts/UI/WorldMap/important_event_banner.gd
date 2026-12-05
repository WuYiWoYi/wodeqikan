class_name ImportantEventBanner
extends Control
## 屏幕上方中央的重要事件短提示。
##
## 只订阅 EventBus 已发生的外交/战争/领地事实，不参与规则结算，
## 也不修改外交、王国或家族数据。日志与提示消费同一事件源。
##
## 行为：淡入 → 保持 → 淡出；多个事件按队列依次显示；
## 相同事件在短冷却内去重；不拦截鼠标输入。

const BANNER_WIDTH: float = 620.0
const BANNER_HEIGHT: float = 44.0
## 「已暂停」文本位于 90–120，提示从其下方开始，避免重叠。
const BANNER_TOP: float = 128.0
const FADE_IN_SECONDS: float = 0.2
const HOLD_SECONDS: float = 3.0
const FADE_OUT_SECONDS: float = 0.4
const DEDUPE_SECONDS: float = 8.0
const MAX_QUEUE: int = 10

const NEUTRAL_COLOR: Color = Color("#f3ead6")
const WARNING_COLOR: Color = Color("#ff9a7a")

var _context: WorldContext = null
var _panel: PanelContainer = null
var _label: Label = null
var _queue: Array[Dictionary] = []
var _cooldowns: Dictionary = {}
var _current_key: String = ""
var _elapsed: float = 0.0
var _active: bool = false
var _signals_connected: bool = false


func _ready() -> void:
	_build()
	# setup() 可能先于入树调用；context 已存在时在此完成订阅。
	if _context != null:
		_connect_signals()


func _exit_tree() -> void:
	_disconnect_signals()


func setup(context: WorldContext) -> void:
	_context = context
	if is_inside_tree():
		_connect_signals()


## 在各游戏场景的 UI 根节点挂载同一提示组件；小场景与大地图共用队列、动画与去重。
static func mount(
	parent: Node, context: WorldContext, node_name: String = "ImportantEventBanner"
) -> ImportantEventBanner:
	var banner := ImportantEventBanner.new()
	banner.name = node_name
	parent.add_child(banner)
	banner.setup(context)
	return banner


## 当前正在显示的提示文本；无提示时为空。
func get_display_text() -> String:
	return _label.text if _label != null and _active else ""


## 队列中等待显示的提示数量（不含当前）。
func get_pending_count() -> int:
	return _queue.size()


func is_showing() -> bool:
	return _active


## 仅用于自动化测试推进动画；正常运行时由 _process 驱动。
func advance_for_test(delta: float) -> void:
	_process(delta)


func _process(delta: float) -> void:
	_tick_cooldowns(delta)
	if not _active:
		if not _queue.is_empty():
			_start_next()
		return
	_elapsed += delta
	var hold_end: float = FADE_IN_SECONDS + HOLD_SECONDS
	var total: float = hold_end + FADE_OUT_SECONDS
	if _elapsed < FADE_IN_SECONDS:
		_panel.modulate.a = clampf(_elapsed / FADE_IN_SECONDS, 0.0, 1.0)
	elif _elapsed < hold_end:
		_panel.modulate.a = 1.0
	elif _elapsed < total:
		_panel.modulate.a = 1.0 - clampf(
			(_elapsed - hold_end) / FADE_OUT_SECONDS, 0.0, 1.0
		)
	else:
		_finish_current()
		if not _queue.is_empty():
			_start_next()


func _build() -> void:
	name = "ImportantEventBanner"
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = -BANNER_WIDTH * 0.5
	offset_right = BANNER_WIDTH * 0.5
	offset_top = BANNER_TOP
	offset_bottom = BANNER_TOP + BANNER_HEIGHT
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_panel = PanelContainer.new()
	_panel.name = "ImportantEventPanel"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.modulate.a = 0.0
	_panel.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.04, 0.88)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color("#d97706")
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	_label = Label.new()
	_label.name = "ImportantEventLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(20))
	_label.add_theme_color_override("font_color", NEUTRAL_COLOR)
	_label.add_theme_color_override(
		"font_outline_color", Color(0.10, 0.06, 0.02, 0.95)
	)
	_label.add_theme_constant_override("outline_size", 5)
	_panel.add_child(_label)


func _connect_signals() -> void:
	if _signals_connected:
		return
	if not EventBus.kingdom_war_declared.is_connected(_on_kingdom_war_declared):
		EventBus.kingdom_war_declared.connect(_on_kingdom_war_declared)
	if not EventBus.player_war_declared.is_connected(_on_player_war_declared):
		EventBus.player_war_declared.connect(_on_player_war_declared)
	if not EventBus.settlement_under_attack.is_connected(
		_on_settlement_under_attack
	):
		EventBus.settlement_under_attack.connect(_on_settlement_under_attack)
	if not EventBus.settlement_ownership_changed.is_connected(
		_on_settlement_ownership_changed
	):
		EventBus.settlement_ownership_changed.connect(
			_on_settlement_ownership_changed
		)
	if not EventBus.character_discovered.is_connected(_on_character_discovered):
		EventBus.character_discovered.connect(_on_character_discovered)
	_signals_connected = true
	set_process(true)


func _disconnect_signals() -> void:
	if not _signals_connected:
		return
	if EventBus.kingdom_war_declared.is_connected(_on_kingdom_war_declared):
		EventBus.kingdom_war_declared.disconnect(_on_kingdom_war_declared)
	if EventBus.player_war_declared.is_connected(_on_player_war_declared):
		EventBus.player_war_declared.disconnect(_on_player_war_declared)
	if EventBus.settlement_under_attack.is_connected(_on_settlement_under_attack):
		EventBus.settlement_under_attack.disconnect(_on_settlement_under_attack)
	if EventBus.settlement_ownership_changed.is_connected(
		_on_settlement_ownership_changed
	):
		EventBus.settlement_ownership_changed.disconnect(
			_on_settlement_ownership_changed
		)
	if EventBus.character_discovered.is_connected(_on_character_discovered):
		EventBus.character_discovered.disconnect(_on_character_discovered)
	_signals_connected = false


# ---------------------------------------------------------------------------
# 事件 → 简短提示文本
# ---------------------------------------------------------------------------


func _on_character_discovered(person_id: String) -> void:
	# 发现状态由 CharacterDiscoveryManager 幂等控制；这里只负责显示固定文案。
	_enqueue(
		"发现新人物！",
		"character:%s" % person_id,
		false
	)


func _on_kingdom_war_declared(
	declaring_kingdom_id: String, target_kingdom_id: String
) -> void:
	var declaring_name: String = _kingdom_name(declaring_kingdom_id)
	var target_name: String = _kingdom_name(target_kingdom_id)
	var player_kingdom_id: String = _player_kingdom_id()
	if not player_kingdom_id.is_empty() \
			and player_kingdom_id == declaring_kingdom_id:
		_enqueue(
			"你的王国与%s爆发战争！" % target_name,
			"war:%s|%s" % [declaring_kingdom_id, target_kingdom_id],
			true
		)
		return
	if not player_kingdom_id.is_empty() \
			and player_kingdom_id == target_kingdom_id:
		_enqueue(
			"%s向你的王国宣战！" % declaring_name,
			"war:%s|%s" % [declaring_kingdom_id, target_kingdom_id],
			true
		)
		return
	_enqueue(
		"%s与%s进入战争状态！" % [declaring_name, target_name],
		"war:%s|%s" % [declaring_kingdom_id, target_kingdom_id],
		false
	)


func _on_player_war_declared(
	kingdom_id: String, target_house_id: String, player_has_house: bool
) -> void:
	var kingdom_name: String = _kingdom_name(kingdom_id)
	var text: String = "%s向你的家族宣战！" % kingdom_name \
		if player_has_house else "%s向你宣战！" % kingdom_name
	_enqueue(
		text, "player_war:%s|%s" % [kingdom_id, target_house_id], true
	)


func _on_settlement_under_attack(
	settlement_id: String, _attacker_house_id: String
) -> void:
	if _context == null:
		return
	var settlement := _context.settlement_manager.get_settlement(settlement_id) \
		if _context.settlement_manager != null else null
	if settlement == null or settlement.owner_house_id.is_empty():
		return
	var player_house := _context.get_player_house()
	if player_house != null and settlement.owner_house_id == player_house.house_id:
		_enqueue(
			"警告：你的家族领地%s正在遭受攻击！" % settlement.display_name,
			"attack:%s" % settlement_id,
			true
		)
		return
	var player_kingdom := _context.get_player_kingdom()
	if player_kingdom == null:
		return
	var owner_kingdom := _context.kingdom_manager.get_kingdom_for_house(
		settlement.owner_house_id
	)
	if owner_kingdom != null \
			and owner_kingdom.kingdom_id == player_kingdom.kingdom_id:
		_enqueue(
			"警告：%s正在遭受敌军攻击！" % settlement.display_name,
			"attack:%s" % settlement_id,
			true
		)


func _on_settlement_ownership_changed(
	settlement_id: String, old_house_id: String, new_house_id: String
) -> void:
	if _context == null:
		return
	var settlement := _context.settlement_manager.get_settlement(settlement_id) \
		if _context.settlement_manager != null else null
	if settlement == null:
		return
	var old_kingdom := _context.kingdom_manager.get_kingdom_for_house(
		old_house_id
	)
	var new_kingdom := _context.kingdom_manager.get_kingdom_for_house(
		new_house_id
	)
	if old_kingdom != null and new_kingdom != null \
			and old_kingdom.kingdom_id == new_kingdom.kingdom_id:
		return
	var player_house := _context.get_player_house()
	if player_house != null and old_house_id == player_house.house_id:
		_enqueue(
			"警告：你的家族失去了%s！" % settlement.display_name,
			"lost:%s|%s" % [settlement_id, new_house_id],
			true
		)
		return
	var player_kingdom := _context.get_player_kingdom()
	if player_kingdom == null:
		return
	if old_kingdom != null \
			and old_kingdom.kingdom_id == player_kingdom.kingdom_id:
		_enqueue(
			"警告：你的王国失去了%s！" % settlement.display_name,
			"lost:%s|%s" % [settlement_id, new_house_id],
			true
		)


# ---------------------------------------------------------------------------
# 队列与显示
# ---------------------------------------------------------------------------


func _enqueue(text: String, dedupe_key: String, warning: bool) -> void:
	if text.strip_edges().is_empty():
		return
	if not dedupe_key.is_empty():
		if _cooldowns.has(dedupe_key) or _current_key == dedupe_key \
				or _queue_has_key(dedupe_key):
			return
		_cooldowns[dedupe_key] = DEDUPE_SECONDS
	_queue.append({
		"text": text,
		"key": dedupe_key,
		"warning": warning,
	})
	while _queue.size() > MAX_QUEUE:
		_queue.pop_front()
	if not _active:
		_start_next()


func _queue_has_key(key: String) -> bool:
	for item: Dictionary in _queue:
		if str(item.get("key", "")) == key:
			return true
	return false


func _start_next() -> void:
	if _queue.is_empty():
		return
	var item: Dictionary = _queue.pop_front()
	_current_key = str(item.get("key", ""))
	_active = true
	_elapsed = 0.0
	_label.text = str(item.get("text", ""))
	_label.add_theme_color_override(
		"font_color",
		WARNING_COLOR if bool(item.get("warning", false)) else NEUTRAL_COLOR
	)
	_panel.visible = true
	_panel.modulate.a = 0.0


func _finish_current() -> void:
	_active = false
	_current_key = ""
	_elapsed = 0.0
	_panel.modulate.a = 0.0
	_panel.visible = false


func _tick_cooldowns(delta: float) -> void:
	if _cooldowns.is_empty():
		return
	var expired: Array[String] = []
	for key: String in _cooldowns.keys():
		var remaining: float = float(_cooldowns[key]) - delta
		if remaining <= 0.0:
			expired.append(key)
		else:
			_cooldowns[key] = remaining
	for key: String in expired:
		_cooldowns.erase(key)


func _kingdom_name(kingdom_id: String) -> String:
	if _context == null or _context.kingdom_manager == null:
		return "王国"
	var kingdom := _context.kingdom_manager.get_kingdom(kingdom_id)
	return kingdom.kingdom_name if kingdom != null else "王国"


func _player_kingdom_id() -> String:
	if _context == null:
		return ""
	var kingdom := _context.get_player_kingdom()
	return kingdom.kingdom_id if kingdom != null else ""
