class_name EvergreenPark
extends Node3D
## Builds a baked map at load time: terrain, instanced scenery, collision, water and sky.

const DIR := "res://assets/parks/evergreen/"
const SOLID_GROUPS := ["prop"]
const PHOTO_DETAIL: Dictionary = Graphics.PROFILES.balanced ## what every photo shows, on every device

## True while the bake renders the reflection panorama: no water, sky, ground cover or colliders.
@export var bake_mode := false

var by_steps := false ## somebody else calls steps(), one after the other, so the screen stays alive

var data: ParkData
var subjects: Array[PhotoSubject] = []

var _mats := {}
var _trees_near: Array[MultiMeshInstance3D] = []
var _trees_far: Array[MultiMeshInstance3D] = []
var _cover: Array[MultiMeshInstance3D] = []


func _ready() -> void:
	if not by_steps:
		for s: Array in steps():
			(s[1] as Callable).call()


const SLICES := 6

## Everything that builds the park, in order: [name of the stage, work].
func steps() -> Array:
	var out := [["Preparing the light", _prepare]]
	for row in 8:
		out.append(["Shaping the ground", _build_terrain.bind(row)])
	for i in SLICES:
		out.append(["Planting trees and flowers", _build_batches.bind(i)])
	out.append(["Planting trees and flowers", _build_landmarks])
	if bake_mode:
		out.append(["", _apply_distances.bind({"tree_lod": 500.0, "cover": 0.0, "density": 0.0})])
		return out
	out.append_array([["Filling the lake", _build_water], ["Filling the lake", _build_sky], ["Filling the lake", _build_collision], ["Placing the animals", _build_subjects], ["Placing the animals", func() -> void:
		Graphics.profile_changed.connect(_on_profile_changed)
		_on_profile_changed()]])
	return out


func _prepare() -> void:
	data = load(DIR + "park.res")
	Atmosphere.apply("golden_hour", data.sun_dir)
	_make_materials()


func _make_materials() -> void:
	var light: Texture2D = load(DIR + "light.res")
	var ground: Texture2D = load(DIR + "ground.res")
	var noise: Texture2D = load(DIR + "noise.res")
	var world: Shader = load("res://shaders/world.gdshader")
	for spec in [["solid", 0.0, 0.0, 3.2], ["tree", 1.0, 0.0, 4.5], ["cover", 0.75, 1.0, 1.5], ["bush", 0.8, 0.0, 2.2]]:
		var m := ShaderMaterial.new()
		m.shader = world
		m.set_shader_parameter("light_map", light)
		m.set_shader_parameter("ground_map", ground)
		m.set_shader_parameter("leaf", spec[1])
		m.set_shader_parameter("ground_blend", spec[2])
		m.set_shader_parameter("shade_height", spec[3])
		_mats[spec[0]] = m
	var terrain := ShaderMaterial.new()
	terrain.shader = load("res://shaders/terrain.gdshader")
	var water := ShaderMaterial.new()
	water.shader = load("res://shaders/water.gdshader")
	water.set_shader_parameter("reflection_map", load(DIR + "reflection.res") if not bake_mode else null)
	var sky := ShaderMaterial.new()
	sky.shader = load("res://shaders/sky.gdshader")
	sky.set_shader_parameter("cloud_map", noise)
	for m: ShaderMaterial in [terrain, water]:
		m.set_shader_parameter("light_map", light)
		m.set_shader_parameter("ground_map", ground)
		m.set_shader_parameter("detail_map", noise)
	_mats["terrain"] = terrain
	_mats["water"] = water
	_mats["sky"] = sky


func _mesh(id: String) -> Mesh:
	return load(DIR + "meshes/%s.res" % id)


func _add_mesh(mesh: Mesh, mat: Material, xform := Transform3D.IDENTITY) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.transform = xform
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m


func _build_terrain(cz: int) -> void:
	for cx in 8:
		_add_mesh(_mesh("terrain_%d_%d" % [cx, cz]), _mats.terrain)
	if cz == 7:
		_add_mesh(_mesh("mountains"), _mats.solid)


func _build_batches(slice: int) -> void:
	var many := data.batches.size()
	for i in range(many * slice / SLICES, many * (slice + 1) / SLICES):
		var b: Dictionary = data.batches[i]
		if bake_mode and b.group in ["grass", "flower"]:
			continue
		var kind: String = "tree" if b.group == "tree" else ("cover" if b.group in ["grass", "flower"] else "solid")
		if (b.mesh as String).begins_with("bush") or b.mesh == "reeds":
			kind = "bush"
		var xf: PackedFloat32Array = b.xf
		if b.group == "tree":
			_trees_near.append(_add_multimesh(b.mesh, xf, _mats[kind]))
			_trees_far.append(_add_multimesh(b.mesh + "_far", xf, _mats[kind]))
			_for_photos(_trees_near[-1], 0.0, PHOTO_DETAIL.tree_lod)
			_for_photos(_trees_far[-1], PHOTO_DETAIL.tree_lod, 0.0)
		else:
			var mi := _add_multimesh(b.mesh, xf, _mats[kind])
			mi.set_meta("group", b.group)
			_cover.append(mi)
			_for_photos(mi, 0.0, _cover_range(b.group, PHOTO_DETAIL), 1.0 if b.group != "grass" else float(PHOTO_DETAIL.density))


func _add_multimesh(mesh_name: String, xf: PackedFloat32Array, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _mesh(mesh_name)
	mm.instance_count = xf.size() / 16
	mm.buffer = xf
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## The view shows as many plants as the graphics profile allows. A photo always shows the same ones,
## or a slow device would take other pictures than a fast one. So photos see plants of their own,
## which the view never draws.
func _for_photos(plants: MultiMeshInstance3D, from: float, to: float, share := 1.0) -> void:
	if bake_mode:
		return
	var twin := plants.duplicate() as MultiMeshInstance3D
	if share < 1.0:
		twin.multimesh = MultiMesh.new()
		twin.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		twin.multimesh.use_colors = true
		twin.multimesh.mesh = plants.multimesh.mesh
		twin.multimesh.instance_count = int(plants.multimesh.instance_count * share)
		twin.multimesh.buffer = plants.multimesh.buffer.slice(0, twin.multimesh.instance_count * 16)
	twin.visibility_range_begin = from
	twin.visibility_range_end = to
	twin.layers = PhotoCapture.PHOTO_LAYER
	plants.layers = PhotoCapture.VIEW_LAYER
	add_child(twin)


func _build_landmarks() -> void:
	for l in data.landmarks:
		_add_mesh(_mesh(l.id), _mats.solid, l.xform)


func _build_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(110, 170)
	plane.subdivide_width = 10
	plane.subdivide_depth = 16
	_add_mesh(plane, _mats.water, Transform3D(Basis.IDENTITY, Vector3(14, ParkData.WATER_Y, -44)))


func _build_sky() -> void:
	var dome := SphereMesh.new()
	dome.radius = 520.0
	dome.height = 1040.0
	dome.radial_segments = 32
	dome.rings = 20
	_add_mesh(dome, _mats.sky).extra_cull_margin = 2000.0


func _on_profile_changed() -> void:
	_apply_distances(Graphics.current())


func _apply_distances(p: Dictionary) -> void:
	var lod: float = p.tree_lod
	for mi in _trees_near:
		mi.visibility_range_end = lod
		mi.visibility_range_end_margin = 4.0
	for mi in _trees_far:
		mi.visibility_range_begin = lod
		mi.visibility_range_begin_margin = 4.0
	for mi in _cover:
		var group: String = mi.get_meta("group")
		mi.visibility_range_end = _cover_range(group, p)
		if group == "prop":
			continue
		mi.visibility_range_end_margin = 3.0
		# Flowers are photo subjects, so every profile shows all of them. Only grass is thinned.
		var share: float = 1.0 if group == "flower" else float(p.density)
		mi.multimesh.visible_instance_count = int(mi.multimesh.instance_count * share)


func _cover_range(group: String, p: Dictionary) -> float:
	if group == "prop":
		return 0.0 if bake_mode else maxf(p.cover * 2.2, 70.0)
	return p.cover * (1.35 if group == "flower" else 1.0)


# --- collision ------------------------------------------------------------------------------

func _build_collision() -> void:
	var ground := StaticBody3D.new()
	ground.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE # photos are still judged while the park rests
	ground.collision_layer = 1
	ground.collision_mask = 0
	var map := HeightMapShape3D.new()
	map.map_width = ParkData.CELLS + 1
	map.map_depth = ParkData.CELLS + 1
	map.map_data = data.heights
	var cs := CollisionShape3D.new()
	cs.shape = map
	cs.scale = Vector3(ParkData.STEP, 1.0, ParkData.STEP)
	ground.add_child(cs)
	add_child(ground)

	var props := StaticBody3D.new()
	props.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE # photos are still judged while the park rests
	props.collision_layer = 2
	props.collision_mask = 0
	add_child(props)
	var rid := props.get_rid()
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.42
	trunk.height = 5.0
	var keep: Array[Shape3D] = [trunk]
	for t in data.trunks:
		PhysicsServer3D.body_add_shape(rid, trunk.get_rid(), Transform3D(Basis.IDENTITY, t + Vector3(0, 2.2, 0)))
	for i in range(0, data.boulders.size(), 4):
		var s := SphereShape3D.new()
		s.radius = data.boulders[i + 3]
		keep.append(s)
		PhysicsServer3D.body_add_shape(rid, s.get_rid(), Transform3D(Basis.IDENTITY, Vector3(data.boulders[i], data.boulders[i + 1], data.boulders[i + 2])))
	for l in data.landmarks:
		for b in l.boxes:
			var s := BoxShape3D.new()
			s.size = b.size
			keep.append(s)
			var basis_local := Basis(Vector3.UP, b.yaw) * Basis(Vector3.BACK, b.pitch) * Basis(Vector3.RIGHT, b.get("tilt", 0.0))
			PhysicsServer3D.body_add_shape(rid, s.get_rid(), l.xform * Transform3D(basis_local, b.at))
	props.set_meta("shapes", keep) # the server does not hold references

	var bounds := StaticBody3D.new()
	bounds.collision_layer = 8
	bounds.collision_mask = 0
	var sides := 24
	for i in sides:
		var a := TAU * i / sides
		var wall := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(TAU * data.play_radius / sides * 1.1, 60, 2)
		wall.shape = box
		wall.transform = Transform3D(Basis(Vector3.UP, -a + PI * 0.5), Vector3(cos(a), 0, sin(a)) * (data.play_radius + 1.0) + Vector3(0, 10, 0))
		bounds.add_child(wall)
	add_child(bounds)


func _build_subjects() -> void:
	for s in data.subjects:
		var p := PhotoSubject.new()
		p.id = s.id
		p.kind = s.kind
		p.label = s.label
		p.zone = s.zone
		p.half = s.half
		p.transform = s.xform
		add_child(p)
		subjects.append(p)
