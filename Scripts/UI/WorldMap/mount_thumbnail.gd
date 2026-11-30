class_name MountThumbnail
extends Control
## 交易列表中的马匹缩略图。
##
## 复用 MountVisualConfig 的毛色/马鞍贴图与 HorseVisual 的部件叠放顺序，
## 只把 48×96 的马匹画布等比缩放进固定方形区域，不另建一套马匹美术。
## 这里只绘制静态待机姿态，不包含战斗动画。

const CANVAS_SIZE: Vector2 = Vector2(48.0, 96.0)

## 背包/交易行使用的方形马匹图标缓存，键为毛色 + 马鞍 + 目标尺寸。
static var _icon_texture_cache: Dictionary = {}

var coat_style_id: String = "brown"
var saddle_style_id: String = "saddle_01"

var _textures: Array[Texture2D] = []


## 把实际毛色/马鞍的部件贴图合成为方形图标，供按钮图标等非绘制控件使用。
## 复用 MountVisualConfig 与 HorseVisual 的叠放顺序，不新增马匹美术。
static func build_icon_texture(
	coat_style_id_value: String,
	saddle_style_id_value: String,
	target_size: int
) -> Texture2D:
	var key: String = "%s|%s|%d" % [
		coat_style_id_value, saddle_style_id_value, target_size
	]
	if _icon_texture_cache.has(key):
		return _icon_texture_cache[key] as Texture2D

	var paths: Dictionary = MountVisualConfig.get_coat_paths(coat_style_id_value)
	var layer_paths: Array[String] = [
		str(paths.get("front_leg_1", "")),
		str(paths.get("front_leg_2", "")),
		str(paths.get("back_leg_1", "")),
		str(paths.get("back_leg_2", "")),
		str(paths.get("body", "")),
		MountVisualConfig.get_saddle_path(saddle_style_id_value),
		str(paths.get("head", "")),
	]
	var images: Array[Image] = []
	for path: String in layer_paths:
		if path.is_empty() or not ResourceLoader.exists(path):
			continue
		var texture := load(path) as Texture2D
		if texture == null:
			continue
		var image := texture.get_image()
		if image == null:
			continue
		if image.is_compressed():
			image.decompress()
		if image.get_format() != Image.FORMAT_RGBA8:
			image.convert(Image.FORMAT_RGBA8)
		images.append(image)
	if images.is_empty():
		return null

	var canvas_size := Vector2i.ZERO
	for image: Image in images:
		canvas_size.x = maxi(canvas_size.x, image.get_width())
		canvas_size.y = maxi(canvas_size.y, image.get_height())
	var canvas := Image.create(
		canvas_size.x, canvas_size.y, false, Image.FORMAT_RGBA8
	)
	canvas.fill(Color(0.0, 0.0, 0.0, 0.0))
	for image: Image in images:
		canvas.blend_rect(
			image,
			Rect2i(Vector2i.ZERO, image.get_size()),
			Vector2i.ZERO
		)

	var used := canvas.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return null
	var cropped := canvas.get_region(used)
	var factor: float = minf(
		float(target_size) / float(cropped.get_width()),
		float(target_size) / float(cropped.get_height())
	)
	var target_width: int = maxi(1, int(round(cropped.get_width() * factor)))
	var target_height: int = maxi(1, int(round(cropped.get_height() * factor)))
	cropped.resize(target_width, target_height, Image.INTERPOLATE_NEAREST)

	var icon := Image.create(target_size, target_size, false, Image.FORMAT_RGBA8)
	icon.fill(Color(0.0, 0.0, 0.0, 0.0))
	icon.blit_rect(
		cropped,
		Rect2i(Vector2i.ZERO, Vector2i(target_width, target_height)),
		Vector2i(
			(target_size - target_width) >> 1,
			(target_size - target_height) >> 1
		)
	)
	var result := ImageTexture.create_from_image(icon)
	_icon_texture_cache[key] = result
	return result


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)


## 设置要展示的马匹外观；缺少贴图时由 MountVisualConfig 回退到棕马/基础马鞍。
func setup(p_coat_style_id: String, p_saddle_style_id: String) -> void:
	coat_style_id = p_coat_style_id
	saddle_style_id = p_saddle_style_id
	_reload_textures()
	queue_redraw()


func setup_from_instance(instance: MountInstanceData) -> void:
	if instance == null:
		setup("brown", "saddle_01")
		return
	setup(instance.coat_style_id, instance.saddle_style_id)


func _reload_textures() -> void:
	_textures.clear()
	var paths: Dictionary = MountVisualConfig.get_coat_paths(coat_style_id)
	# 与 HorseVisual.rebuild 的叠放顺序一致：腿 → 身体 → 马鞍 → 马头。
	for key: String in [
		"front_leg_1", "front_leg_2", "back_leg_1", "back_leg_2",
		"body",
	]:
		_append_texture(str(paths.get(key, "")))
	_append_texture(MountVisualConfig.get_saddle_path(saddle_style_id))
	_append_texture(str(paths.get("head", "")))


func _append_texture(path: String) -> void:
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var texture := load(path) as Texture2D
	if texture != null:
		_textures.append(texture)


func _draw() -> void:
	var box: Vector2 = size
	if box.x <= 0.0 or box.y <= 0.0:
		return
	var scale_factor: float = minf(box.x / CANVAS_SIZE.x, box.y / CANVAS_SIZE.y)
	var draw_size: Vector2 = CANVAS_SIZE * scale_factor
	var origin: Vector2 = (box - draw_size) * 0.5
	var target := Rect2(origin, draw_size)
	for texture: Texture2D in _textures:
		draw_texture_rect(texture, target, false)
