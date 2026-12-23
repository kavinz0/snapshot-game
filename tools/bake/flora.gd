class_name BakeFlora
extends RefCounted
## Vegetation and rock meshes. Each returns an ArrayMesh with its origin on the ground.

const BARK := Color("5b4334")
const BARK_WARM := Color("74543c")
const PINE_TOP := Color("5f8a48")
const PINE_LOW := Color("2c4a37", 0.62)
const LEAF_TOP := Color("8fae45")
const LEAF_LOW := Color("3f5e30", 0.55)
const GOLD_TOP := Color("dfa545")
const GOLD_LOW := Color("94552a", 0.6)
const ROCK_TOP := Color("a59c95")
const ROCK_LOW := Color("6a6370", 0.75)


## Drooping, ragged skirts. Tiers alternate long and short points to break the cone outline.
static func pine(seed_value: int, height: float, near: bool) -> ArrayMesh:
	var k := MeshKit.new(seed_value)
	var lean := Vector3(k.rng.randf_range(-0.25, 0.25), 0, k.rng.randf_range(-0.25, 0.25))
	k.tube([Vector3(0, -0.4, 0), lean * 0.3 + Vector3(0, height * 0.3, 0), lean + Vector3(0, height * 0.9, 0)],
		[0.30, 0.20, 0.05], 6 if near else 4, BARK, BARK_WARM)
	var tiers := 9 if near else 5
	var segs := 11 if near else 7
	for t in tiers:
		var f := float(t) / (tiers - 1)
		var y := lerpf(height * 0.17, height * 0.90, pow(f, 0.92))
		var r := lerpf(height * 0.255, height * 0.045, pow(f, 0.85)) * k.rng.randf_range(0.88, 1.1)
		var rise := height * lerpf(0.21, 0.13, f)
		var apex := lean * f + Vector3(0, y + rise, 0)
		var turn := k.rng.randf() * TAU
		var col_out := k.vary(PINE_LOW.lerp(PINE_TOP, 0.30 + f * 0.6), 0.09)
		var col_in := k.vary(PINE_LOW, 0.05)
		col_out.a = lerpf(0.78, 1.0, f)
		col_in.a = 0.42
		var rim := PackedVector3Array()
		for s in segs * 2:
			var a := turn + TAU * s / (segs * 2)
			var tip := s % 2 == 0
			var rr := r * (k.rng.randf_range(0.92, 1.18) if tip else k.rng.randf_range(0.62, 0.74))
			rim.append(lean * f + Vector3(cos(a) * rr, y - (r * 0.20 if tip else -r * 0.10) * k.rng.randf_range(0.7, 1.3), sin(a) * rr))
		var wind := 0.05 + f * 0.16
		for s in segs * 2:
			var a := rim[s]
			var b := rim[(s + 1) % (segs * 2)]
			var na := (Vector3(a.x, 0, a.z).normalized() + Vector3.UP * 0.55).normalized()
			var nb := (Vector3(b.x, 0, b.z).normalized() + Vector3.UP * 0.55).normalized()
			k.vert(apex, (na + nb).normalized(), col_in.lerp(col_out, 0.35), Vector2(wind * 0.5, f))
			k.vert(a, na, col_out if s % 2 == 0 else col_in.lerp(col_out, 0.6), Vector2(wind, f))
			k.vert(b, nb, col_in.lerp(col_out, 0.6) if s % 2 == 0 else col_out, Vector2(wind, f))
	return k.commit()


## Broadleaf: a leaning trunk, a few limbs and overlapping leafy masses.
static func broadleaf(seed_value: int, height: float, near: bool, top: Color, low: Color, masses := 6) -> ArrayMesh:
	var k := MeshKit.new(seed_value)
	var lean := Vector3(k.rng.randf_range(-0.7, 0.7), 0, k.rng.randf_range(-0.7, 0.7))
	var fork := lean * 0.5 + Vector3(0, height * 0.42, 0)
	k.tube([Vector3(0, -0.4, 0), Vector3(0, 0.25, 0), lean * 0.25 + Vector3(0, height * 0.22, 0), fork],
		[0.62, 0.40, 0.29, 0.22], 7 if near else 5, BARK, BARK_WARM)
	for m in masses:
		var f := float(m) / masses
		var a := m * 2.39996 + k.rng.randf() * 0.6
		var spread := height * 0.23 * (1.0 if m > 0 else 0.0)
		var c := lean + Vector3(cos(a) * spread, height * lerpf(0.60, 0.80, k.rng.randf()) if m > 0 else height * 0.80, sin(a) * spread)
		var r := height * k.rng.randf_range(0.17, 0.23) * (1.15 if m == 0 else 1.0)
		var radii := Vector3(r * 1.12, r * 0.86, r * 1.12)
		if m > 0 and near:
			k.tube([fork, (fork + c) * 0.5 + Vector3(0, -0.1, 0), c], [0.17, 0.10, 0.05], 5, BARK, BARK_WARM)
		var t := k.vary(top, 0.07)
		var l := k.vary(low, 0.05)
		if near:
			k.blob(c, radii * 0.86, 1, 0.28, low.lerp(top, 0.45), Color(l, 0.40), true, 0.07)
			k.leaves(c, radii, 84, height * 0.062, t, l, 0.13)
		else:
			k.blob(c, radii * 1.02, 1, 0.55, t, l, true, 0.05)
	return k.commit()


static func birch(seed_value: int, height: float, near: bool) -> ArrayMesh:
	var k := MeshKit.new(seed_value)
	var lean := Vector3(k.rng.randf_range(-0.5, 0.5), 0, k.rng.randf_range(-0.5, 0.5))
	var pale := Color("d9cdbd")
	var pts: Array = []
	var rad: Array = []
	for i in 7:
		var f := i / 6.0
		pts.append(lean * f * f + Vector3(0, -0.3 + f * height * 0.92, 0))
		rad.append(lerpf(0.21, 0.04, f))
	k.tube(pts, rad, 6 if near else 4, pale, Color("b9a08a"))
	if near:
		for i in 9: # bark scars
			var y := k.rng.randf_range(0.5, height * 0.55)
			var a := k.rng.randf() * TAU
			var f := y / (height * 0.92)
			var at := lean * f * f + Vector3(cos(a), 0, sin(a)) * lerpf(0.21, 0.04, f) * 0.93 + Vector3(0, y, 0)
			k.box(Transform3D(Basis(Vector3.UP, -a), at), Vector3(0.05, 0.06, 0.2), Color("4a3c38"))
	for m in 7:
		var f := lerpf(0.42, 0.98, m / 6.0)
		var a := m * 2.39996 + k.rng.randf()
		var off := height * 0.12 * (1.0 - f * 0.7)
		var c := lean * f * f + Vector3(cos(a) * off, height * f, sin(a) * off)
		var r := height * lerpf(0.13, 0.075, f)
		if near:
			k.leaves(c, Vector3(r * 1.2, r, r * 1.2), 58, height * 0.036, k.vary(GOLD_TOP), GOLD_LOW, 0.20, 0.7)
			k.blob(c, Vector3(r, r * 0.8, r) * 0.7, 0, 0.3, GOLD_LOW.lerp(GOLD_TOP, 0.5), Color(GOLD_LOW, 0.45), true, 0.1)
		else:
			k.blob(c, Vector3(r * 1.25, r, r * 1.25), 0, 0.5, GOLD_TOP, GOLD_LOW, true, 0.08)
	return k.commit()


static func bush(seed_value: int, top: Color, low: Color, dots := Color(0, 0, 0, 0)) -> ArrayMesh:
	var k := MeshKit.new(seed_value)
	for m in 3:
		var a := m * 2.1 + k.rng.randf()
		var c := Vector3(cos(a) * 0.42, 0.42 + k.rng.randf() * 0.2, sin(a) * 0.42)
		var r := k.rng.randf_range(0.5, 0.68)
		k.blob(c, Vector3(r, r * 0.8, r) * 0.88, 1, 0.3, low.lerp(top, 0.5), Color(low, 0.4), true, 0.03)
		k.leaves(c, Vector3(r, r * 0.82, r), 46, 0.2, top, low, 0.05)
		if dots.a > 0.0:
			k.leaves(c, Vector3(r, r * 0.82, r) * 1.07, 16, 0.12, dots, dots.darkened(0.2), 0.05, 0.0)
	return k.commit()


static func rock(seed_value: int) -> ArrayMesh:
	var k := MeshKit.new(seed_value)
	k.blob(Vector3(0, 0.25, 0), Vector3(1.0, k.rng.randf_range(0.6, 0.85), k.rng.randf_range(0.7, 0.95)), 1, 0.9, ROCK_TOP, ROCK_LOW, false)
	return k.commit()


## One tuft: curved tapering blades, dark at the root.
static func grass(seed_value: int, blades: int, height: float, top: Color, low: Color, spread := 0.34) -> ArrayMesh:
	var k := MeshKit.new(seed_value)
	for i in blades:
		var a := k.rng.randf() * TAU
		var root := Vector3(cos(a), 0, sin(a)) * spread * sqrt(k.rng.randf())
		var yaw := k.rng.randf() * TAU
		var side := Vector3(cos(yaw), 0, sin(yaw))
		var bend := (root.normalized() * 0.6 + Vector3(k.rng.randf() - 0.5, 0, k.rng.randf() - 0.5)) * height * 0.55
		var h := height * k.rng.randf_range(0.6, 1.15)
		var w := 0.034 * k.rng.randf_range(0.8, 1.4)
		var c := k.vary(top, 0.13)
		var ph := k.rng.randf()
		var mid := root + bend * 0.32 + Vector3(0, h * 0.58, 0)
		var tip := root + bend + Vector3(0, h, 0)
		root.y = -0.06
		var n := (Vector3.UP + bend * 0.5).normalized()
		var cm := low.lerp(c, 0.6)
		var pts := [[root - side * w, low, 0.0], [root + side * w, low, 0.0], [mid + side * w * 0.8, cm, 0.45], [mid - side * w * 0.8, cm, 0.45], [tip, c, 1.0]]
		for j in [0, 1, 2, 0, 2, 3, 3, 2, 4]:
			k.vert(pts[j][0], n, pts[j][1], Vector2(pts[j][2], ph))
	return k.commit()


## Flower clump: stems with five-petal heads tilted towards the viewer and light.
static func flowers(seed_value: int, petal: Color, petal_tip: Color, count := 7, height := 0.5) -> ArrayMesh:
	var k := MeshKit.new(seed_value)
	var green := Color("5c7a35")
	for i in count:
		var a := i * 2.39996
		var root := Vector3(cos(a), 0, sin(a)) * 0.33 * sqrt((i + 0.5) / count)
		var h := height * k.rng.randf_range(0.7, 1.2)
		var head := root + Vector3(k.rng.randf() - 0.5, 0, k.rng.randf() - 0.5) * 0.16 + Vector3(0, h, 0)
		var ph := k.rng.randf()
		var side := Vector3(cos(a * 3.0), 0, sin(a * 3.0)) * 0.012
		for p in [[root - side, 0.0], [root + side, 0.0], [head + side, 0.9], [root - side, 0.0], [head + side, 0.9], [head - side, 0.9]]:
			k.vert(p[0], Vector3.UP, green, Vector2(p[1], ph))
		for s in 2: # leaves
			var la := a + s * PI
			var o := Vector3(cos(la), 0.9, sin(la)) * 0.17
			var ls := Vector3(-sin(la), 0, cos(la)) * 0.03
			for p in [root + ls, root + o, root - ls]:
				k.vert(p, Vector3.UP, k.vary(green, 0.15), Vector2(0.3, ph))
		var face := (Vector3.UP + Vector3(k.rng.randf() - 0.5, 0, k.rng.randf() - 0.5) * 1.1).normalized()
		var u := face.cross(Vector3.RIGHT).normalized()
		var v := face.cross(u)
		var size := 0.105 * k.rng.randf_range(0.8, 1.25)
		var c := k.vary(petal, 0.08)
		var ct := k.vary(petal_tip, 0.08)
		for p in 5:
			var pa := TAU * p / 5.0
			var d := u * cos(pa) + v * sin(pa)
			var s := u * -sin(pa) + v * cos(pa)
			var pts := [[head, c], [head + d * size * 0.65 + s * size * 0.42 + face * size * 0.16, ct], [head + d * size + face * size * 0.10, ct], [head + d * size * 0.65 - s * size * 0.42 + face * size * 0.16, ct]]
			for j in [0, 1, 2, 0, 2, 3]:
				k.vert(pts[j][0], face, pts[j][1], Vector2(0.9, ph))
		for p in 4: # centre
			var pa := TAU * p / 4.0
			var pb := TAU * (p + 1) / 4.0
			for q in [head + face * size * 0.24, head + (u * cos(pa) + v * sin(pa)) * size * 0.26 + face * size * 0.08, head + (u * cos(pb) + v * sin(pb)) * size * 0.26 + face * size * 0.08]:
				k.vert(q, face, Color("f3c04b"), Vector2(0.9, ph))
	return k.commit()


static func reeds(seed_value: int) -> ArrayMesh:
	var k := MeshKit.new(seed_value)
	for i in 11:
		var a := k.rng.randf() * TAU
		var root := Vector3(cos(a), 0, sin(a)) * 0.4 * k.rng.randf()
		var h := k.rng.randf_range(1.0, 1.7)
		var bend := Vector3(k.rng.randf() - 0.5, 0, k.rng.randf() - 0.5) * 0.5
		var s := Vector3(cos(a * 2.0), 0, sin(a * 2.0)) * 0.025
		var ph := k.rng.randf()
		var low := Color("4f6235", 0.6)
		var c := k.vary(Color("93a04d"), 0.12)
		root.y = -0.7
		for p in [[root - s, low, 0.0], [root + s, low, 0.0], [root + bend + Vector3(0, h + 0.7, 0), c, 0.6]]:
			k.vert(p[0], Vector3.UP, p[1], Vector2(p[2], ph))
		if i % 3 == 0:
			var at := root + bend * 0.9 + Vector3(0, h + 0.55, 0)
			k.tube([at, at + Vector3(0, 0.26, 0)], [0.035, 0.03], 5, Color("6b4326"))
	return k.commit()


static func lily(seed_value: int, bloom: bool) -> ArrayMesh:
	var k := MeshKit.new(seed_value)
	for i in 4:
		var a := i * 1.9 + k.rng.randf()
		var c := Vector3(cos(a), 0, sin(a)) * (0.62 if i > 0 else 0.0)
		c.y = 0.018 + i * 0.006
		var r := k.rng.randf_range(0.27, 0.42)
		var notch := k.rng.randf() * TAU
		var col := k.vary(Color("7f9a48"), 0.12)
		for s in 9:
			var a0 := notch + 0.25 + (TAU - 0.5) * s / 9.0
			var a1 := notch + 0.25 + (TAU - 0.5) * (s + 1) / 9.0
			k.vert(c, Vector3.UP, col.darkened(0.12))
			k.vert(c + Vector3(cos(a0), 0.05, sin(a0)) * r, Vector3.UP, col)
			k.vert(c + Vector3(cos(a1), 0.05, sin(a1)) * r, Vector3.UP, col)
	if bloom:
		var h := Vector3(0.1, 0.05, 0.05)
		for ring in 2:
			for p in 8:
				var a := TAU * (p + ring * 0.5) / 8.0
				var d := Vector3(cos(a), 0, sin(a))
				var s := Vector3(-sin(a), 0, cos(a)) * 0.055
				var reach := 0.24 - ring * 0.08
				var lift := 0.11 + ring * 0.11
				var n := (Vector3.UP + d * 0.4).normalized()
				var c0 := Color("f1b6c4")
				var c1 := Color("fbe9ea")
				for q in [[h, c0], [h + d * reach * 0.6 + s + Vector3(0, lift * 0.55, 0), c1], [h + d * reach + Vector3(0, lift, 0), c1], [h, c0], [h + d * reach + Vector3(0, lift, 0), c1], [h + d * reach * 0.6 - s + Vector3(0, lift * 0.55, 0), c1]]:
					k.vert(q[0], n, q[1])
		k.blob(h + Vector3(0, 0.08, 0), Vector3(0.05, 0.05, 0.05), 0, 0.0, Color("f5c451"), Color("d99a35"))
	return k.commit()
