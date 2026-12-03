class_name VisionRadiusIndicator
extends Node2D
## 玩家视野圆形边界表现。
##
## 只绘制一条世界坐标圆形描边，不参与可见性判断、输入或世界数据。
## 圆心使用节点自身 position（由 WorldMap 每帧同步玩家世界坐标），
## 半径直接使用 WorldMap 的最终观测半径，因此相机移动/缩放时自然正确。
## 线宽按相机缩放换算，保持屏幕上约 1.5 像素，避免缩放时过粗或过细。

## 屏幕上的期望线宽（像素）；略细于原 2 像素，保持白色无填充风格。
const SCREEN_LINE_WIDTH: float = 1.5
## 圆形分段数；半径较大时仍保持平滑。
const CIRCLE_SEGMENTS: int = 160

var _radius: float = 0.0
var _line_width_world: float = SCREEN_LINE_WIDTH


func _ready() -> void:
	# 位于地图内容之上、UI CanvasLayer 之下；不拦截任何鼠标事件。
	z_index = 30
	visible = false


func set_radius(radius: float) -> void:
	_radius = maxf(radius, 0.0)
	queue_redraw()


func get_radius() -> float:
	return _radius


func get_screen_line_width() -> float:
	return SCREEN_LINE_WIDTH


func get_world_line_width() -> float:
	return _line_width_world


## 把屏幕线宽换算为世界线宽：世界线宽 × 相机缩放 = 屏幕线宽。
func set_camera_zoom(zoom: float) -> void:
	_line_width_world = SCREEN_LINE_WIDTH / maxf(zoom, 0.01)
	queue_redraw()


func _draw() -> void:
	if _radius <= 0.0:
		return
	draw_arc(
		Vector2.ZERO,
		_radius,
		0.0,
		TAU,
		CIRCLE_SEGMENTS,
		Color(1.0, 1.0, 1.0, 0.9),
		_line_width_world,
		true
	)
