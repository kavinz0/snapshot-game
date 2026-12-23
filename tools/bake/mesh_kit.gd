class_name MeshKit
extends RefCounted
## Small procedural modelling kit used by the offline bake. Colours are sRGB vertex colours with
## occlusion in alpha; UV holds wind weight and wind phase (see shaders/world.gdshader).

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var uvs := PackedVector2Array()
var rng := RandomNumberGenerator.new()
var xform := Transform3D.IDENTITY ## applied to everything added
var part := Vector2(-1, 0) ## when x >= 0, written to UV instead: creature part id and phase


func _init(seed_value := 1) -> void:
	rng.seed = seed_value


func vary(c: Color, amount := 0.06) -> Color:
	var k := 1.0 + rng.randf_range(-amount, amount)
	return Color(c.r * k, c.g * k, c.b * k, c.a)


func vert(p: Vector3, n: Vector3, c: Color, uv := Vector2.ZERO) -> void:
	verts.append(xform * p)
	norms.append((xform.basis * n).normalized())
	cols.append(c)
	uvs.append(part if part.x >= 0.0 else uv)


## a, b, c counter-clockwise seen from outside. Flat normal unless normals are given.
func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, uv := Vector2.ZERO) -> void:
	var n := (b - a).cross(c - a).normalized()
	vert(a, n, col, uv)
	vert(c, n, col, uv)
	vert(b, n, col, uv)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, uv := Vector2.ZERO) -> void:
	tri(a, b, c, col, uv)
	tri(a, c, d, col, uv)


## Box centred on t. taper narrows the top face. Bottom faces are darkened a little.
func box(t: Transform3D, size: Vector3, col: Color, taper := 1.0) -> void:
	var h := size * 0.5
	var p: Array[Vector3] = []
	for y: float in [-1.0, 1.0]:
		var k := taper if y > 0.0 else 1.0
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			p.append(t * Vector3(s.x * h.x * k, y * h.y, s.y * h.z * k))
	var low := Color(col.r, col.g, col.b, col.a * 0.72)
	quad(p[7], p[6], p[5], p[4], col)
	quad(p[0], p[1], p[2], p[3], low)
	quad(p[4], p[5], p[1], p[0], col)
	quad(p[5], p[6], p[2], p[1], col)
	quad(p[6], p[7], p[3], p[2], col)
	quad(p[7], p[4], p[0], p[3], col)


func box_at(center: Vector3, size: Vector3, col: Color, yaw := 0.0, taper := 1.0) -> void:
	box(Transform3D(Basis(Vector3.UP, yaw), center), size, col, taper)


## Beam between two points with a rectangular section.
func beam(a: Vector3, b: Vector3, width: float, height: float, col: Color) -> void:
	var dir := (b - a)
	var length := dir.length()
	dir /= length
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD
	var side := dir.cross(up).normalized()
	up = side.cross(dir).normalized()
	box(Transform3D(Basis(side, up, -dir), (a + b) * 0.5), Vector3(width, height, length), col)


## Smooth tube through points with a radius each. weights gives per-ring wind weight.
func tube(points: Array, radii: Array, sides: int, col: Color, end_col := Color(-1, 0, 0), smooth := true) -> void:
	if end_col.r < 0.0:
		end_col = col
	var rings: Array = []
	var ring_n: Array = []
	var side_prev := Vector3.RIGHT
	for i in points.size():
		var ahead: Vector3 = points[mini(i + 1, points.size() - 1)]
		var behind: Vector3 = points[maxi(i - 1, 0)]
		var dir := (ahead - behind).normalized()
		var side := (side_prev - dir * side_prev.dot(dir))
		side = side.normalized() if side.length() > 0.01 else dir.cross(Vector3.FORWARD).normalized()
		side_prev = side
		var up := side.cross(dir).normalized()
		var ring := PackedVector3Array()
		var ns := PackedVector3Array()
		for s in sides:
			var a := TAU * s / sides
			var o := side * cos(a) + up * sin(a)
			ring.append(points[i] + o * float(radii[i]))
			ns.append(o)
		rings.append(ring)
		ring_n.append(ns)
	for i in points.size() - 1:
		var c0 := col.lerp(end_col, float(i) / (points.size() - 1))
		var c1 := col.lerp(end_col, float(i + 1) / (points.size() - 1))
		for s in sides:
			var t := (s + 1) % sides
			var a: Vector3 = rings[i][s]
			var b: Vector3 = rings[i][t]
			var c: Vector3 = rings[i + 1][t]
			var d: Vector3 = rings[i + 1][s]
			if smooth:
				for v in [[a, i, s, c0], [b, i, t, c0], [c, i + 1, t, c1], [a, i, s, c0], [c, i + 1, t, c1], [d, i + 1, s, c1]]:
					vert(v[0], ring_n[v[1]][v[2]], v[3])
			else:
				quad(a, d, c, b, c0)
	# End cap so posts and cut logs are closed.
	var last: int = points.size() - 1
	var tip: Vector3 = points[last]
	if float(radii[last]) > 0.02:
		var n: Vector3 = (tip - points[last - 1]).normalized()
		for s in sides:
			for p in [tip, rings[last][s], rings[last][(s + 1) % sides]]:
				vert(p, n, end_col)


func post(base: Vector3, height: float, r0: float, r1: float, sides: int, col: Color) -> void:
	tube([base, base + Vector3.UP * height], [r0, r1], sides, col)


static func icosphere(subdiv: int) -> Array:
	var g := (1.0 + sqrt(5.0)) * 0.5
	var v: Array[Vector3] = []
	for p in [[-1, g, 0], [1, g, 0], [-1, -g, 0], [1, -g, 0], [0, -1, g], [0, 1, g], [0, -1, -g], [0, 1, -g], [g, 0, -1], [g, 0, 1], [-g, 0, -1], [-g, 0, 1]]:
		v.append(Vector3(p[0], p[1], p[2]).normalized())
	var f := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var tris: Array = []
	for t in f:
		tris.append([v[t[0]], v[t[1]], v[t[2]]])
	for i in subdiv:
		var next: Array = []
		for t in tris:
			var ab: Vector3 = ((t[0] + t[1]) * 0.5).normalized()
			var bc: Vector3 = ((t[1] + t[2]) * 0.5).normalized()
			var ca: Vector3 = ((t[2] + t[0]) * 0.5).normalized()
			next.append_array([[t[0], ab, ca], [t[1], bc, ab], [t[2], ca, bc], [ab, bc, ca]])
		tris = next
	return tris


## Lumpy ellipsoid. soft uses spherical normals (foliage), otherwise facets (rock).
func blob(center: Vector3, radii: Vector3, subdiv: int, lump: float, top: Color, bottom: Color, soft := true, wind := 0.0) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.9
	var phase := rng.randf()
	for t in icosphere(subdiv):
		var p: Array[Vector3] = []
		for d: Vector3 in t:
			p.append(center + d * radii * (1.0 + noise.get_noise_3dv(d * 1.6) * lump))
		var flat_n := (p[1] - p[0]).cross(p[2] - p[0]).normalized()
		if flat_n.dot(t[0]) < 0.0:
			flat_n = -flat_n
		var face_col := vary(Color.WHITE, 0.05)
		for i in [0, 2, 1]:
			var d: Vector3 = t[i]
			var k := clampf(d.y * 0.5 + 0.5, 0.0, 1.0)
			var c := bottom.lerp(top, k) * face_col
			c.a = lerpf(bottom.a, top.a, k)
			vert(p[i], (d / radii * radii.length() * 0.577).normalized() if soft else flat_n, c, Vector2(wind, phase))


## Opaque diamond leaves over an ellipsoid. No alpha, so they stay cheap on tile GPUs.
func leaves(center: Vector3, radii: Vector3, count: int, size: float, top: Color, bottom: Color, wind := 0.12, droop := 0.35) -> void:
	for i in count:
		var y := 1.0 - 2.0 * (i + 0.5) / count
		var a := i * 2.39996 + rng.randf() * 0.7
		var ring := sqrt(maxf(1.0 - y * y, 0.0))
		var d := Vector3(cos(a) * ring, y, sin(a) * ring)
		var at := center + d * radii * rng.randf_range(0.92, 1.10)
		var out := (d + Vector3(0, -droop, 0) + Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5) * 0.7).normalized()
		var side := out.cross(d if absf(out.dot(d)) < 0.97 else Vector3.UP).normalized()
		var s := size * rng.randf_range(0.7, 1.25)
		var k := clampf(d.y * 0.5 + 0.5 + rng.randf_range(-0.16, 0.16), 0.0, 1.0)
		var c := vary(bottom.lerp(top, k), 0.10)
		c.a = lerpf(bottom.a, top.a, k)
		var n := (d + Vector3(0, 0.15, 0)).normalized()
		var uv := Vector2(wind, rng.randf())
		var tip := at + out * s
		var tail := at - out * s * 0.6
		for p in [tail, at + side * s * 0.42, tip, tail, tip, at - side * s * 0.42]:
			vert(p, n, c, uv)


func commit() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_TEX_UV] = uvs
	# Weld identical vertices so the GPU can reuse them.
	var st := SurfaceTool.new()
	st.create_from_arrays(a)
	st.index()
	return st.commit()
