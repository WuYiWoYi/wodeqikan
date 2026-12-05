class_name WorldLogPanel
extends PanelContainer
## 大地图与村庄共用的世界日志面板。
##
## 只读取 WorldLogManager 的条目；订阅 entry_added 自动刷新。
## 节点名称保持 WorldLogPanel / WorldLogScroll / WorldLogContent / WorldLogTitle，
## 便于自动化测试在任一场景中稳定查找。

const PANEL_WIDTH: float = 460.0
const PANEL_HEIGHT: float = 220.0
const BOTTOM_MARGIN: float = 54.0
## 大地图折叠态显示最近 10 条事件文本，高度按实际条目数与内边距计算。
const COLLAPSED_ENTRY_LIMIT: int = 10
const COLLAPSED_MIN_HEIGHT: float = 42.0
const COLLAPSED_MARGIN_HEIGHT: float = 16.0
const COLLAPSED_FONT_SIZE: int = 13
## 事件性质只读取条目自带的 tone，不在 UI 中按文本关键词推断。
const TONE_NEUTRAL_COLOR: Color = Color("#f3ead6")
const TONE_POSITIVE_COLOR: Color = Color("#6fd08a")
const TONE_NEGATIVE_COLOR: Color = Color("#e05a5a")

var _log_manager: WorldLogManager = null
var _scroll: ScrollContainer = null
var _content: VBoxContainer = null
var _title: Label = null
var _separator: HSeparator = null
var _collapsed_box: VBoxContainer = null
## 固定标签池：节点身份保持稳定，日志刷新只更新文本与可见性。
var _collapsed_labels: Array[Label] = []
var _collapsed_label: Label = null
var _collapsed_height: float = COLLAPSED_MIN_HEIGHT

## 大地图日志默认折叠为纯事件文本；村庄等场景保持完整面板。
var _collapsible: bool = false
var _expanded: bool = true
## 小场景只读模式：保留全部显示内容，但整块面板不接收鼠标事件。
var _interaction_enabled: bool = true
var _saved_mouse_filters: Dictionary = {}


func _ready() -> void:
	_build()


func _exit_tree() -> void:
	unbind()


func setup(log_manager: WorldLogManager) -> void:
	unbind()
	_log_manager = log_manager
	if _log_manager != null and not _log_manager.entry_added.is_connected(
		_on_entry_added
	):
		_log_manager.entry_added.connect(_on_entry_added)
	rebuild()


func unbind() -> void:
	if _log_manager != null and _log_manager.entry_added.is_connected(_on_entry_added):
		_log_manager.entry_added.disconnect(_on_entry_added)
	_log_manager = null


func rebuild() -> void:
	if _content == null:
		return
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()

	var entries: Array[WorldLogEntry] = (
		_log_manager.get_entries() if _log_manager != null else []
	)
	if entries.is_empty():
		var empty := _make_label("暂无世界事件", 12)
		empty.name = "WorldLogEmpty"
		empty.modulate = Color(0.82, 0.82, 0.78)
		_content.add_child(empty)
		_refresh_collapsed_text()
		return

	for index: int in range(entries.size()):
		var entry: WorldLogEntry = entries[index]
		var line: String = entry.text
		if not entry.time_text.is_empty():
			line = "%s  %s" % [entry.time_text, entry.text]
		var label := _make_label(line, 12)
		label.name = "WorldLogEntry_%d" % index
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.custom_minimum_size = Vector2(PANEL_WIDTH - 56.0, 0.0)
		label.add_theme_color_override("font_color", _tone_color(entry.tone))
		_content.add_child(label)

	_refresh_collapsed_text()
	call_deferred("_scroll_to_bottom")


func get_log_text() -> String:
	var lines: Array[String] = []
	if _log_manager != null:
		for entry: WorldLogEntry in _log_manager.get_entries():
			lines.append(entry.text)
	return "\n".join(lines)


func get_entry_count() -> int:
	return _log_manager.get_entry_count() if _log_manager != null else 0


func _build() -> void:
	name = "WorldLogPanel"
	anchor_left = 0.0
	anchor_top = 1.0
	anchor_right = 0.0
	anchor_bottom = 1.0
	offset_left = 12.0
	offset_right = 12.0 + PANEL_WIDTH
	offset_top = -BOTTOM_MARGIN - PANEL_HEIGHT
	offset_bottom = -BOTTOM_MARGIN
	mouse_filter = Control.MOUSE_FILTER_PASS

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)

	_title = _make_label("世界日志", 16)
	_title.name = "WorldLogTitle"
	column.add_child(_title)

	_separator = HSeparator.new()
	_separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_separator)

	_scroll = ScrollContainer.new()
	_scroll.name = "WorldLogScroll"
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	column.add_child(_scroll)

	_content = VBoxContainer.new()
	_content.name = "WorldLogContent"
	_content.mouse_filter = Control.MOUSE_FILTER_PASS
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 3)
	_scroll.add_child(_content)

	# 折叠态保留最近若干条事件文本；标题、分隔线与滚动区域隐藏。
	_collapsed_box = VBoxContainer.new()
	_collapsed_box.name = "WorldLogCollapsedContent"
	_collapsed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_collapsed_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_collapsed_box.add_theme_constant_override("separation", 1)
	_collapsed_box.visible = false
	column.add_child(_collapsed_box)
	for slot: int in range(COLLAPSED_ENTRY_LIMIT):
		var label := _make_collapsed_label("")
		label.name = "WorldLogCollapsedText" \
			if slot == COLLAPSED_ENTRY_LIMIT - 1 else "WorldLogCollapsedEntry_%d" % slot
		label.visible = false
		_collapsed_box.add_child(label)
		_collapsed_labels.append(label)
	_collapsed_label = _collapsed_labels[-1]


## 大地图启用折叠；村庄等共享面板保持完整显示。
func set_collapsible(value: bool) -> void:
	_collapsible = value
	_expanded = not value
	_apply_visibility_state()


func is_collapsible() -> bool:
	return _collapsible


func is_expanded() -> bool:
	return _expanded


func is_collapsed() -> bool:
	return _collapsible and not _expanded


## 小场景复用同一面板时关闭鼠标交互。
## 只改 Control.mouse_filter，不改文本、可见性、折叠状态或日志数据。
func set_interaction_enabled(value: bool) -> void:
	if _interaction_enabled == value:
		return
	_interaction_enabled = value
	if value:
		_restore_mouse_filters()
	else:
		_suppress_mouse_filters()
	_apply_visibility_state()


func is_interaction_enabled() -> bool:
	return _interaction_enabled


func _suppress_mouse_filters() -> void:
	_saved_mouse_filters.clear()
	var controls: Array[Control] = [self]
	for node: Node in find_children("*", "Control", true, false):
		var control := node as Control
		if control != null:
			controls.append(control)
	for control: Control in controls:
		_saved_mouse_filters[control.get_instance_id()] = int(control.mouse_filter)
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _restore_mouse_filters() -> void:
	for instance_id_value: Variant in _saved_mouse_filters:
		var control := instance_from_id(int(instance_id_value)) as Control
		if control != null:
			control.mouse_filter = int(_saved_mouse_filters[instance_id_value])
	_saved_mouse_filters.clear()


func expand() -> void:
	if not _collapsible or _expanded:
		return
	_expanded = true
	_apply_visibility_state()
	call_deferred("_scroll_to_bottom")


func collapse() -> void:
	if not _collapsible or not _expanded:
		return
	_expanded = false
	_apply_visibility_state()


## 折叠时只替换面板装饰与容器表现，事件文本保持可见。
func _apply_visibility_state() -> void:
	if _scroll == null or _title == null or _separator == null \
			or _collapsed_box == null:
		return
	var expanded: bool = not _collapsible or _expanded
	_title.visible = expanded
	_separator.visible = expanded
	_scroll.visible = expanded
	_collapsed_box.visible = not expanded
	if expanded:
		remove_theme_stylebox_override("panel")
		if not _interaction_enabled:
			mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			mouse_filter = Control.MOUSE_FILTER_STOP if _collapsible \
				else Control.MOUSE_FILTER_PASS
		offset_top = -BOTTOM_MARGIN - PANEL_HEIGHT
		offset_bottom = -BOTTOM_MARGIN
	else:
		# 折叠态不绘制底板，也不拦截任何鼠标事件；高度随最近日志条数变化。
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		offset_top = -BOTTOM_MARGIN - _collapsed_height
		offset_bottom = -BOTTOM_MARGIN


func get_collapsed_text() -> String:
	return _collapsed_label.text if _collapsed_label != null else ""


## 折叠态可点击展开的区域：最近若干条日志文本自身的屏幕矩形并集，
## 不包含面板空白范围。
func get_collapsed_interaction_rect() -> Rect2:
	if _collapsed_box == null or not _collapsed_box.visible:
		return Rect2()
	var combined := Rect2()
	var has_rect: bool = false
	for label: Label in _collapsed_labels:
		if not is_instance_valid(label) or not label.visible:
			continue
		var rect := _collapsed_label_rect(label)
		if has_rect:
			combined = combined.merge(rect)
		else:
			combined = rect
			has_rect = true
	return combined


func _collapsed_label_rect(label: Label) -> Rect2:
	var rect := label.get_global_rect()
	var font := label.get_theme_font("font")
	var font_size: int = label.get_theme_font_size("font_size")
	var text_width: float = rect.size.x
	if font != null and not label.text.is_empty():
		text_width = font.get_string_size(
			label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size
		).x
	rect.size.x = clampf(text_width + 4.0, 1.0, rect.size.x)
	rect.size.y = maxf(rect.size.y, 18.0)
	return rect


## 折叠态只更新最近 COLLAPSED_ENTRY_LIMIT 条文本；不影响完整滚动内容。
func _refresh_collapsed_text() -> void:
	if _collapsed_box == null or _collapsed_labels.is_empty():
		return
	var entries: Array[WorldLogEntry] = (
		_log_manager.get_entries() if _log_manager != null else []
	)
	var visible_count: int = 1 if entries.is_empty() else mini(
		entries.size(), COLLAPSED_ENTRY_LIMIT
	)
	var first_slot: int = COLLAPSED_ENTRY_LIMIT - visible_count
	for slot: int in range(COLLAPSED_ENTRY_LIMIT):
		var label: Label = _collapsed_labels[slot]
		var show_slot: bool = slot >= first_slot
		label.visible = show_slot
		if not show_slot:
			label.text = ""
			continue
		if entries.is_empty():
			label.text = "暂无世界事件"
			label.add_theme_color_override("font_color", TONE_NEUTRAL_COLOR)
			continue
		var entry_index: int = entries.size() - (COLLAPSED_ENTRY_LIMIT - slot)
		label.text = entries[entry_index].text
		label.add_theme_color_override(
			"font_color", _tone_color(entries[entry_index].tone)
		)
	_update_collapsed_height()
	_apply_visibility_state()


func _make_collapsed_label(text: String) -> Label:
	var label := _make_label(text, COLLAPSED_FONT_SIZE)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.clip_text = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", Color("#f3ead6"))
	label.add_theme_color_override(
		"font_shadow_color", Color(0.0, 0.0, 0.0, 0.9)
	)
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


func _update_collapsed_height() -> void:
	if _collapsed_box == null:
		return
	var content_height: float = 0.0
	var visible_count: int = 0
	for label: Label in _collapsed_labels:
		if not label.visible:
			continue
		content_height += label.get_combined_minimum_size().y
		visible_count += 1
	if visible_count > 1:
		content_height += float(visible_count - 1) * 1.0
	_collapsed_height = clampf(
		content_height + COLLAPSED_MARGIN_HEIGHT,
		COLLAPSED_MIN_HEIGHT,
		PANEL_HEIGHT
	)


func _scroll_to_bottom() -> void:
	if _scroll == null:
		return
	var scroll_bar := _scroll.get_v_scroll_bar()
	if scroll_bar != null:
		_scroll.scroll_vertical = int(scroll_bar.max_value)


func _on_entry_added(_entry: WorldLogEntry) -> void:
	rebuild()


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(font_size))
	return label


## 事件性质 → 字体颜色：不利红色、有利绿色、中性米白。
func _tone_color(tone: int) -> Color:
	match tone:
		WorldLogEntry.Tone.POSITIVE:
			return TONE_POSITIVE_COLOR
		WorldLogEntry.Tone.NEGATIVE:
			return TONE_NEGATIVE_COLOR
		_:
			return TONE_NEUTRAL_COLOR
