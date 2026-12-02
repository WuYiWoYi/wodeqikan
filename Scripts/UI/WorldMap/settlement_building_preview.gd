class_name SettlementBuildingPreview
extends Control
## 百科等地点的建筑缩略图：复用大地图 SettlementIcon 的程序化建筑美术。
##
## 只读取 SettlementData 的类型与外观，不修改地点数据；通过小型 SubViewport
## 渲染同一套建筑绘制，避免为城镇/城堡/村庄重复创建贴图资源。

const SettlementIconScript = preload("res://Scripts/Systems/WorldMap/settlement_icon.gd")

const DEFAULT_SIZE := Vector2(56.0, 48.0)
## SettlementIcon 建筑美术的近似原始包围盒（已含 BUILDING_ART_SCALE）。
const ART_WIDTH: float = 105.0
const ART_HEIGHT: float = 95.0

var _container: SubViewportContainer = null
var _viewport: SubViewport = null
var _icon: SettlementIcon = null


func _init() -> void:
	name = "SettlementBuildingPreview"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	custom_minimum_size = DEFAULT_SIZE
	_build_viewport()


func setup(
	settlement: SettlementData, preview_size: Vector2 = DEFAULT_SIZE
) -> void:
	if preview_size.x <= 0.0 or preview_size.y <= 0.0:
		preview_size = DEFAULT_SIZE
	custom_minimum_size = preview_size
	size = preview_size
	if _viewport != null:
		_viewport.size = Vector2i(
			maxi(1, int(preview_size.x)), maxi(1, int(preview_size.y))
		)
	if _icon == null:
		return
	if settlement == null:
		_icon.visible = false
		return
	_icon.visible = true
	_icon.setup(settlement)
	var factor: float = minf(
		preview_size.x / ART_WIDTH, preview_size.y / ART_HEIGHT
	)
	_icon.scale = Vector2(factor, factor)
	# 建筑绘制以地面为原点；把地面放到画布下方，保留上方屋顶空间。
	_icon.position = Vector2(preview_size.x * 0.5, preview_size.y * 0.78)
	_icon.queue_redraw()


func _build_viewport() -> void:
	_container = SubViewportContainer.new()
	_container.name = "BuildingPreviewContainer"
	# 预览尺寸与 SubViewport 一致，关闭 stretch 以便按需调整画布尺寸。
	_container.stretch = false
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.anchor_left = 0.0
	_container.anchor_top = 0.0
	_container.anchor_right = 1.0
	_container.anchor_bottom = 1.0
	_container.offset_left = 0.0
	_container.offset_top = 0.0
	_container.offset_right = 0.0
	_container.offset_bottom = 0.0
	add_child(_container)

	_viewport = SubViewport.new()
	_viewport.name = "BuildingPreviewViewport"
	_viewport.size = Vector2i(int(DEFAULT_SIZE.x), int(DEFAULT_SIZE.y))
	_viewport.transparent_bg = true
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_container.add_child(_viewport)

	_icon = SettlementIconScript.new()
	_icon.name = "BuildingPreviewIcon"
	_icon.visible = false
	_viewport.add_child(_icon)
