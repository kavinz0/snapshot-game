extends Node3D
## Draws the picture behind the menu and the loading screen from the real park, plus a map that tells
## the shader what is water, what is leaves and how near everything is. Development only.
##   tools/gd.sh 55 --resolution 1920x1080 res://scenes/dev/backdrop_shot.tscn -- <folder> [look x z yaw pitch fov ...]

const VIEW := [-15.0, 29.5, -20.0, -3.5, 60.0]
const OUT := "res://assets/maps/evergreen"
## Red: water. Green: how near. Blue: leaves and grass.
const PARTS := "shader_type spatial; render_mode unshaded, cull_disabled; uniform vec3 what; void fragment() { ALBEDO = pow(vec3(what.r, clamp(4.0 / length(VERTEX), 0.0, 1.0) * what.g, what.b), vec3(2.2)); }"

var _park: EvergreenPark
var _cam := Camera3D.new()


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	Graphics.dynamic_resolution = false
	Graphics.set_profile("quality")
	_park = load("res://scenes/environment/evergreen_park.tscn").instantiate()
	add_child(_park)
	add_child(_cam)
	_cam.current = true
	_cam.far = 700.0
	_cam.cull_mask = 0xFFFFF & ~PhotoCapture.NOT_IN_VIEW
	var animals := Wildlife.new()
	add_child(animals)
	animals.populate(_park)
	if args.size() > 1: # looking for a view
		for i in range(1, args.size(), 6):
			_look(Array(args).slice(i + 1, i + 6).map(func(a: String) -> float: return float(a)))
			await _save("%s/%s.png" % [args[0], args[i]])
		print("[sun] ", _park.data.sun_dir, " ", _park.data.landmarks.map(func(l: Dictionary) -> Array: return [l.id, l.xform.origin.round()]))
	else:
		_look(VIEW)
		await _save(OUT + ".webp")
		for g: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
			var m := ShaderMaterial.new()
			m.shader = Shader.new()
			m.shader.code = PARTS
			var was: Material = g.material_override
			m.set_shader_parameter("what", Vector3(float(was == _park._mats.water), float(was != _park._mats.sky), float(was in [_park._mats.tree, _park._mats.cover, _park._mats.bush])))
			g.material_override = m
		await _save(OUT + "_parts.webp")
	get_tree().quit()


func _look(v: Array) -> void: # x, z, yaw, pitch in degrees, field of view; height is above the ground or water
	_cam.position = Vector3(v[0], maxf(_park.data.height_at(v[0], v[1]), ParkData.WATER_Y) + 1.7, v[1])
	_cam.rotation_degrees = Vector3(v[3], v[2], 0)
	_cam.fov = v[4]


func _save(path: String) -> void:
	for i in 12:
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if path.ends_with("_parts.webp"):
		img.resize(640, 360, Image.INTERPOLATE_BILINEAR)
	if path.ends_with(".png"):
		img.save_png(path)
	else:
		img.save_webp(path, true, 0.86)
	print("[shot] ", path)
