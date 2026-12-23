class_name Backdrop
extends TextureRect
## The living picture of a map behind the menu and the loading screen. See shaders/backdrop.gdshader.

const DEEP := Color(0.030, 0.034, 0.042) ## the shader fades to this

var _map: MapInfo


func _init() -> void:
	expand_mode = EXPAND_IGNORE_SIZE
	stretch_mode = STRETCH_KEEP_ASPECT_COVERED
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/backdrop.gdshader")
	material = m
	Settings.changed.connect(_calm)
	_calm()


func _calm() -> void:
	shade("moving", 0.0 if Settings.reduced_effects else 1.0)


func shade(what: String, value: Variant) -> void:
	(material as ShaderMaterial).set_shader_parameter(what, value)


static func files(map: MapInfo) -> Array:
	return [map.picture + ".webp", map.picture + "_parts.webp"] if map.picture != "" else []


func show_map(map: MapInfo) -> void:
	_map = map
	_fetch()


## The picture only takes graphics memory while somebody can see it.
func _fetch() -> void:
	var on := _map != null and _map.picture != "" and is_visible_in_tree()
	texture = load(_map.picture + ".webp") if on else null # a map without a picture stays dark
	shade("parts", load(_map.picture + "_parts.webp") if on else null)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_ENTER_TREE:
		_fetch()
