class_name BakeLandmarks
extends RefCounted
## Built structures. Each returns {mesh, boxes}; boxes are collision boxes {at, size, yaw, pitch}
## in local space.

const WOOD := Color("8a5a3a")
const WOOD_LIGHT := Color("a9744a")
const WOOD_DARK := Color("5d3c2a")
const SLATE := Color("4b4a5c")
const STONE := Color("a39a94")
const STONE_DARK := Color("7c7480")
const RED := Color("b8452f")
const CREAM := Color("e6d5b8")


static func _box(at: Vector3, size: Vector3, yaw := 0.0, pitch := 0.0) -> Dictionary:
	return {"at": at, "size": size, "yaw": yaw, "pitch": pitch}


static func _planks(k: MeshKit, a: Vector3, b: Vector3, width: float, plank: float, thick: float) -> void:
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var n := int(length / plank)
	var yaw := atan2(-dir.z, dir.x)
	for i in n:
		var p := a.lerp(b, (i + 0.5) / n)
		k.box_at(p + Vector3(0, k.rng.randf_range(-0.012, 0.012), 0), Vector3(plank * 0.92, thick, width * k.rng.randf_range(0.97, 1.02)), k.vary(WOOD_LIGHT, 0.12), yaw)


static func gazebo() -> Dictionary:
	var k := MeshKit.new(11)
	var boxes: Array = []
	var sides := 6
	var r := 3.7
	# Stone base with a step, floor boards, posts, railing, two-tier roof and finial.
	for layer: Array in [[4.5, 0.0, 0.28, STONE_DARK], [4.1, 0.28, 0.26, STONE]]:
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			var p0 := Vector3(cos(a0), 0, sin(a0)) * float(layer[0])
			var p1 := Vector3(cos(a1), 0, sin(a1)) * float(layer[0])
			var y0 := Vector3(0, layer[1] - (0.6 if layer[1] == 0.0 else 0.0), 0)
			var y1 := Vector3(0, layer[1] + layer[2], 0)
			var c := k.vary(layer[3], 0.05)
			k.quad(p1 + y0, p0 + y0, p0 + y1, p1 + y1, c)
			k.tri(y1, p1 + y1, p0 + y1, c.lightened(0.06) if layer[1] == 0.0 else k.vary(WOOD_LIGHT, 0.05))
	var top := 3.35
	for s in sides:
		var a := TAU * s / sides
		var p := Vector3(cos(a), 0, sin(a)) * r
		k.box_at(p + Vector3(0, 0.54 + top * 0.5 - 0.2, 0), Vector3(0.26, top - 0.35, 0.26), k.vary(WOOD, 0.06), -a)
		k.box_at(p + Vector3(0, 0.72, 0), Vector3(0.38, 0.36, 0.38), WOOD_DARK, -a, 0.8)
		var a1 := TAU * (s + 1) / sides
		var q := Vector3(cos(a1), 0, sin(a1)) * r
		k.beam(p + Vector3(0, top + 0.02, 0), q + Vector3(0, top + 0.02, 0), 0.2, 0.26, WOOD)
		k.beam(p + Vector3(0, top - 0.5, 0), p.lerp(q, 0.2) + Vector3(0, top - 0.08, 0), 0.09, 0.11, WOOD)
		k.beam(q + Vector3(0, top - 0.5, 0), q.lerp(p, 0.2) + Vector3(0, top - 0.08, 0), 0.09, 0.11, WOOD)
		boxes.append(_box(p + Vector3(0, 1.8, 0), Vector3(0.36, 2.8, 0.36), -a))
		if s != 0 and s != 3: # two open sides
			k.beam(p + Vector3(0, 1.42, 0), q + Vector3(0, 1.42, 0), 0.12, 0.09, WOOD)
			k.beam(p + Vector3(0, 0.78, 0), q + Vector3(0, 0.78, 0), 0.08, 0.08, WOOD)
			for b in range(1, 10):
				k.box_at(p.lerp(q, b / 10.0) + Vector3(0, 1.1, 0), Vector3(0.055, 0.6, 0.055), k.vary(WOOD, 0.08), -a)
			var mid := (p + q) * 0.5
			var yaw := atan2(-(q - p).z, (q - p).x)
			boxes.append(_box(mid + Vector3(0, 1.0, 0), Vector3(p.distance_to(q), 0.95, 0.16), yaw))
			k.box_at(mid * 0.86 + Vector3(0, 0.98, 0), Vector3(p.distance_to(q) * 0.72, 0.07, 0.42), WOOD_LIGHT, yaw)
	var tiers := [[4.75, top + 0.02, 1.35, top + 1.72], [1.55, top + 1.78, 0.22, top + 2.75]]
	for t: Array in tiers:
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			var rows := 5 if t[0] > 2.0 else 3
			for row in rows: # overlapping shingle courses
				var f0 := float(row) / rows
				var f1 := float(row + 1) / rows + 0.02
				var curve0 := pow(f0, 0.88)
				var curve1 := pow(minf(f1, 1.0), 0.88)
				var ra := lerpf(t[0], t[2], f0)
				var rb := lerpf(t[0], t[2], minf(f1, 1.0))
				var ya := lerpf(t[1], t[3], curve0) + 0.05
				var yb := lerpf(t[1], t[3], curve1)
				var v0 := Vector3(cos(a0), 0, sin(a0))
				var v1 := Vector3(cos(a1), 0, sin(a1))
				k.quad(v1 * ra + Vector3(0, ya, 0), v0 * ra + Vector3(0, ya, 0), v0 * rb + Vector3(0, yb, 0), v1 * rb + Vector3(0, yb, 0), k.vary(SLATE, 0.10))
				k.quad(v0 * ra + Vector3(0, ya, 0), v1 * ra + Vector3(0, ya, 0), v1 * ra + Vector3(0, ya - 0.07, 0), v0 * ra + Vector3(0, ya - 0.07, 0), SLATE.darkened(0.3))
			var v := Vector3(cos(a0), 0, sin(a0))
			k.beam(v * float(t[0]) + Vector3(0, t[1] + 0.09, 0), v * float(t[2]) + Vector3(0, t[3] + 0.07, 0), 0.13, 0.1, SLATE.darkened(0.15))
	# Underside so the ceiling reads as timber.
	for s in sides:
		var a0 := TAU * s / sides
		var a1 := TAU * (s + 1) / sides
		k.tri(Vector3(0, top + 1.5, 0), Vector3(cos(a0), 0, sin(a0)) * 4.7 + Vector3(0, top - 0.02, 0), Vector3(cos(a1), 0, sin(a1)) * 4.7 + Vector3(0, top - 0.02, 0), Color(WOOD_DARK, 0.6))
	k.tube([Vector3(0, top + 2.6, 0), Vector3(0, top + 2.85, 0), Vector3(0, top + 3.0, 0), Vector3(0, top + 3.5, 0)], [0.24, 0.13, 0.19, 0.015], 8, SLATE)
	boxes.append(_box(Vector3(0, 0.17, 0), Vector3(7.2, 0.74, 7.2)))
	boxes.append(_box(Vector3(0, 0.04, 0), Vector3(8.0, 0.48, 8.0), 0.5))
	return {"mesh": k.commit(), "boxes": boxes}


## Stone arch bridge along local X. span is the clear width of the arch.
static func bridge() -> Dictionary:
	var k := MeshKit.new(12)
	var boxes: Array = []
	var half := 12.0
	var width := 3.4
	var arch := 6.6
	var deck := func(x: float) -> float: return 1.05 + 2.0 * (1.0 - pow(absf(x) / half, 2.0))
	var under := func(x: float) -> float: return -1.2 if absf(x) >= arch else -0.9 + 3.15 * sqrt(1.0 - pow(x / arch, 2.0))
	var n := 36
	for i in n:
		var x0 := lerpf(-half, half, float(i) / n)
		var x1 := lerpf(-half, half, float(i + 1) / n)
		var d0: float = deck.call(x0)
		var d1: float = deck.call(x1)
		var u0 := minf(under.call(x0), d0 - 0.35)
		var u1 := minf(under.call(x1), d1 - 0.35)
		k.quad(Vector3(x0, d0, width * 0.5), Vector3(x1, d1, width * 0.5), Vector3(x1, d1, -width * 0.5), Vector3(x0, d0, -width * 0.5), k.vary(Color("b6a690"), 0.09))
		k.quad(Vector3(x0, u0, -width * 0.5), Vector3(x1, u1, -width * 0.5), Vector3(x1, u1, width * 0.5), Vector3(x0, u0, width * 0.5), Color(STONE_DARK, 0.6))
		for side: float in [-1.0, 1.0]:
			var z := side * width * 0.5
			var rows := 4
			for r in rows:
				var a0 := lerpf(u0, d0, float(r) / rows)
				var b0 := lerpf(u0, d0, float(r + 1) / rows)
				var a1 := lerpf(u1, d1, float(r) / rows)
				var b1 := lerpf(u1, d1, float(r + 1) / rows)
				var c := k.vary(STONE.lerp(STONE_DARK, 0.25 if (r + i / 2) % 2 == 0 else 0.0), 0.09)
				if side > 0.0:
					k.quad(Vector3(x0, a0, z), Vector3(x1, a1, z), Vector3(x1, b1, z), Vector3(x0, b0, z), c)
				else:
					k.quad(Vector3(x1, a1, z), Vector3(x0, a0, z), Vector3(x0, b0, z), Vector3(x1, b1, z), c)
			# Parapet: coping stones on top of a low wall.
			var zp := side * (width * 0.5 - 0.02)
			k.beam(Vector3(x0, d0 + 0.32, zp), Vector3(x1, d1 + 0.32, zp), 0.24, 0.66, k.vary(STONE, 0.08))
			k.beam(Vector3(x0 + 0.01, d0 + 0.72, zp), Vector3(x1 - 0.01, d1 + 0.72, zp), 0.36, 0.14, k.vary(STONE.lightened(0.08), 0.06))
	for i in 15: # arch ring
		var a := PI * (i + 0.5) / 15.0
		for side: float in [-1.0, 1.0]:
			var p := Vector3(cos(a) * (arch + 0.18), -0.9 + sin(a) * 3.35, side * (width * 0.5 + 0.04))
			k.box(Transform3D(Basis(Vector3.BACK, a), p), Vector3(0.52, 1.2, 0.16), k.vary(STONE.lightened(0.12), 0.07))
	for x: float in [-half, -4.0, 4.0, half]:
		for side: float in [-1.0, 1.0]:
			var y: float = deck.call(x)
			k.box_at(Vector3(x, y + 0.45, side * width * 0.5), Vector3(0.55, 1.3, 0.5), STONE)
			k.box_at(Vector3(x, y + 1.18, side * width * 0.5), Vector3(0.7, 0.18, 0.64), STONE.lightened(0.1), 0.0, 0.7)
	var segs := 12
	for i in segs:
		var x0 := lerpf(-half - 0.4, half + 0.4, float(i) / segs)
		var x1 := lerpf(-half - 0.4, half + 0.4, float(i + 1) / segs)
		var y0: float = deck.call(clampf(x0, -half, half))
		var y1: float = deck.call(clampf(x1, -half, half))
		var pitch := atan2(y1 - y0, x1 - x0)
		var mid := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0)
		boxes.append(_box(mid - Vector3(0, 0.25, 0), Vector3((x1 - x0) * 1.06, 0.5, width), 0.0, pitch))
		for side: float in [-1.0, 1.0]:
			boxes.append(_box(mid + Vector3(0, 0.4, side * width * 0.5), Vector3((x1 - x0) * 1.06, 0.95, 0.34), 0.0, pitch))
	return {"mesh": k.commit(), "boxes": boxes}


## Dock along local -Z, starting at the shore.
static func dock() -> Dictionary:
	var k := MeshKit.new(13)
	var boxes: Array = []
	var length := 13.0
	var deck_y := 0.62
	_planks(k, Vector3(0, deck_y, 1.6), Vector3(0, deck_y, -length + 3.6), 2.3, 0.3, 0.09)
	_planks(k, Vector3(0, deck_y, -length + 3.6), Vector3(0, deck_y, -length), 4.6, 0.3, 0.09)
	for x: float in [-0.95, 0.95]:
		k.beam(Vector3(x, deck_y - 0.14, 1.6), Vector3(x, deck_y - 0.14, -length), 0.14, 0.18, WOOD_DARK)
	var spots := []
	for z: float in [1.2, -2.0, -5.2, -8.6]:
		spots.append_array([Vector3(-1.2, 0, z), Vector3(1.2, 0, z)])
	spots.append_array([Vector3(-2.35, 0, -length + 3.3), Vector3(2.35, 0, -length + 3.3), Vector3(-2.35, 0, -length + 0.1), Vector3(2.35, 0, -length + 0.1)])
	for p: Vector3 in spots:
		var h := 3.1 + k.rng.randf_range(-0.05, 0.12)
		k.post(p + Vector3(0, -1.6, 0), h, 0.16, 0.145, 8, k.vary(WOOD_DARK, 0.1))
		k.tube([p + Vector3(0, h - 1.62, 0), p + Vector3(0, h - 1.56, 0)], [0.165, 0.15], 8, WOOD_LIGHT)
		boxes.append(_box(p + Vector3(0, 0.6, 0), Vector3(0.3, 2.0, 0.3)))
	for pair in [[0, 2], [2, 4], [4, 6], [1, 3], [3, 5], [5, 7], [8, 10], [9, 11]]:
		for y: float in [1.28, 0.95]:
			k.beam(spots[pair[0]] + Vector3(0, y, 0), spots[pair[1]] + Vector3(0, y, 0), 0.07, 0.1, WOOD)
	for i in 4: # rope coil
		var pts: Array = []
		var rad: Array = []
		for s in 13:
			var a := TAU * s / 12.0
			pts.append(Vector3(1.4 + cos(a) * (0.32 - i * 0.05), deck_y + 0.08 + i * 0.05, -length + 1.0 + sin(a) * (0.32 - i * 0.05)))
			rad.append(0.035)
		k.tube(pts, rad, 5, CREAM.darkened(0.1))
	boxes.append(_box(Vector3(0, deck_y - 0.2, -length * 0.5 + 0.9), Vector3(2.4, 0.5, length + 1.4)))
	boxes.append(_box(Vector3(0, deck_y - 0.2, -length + 1.8), Vector3(4.7, 0.5, 3.8)))
	return {"mesh": k.commit(), "boxes": boxes}


static func fountain() -> Dictionary:
	var k := MeshKit.new(14)
	var boxes: Array = []
	var n := 16
	for s in n: # basin wall
		var a := TAU * (s + 0.5) / n
		var d := Vector3(cos(a), 0, sin(a))
		k.box(Transform3D(Basis(Vector3.UP, -a + PI * 0.5), d * 3.1 + Vector3(0, 0.3, 0)), Vector3(1.26, 0.8, 0.4), k.vary(STONE, 0.07))
		k.box(Transform3D(Basis(Vector3.UP, -a + PI * 0.5), d * 3.1 + Vector3(0, 0.76, 0)), Vector3(1.34, 0.13, 0.58), k.vary(STONE.lightened(0.12), 0.05))
		boxes.append(_box(d * 3.1 + Vector3(0, 0.35, 0), Vector3(1.3, 0.95, 0.5), -a + PI * 0.5))
		var a0 := TAU * s / n
		var a1 := TAU * (s + 1) / n
		k.tri(Vector3(0, 0.52, 0), Vector3(cos(a1), 0, sin(a1)) * 3.0 + Vector3(0, 0.52, 0), Vector3(cos(a0), 0, sin(a0)) * 3.0 + Vector3(0, 0.52, 0), Color("7fb3b8"))
	k.tube([Vector3(0, 0, 0), Vector3(0, 0.7, 0), Vector3(0, 1.2, 0), Vector3(0, 1.75, 0)], [0.62, 0.42, 0.26, 0.34], 12, STONE)
	k.tube([Vector3(0, 1.72, 0), Vector3(0, 1.86, 0), Vector3(0, 2.1, 0)], [0.35, 1.0, 1.35], 14, STONE.lightened(0.05))
	k.tube([Vector3(0, 2.04, 0), Vector3(0, 2.05, 0)], [1.27, 1.27], 14, Color("8fc4c6"))
	k.tube([Vector3(0, 2.0, 0), Vector3(0, 2.5, 0), Vector3(0, 2.85, 0)], [0.22, 0.15, 0.2], 10, STONE)
	k.tube([Vector3(0, 2.84, 0), Vector3(0, 2.92, 0), Vector3(0, 3.06, 0)], [0.2, 0.52, 0.7], 12, STONE.lightened(0.08))
	k.blob(Vector3(0, 3.2, 0), Vector3(0.2, 0.32, 0.2), 1, 0.0, CREAM, STONE)
	for ring: Array in [[2.05, 1.33, 0.52, 1.75, 18], [3.02, 0.68, 2.05, 0.95, 12]]: # falling water
		for s in int(ring[4]):
			var a: float = TAU * s / float(ring[4])
			var d := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-sin(a), 0, cos(a)) * 0.05
			var p0 := d * float(ring[1]) + Vector3(0, ring[0], 0)
			var p1 := d * lerpf(ring[1], ring[3], 0.75) + Vector3(0, lerpf(ring[0], ring[2], 0.45), 0)
			var p2 := d * float(ring[3]) + Vector3(0, ring[2], 0)
			var c := Color("dbeeee")
			for q in [p0 - side, p0 + side, p1 + side, p0 - side, p1 + side, p1 - side, p1 - side, p1 + side, p2 + side, p1 - side, p2 + side, p2 - side]:
				k.vert(q, (d + Vector3.UP).normalized(), c, Vector2(0.03, s * 0.13))
	boxes.append(_box(Vector3(0, 1.0, 0), Vector3(0.9, 2.4, 0.9)))
	return {"mesh": k.commit(), "boxes": boxes}


## Timber lookout with a ramped stair on +Z.
static func lookout() -> Dictionary:
	var k := MeshKit.new(15)
	var boxes: Array = []
	var deck := 5.2
	var s := 2.3
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			k.beam(Vector3(x * (s + 0.55), -0.8, z * (s + 0.55)), Vector3(x * s, deck + 3.3, z * s), 0.3, 0.3, k.vary(WOOD, 0.06))
			boxes.append(_box(Vector3(x * (s + 0.25), 2.6, z * (s + 0.25)), Vector3(0.45, 6.4, 0.45)))
	for f in 4:
		var yaw := f * PI * 0.5
		var b := Basis(Vector3.UP, yaw)
		k.beam(b * Vector3(-s - 0.45, 0.5, s + 0.4), b * Vector3(s + 0.1, deck - 0.5, s + 0.1), 0.13, 0.16, WOOD_DARK)
		k.beam(b * Vector3(s + 0.45, 0.5, s + 0.4), b * Vector3(-s - 0.1, deck - 0.5, s + 0.1), 0.13, 0.16, WOOD_DARK)
		k.beam(b * Vector3(-s - 0.4, deck - 0.12, s + 0.3), b * Vector3(s + 0.4, deck - 0.12, s + 0.3), 0.16, 0.24, WOOD)
		if f != 0:
			for y: float in [0.55, 1.05]:
				k.beam(b * Vector3(-s, deck + y, s + 0.2), b * Vector3(s, deck + y, s + 0.2), 0.09, 0.11, WOOD_LIGHT)
			boxes.append(_box(b * Vector3(0, deck + 0.6, s + 0.2), Vector3(s * 2.0, 1.2, 0.16), yaw))
		else:
			for side: float in [-1.0, 1.0]:
				k.beam(Vector3(side * s, deck + 1.05, s + 0.2), Vector3(side * 0.85, deck + 1.05, s + 0.2), 0.09, 0.11, WOOD_LIGHT)
				boxes.append(_box(Vector3(side * (s + 0.85) * 0.5, deck + 0.6, s + 0.2), Vector3(s - 0.85, 1.2, 0.16)))
	_planks(k, Vector3(-s - 0.35, deck, 0), Vector3(s + 0.35, deck, 0), s * 2.0 + 0.7, 0.32, 0.1)
	boxes.append(_box(Vector3(0, deck - 0.2, 0), Vector3(s * 2.0 + 0.7, 0.5, s * 2.0 + 0.7)))
	# Roof
	var e := s + 0.95
	var ry := deck + 3.2
	for f in 4:
		var b := Basis(Vector3.UP, f * PI * 0.5)
		for row in 5:
			var f0 := row / 5.0
			var f1 := (row + 1) / 5.0
			var w0 := lerpf(e, 0.05, f0)
			var w1 := lerpf(e, 0.05, f1)
			var y0 := ry + f0 * 1.9 + 0.05
			var y1 := ry + f1 * 1.9
			k.quad(b * Vector3(-w0, y0, w0), b * Vector3(w0, y0, w0), b * Vector3(w1, y1, w1), b * Vector3(-w1, y1, w1), k.vary(RED, 0.08))
		k.tri(b * Vector3(0, ry + 1.6, 0), b * Vector3(e, ry, e), b * Vector3(-e, ry, e), Color(WOOD_DARK, 0.6))
	k.tube([Vector3(0, ry + 1.8, 0), Vector3(0, ry + 2.9, 0)], [0.05, 0.03], 5, WOOD_DARK)
	k.tri(Vector3(0, ry + 2.9, 0), Vector3(0, ry + 2.4, 0), Vector3(0.95, ry + 2.62, 0.1), CREAM)
	k.tri(Vector3(0, ry + 2.9, 0), Vector3(0.95, ry + 2.62, 0.1), Vector3(0, ry + 2.4, 0), CREAM)
	# Stair: treads you see, one smooth ramp you walk on.
	var run := 8.6
	var steps := 20
	for i in steps:
		var t := (i + 0.5) / steps
		k.box_at(Vector3(0, deck * t - 0.04, s + 0.3 + run * (1.0 - t)), Vector3(1.6, 0.09, run / steps * 1.05), k.vary(WOOD_LIGHT, 0.1))
	for side: float in [-1.0, 1.0]:
		k.beam(Vector3(side * 0.82, -0.25, s + 0.3 + run), Vector3(side * 0.82, deck - 0.1, s + 0.3), 0.1, 0.34, WOOD)
		k.beam(Vector3(side * 0.82, 0.95, s + 0.3 + run), Vector3(side * 0.82, deck + 1.05, s + 0.3), 0.09, 0.1, WOOD_LIGHT)
		for i in 6:
			var t := i / 5.0
			var at := Vector3(side * 0.82, deck * t, s + 0.3 + run * (1.0 - t))
			k.box_at(at + Vector3(0, 0.5, 0), Vector3(0.1, 1.0, 0.1), WOOD)
	var pitch_len := Vector2(run, deck).length()
	boxes.append({"at": Vector3(0, deck * 0.5 - 0.17, s + 0.3 + run * 0.5), "size": Vector3(1.6, 0.3, pitch_len + 0.3), "yaw": 0.0, "pitch": 0.0, "tilt": atan2(deck, run)})
	return {"mesh": k.commit(), "boxes": boxes}


static func playground() -> Dictionary:
	var k := MeshKit.new(16)
	var boxes: Array = []
	var blue := Color("4a7fa0")
	var yellow := Color("e2a63b")
	# Swing set
	for x: float in [-6.4, -2.0]:
		for z: float in [-1.0, 1.0]:
			k.beam(Vector3(x, -0.3, z * 1.25 - 1.0), Vector3(x, 2.9, -1.0), 0.14, 0.14, RED)
	k.beam(Vector3(-6.7, 2.9, -1.0), Vector3(-1.7, 2.9, -1.0), 0.16, 0.16, RED)
	for x: float in [-5.2, -3.2]:
		var sway := 0.35 if x < -4.0 else -0.12
		for dx in [-0.27, 0.27]:
			k.beam(Vector3(x + dx, 2.85, -1.0), Vector3(x + dx, 0.62, -1.0 + sway), 0.025, 0.025, STONE_DARK)
		k.box_at(Vector3(x, 0.6, -1.0 + sway), Vector3(0.66, 0.06, 0.3), yellow)
	boxes.append(_box(Vector3(-6.4, 1.4, -1.0), Vector3(0.3, 3.0, 1.6)))
	boxes.append(_box(Vector3(-2.0, 1.4, -1.0), Vector3(0.3, 3.0, 1.6)))
	# Slide tower
	for x: float in [1.0, 2.8]:
		for z: float in [-1.9, -0.1]:
			k.box_at(Vector3(x, 1.7, z), Vector3(0.17, 4.0, 0.17), WOOD)
			boxes.append(_box(Vector3(x, 1.6, z), Vector3(0.2, 3.4, 0.2)))
	k.box_at(Vector3(1.9, 1.75, -1.0), Vector3(2.0, 0.12, 2.0), WOOD_LIGHT)
	boxes.append(_box(Vector3(1.9, 1.7, -1.0), Vector3(2.0, 0.2, 2.0)))
	for f in 2:
		var d := -1.0 if f == 0 else 1.0
		k.quad(Vector3(1.9 + d * 1.35, 3.45, 0.2), Vector3(1.9 + d * 1.35, 3.45, -2.2), Vector3(1.9, 4.4, -2.2), Vector3(1.9, 4.4, 0.2), blue)
		k.quad(Vector3(1.9 + d * 1.35, 3.42, -2.2), Vector3(1.9 + d * 1.35, 3.42, 0.2), Vector3(1.9, 4.37, 0.2), Vector3(1.9, 4.37, -2.2), blue.darkened(0.25))
	for i in 9:
		var t0 := i / 9.0
		var t1 := (i + 1) / 9.0
		var curve := func(t: float) -> Vector3: return Vector3(1.9, lerpf(1.8, 0.28, smoothstep(0.0, 1.0, t)), 0.0 + t * 3.6)
		var a: Vector3 = curve.call(t0)
		var b: Vector3 = curve.call(t1)
		k.quad(a + Vector3(-0.42, 0, 0), b + Vector3(-0.42, 0, 0), b + Vector3(0.42, 0, 0), a + Vector3(0.42, 0, 0), yellow)
		for side: float in [-1.0, 1.0]:
			k.beam(a + Vector3(side * 0.44, 0.12, 0), b + Vector3(side * 0.44, 0.12, 0), 0.07, 0.3, RED)
	for i in 6:
		k.beam(Vector3(1.4, 0.25 + i * 0.29, -2.02 - (5 - i) * 0.05), Vector3(2.4, 0.25 + i * 0.29, -2.02 - (5 - i) * 0.05), 0.07, 0.07, RED)
	boxes.append({"at": Vector3(1.9, 0.75, 1.7), "size": Vector3(1.0, 0.2, 3.7), "yaw": 0.0, "pitch": 0.0, "tilt": -atan2(1.5, 3.6)})
	# Spring rider and sandbox edge
	for f in 4:
		var b := Basis(Vector3.UP, f * PI * 0.5)
		k.box(Transform3D(b, b * Vector3(0, 0.12, 1.7) + Vector3(-4.2, 0, 3.4)), Vector3(3.5, 0.32, 0.22), k.vary(WOOD, 0.1))
	return {"mesh": k.commit(), "boxes": boxes}


static func stones() -> Dictionary:
	var k := MeshKit.new(17)
	var boxes: Array = []
	for i in 7:
		var a := TAU * i / 8.0 + 0.4
		var h := k.rng.randf_range(2.3, 3.7)
		var p := Vector3(cos(a), 0, sin(a)) * 5.2
		var c := k.vary(STONE.lerp(STONE_DARK, 0.35), 0.07)
		var b := Basis(Vector3.UP, -a) * Basis(Vector3.FORWARD, k.rng.randf_range(-0.09, 0.09))
		k.box(Transform3D(b, p + Vector3(0, h * 0.28, 0)), Vector3(0.85, h * 0.62, 1.55), c, 0.94)
		k.box(Transform3D(b, p + b * Vector3(0, h * 0.79, 0)), Vector3(0.79, h * 0.42, 1.44), c.lightened(0.04), 0.72)
		boxes.append(_box(p + Vector3(0, h * 0.5, 0), Vector3(0.9, h * 1.1, 1.6), -a))
	var top := Vector3(cos(0.4), 0, sin(0.4)) * 1.2
	k.box_at(top * 0.2 + Vector3(0, 0.35, 0), Vector3(2.1, 0.7, 1.4), STONE_DARK, 0.4, 0.9)
	boxes.append(_box(top * 0.2 + Vector3(0, 0.35, 0), Vector3(2.0, 0.7, 1.3), 0.4))
	return {"mesh": k.commit(), "boxes": boxes}


static func bench() -> Dictionary:
	var k := MeshKit.new(18)
	for i in 3:
		k.box_at(Vector3(0, 0.48, -0.17 + i * 0.17), Vector3(1.9, 0.06, 0.15), k.vary(WOOD_LIGHT, 0.08))
	for i in 2:
		k.box(Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3(0, 0.76 + i * 0.2, -0.33 - i * 0.04)), Vector3(1.9, 0.15, 0.05), k.vary(WOOD_LIGHT, 0.08))
	for x: float in [-0.75, 0.75]:
		k.box_at(Vector3(x, 0.2, 0.12), Vector3(0.09, 0.52, 0.09), SLATE)
		k.beam(Vector3(x, -0.05, -0.2), Vector3(x, 1.05, -0.42), 0.08, 0.08, SLATE)
		k.box_at(Vector3(x, 0.43, 0), Vector3(0.08, 0.06, 0.5), SLATE)
	return {"mesh": k.commit(), "boxes": [_box(Vector3(0, 0.27, 0), Vector3(1.9, 0.55, 0.55))]}


static func lamp() -> Dictionary:
	var k := MeshKit.new(19)
	k.tube([Vector3(0, -0.2, 0), Vector3(0, 0.3, 0), Vector3(0, 0.4, 0), Vector3(0, 2.8, 0)], [0.16, 0.14, 0.07, 0.05], 8, SLATE)
	k.box_at(Vector3(0, 2.98, 0), Vector3(0.24, 0.34, 0.24), Color("ffe0a0"), 0.0, 1.25)
	k.box_at(Vector3(0, 3.22, 0), Vector3(0.44, 0.14, 0.44), SLATE, 0.0, 0.3)
	return {"mesh": k.commit(), "boxes": [_box(Vector3(0, 1.4, 0), Vector3(0.22, 2.8, 0.22))]}


static func log_seat() -> Dictionary:
	var k := MeshKit.new(20)
	k.tube([Vector3(-1.9, 0.3, 0), Vector3(-0.6, 0.33, 0.05), Vector3(0.8, 0.31, 0), Vector3(1.9, 0.29, 0.06)], [0.36, 0.38, 0.35, 0.33], 9, BakeFlora.BARK, BakeFlora.BARK_WARM)
	k.tube([Vector3(0.6, 0.45, 0), Vector3(0.85, 0.95, 0.2)], [0.1, 0.05], 5, BakeFlora.BARK_WARM)
	return {"mesh": k.commit(), "boxes": [_box(Vector3(0, 0.3, 0), Vector3(3.8, 0.66, 0.66))]}


## Hazy ridge line beyond the playable rim, open towards the sunset notch.
static func mountains(sun_yaw: float) -> ArrayMesh:
	var k := MeshKit.new(21)
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 1.0
	for ring: Array in [[290.0, 34.0, Color("6f6673")], [380.0, 78.0, Color("7d7488")]]:
		var n := 96
		for i in n:
			var pts: Array[Vector3] = []
			for j in [i, i + 1]:
				var a: float = TAU * j / n
				var d := Vector2(cos(a), sin(a))
				var notch := smoothstep(0.10, 0.75, absf(wrapf(a - sun_yaw, -PI, PI)))
				var h: float = ring[1] * (0.45 + 0.55 * absf(noise.get_noise_2dv(d * 3.1 + Vector2(ring[0], 0))) * 1.9 + 0.16 * noise.get_noise_2dv(d * 13.0))
				pts.append(Vector3(d.x * ring[0], h * lerpf(0.34, 1.0, notch), d.y * ring[0]))
			var base0 := Vector3(pts[0].x, -20, pts[0].z)
			var base1 := Vector3(pts[1].x, -20, pts[1].z)
			k.quad(pts[0], pts[1], base1, base0, k.vary(ring[2], 0.04))
	return k.commit()
