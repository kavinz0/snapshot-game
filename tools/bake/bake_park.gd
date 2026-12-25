extends Node
## Offline bake for Evergreen Park, in three stages that can be rerun alone:
##   tools/gd.sh 60 --headless res://tools/bake/bake_park.tscn -- geometry
##   tools/gd.sh 60 --headless res://tools/bake/bake_park.tscn -- surfaces (part of geometry)
##   tools/gd.sh 60 --headless res://tools/bake/bake_park.tscn -- ways     (after geometry)
##   tools/gd.sh 60 res://tools/bake/bake_park.tscn -- light        (needs a window)
##   tools/gd.sh 60 res://tools/bake/bake_park.tscn -- reflection   (needs a window)
## Writes assets/parks/evergreen/*. Same input, same output: the seed is fixed.

const OUT := "res://assets/parks/evergreen/"
const MAP := 1024
const CELL_TREES := 32.0
const CELL_COVER := 16.0

var layout := EvergreenLayout.new()
var rng := RandomNumberGenerator.new()
var data := ParkData.new()
var meshes := {}
var path_dist := PackedFloat32Array() ## metres from the nearest path edge, MAP^2
var scatter := {} ## mesh name -> Array[Transform3D + Color]
var occupied := {} ## 2 m hash of placed trunks
var paths: Array = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var stages := OS.get_cmdline_user_args()
	for stage in (stages if stages.size() > 0 else PackedStringArray(["geometry", "light", "reflection"])):
		var t0 := Time.get_ticks_msec()
		match stage:
			"geometry": _bake_geometry()
			"surfaces":
				data = load(OUT + "park.res")
				_bake_surfaces()
				_save(data, OUT + "park.res")
			"ways": await _bake_ways()
			"photographer": _save(BakeFauna.photographer(), OUT + "meshes/photographer.res")
			"light":
				data = load(OUT + "park.res")
				await _bake_light()
			"reflection": await _bake_reflection()
		print("[bake] %s took %d ms" % [stage, Time.get_ticks_msec() - t0])
	get_tree().quit()


func _bake_geometry() -> void:
	rng.seed = 20261222
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "meshes"))
	_make_meshes()
	_step("meshes")
	_make_heights()
	_step("terrain")
	_make_path_field()
	_step("paths")
	_save_texture(_ground_paint(), "ground")
	_step("ground paint")
	_save_texture(_noise_pack(), "noise")
	_step("noise")
	_place_landmarks()
	_place_trees()
	_place_cover()
	_step("placement")
	_flush_batches()
	data.display_name = "Evergreen Park"
	data.sun_dir = EvergreenLayout.SUN.normalized()
	var s := EvergreenLayout.SPAWN
	data.spawn = Vector3(s.x, data.height_at(s.x, s.y), s.y)
	data.spawn_yaw = -0.02
	_bake_surfaces()
	_save(data, OUT + "park.res")


var _last_step := 0
func _step(what: String) -> void:
	var now := Time.get_ticks_msec()
	print("[bake]   %s %d ms" % [what, now - _last_step])
	_last_step = now


func _save(res: Resource, path: String) -> void:
	var err := ResourceSaver.save(res, path, ResourceSaver.FLAG_COMPRESS)
	assert(err == OK, "could not save " + path)


func _save_texture(img: Image, texture_name: String) -> void:
	_save(ImageTexture.create_from_image(img), OUT + texture_name + ".res")


# --- meshes ---------------------------------------------------------------------------------

func _make_meshes() -> void:
	var f := BakeFlora
	for near in [true, false]:
		var s := "" if near else "_far"
		meshes["pine_a" + s] = f.pine(1, 11.5, near)
		meshes["pine_b" + s] = f.pine(2, 8.2, near)
		meshes["oak_a" + s] = f.broadleaf(3, 9.5, near, f.LEAF_TOP, f.LEAF_LOW, 6 if near else 5)
		meshes["oak_b" + s] = f.broadleaf(9, 8.0, near, Color("c9a23f"), Color("6f5a2c", 0.55), 6 if near else 5)
		meshes["birch" + s] = f.birch(5, 9.0, near)
	meshes["bush_green"] = f.bush(6, Color("97a548"), Color("40592f", 0.6))
	meshes["bush_pink"] = f.bush(7, Color("8aa04a"), Color("3f5a34", 0.6), Color("e88aa0"))
	meshes["rock"] = f.rock(8)
	meshes["slab"] = _slab()
	meshes["grass"] = f.grass(10, 10, 0.52, Color("8fae45"), Color("4b6b2f", 0.6))
	meshes["grass_dry"] = f.grass(11, 9, 0.78, Color("c4b356"), Color("6b7034", 0.6))
	meshes["flower_pink"] = f.flowers(12, Color("d9527f"), Color("f49ab4"))
	meshes["flower_violet"] = f.flowers(13, Color("7a55b8"), Color("a98be0"), 8, 0.58)
	meshes["flower_white"] = f.flowers(14, Color("f0dfc8"), Color("fff6e4"), 8, 0.42)
	meshes["flower_gold"] = f.flowers(15, Color("e58a2b"), Color("f7bf4f"), 7, 0.46)
	meshes["reeds"] = f.reeds(16)
	meshes["lily"] = f.lily(17, false)
	meshes["lily_bloom"] = f.lily(18, true)
	var built_by := {
		"gazebo": BakeLandmarks.gazebo, "bridge": BakeLandmarks.bridge, "dock": BakeLandmarks.dock,
		"fountain": BakeLandmarks.fountain, "lookout": BakeLandmarks.lookout, "playground": BakeLandmarks.playground,
		"stones": BakeLandmarks.stones, "bench": BakeLandmarks.bench, "lamp": BakeLandmarks.lamp, "log_seat": BakeLandmarks.log_seat,
	}
	for id: String in built_by:
		var built: Dictionary = built_by[id].call()
		meshes[id] = built.mesh
		meshes[id + ":boxes"] = built.boxes
	for id: String in {"duck": 0, "duck_hen": 0, "deer": 0, "butterfly": 0, "handheld": 0, "photographer": 0}:
		meshes[id] = {"duck": BakeFauna.duck.bind(true), "duck_hen": BakeFauna.duck.bind(false), "deer": BakeFauna.deer, "butterfly": BakeFauna.butterfly, "handheld": BakeFauna.handheld, "photographer": BakeFauna.photographer}[id].call()
	meshes["mountains"] = BakeLandmarks.mountains(atan2(EvergreenLayout.SUN.z, EvergreenLayout.SUN.x))
	for id: String in meshes:
		if not id.contains(":"):
			_save(meshes[id], OUT + "meshes/%s.res" % id)


func _slab() -> ArrayMesh:
	var k := MeshKit.new(30)
	var n := 7
	var c := Color("b3a797")
	var top: Array[Vector3] = []
	for i in n:
		var a := TAU * i / n
		var r := 0.42 * k.rng.randf_range(0.8, 1.15)
		top.append(Vector3(cos(a) * r, 0.045, sin(a) * r * 0.8))
	for i in n:
		var a := top[i]
		var b := top[(i + 1) % n]
		k.tri(Vector3(0, 0.055, 0), b, a, k.vary(c, 0.03))
		k.quad(a, b, b * 1.08 + Vector3(0, -0.1, 0), a * 1.08 + Vector3(0, -0.1, 0), Color(c.darkened(0.3), 0.7))
	return k.commit()


# --- ground ---------------------------------------------------------------------------------

func _make_heights() -> void:
	var n := ParkData.CELLS + 1
	data.heights.resize(n * n)
	for z in n:
		for x in n:
			data.heights[z * n + x] = layout.height((x - ParkData.CELLS * 0.5) * ParkData.STEP, (z - ParkData.CELLS * 0.5) * ParkData.STEP)
	for cz in 8:
		for cx in 8:
			_save(_terrain_chunk(cx * 16, cz * 16), OUT + "meshes/terrain_%d_%d.res" % [cx, cz])


func _terrain_chunk(ox: int, oz: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in 17:
		for x in 17:
			var wx := (ox + x - ParkData.CELLS * 0.5) * ParkData.STEP
			var wz := (oz + z - ParkData.CELLS * 0.5) * ParkData.STEP
			st.set_normal(data.normal_at(wx, wz))
			st.add_vertex(Vector3(wx, data.height_at(wx, wz), wz))
	for z in 16:
		for x in 16:
			var i := z * 17 + x
			for j in [i, i + 1, i + 18, i, i + 18, i + 17]:
				st.add_index(j)
	return st.commit()


func _make_path_field() -> void:
	path_dist.resize(MAP * MAP)
	path_dist.fill(99.0)
	var px := ParkData.SIZE / MAP
	for p in EvergreenLayout.PATHS:
		var pts := EvergreenLayout.curve(p.pts)
		paths.append(pts)
		for q in pts:
			var cx := int((q.x / ParkData.SIZE + 0.5) * MAP)
			var cz := int((q.y / ParkData.SIZE + 0.5) * MAP)
			for dz in range(-18, 19):
				for dx in range(-18, 19):
					var x := cx + dx
					var z := cz + dz
					if x < 0 or z < 0 or x >= MAP or z >= MAP:
						continue
					var d := Vector2((x + 0.5) * px - ParkData.SIZE * 0.5 - q.x, (z + 0.5) * px - ParkData.SIZE * 0.5 - q.y).length() - float(p.w)
					if d < path_dist[z * MAP + x]:
						path_dist[z * MAP + x] = d


func path_at(x: float, z: float) -> float:
	var ix := clampi(int((x / ParkData.SIZE + 0.5) * MAP), 0, MAP - 1)
	var iz := clampi(int((z / ParkData.SIZE + 0.5) * MAP), 0, MAP - 1)
	return path_dist[iz * MAP + ix]


func _ground_paint() -> Image:
	var img := Image.create(MAP, MAP, false, Image.FORMAT_RGB8)
	var meadow := Color("7d9c42")
	var deep := Color("557a36")
	var dry := Color("a8a250")
	var needles := Color("7d5c38")
	var moss := Color("5d6a35")
	var dirt := Color("b0906a")
	var dirt_edge := Color("8d7548")
	var sand := Color("c4a877")
	var bed := Color("5c6a50")
	var px := ParkData.SIZE / MAP
	var garden: Vector2 = EvergreenLayout.LANDMARKS.fountain.at
	var play: Vector2 = EvergreenLayout.LANDMARKS.playground.at
	for iz in MAP:
		var z := (iz + 0.5) * px - ParkData.SIZE * 0.5
		for ix in MAP:
			var x := (ix + 0.5) * px - ParkData.SIZE * 0.5
			var a := layout.noise(x, z, 0.7)
			var b := layout.noise(z, x, 2.6)
			var y := data.height_at(x, z)
			var c := deep.lerp(meadow, clampf(0.55 + a * 1.1 + b * 0.35, 0.0, 1.0))
			c = c.lerp(dry, clampf(smoothstep(2.5, 9.0, y) * 0.8 + maxf(b, 0.0) * 0.5, 0.0, 0.85))
			var f := layout.forest(x, z)
			c = c.lerp(needles.lerp(moss, clampf(0.35 + a * 1.4 + b * 0.6, 0.0, 1.0)), f * 0.88)
			var g := Vector2(x, z).distance_to(garden)
			if g < 24.0: # mown garden lawn with soft stripes
				var stripe := 0.5 + 0.5 * sin((x + z) * 1.6)
				c = c.lerp(Color("7f9a42").lerp(Color("6d8a3a"), smoothstep(0.35, 0.65, stripe)), 1.0 - smoothstep(18.0, 24.0, g))
				if g < 7.2:
					c = dirt.lightened(0.10 + b * 0.05)
			var pg := Vector2(x, z).distance_to(play + Vector2(-1.5, 0.5))
			c = c.lerp(sand.darkened(0.03 - b * 0.05), 1.0 - smoothstep(7.0, 8.2, pg + a * 2.0))
			var s := y
			if s < 0.42:
				c = c.lerp(sand, 1.0 - smoothstep(0.16, 0.42, s + b * 0.10))
			if s < 0.02:
				c = c.lerp(bed, smoothstep(0.02, -0.5, s))
			var d := path_dist[iz * MAP + ix]
			if d < 1.4 and y > 0.0:
				d += b * 0.35
				c = c.lerp(dirt_edge, (1.0 - smoothstep(0.1, 1.0, d)) * 0.7)
				c = c.lerp(dirt.darkened(clampf(-a * 0.18, -0.08, 0.14)), 1.0 - smoothstep(-0.25, 0.15, d))
			img.set_pixel(ix, iz, c)
	img.generate_mipmaps()
	return img


## What each square metre sounds like underfoot. Follows the same rules as the paint above.
func _bake_surfaces() -> void:
	var n := int(ParkData.SIZE)
	data.ground.resize(n * n)
	var ways := []
	for p in EvergreenLayout.PATHS:
		ways.append([EvergreenLayout.curve(p.pts), float(p.w), p.slab])
	var stones := {}
	for b in data.batches:
		if b.mesh == "slab":
			for i in range(0, b.xf.size(), 16):
				stones[Vector2i(floori(b.xf[i + 3]), floori(b.xf[i + 11]))] = true
	for iz in n:
		for ix in n:
			var at := Vector2(ix + 0.5, iz + 0.5) - Vector2.ONE * ParkData.SIZE * 0.5
			var y := data.height_at(at.x, at.y)
			var kind := "dirt" if layout.forest(at.x, at.y) > 0.6 else "grass"
			if y < 0.3 or at.distance_to(EvergreenLayout.LANDMARKS.playground.at + Vector2(-1.5, 0.5)) < 7.4:
				kind = "sand"
			if at.distance_to(EvergreenLayout.LANDMARKS.fountain.at) < 7.0:
				kind = "gravel"
			for w in ways:
				for q: Vector2 in w[0]:
					if absf(q.x - at.x) < w[1] and at.distance_squared_to(q) < w[1] * w[1]:
						kind = ("stone" if stones.has(Vector2i(at.floor())) else "gravel") if w[2] else "dirt"
						break
			data.ground[iz * n + ix] = Surface.ALL.find(kind)


## R fine mottling, G broad mottling, B clouds, A ripples. All tile.
func _noise_pack() -> Image:
	var n := 512
	var parts: Array[PackedByteArray] = []
	for spec in [[0.045, 4, 0.55, 71], [0.012, 3, 0.5, 72], [0.0062, 6, 0.52, 73], [0.022, 2, 0.4, 74]]:
		var f := FastNoiseLite.new()
		f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		f.frequency = spec[0]
		f.fractal_octaves = spec[1]
		f.fractal_gain = spec[2]
		f.seed = spec[3]
		var im := f.get_seamless_image(n, n, false, false, 0.2)
		im.convert(Image.FORMAT_L8)
		parts.append(im.get_data())
	var out := PackedByteArray()
	out.resize(n * n * 4)
	for i in n * n:
		for c in 4:
			out[i * 4 + c] = parts[c][i]
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, out)
	img.generate_mipmaps()
	return img


# --- placement ------------------------------------------------------------------------------

func _add(mesh_name: String, t: Transform3D, tint := Color.WHITE) -> void:
	if not scatter.has(mesh_name):
		scatter[mesh_name] = []
	scatter[mesh_name].append([t, tint])


func _spot(x: float, z: float, scale_value := 1.0, sink := 0.0, align := 0.0, yaw := -1.0) -> Transform3D:
	var up := Vector3.UP.lerp(data.normal_at(x, z), align).normalized()
	var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU if yaw < 0.0 else yaw)
	return Transform3D(b.scaled_local(Vector3.ONE * scale_value), Vector3(x, data.height_at(x, z) - sink, z))


func _tint(amount := 0.10) -> Color:
	var warm := rng.randf_range(-amount, amount)
	var v := 1.0 + rng.randf_range(-amount, amount * 0.6)
	return Color(clampf(v + warm * 0.6, 0, 1.3), v, clampf(v - warm * 0.5, 0, 1.3))


func _clear_of_landmarks(p: Vector2, extra := 0.0) -> bool:
	for id in EvergreenLayout.LANDMARKS:
		var l: Dictionary = EvergreenLayout.LANDMARKS[id]
		if p.distance_to(l.at) < l.clear + extra:
			return false
	return true


## The view from the spawn meadow across the lake stays open: it is the first thing players see.
func _in_vista(p: Vector2) -> bool:
	var v := p - EvergreenLayout.SPAWN - Vector2(0, 5)
	var a := atan2(v.x, -v.y)
	return v.y < 0.0 and a > -0.62 and a < 0.62 and p.y > -26.0


func _crowded(p: Vector2, gap: float) -> bool:
	var r := ceili(gap / 2.0)
	var c := Vector2i((p / 2.0).floor())
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			for q: Vector2 in occupied.get(c + Vector2i(dx, dz), []):
				if q.distance_to(p) < gap:
					return true
	return false


func _occupy(p: Vector2) -> void:
	var c := Vector2i((p / 2.0).floor())
	if not occupied.has(c):
		occupied[c] = []
	occupied[c].append(p)


func _subject(id: String, kind: String, label: String, zone: String, xform: Transform3D, half: Vector3) -> void:
	data.subjects.append({"id": id, "kind": kind, "label": label, "zone": zone, "xform": xform, "half": half})


func _place_landmarks() -> void:
	for id in EvergreenLayout.LANDMARKS:
		var l: Dictionary = EvergreenLayout.LANDMARKS[id]
		var t := Transform3D(Basis(Vector3.UP, l.yaw), Vector3(l.at.x, l.base, l.at.y))
		data.landmarks.append({"id": id, "xform": t, "boxes": meshes[id + ":boxes"]})
		var shift: Vector3 = l.get("shift", Vector3.ZERO)
		_subject(id, id, l.label, l.zone, t * Transform3D(Basis.IDENTITY, shift + Vector3(0, l.lift, 0)), l.half)
	for i in EvergreenLayout.BENCHES.size():
		var b: Vector3 = EvergreenLayout.BENCHES[i]
		var t := _spot(b.x, b.y, 1.0, 0.0, 0.0, b.z)
		data.landmarks.append({"id": "bench", "xform": t, "boxes": meshes["bench:boxes"]})
		_subject("bench_%d" % i, "bench", "a park bench", _zone(b.x, b.y), t * Transform3D(Basis.IDENTITY, Vector3(0, 0.55, -0.1)), Vector3(0.95, 0.5, 0.35))
		_occupy(Vector2(b.x, b.y))
	for p: Vector2 in EvergreenLayout.LAMPS:
		data.landmarks.append({"id": "lamp", "xform": _spot(p.x, p.y), "boxes": meshes["lamp:boxes"]})
		_occupy(p)
	for l: Vector3 in EvergreenLayout.LOGS:
		data.landmarks.append({"id": "log_seat", "xform": _spot(l.x, l.y, 1.0, 0.0, 0.8, l.z), "boxes": meshes["log_seat:boxes"]})
		_occupy(Vector2(l.x, l.y))


func _zone(x: float, z: float) -> String:
	if layout.forest(x, z) > 0.5 or x < -48.0:
		return "Old Forest"
	if x > 46.0 and z < 22.0:
		return "Flower Gardens"
	if x > 46.0:
		return "Lookout Hill"
	if z > 42.0 and x > 14.0:
		return "Playground"
	return "Lakeside"


func _place_trees() -> void:
	var placed := 0
	# Framing trees by hand: the big oak and pines that bracket the opening view.
	for h in [["oak_a", -26.5, 26.5, 1.45], ["oak_b", -47.0, 2.0, 1.2], ["pine_a", 46.0, -24.0, 1.15], ["pine_a", 50.0, -29.0, 0.95], ["birch", 9.5, 41.5, 1.0], ["birch", 12.0, 43.5, 0.85], ["oak_a", 34.0, 38.0, 1.1]]:
		_tree(h[0], Vector2(h[1], h[2]), h[3])
	for attempt in 26000:
		if placed > 900:
			break
		var p := Vector2(rng.randf_range(-126, 126), rng.randf_range(-126, 126))
		var r := p.length()
		if r > 127.0 or layout.shore(p.x, p.y) < 2.6 or path_at(p.x, p.y) < 1.5:
			continue
		if not _clear_of_landmarks(p, 1.0) or _in_vista(p) or p.distance_to(EvergreenLayout.CLEARING) < 13.0 or p.distance_to(EvergreenLayout.SPAWN) < 9.0:
			continue
		var f := layout.forest(p.x, p.y)
		var rim := smoothstep(84.0, 104.0, r)
		var grove := smoothstep(0.02, 0.40, layout.noise(p.x, p.y, 0.45))
		var want := maxf(maxf(f * 0.85, rim * 0.9), grove * 0.34)
		if p.distance_to(EvergreenLayout.LANDMARKS.fountain.at) < 26.0 or p.distance_to(EvergreenLayout.LANDMARKS.lookout.at) < 20.0:
			want *= 0.12
		if rng.randf() > want or _crowded(p, lerpf(5.2, 3.4, maxf(f, rim))):
			continue
		var pick := rng.randf()
		var kind := "pine_a" if pick < 0.55 else "pine_b"
		if f < 0.45 and rim < 0.6:
			kind = "oak_a" if pick < 0.45 else ("oak_b" if pick < 0.68 else ("birch" if pick < 0.88 else "pine_b"))
		elif rim >= 0.6 and f < 0.45 and pick > 0.72:
			kind = "oak_b" if pick > 0.86 else "birch"
		_tree(kind, p, rng.randf_range(0.78, 1.28))
		placed += 1
	print("[bake] trees ", placed)


func _tree(kind: String, p: Vector2, s: float) -> void:
	_add(kind, _spot(p.x, p.y, s, 0.05), _tint(0.09))
	_occupy(p)
	if p.length() < data.play_radius + 6.0:
		data.trunks.append(Vector3(p.x, data.height_at(p.x, p.y), p.y))


func _place_cover() -> void:
	# Flower beds: rings around the fountain, drifts by the paths and the spawn meadow.
	var garden: Vector2 = EvergreenLayout.LANDMARKS.fountain.at
	var kinds := ["flower_pink", "flower_violet", "flower_white", "flower_gold"]
	var beds: Array = []
	for i in 8:
		var a := TAU * i / 8.0 + 0.2
		beds.append([garden + Vector2(cos(a), sin(a)) * 11.5, 2.5, kinds[i % 4], 52])
	for i in 6:
		var a := TAU * i / 6.0 + 0.5
		beds.append([garden + Vector2(cos(a), sin(a)) * 18.0, 2.2, kinds[(i + 2) % 4], 34])
	for b in [[-15, 41, 2.6, 0, 54], [-2.5, 41.5, 2.4, 1, 46], [-13.5, 47, 1.8, 1, 26], [0.5, 47.5, 2.0, 0, 30], [-3.5, 31, 1.7, 0, 24], [-38, 26, 2.2, 2, 34], [-36, -3, 1.9, 1, 28], [36, 20, 2.2, 3, 34], [40, -26, 1.8, 0, 26], [20, 40, 1.8, 2, 26], [-52, -36, 2.4, 2, 34], [58, 36, 2.2, 3, 30], [70, 38, 2.0, 1, 26], [-58, 28, 2.0, 1, 26], [-14, -44, 1.9, 0, 26]]:
		beds.append([Vector2(b[0], b[1]), b[2], kinds[b[3]], b[4]])
	var names := {"flower_pink": "pink flowers", "flower_violet": "violet flowers", "flower_white": "white flowers", "flower_gold": "golden flowers"}
	for i in beds.size():
		var b: Array = beds[i]
		var put := 0
		for j in int(b[3]) * 2:
			if put >= b[3]:
				break
			var a := rng.randf() * TAU
			var p: Vector2 = b[0] + Vector2(cos(a), sin(a)) * b[1] * sqrt(rng.randf())
			if path_at(p.x, p.y) < 0.25 or layout.shore(p.x, p.y) < 0.8:
				continue
			_add(b[2] if rng.randf() < 0.86 else kinds[rng.randi() % 4], _spot(p.x, p.y, rng.randf_range(0.8, 1.3), 0.03, 0.6), _tint(0.08))
			put += 1
		var c: Vector2 = b[0]
		var at := Vector3(c.x, data.height_at(c.x, c.y), c.y)
		data.flower_spots.append(at)
		_subject("flowers_%d" % i, b[2], names[b[2]], _zone(c.x, c.y), Transform3D(Basis.IDENTITY, at + Vector3(0, 0.3, 0)), Vector3(b[1] * 0.75, 0.32, b[1] * 0.75))

	for attempt in 5200: # bushes and rocks
		var p := Vector2(rng.randf_range(-112, 112), rng.randf_range(-112, 112))
		var s := layout.shore(p.x, p.y)
		if s < 0.9 or path_at(p.x, p.y) < 0.9 or not _clear_of_landmarks(p, -0.5) or _crowded(p, 1.7) or p.distance_to(EvergreenLayout.SPAWN) < 3.5:
			continue
		var bank := 1.0 - smoothstep(1.0, 6.0, s)
		var roll := rng.randf()
		if roll < 0.022 + bank * 0.13 + smoothstep(80, 100, p.length()) * 0.05:
			var size := rng.randf_range(0.35, 1.25) * (0.8 if _in_vista(p) else 1.15)
			_add("rock", _spot(p.x, p.y, size, 0.12 * size, 0.7), _tint(0.07))
			if size > 0.55 and p.length() < data.play_radius + 6.0:
				data.boulders.append_array([p.x, data.height_at(p.x, p.y) + 0.13 * size, p.y, size * 0.82])
			_occupy(p)
		elif roll < 0.13 and not (_in_vista(p) and p.y < 34.0):
			_add("bush_pink" if rng.randf() < 0.4 else "bush_green", _spot(p.x, p.y, rng.randf_range(0.7, 1.25), 0.05, 0.4), _tint())
			_occupy(p)
	# One clean foreground boulder, as in the camera reference.
	_add("rock", _spot(-5.2, 39.9, 1.15, 0.15, 0.5, 0.6), Color(0.96, 0.95, 1.0))
	data.boulders.append_array([-5.2, data.height_at(-5.2, 39.9) + 0.13, 39.9, 0.95])

	for i in 62000: # grass, thinned under trees and off the paths
		var p := Vector2(rng.randf_range(-108, 108), rng.randf_range(-108, 108))
		if p.length() > 107.0 or path_at(p.x, p.y) < 0.12 or layout.shore(p.x, p.y) < 0.6:
			continue
		if p.distance_to(garden) < 7.4 or p.distance_to(EvergreenLayout.LANDMARKS.gazebo.at) < 4.7 or p.distance_to(EvergreenLayout.LANDMARKS.playground.at + Vector2(-1.5, 0.5)) < 7.8:
			continue
		var f := layout.forest(p.x, p.y)
		var lawn := 1.0 - smoothstep(18.0, 24.0, p.distance_to(garden))
		if rng.randf() < f * 0.72 or rng.randf() < lawn * 0.55:
			continue
		var y := data.height_at(p.x, p.y)
		var dry := rng.randf() < 0.10 + smoothstep(3.0, 9.0, y) * 0.55
		_add("grass_dry" if dry else "grass", _spot(p.x, p.y, rng.randf_range(0.75, 1.35) * (0.62 if lawn > 0.5 else 1.0), 0.0, 0.7), _tint(0.12))
	for i in 9000: # reeds and lilies along the bank
		var p := Vector2(rng.randf_range(-40, 50), rng.randf_range(-110, 36))
		var s := layout.shore(p.x, p.y)
		if s > -0.9 and s < 0.15 and p.distance_to(EvergreenLayout.LANDMARKS.dock.at) > 4.0 and layout.noise(p.x, p.y, 1.1) > 0.12 and rng.randf() < 0.5:
			_add("reeds", _spot(p.x, p.y, rng.randf_range(0.7, 1.15), -0.35), _tint())
	for patch in [Vector2(-18, 16), Vector2(-20.5, -1), Vector2(27, 18), Vector2(-2.5, -21), Vector2(30, -4), Vector2(12, 21)]:
		var mine := 0
		for i in 40:
			var a := rng.randf() * TAU
			var p: Vector2 = patch + Vector2(cos(a), sin(a)) * 3.4 * sqrt(rng.randf())
			if layout.shore(p.x, p.y) > -0.8 or mine > 11 or _crowded(p, 1.0):
				continue
			var t := _spot(p.x, p.y, rng.randf_range(0.75, 1.15))
			t.origin.y = 0.0
			_add("lily_bloom" if rng.randf() < 0.45 else "lily", t, _tint(0.06))
			_occupy(p)
			mine += 1
		_subject("lily_%d" % data.subjects.size(), "lily", "water lilies", "Lakeside", Transform3D(Basis.IDENTITY, Vector3(patch.x, 0.1, patch.y)), Vector3(2.4, 0.15, 2.4))

	for i in EvergreenLayout.PATHS.size(): # flagstones
		if not EvergreenLayout.PATHS[i].slab:
			continue
		var w: float = EvergreenLayout.PATHS[i].w - 0.35
		for q: Vector2 in paths[i]:
			for tries in 2:
				var a := rng.randf() * TAU
				var p := q + Vector2(cos(a), sin(a)) * w * sqrt(rng.randf())
				if _crowded(p, 0.86) or layout.shore(p.x, p.y) < 0.5 or p.distance_to(EvergreenLayout.LANDMARKS.bridge.at) < 11.6:
					continue
				var t := _spot(p.x, p.y, rng.randf_range(0.82, 1.18), 0.0, 1.0)
				_add("slab", t, _tint(0.08))
				_occupy(p)


func _flush_batches() -> void:
	var total := 0
	for mesh_name: String in scatter:
		var trees := mesh_name in ["pine_a", "pine_b", "oak_a", "oak_b", "birch"]
		var size := CELL_TREES if trees else CELL_COVER
		var cells := {}
		for item in scatter[mesh_name]:
			var o: Vector3 = item[0].origin
			var c := Vector2i(floori(o.x / size), floori(o.z / size))
			if not cells.has(c):
				cells[c] = PackedFloat32Array()
			var t: Transform3D = item[0]
			var b := t.basis
			var col: Color = item[1]
			cells[c].append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z, col.r, col.g, col.b, 1.0]))
			total += 1
		var group := "tree" if trees else ("grass" if mesh_name.begins_with("grass") else ("flower" if mesh_name.begins_with("flower") else "prop"))
		for c: Vector2i in cells:
			data.batches.append({"mesh": mesh_name, "group": group, "cell": c, "size": size, "xf": cells[c]})
		print("[bake] %-14s %6d in %3d cells, %4d verts" % [mesh_name, scatter[mesh_name].size(), cells.size(), meshes[mesh_name].surface_get_array_len(0)])
	print("[bake] instances ", total)


# --- ways -----------------------------------------------------------------------------------

## Where somebody can get to on foot from the start: every square metre is probed with a body of the
## player's size in the real collision of the finished park, on every floor there is (a bridge and
## the water under it), and then everything is kept that can be reached by steps a player can climb.
func _bake_ways() -> void:
	var park: EvergreenPark = load("res://scenes/environment/evergreen_park.tscn").instantiate()
	add_child(park)
	for i in 3:
		await get_tree().physics_frame
	data = park.data
	var space := park.get_world_3d().direct_space_state
	var n := int(ParkData.SIZE)
	var body := CapsuleShape3D.new()
	body.radius = PlayerController.RADIUS + 0.06
	body.height = PlayerController.HEIGHT - 0.1
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = body
	room.collision_mask = 2
	var floors := {} ## cell -> heights
	for iz in n:
		for ix in n:
			var x := ix + 0.5 - ParkData.SIZE * 0.5
			var z := iz + 0.5 - ParkData.SIZE * 0.5
			if Vector2(x, z).length() > data.play_radius - 1.0:
				continue
			var from := 24.0
			var found: Array[float] = []
			for i in 8:
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, -6, z), 3))
				if hit.is_empty():
					break
				from = hit.position.y - 0.05
				if hit.normal.y > 0.64:
					room.transform = Transform3D(Basis.IDENTITY, hit.position + Vector3(0, PlayerController.STEP_UP + 0.12 + body.height * 0.5, 0))
					if space.intersect_shape(room, 1).is_empty():
						found.append(hit.position.y)
				if hit.position.y <= data.height_at(x, z) + 0.02:
					break
			if not found.is_empty():
				floors[Vector2i(ix, iz)] = found
	var start := Vector2i(floori(data.spawn.x + ParkData.SIZE * 0.5), floori(data.spawn.z + ParkData.SIZE * 0.5))
	var level := {start: data.spawn.y}
	var open: Array[Array] = [[start, data.spawn.y]]
	var been := {}
	while not open.is_empty():
		var at: Array = open.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = at[0] + step
			for y: float in floors.get(next, []):
				var key := [next, roundi(y * 10)]
				if absf(y - at[1]) < PlayerController.STEP_UP + 0.25 and not been.has(key):
					been[key] = true
					open.append([next, y])
					level[next] = maxf(level.get(next, -INF), y) # the bridge, not the water under it
	data.ways.resize(n * n)
	data.ways.fill(0)
	for c: Vector2i in level:
		data.ways[c.y * n + c.x] = 2 if level[c] < -0.3 else 1
	print("[bake] %d m2 on foot, %d wading, %d shut" % [data.ways.count(1), data.ways.count(2), n * n - level.size()])
	park.queue_free()
	_save(data, OUT + "park.res")


# --- light ----------------------------------------------------------------------------------

## Renders the terrain from above under many jittered lights and averages the shadows:
## R = how much sun arrives, G = how much sky is visible, B = ground height,
## A = the same height at 1 cm steps around the waterline, for the shore of the lake.
func _bake_light() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(MAP, MAP)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = ParkData.SIZE
	cam.near = 1.0
	cam.far = 160.0
	cam.position = Vector3(0, 90, 0)
	cam.rotation = Vector3(-PI * 0.5, 0, 0)
	vp.add_child(cam)
	var white := ShaderMaterial.new()
	white.shader = Shader.new()
	white.shader.code = "shader_type spatial; render_mode ambient_light_disabled, specular_disabled, cull_disabled; void fragment(){ALBEDO=vec3(1.0);} void light(){DIFFUSE_LIGHT += vec3(step(0.5, ATTENUATION));}"
	for cz in 8:
		for cx in 8:
			var m := MeshInstance3D.new()
			m.mesh = load(OUT + "meshes/terrain_%d_%d.res" % [cx, cz])
			m.material_override = white
			vp.add_child(m)
	for b in data.batches:
		if b.group in ["tree", "prop"] and not (b.mesh in ["slab", "lily", "lily_bloom", "reeds"]):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = load(OUT + "meshes/%s.res" % b.mesh)
			mm.instance_count = b.xf.size() / 16
			mm.buffer = b.xf
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			mi.material_override = white
			vp.add_child(mi)
	for l in data.landmarks:
		var m := MeshInstance3D.new()
		m.mesh = load(OUT + "meshes/%s.res" % l.id)
		m.transform = l.xform
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		m.material_override = white
		vp.add_child(m)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 170.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.0
	vp.add_child(sun)
	RenderingServer.directional_shadow_atlas_set_size(8192, false)
	await get_tree().process_frame
	RenderingServer.force_draw(false)

	var count := MAP * MAP
	var sums: Array[PackedInt32Array] = []
	for pass_index in 2:
		var acc := PackedInt32Array()
		acc.resize(count)
		var n := 20 if pass_index == 0 else 40
		var previous := PackedByteArray()
		for i in n:
			var dir: Vector3
			if pass_index == 0: # a sun wider than life, for soft edges
				var a := i * 2.39996
				var r := 0.050 * sqrt((i + 0.5) / n)
				# Real evening shadows would blanket the park, so the baked sun sits higher.
				var s := Vector3(EvergreenLayout.SUN.x, 0.82, EvergreenLayout.SUN.z).normalized()
				var u := s.cross(Vector3.UP).normalized()
				dir = (s + u * cos(a) * r + s.cross(u) * sin(a) * r).normalized()
			else: # sky dome
				var h := sqrt((i + 0.5) / n) * 0.93 + 0.05
				var a := i * 2.39996
				dir = Vector3(cos(a) * sqrt(1.0 - h * h), h, sin(a) * sqrt(1.0 - h * h)).normalized()
			sun.look_at_from_position(Vector3.ZERO, -dir, Vector3.FORWARD if absf(dir.y) > 0.99 else Vector3.UP)
			# Straight to the renderer: a node's transform is only pushed during a normal frame, and
			# this loop is not frame-paced because macOS throttles hidden windows.
			RenderingServer.instance_set_transform(sun.get_instance(), sun.global_transform)
			RenderingServer.force_draw(false)
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_L8)
			var bytes := img.get_data()
			if i > 0 and bytes == previous:
				push_error("Light pass %d repeats the one before: the sun did not move" % i)
				get_tree().quit(1)
				return
			previous = bytes
			for j in count:
				if bytes[j] > 127:
					acc[j] += 1
		for j in count:
			acc[j] = acc[j] * 255 / n
		sums.append(acc)
		print("[bake] light pass ", pass_index)
	var out := PackedByteArray()
	out.resize(count * 4)
	var px := ParkData.SIZE / MAP
	for iz in MAP:
		for ix in MAP:
			var j := iz * MAP + ix
			out[j * 4] = sums[0][j]
			out[j * 4 + 1] = clampi(int(pow(sums[1][j] / 255.0, 0.8) * 255.0), 40, 255)
			var h := data.height_at((ix + 0.5) * px - 128.0, (iz + 0.5) * px - 128.0)
			out[j * 4 + 2] = clampi(int((h - ParkData.HEIGHT_MIN) / ParkData.HEIGHT_RANGE * 255.0 + 0.5), 0, 255)
			out[j * 4 + 3] = clampi(int((h + 1.5) / 3.0 * 255.0 + 0.5), 0, 255)
	var baked := Image.create_from_data(MAP, MAP, false, Image.FORMAT_RGBA8, out)
	_save_texture(baked, "light")
	baked.convert(Image.FORMAT_RGB8)
	baked.save_png("user://light_preview.png")
	vp.queue_free()


# --- reflection -----------------------------------------------------------------------------

## Panorama of the shoreline from the middle of the lake: 360 x 60 degrees, alpha = not sky.
func _bake_reflection() -> void:
	var blank := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	_save_texture(blank, "reflection")
	var vp := SubViewport.new()
	var face := 768
	vp.size = Vector2i(face, face)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var park: EvergreenPark = load("res://scenes/environment/evergreen_park.tscn").instantiate()
	park.bake_mode = true
	vp.add_child(park)
	var cam := Camera3D.new()
	cam.fov = 92.0
	cam.far = 600.0
	vp.add_child(cam)
	cam.position = Vector3(4.0, 1.2, -4.0)
	cam.current = true
	await get_tree().process_frame
	var tan_half := tan(deg_to_rad(46.0))
	var faces: Array[Image] = []
	for f in 4:
		cam.rotation = Vector3(deg_to_rad(16.0), -f * PI * 0.5, 0)
		cam.force_update_transform()
		for i in 2:
			RenderingServer.force_draw(false)
		faces.append(vp.get_texture().get_image())
	var w := 1024
	var h := 256
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var pitch := Basis(Vector3.RIGHT, deg_to_rad(16.0))
	for y in h:
		var el := (1.0 - (y + 0.5) / h) * PI / 3.0
		for x in w:
			var az := ((x + 0.5) / w - 0.5) * TAU
			var f := posmod(roundi(az / (PI * 0.5)), 4)
			var rel := wrapf(az - f * PI * 0.5, -PI, PI)
			var d := Vector3(sin(rel) * cos(el), sin(el), -cos(rel) * cos(el))
			var c := pitch.inverse() * d
			if c.z > -0.05:
				continue
			var u := c.x / -c.z / tan_half
			var v := c.y / -c.z / tan_half
			if absf(u) < 1.0 and absf(v) < 1.0:
				out.set_pixel(x, y, faces[f].get_pixel(int((u * 0.5 + 0.5) * (face - 1)), int((0.5 - v * 0.5) * (face - 1))))
	_save_texture(out, "reflection")
	out.save_png("user://reflection_preview.png")
