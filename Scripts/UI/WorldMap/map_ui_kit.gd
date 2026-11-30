class_name MapUiKit
extends RefCounted
## 大地图 UI 构件：无状态的控件创建与布局辅助。
## 只统一外观，不持有世界数据，也不管理暂停或场景生命周期。

## 项目基准视口；无有效视口尺寸时用于计算覆盖层窗口大小。
const REFERENCE_VIEWPORT_SIZE := Vector2(1920.0, 1080.0)


## 按视口比例计算覆盖层窗口尺寸，并限制在允许范围内。
## ratio 为可用宽高的占比（例如 0.86 表示 86%）；尺寸不会超过 max_size，
## 也不会占满视口，始终保留至少 PANEL_EDGE_MARGIN 的两侧边距。
static func fit_panel_size(
	available: Vector2, ratio: Vector2, min_size: Vector2, max_size: Vector2
) -> Vector2:
	const PANEL_EDGE_MARGIN: float = 24.0
	var base: Vector2 = available
	if base.x <= 1.0 or base.y <= 1.0:
		base = REFERENCE_VIEWPORT_SIZE
	var usable := Vector2(
		maxf(base.x - PANEL_EDGE_MARGIN * 2.0, 1.0),
		maxf(base.y - PANEL_EDGE_MARGIN * 2.0, 1.0)
	)
	return Vector2(
		minf(clampf(base.x * ratio.x, min_size.x, max_size.x), usable.x),
		minf(clampf(base.y * ratio.y, min_size.y, max_size.y), usable.y)
	)


## 以父控件中心为锚点放置窗口，沿用现有居中覆盖层布局方式。
static func center_panel(control: Control, panel_size: Vector2) -> void:
	control.anchor_left = 0.5
	control.anchor_top = 0.5
	control.anchor_right = 0.5
	control.anchor_bottom = 0.5
	control.offset_left = -panel_size.x * 0.5
	control.offset_top = -panel_size.y * 0.5
	control.offset_right = panel_size.x * 0.5
	control.offset_bottom = panel_size.y * 0.5


static func set_full_rect(control: Control) -> void:
	control.anchor_left = 0.0
	control.anchor_top = 0.0
	control.anchor_right = 1.0
	control.anchor_bottom = 1.0
	control.offset_left = 0.0
	control.offset_top = 0.0
	control.offset_right = 0.0
	control.offset_bottom = 0.0


static func make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	return label


static func make_button(text: String, node_name: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(64.0, 30.0)
	button.focus_mode = Control.FOCUS_NONE
	return button


static func settlement_type_text(type: SettlementData.SettlementType) -> String:
	match type:
		SettlementData.SettlementType.CASTLE:
			return "城堡"
		SettlementData.SettlementType.TOWN:
			return "城镇"
		_:
			return "村庄"
