class_name Critter
extends PhotoSubject
## One animal. Its position is a pure function of the match clock and its seed, so every player
## and the server see the same animal in the same place without sending anything.

enum Species { DUCK, DEER, BUTTERFLY }

var species := Species.DUCK
var seed_value := 0
var home := Vector3.ZERO
var data: ParkData

var _mat: ShaderMaterial
var _r: PackedFloat32Array = [] ## this animal's fixed random numbers


func setup(kind_id: Species, seed_number: int, at: Vector3, park: ParkData, light_map: Texture2D) -> void:
	species = kind_id
	seed_value = seed_number
	home = at
	data = park
	moves = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_number * 7919 + kind_id)
	for i in 8:
		_r.append(rng.randf())
	var mesh_name := "duck"
	match species:
		Species.DUCK:
			kind = "duck"; label = "Duck"; zone = "Lakeside"; half = Vector3(0.34, 0.34, 0.62)
			mesh_name = "duck" if _r[7] < 0.6 else "duck_hen"
		Species.DEER:
			kind = "deer"; label = "Deer"; zone = "Old Forest"; half = Vector3(0.38, 0.95, 1.0)
			mesh_name = "deer"
		Species.BUTTERFLY:
			kind = "butterfly"; label = "Butterfly"; zone = "Flower Gardens"; half = Vector3(0.22, 0.12, 0.17)
			mesh_name = "butterfly"
	id = "%s_%d" % [kind, seed_number]
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/creature.gdshader")
	_mat.set_shader_parameter("light_map", light_map)
	_mat.set_shader_parameter("hip", 1.0)
	_mat.set_shader_parameter("neck", Vector2(1.12, -0.5) if species == Species.DEER else Vector2(0.2, -0.24))
	var m := MeshInstance3D.new()
	m.mesh = load(EvergreenPark.DIR + "meshes/%s.res" % mesh_name)
	m.material_override = _mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = Vector3(0, -mesh_lift(), 0)
	m.scale = Vector3.ONE * mesh_scale()
	# Every profile draws animals to the same distance: they are objectives.
	m.visibility_range_end = 150.0 if species != Species.BUTTERFLY else 60.0
	add_child(m)


func mesh_scale() -> float:
	return 1.35 if species == Species.DUCK else (1.15 if species == Species.BUTTERFLY else 1.0)


func mesh_lift() -> float: ## the node sits at the animal's middle, the mesh at its feet
	return 0.28 if species == Species.DUCK else (0.92 if species == Species.DEER else 0.0)


## Position and heading at a moment of the match. No state, no physics.
func pose_at(t: float) -> Dictionary:
	match species:
		Species.DUCK:
			var p := _swim(t)
			var ahead := _swim(t + 0.25)
			var bob := sin(t * 1.9 + _r[0] * TAU) * 0.018
			return {"at": Vector3(p.x, mesh_lift() + bob - 0.02, p.y), "dir": ahead - p, "walk": 0.0, "nod": sin(t * 2.3 + _r[1] * 9.0) * 0.10}
		Species.DEER:
			return _wander(t)
		_:
			var u := t * (0.55 + _r[0] * 0.3) + _r[1] * 40.0
			var at := home + Vector3(sin(u * 1.3) * 1.5 + sin(u * 2.9 + 1.0) * 0.5, 0.95 + sin(u * 2.1) * 0.35 + sin(u * 5.3) * 0.10, cos(u * 1.1) * 1.5 + cos(u * 3.1) * 0.45)
			return {"at": at, "dir": Vector2(cos(u * 1.3) * 1.95 + cos(u * 2.9 + 1.0) * 1.45, -sin(u * 1.1) * 1.65 - sin(u * 3.1) * 1.4), "walk": 1.0, "nod": 0.0}


func _swim(t: float) -> Vector2:
	var w := (0.10 + _r[2] * 0.07) * (1.0 if _r[3] > 0.5 else -1.0)
	var a := t * w + _r[4] * TAU
	var r := 2.6 + _r[5] * 2.4
	return Vector2(home.x + cos(a) * r + cos(a * 2.0 + _r[6] * 6.0) * 0.9, home.z + sin(a) * r * 0.75 + sin(a * 3.0) * 0.4)


## Graze, walk to the next spot, graze again. Six spots in a loop.
func _wander(t: float) -> Dictionary:
	const SPOTS := 6
	const GRAZE := 5.5
	const SPEED := 1.15
	var pts: Array[Vector2] = []
	for i in SPOTS:
		var a := TAU * (i + _r[i] * 0.6) / SPOTS
		var r := 3.0 + _r[(i + 3) % 8] * 5.0
		pts.append(Vector2(home.x + cos(a) * r, home.z + sin(a) * r))
	var legs: Array[float] = []
	var loop := 0.0
	for i in SPOTS:
		var walk_time := pts[i].distance_to(pts[(i + 1) % SPOTS]) / SPEED
		legs.append(walk_time)
		loop += walk_time + GRAZE
	var u := fposmod(t + _r[7] * loop, loop)
	for i in SPOTS:
		var a := pts[i]
		var b := pts[(i + 1) % SPOTS]
		if u < GRAZE:
			var down := smoothstep(0.0, 1.0, u) * (1.0 - smoothstep(GRAZE - 1.2, GRAZE - 0.3, u))
			var before := pts[(i + SPOTS - 1) % SPOTS]
			var d := (a - before).normalized().slerp((b - a).normalized(), smoothstep(GRAZE - 1.4, GRAZE, u))
			var look := sin(u * 1.1 + _r[1] * 9.0) * 0.06
			return {"at": _on_ground(a), "dir": d, "walk": 0.0, "nod": -1.75 * down * (1.0 if _r[0] < 0.8 else 0.15) + look}
		u -= GRAZE
		if u < legs[i]:
			return {"at": _on_ground(a.lerp(b, u / legs[i])), "dir": b - a, "walk": smoothstep(0.0, 0.4, u) * smoothstep(0.0, 0.4, legs[i] - u), "nod": -0.08}
		u -= legs[i]
	return {"at": _on_ground(pts[0]), "dir": pts[1] - pts[0], "walk": 0.0, "nod": 0.0}


func _on_ground(p: Vector2) -> Vector3:
	return Vector3(p.x, data.height_at(p.x, p.y) + mesh_lift(), p.y)


func show_at(t: float) -> void:
	var p := pose_at(t)
	var d: Vector2 = p.dir
	var yaw := atan2(-d.x, -d.y)
	transform = Transform3D(Basis(Vector3.UP, yaw), p.at)
	match species:
		Species.BUTTERFLY:
			_mat.set_shader_parameter("flap", 0.25 + sin(t * (17.0 + _r[2] * 5.0) + _r[3] * 9.0) * 1.0)
		Species.DEER:
			_mat.set_shader_parameter("walk", p.walk)
			_mat.set_shader_parameter("stride", t * 0.95)
			_mat.set_shader_parameter("nod", p.nod)
		_:
			_mat.set_shader_parameter("nod", p.nod)
