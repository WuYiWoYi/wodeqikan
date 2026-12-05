class_name EventFeed
extends Control
## 大地图右侧纵向事件框。
##
## 只展示 EventCenter 聚合出的“可操作事件”（当前为家族赎回请求）。
## 没有可操作事件时整体隐藏，不占用地图空间；点击条目发出意图信号，
## 打开详情由 WorldMap 决定，本控件不结算任何规则。

signal event_selected(event_id: String)

const WIDTH: float = 280.0
const RIGHT_MARGIN: float = 12.0
## 事件框位于右侧上部；最大高度限制在垂直居中的缩放条上方，避免重叠。
const TOP_OFFSET: float = 56.0
const MAX_HEIGHT: float = 360.0
## 事件框底部与屏幕垂直中心之间预留的空间：容纳高 188 的缩放条与间隙。
## 按视口高度动态收缩，低分辨率窗口下仍不会覆盖缩放条。
const BOTTOM_CLEARANCE: float = 120.0
## 面板内容区上下边距；高度预算由 EventFeedPanel 的 StyleBox 决定。
const CONTENT_MARGIN: float = 10.0
## 标题、分隔线与列表之间共用的纵向间距。
const COLUMN_SEPARATION: int = 6
## 事件列表底部 Panel 背景透明度：保留边框与文字对比度，让地图明显透出。
const PANEL_BG_COLOR := Color(0.12, 0.10, 0.07, 0.30)

var _context: WorldContext = null
var _panel: PanelContainer = null
var _scroll: ScrollContainer = null
var _header: HBoxContainer = null
var _separator: HSeparator = null
var _list: VBoxContainer = null
var _count_label: Label = null
var _event_ids: Array[String] = []
var _signature: String = ""
## 信息面板打开期间临时隐藏；只影响显示，不删除或重置任何事件数据。
var _suppressed: bool = false


func setup(context: WorldContext) -> void:
	_context = context
	# 事件框是右侧可交互 UI：占据矩形内不再把鼠标事件传给背后地图。
	mouse_filter = Control.MOUSE_FILTER_STOP
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = -WIDTH - RIGHT_MARGIN
	offset_right = -RIGHT_MARGIN
	offset_top = TOP_OFFSET
	offset_bottom = TOP_OFFSET + MAX_HEIGHT
	_build()
	refresh(true)


func refresh_if_needed() -> void:
	refresh(false)


## 信息面板打开/关闭时由 WorldMap 调用；恢复显示时仍以事件真实状态为准。
func set_suppressed(suppressed: bool) -> void:
	if _suppressed == suppressed:
		return
	_suppressed = suppressed
	_update_visibility()


func refresh(force: bool = false) -> void:
	if _context == null or _context.event_center == null:
		visible = false
		return
	var events: Array[Dictionary] = _context.event_center.get_actionable_events()
	var signature: String = _build_signature(events)
	if not force and signature == _signature:
		return
	_signature = signature
	_event_ids.clear()
	for event: Dictionary in events:
		_event_ids.append(str(event.get("event_id", "")))
	_rebuild(events)
	_update_visibility()


## 只在存在可操作事件且未被信息面板抑制时显示。
func _update_visibility() -> void:
	visible = not _event_ids.is_empty() and not _suppressed


func get_event_ids() -> Array[String]:
	return _event_ids.duplicate()


func get_event_count() -> int:
	return _event_ids.size()


func _build_signature(events: Array[Dictionary]) -> String:
	var parts: Array[String] = []
	for event: Dictionary in events:
		parts.append("%s|%s|%s" % [
			str(event.get("event_id", "")),
			str(event.get("title", "")),
			str(event.get("gold", 0)),
		])
	return "||".join(parts)


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "EventFeedPanel"
	_set_full_rect(_panel)
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG_COLOR
	style.border_color = Color(0.85, 0.68, 0.32, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(int(CONTENT_MARGIN))
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var column := VBoxContainer.new()
	column.name = "EventFeedColumn"
	column.add_theme_constant_override("separation", COLUMN_SEPARATION)
	_panel.add_child(column)

	_header = HBoxContainer.new()
	_header.add_theme_constant_override("separation", 6)
	column.add_child(_header)

	var title := Label.new()
	title.name = "EventFeedTitle"
	title.text = "待处理事件"
	title.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(16))
	title.add_theme_color_override("font_color", Color(0.96, 0.82, 0.52))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(title)

	_count_label = Label.new()
	_count_label.name = "EventFeedCount"
	_count_label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(13))
	_count_label.modulate = Color(1.0, 1.0, 1.0, 0.75)
	_header.add_child(_count_label)

	_separator = HSeparator.new()
	column.add_child(_separator)

	_scroll = ScrollContainer.new()
	_scroll.name = "EventFeedScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)

	_list = VBoxContainer.new()
	_list.name = "EventFeedList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", COLUMN_SEPARATION)
	_scroll.add_child(_list)


func _rebuild(events: Array[Dictionary]) -> void:
	if _list == null:
		return
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_count_label.text = "%d" % events.size()
	for event: Dictionary in events:
		_add_event_button(event)
	_update_panel_height()


## 底框高度跟随实际内容：事件少时只保留标题与列表所需高度，
## 超过高度上限后固定，剩余列表通过 ScrollContainer 滚动查看。
## 上限同时受 MAX_HEIGHT 与视口高度约束，避免覆盖垂直居中的缩放指示条。
func _update_panel_height() -> void:
	if _header == null or _separator == null or _scroll == null:
		return
	var header_height: float = _header.get_combined_minimum_size().y
	var separator_height: float = _separator.get_combined_minimum_size().y
	var list_height: float = (
		_list.get_combined_minimum_size().y if _list != null else 0.0
	)
	var fixed_height: float = (
		header_height + separator_height
		+ float(COLUMN_SEPARATION) * 2.0
	)
	var height_cap: float = MAX_HEIGHT
	var viewport_height: float = get_viewport_rect().size.y
	if viewport_height > 0.0:
		height_cap = clampf(
			viewport_height * 0.5 - TOP_OFFSET - BOTTOM_CLEARANCE,
			120.0,
			MAX_HEIGHT
		)
	var desired_height: float = clampf(
		fixed_height + list_height + CONTENT_MARGIN * 2.0,
		0.0,
		height_cap
	)
	offset_bottom = TOP_OFFSET + desired_height
	# 滚动区只占底框扣除标题后的剩余高度；内容不足时与列表同高。
	var scroll_height: float = maxf(
		0.0, desired_height - fixed_height - CONTENT_MARGIN * 2.0
	)
	_scroll.custom_minimum_size = Vector2(0.0, scroll_height)


func _add_event_button(event: Dictionary) -> void:
	var event_id: String = str(event.get("event_id", ""))
	if event_id.is_empty():
		return
	var button := Button.new()
	button.name = "EventFeedItem_%s" % _safe_node_suffix(event_id)
	var lord_name: String = str(event.get("lord_name", "领主"))
	var house_name: String = str(event.get("house_name", "家族"))
	var gold: int = int(event.get("gold", 0))
	var tag: String = str(event.get("tag", event.get("type_text", "赎回")))
	button.text = "[%s] %s\n%s · %s · %d 金币" % [
		tag,
		str(event.get("title", "家族赎回请求")),
		lord_name,
		house_name,
		gold,
	]
	button.tooltip_text = str(event.get("detail", ""))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0.0, 54.0)
	button.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(13))
	button.pressed.connect(_on_item_pressed.bind(event_id))
	_list.add_child(button)


func _on_item_pressed(event_id: String) -> void:
	event_selected.emit(event_id)


func _safe_node_suffix(value: String) -> String:
	var result: String = value
	for invalid: String in [":", "/", ".", "@", "%"]:
		result = result.replace(invalid, "_")
	return result


func _set_full_rect(control: Control) -> void:
	control.anchor_left = 0.0
	control.anchor_top = 0.0
	control.anchor_right = 1.0
	control.anchor_bottom = 1.0
	control.offset_left = 0.0
	control.offset_top = 0.0
	control.offset_right = 0.0
	control.offset_bottom = 0.0
