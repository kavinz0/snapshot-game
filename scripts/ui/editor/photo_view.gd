class_name PhotoView
extends Control
## Draws one photo with its edit through the develop shader. Used at every size.

var texture: Texture2D
var edit: PhotoEdit
var cover := true ## fill the control; false draws exactly the finished crop
var framing := false ## crop tool: the whole photo, uncropped
var corner := 8.0
var visible_box := Rect2() ## rounds the corners of a part of the control; empty = all of it

var _mat := ShaderMaterial.new()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mat.shader = load("res://shaders/develop.gdshader")
	material = _mat


func _ready() -> void:
	resized.connect(refresh)


func show_photo(photo: Photo, with: PhotoEdit) -> void:
	texture = photo.texture if photo else null
	edit = with
	_mat.set_shader_parameter("grain_seed", photo.number if photo else 0)
	refresh()


func refresh() -> void:
	queue_redraw()
	if edit == null or size.x < 1.0 or size.y < 1.0:
		return
	for id: String in PhotoEdit.ADJUSTMENTS:
		_mat.set_shader_parameter(id, edit.value(id) / PhotoEdit.ADJUSTMENTS[id].span)
	var frame := edit.frame()
	var window := Rect2(0, 0, 1, 1) if framing else frame
	if cover:
		var shape := window.size.x / window.size.y * PhotoEdit.SOURCE_ASPECT
		var mine := size.x / size.y
		var keep := Vector2(minf(mine / shape, 1.0), minf(shape / mine, 1.0)) * window.size
		window = Rect2(window.get_center() - keep * 0.5, keep)
	var round_box := visible_box if visible_box.has_area() else Rect2(Vector2.ZERO, size)
	_mat.set_shader_parameter("window", Vector4(window.position.x, window.position.y, window.size.x, window.size.y))
	_mat.set_shader_parameter("frame", Vector4(frame.position.x, frame.position.y, frame.size.x, frame.size.y))
	_mat.set_shader_parameter("turn", deg_to_rad(edit.angle))
	_mat.set_shader_parameter("photo_aspect", PhotoEdit.SOURCE_ASPECT)
	_mat.set_shader_parameter("box", size)
	_mat.set_shader_parameter("visible_box", Vector4(round_box.position.x, round_box.position.y, round_box.size.x, round_box.size.y))
	_mat.set_shader_parameter("corner", minf(corner, minf(round_box.size.x, round_box.size.y) * 0.5))


func _draw() -> void:
	if texture:
		draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)
