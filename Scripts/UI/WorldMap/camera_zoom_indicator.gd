class_name CameraZoomIndicator
extends Control
## 大地图右侧竖向镜头缩放指示条。
##
## 只读取 Camera2D.zoom 并按外部传入的上下限映射滑块位置；
## 不持有缩放状态、不拦截鼠标，也不参与地图点击/悬浮判定。
## 鼠标滚轮实际改变缩放时调用 notify_zoom_changed() 淡入，
## 停止操作 HOLD_SECONDS 后自动淡出；淡出期间仍每帧同步滑块数据。

const WIDTH: float = 22.0
## 略缩短轨道高度，仍能清晰区分最大/最小缩放；整体保持垂直居中。
const HEIGHT: float = 188.0
## 距屏幕右缘的安全边距；指示条紧贴右侧，不再为事件框让位。
const DEFAULT_RIGHT_GAP: float = 12.0
const RAIL_WIDTH: float = 6.0
const KNOB_RADIUS: float = 7.0
const FADE_IN_SECONDS: float = 0.2
const FADE_OUT_SECONDS: float = 0.2
const HOLD_SECONDS: float = 0.8
const BG_COLOR := Color(0.08, 0.06, 0.04, 0.55)
const RAIL_COLOR := Color(0.92, 0.78, 0.45, 0.35)
const FILLED_RAIL_COLOR := Color(0.92, 0.78, 0.45, 0.6)
const KNOB_COLOR := Color(0.96, 0.82, 0.5, 0.98)
const KNOB_BORDER_COLOR := Color(0.18, 0.12, 0.06, 0.9)

var _camera: Camera2D = null
var _zoom_min: float = 0.0
var _zoom_max: float = 1.0
## 距屏幕右缘的距离；指示条整体紧贴右侧并垂直居中。
var _right_edge_offset: float = 0.0
var _hold_remaining: float = 0.0
var _target_alpha: float = 0.0
var _fade_tween: Tween = null
var _last_zoom: float = -1.0
var _background_style: StyleBoxFlat = null


func setup(
	camera: Camera2D,
	zoom_min: float,
	zoom_max: float,
	right_edge_offset: float = -1.0
) -> void:
	_camera = camera
	_zoom_min = minf(zoom_min, zoom_max)
	_zoom_max = maxf(zoom_min, zoom_max)
	_right_edge_offset = (
		DEFAULT_RIGHT_GAP if right_edge_offset < 0.0 else right_edge_offset
	)
	# 纯展示控件：任何鼠标事件都穿透给地图与原有 UI。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -_right_edge_offset - WIDTH
	offset_right = -_right_edge_offset
	offset_top = -HEIGHT * 0.5
	offset_bottom = HEIGHT * 0.5
	_background_style = StyleBoxFlat.new()
	_background_style.bg_color = BG_COLOR
	_background_style.border_color = Color(0.85, 0.68, 0.32, 0.45)
	_background_style.set_border_width_all(1)
	_background_style.set_corner_radius_all(9)
	modulate.a = 0.0
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_sync_zoom()
	if _hold_remaining <= 0.0:
		return
	_hold_remaining -= delta
	if _hold_remaining <= 0.0:
		_hold_remaining = 0.0
		_fade_to(0.0, FADE_OUT_SECONDS)


## 滚轮实际改变缩放后调用：重置淡出等待并确保指示条显示。
func notify_zoom_changed() -> void:
	_hold_remaining = HOLD_SECONDS
	_sync_zoom()
	_fade_to(1.0, FADE_IN_SECONDS)


## 摄像头当前缩放映射到轨道 0（最小，底部）～1（最大，顶部）。
func get_knob_ratio() -> float:
	if _camera == null or _zoom_max <= _zoom_min:
		return 0.0
	return clampf(
		(_camera.zoom.x - _zoom_min) / (_zoom_max - _zoom_min), 0.0, 1.0
	)


func get_indicator_alpha() -> float:
	return modulate.a


func is_showing() -> bool:
	return _target_alpha > 0.0


func get_zoom_min() -> float:
	return _zoom_min


func get_zoom_max() -> float:
	return _zoom_max


func _sync_zoom() -> void:
	if _camera == null:
		return
	if is_equal_approx(_camera.zoom.x, _last_zoom):
		return
	_last_zoom = _camera.zoom.x
	queue_redraw()


func _fade_to(target_alpha: float, duration: float) -> void:
	_target_alpha = target_alpha
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if is_equal_approx(modulate.a, target_alpha):
		return
	_fade_tween = create_tween()
	_fade_tween.set_trans(Tween.TRANS_SINE)
	_fade_tween.set_ease(Tween.EASE_OUT)
	_fade_tween.tween_property(self, "modulate:a", target_alpha, duration)


func _draw() -> void:
	if _background_style != null:
		draw_style_box(_background_style, Rect2(Vector2.ZERO, size))
	var center_x: float = size.x * 0.5
	var track_top: float = KNOB_RADIUS + 2.0
	var track_bottom: float = size.y - KNOB_RADIUS - 2.0
	if track_bottom <= track_top:
		return
	draw_line(
		Vector2(center_x, track_top),
		Vector2(center_x, track_bottom),
		RAIL_COLOR,
		RAIL_WIDTH,
		true
	)
	var knob_y: float = lerpf(track_bottom, track_top, get_knob_ratio())
	# 滑块以上部分用更亮的轨道色，直观表示“当前放大程度”。
	draw_line(
		Vector2(center_x, track_top),
		Vector2(center_x, knob_y),
		FILLED_RAIL_COLOR,
		RAIL_WIDTH,
		true
	)
	draw_circle(Vector2(center_x, knob_y), KNOB_RADIUS, KNOB_COLOR)
	draw_arc(
		Vector2(center_x, knob_y),
		KNOB_RADIUS,
		0.0,
		TAU,
		24,
		KNOB_BORDER_COLOR,
		1.5,
		true
	)
