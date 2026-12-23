class_name Interference
extends ColorRect
## What a disruption does to this screen: the picture in the viewfinder is lost for two seconds.
## Around it, and while the camera is down, there is only a faint veil, so walking and looking go on.
## One rise and one fall, never a flicker. The softer version is an even veil below a third.

var _t := INF
var _length := 2.0
var _finder: Viewfinder


func _init(finder: Viewfinder) -> void:
	_finder = finder


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/interference.gdshader")
	material = m


func start(seconds: float) -> void:
	_length = seconds
	_t = 0.0
	visible = true


func stop() -> void:
	_t = INF
	visible = false


static func strength(t: float, length: float, softer: bool) -> float:
	if t < 0.0 or t >= length:
		return 0.0
	var rise := 0.4 if softer else 0.10
	return (0.30 if softer else 0.90) * minf(t / rise, 1.0) * (1.0 - smoothstep(length - 0.35, length, t))


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	visible = _t < _length
	var softer := Settings.soft_flash or Settings.reduced_effects
	var f := _finder.frame()
	var m: ShaderMaterial = material
	m.set_shader_parameter("strength", strength(_t, _length, softer))
	m.set_shader_parameter("raised", _finder.camera.amount)
	m.set_shader_parameter("frame", Vector4(f.position.x / size.x, f.position.y / size.y, f.end.x / size.x, f.end.y / size.y))
	m.set_shader_parameter("moment", _t)
	m.set_shader_parameter("soft", softer)
