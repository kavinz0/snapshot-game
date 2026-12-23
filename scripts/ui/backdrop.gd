class_name Backdrop
extends TextureRect
## The living picture of a map behind the menu and the loading screen. See shaders/backdrop.gdshader.

const DEEP := Color(0.030, 0.034, 0.042) ## the shader fades to this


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


func shade(what: String, value: float) -> void:
	(material as ShaderMaterial).set_shader_parameter(what, value)


static func files(map: MapInfo) -> Array:
	return [map.picture + ".webp", map.picture + "_parts.webp"] if map.picture != "" else []


func show_map(map: MapInfo) -> void:
	visible = map.picture != "" # a map without a picture stays dark instead of showing another one
	if visible:
		texture = load(map.picture + ".webp")
		(material as ShaderMaterial).set_shader_parameter("parts", load(map.picture + "_parts.webp"))
