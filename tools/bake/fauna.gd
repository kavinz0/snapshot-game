class_name BakeFauna
extends RefCounted
## Animals and the player's camera. Facing -Z. UV.x is the moving part for creature.gdshader:
## 0 body, 1 leg, 2 wing, 3 head and neck. UV.y is that part's phase.


static func duck(drake: bool) -> ArrayMesh:
	var k := MeshKit.new(50)
	var back := Color("8a7a68") if drake else Color("9a734c")
	var belly := Color("cdbfa8") if drake else Color("c39a6b")
	var head := Color("2f6b4c") if drake else Color("8c6640")
	k.part = Vector2(0, 0)
	k.blob(Vector3(0, 0.10, 0.02), Vector3(0.19, 0.15, 0.34), 2, 0.0, back, belly)
	k.blob(Vector3(0, 0.11, -0.20), Vector3(0.15, 0.13, 0.14), 1, 0.0, Color("6b3a2a") if drake else back, belly)
	for side: float in [-1.0, 1.0]:
		k.blob(Vector3(side * 0.15, 0.15, 0.07), Vector3(0.06, 0.085, 0.24), 1, 0.0, back.darkened(0.22), back.darkened(0.05))
		k.blob(Vector3(side * 0.185, 0.14, 0.12), Vector3(0.03, 0.03, 0.07), 0, 0.0, Color("3f63a8"), Color("3f63a8"))
	k.tube([Vector3(0, 0.15, 0.28), Vector3(0, 0.21, 0.40), Vector3(0, 0.27, 0.45)], [0.10, 0.05, 0.01], 6, Color("4a3f3a") if drake else back.darkened(0.2))
	k.part = Vector2(3, 0)
	k.tube([Vector3(0, 0.13, -0.24), Vector3(0, 0.26, -0.29), Vector3(0, 0.36, -0.30)], [0.10, 0.065, 0.06], 8, Color("e9e0d0") if drake else back, head)
	k.blob(Vector3(0, 0.40, -0.32), Vector3(0.082, 0.082, 0.10), 2, 0.0, head.lightened(0.10), head)
	k.tube([Vector3(0, 0.39, -0.39), Vector3(0, 0.375, -0.47), Vector3(0, 0.37, -0.52)], [0.035, 0.036, 0.022], 6, Color("e0a53a") if drake else Color("c98338"))
	for side: float in [-1.0, 1.0]:
		k.blob(Vector3(side * 0.068, 0.42, -0.36), Vector3(0.015, 0.015, 0.015), 0, 0.0, Color("16120f"), Color("16120f"))
	return k.commit()


static func deer() -> ArrayMesh:
	var k := MeshKit.new(51)
	var coat := Color("b5753f")
	var pale := Color("e3c49a")
	var dark := Color("5a3a28")
	k.part = Vector2(0, 0)
	k.tube([Vector3(0, 1.02, 0.66), Vector3(0, 1.05, 0.50), Vector3(0, 1.03, 0.18), Vector3(0, 1.02, -0.18), Vector3(0, 1.08, -0.44), Vector3(0, 1.12, -0.58)], [0.09, 0.225, 0.235, 0.235, 0.215, 0.10], 10, coat)
	k.blob(Vector3(0, 0.93, 0.02), Vector3(0.17, 0.16, 0.46), 1, 0.0, coat, pale)
	k.blob(Vector3(0, 1.08, 0.68), Vector3(0.06, 0.12, 0.05), 1, 0.0, coat, Color("f6ead2"))
	for i in 12:
		var side := -1.0 if i % 2 == 0 else 1.0
		k.blob(Vector3(side * k.rng.randf_range(0.11, 0.17), k.rng.randf_range(1.13, 1.20), k.rng.randf_range(-0.35, 0.5)), Vector3(0.028, 0.018, 0.028), 0, 0.0, pale, pale)
	var legs := [[-0.13, -0.42, 0.0], [0.13, -0.42, 0.5], [-0.13, 0.46, 0.5], [0.13, 0.46, 0.0]]
	for l: Array in legs:
		k.part = Vector2(1, l[2])
		var hind: bool = l[1] > 0.0
		var bend := 0.09 if hind else 0.02
		k.tube([Vector3(l[0], 1.0, l[1]), Vector3(l[0], 0.72, l[1] - bend * 0.4), Vector3(l[0], 0.44, l[1] + bend), Vector3(l[0], 0.08, l[1])], [0.12 if hind else 0.09, 0.075, 0.038, 0.034], 7, coat, coat.darkened(0.18))
		k.tube([Vector3(l[0], 0.10, l[1]), Vector3(l[0], 0.0, l[1] - 0.03)], [0.036, 0.05], 6, dark)
	k.part = Vector2(3, 0)
	k.tube([Vector3(0, 1.10, -0.46), Vector3(0, 1.32, -0.66), Vector3(0, 1.58, -0.80)], [0.165, 0.105, 0.085], 9, coat)
	k.tube([Vector3(0, 1.64, -0.74), Vector3(0, 1.64, -0.88), Vector3(0, 1.58, -1.05), Vector3(0, 1.555, -1.12)], [0.075, 0.098, 0.058, 0.04], 9, coat, coat.lightened(0.1))
	k.blob(Vector3(0, 1.565, -1.13), Vector3(0.036, 0.03, 0.026), 1, 0.0, dark, dark)
	for side: float in [-1.0, 1.0]:
		k.blob(Vector3(side * 0.083, 1.665, -0.90), Vector3(0.018, 0.022, 0.024), 1, 0.0, Color("1a1210"), Color("1a1210"))
		var ear := Vector3(side * 0.08, 1.70, -0.77)
		var tip := ear + Vector3(side * 0.18, 0.09, 0.02)
		k.tri(ear + Vector3(0, -0.035, 0.03), ear + Vector3(0, 0.045, -0.02), tip, coat)
		k.tri(ear + Vector3(0, -0.035, 0.03), tip, ear + Vector3(0, 0.0, -0.06), pale)
		var a := Vector3(side * 0.045, 1.72, -0.82)
		var b := a + Vector3(side * 0.13, 0.22, 0.10)
		var c := b + Vector3(side * 0.06, 0.24, -0.08)
		k.tube([a, b, c], [0.02, 0.016, 0.006], 5, Color("d9c3a0"))
		k.tube([a.lerp(b, 0.35), a.lerp(b, 0.35) + Vector3(side * 0.03, 0.15, -0.12)], [0.014, 0.005], 4, Color("d9c3a0"))
		k.tube([b, b + Vector3(side * 0.10, 0.12, 0.10)], [0.014, 0.005], 4, Color("d9c3a0"))
	return k.commit()


static func butterfly() -> ArrayMesh:
	var k := MeshKit.new(52)
	var orange := Color("f0852a")
	var edge := Color("3a2018")
	k.part = Vector2(0, 0)
	k.tube([Vector3(0, 0, 0.09), Vector3(0, 0.005, 0), Vector3(0, 0.0, -0.08)], [0.006, 0.012, 0.008], 5, edge)
	k.part = Vector2(2, 0)
	for side: float in [-1.0, 1.0]:
		for wing: Array in [[[Vector2(0.0, -0.03), Vector2(0.10, -0.15), Vector2(0.20, -0.14), Vector2(0.19, -0.04), Vector2(0.08, 0.01)], 1.0], [[Vector2(0.0, 0.01), Vector2(0.09, 0.01), Vector2(0.16, 0.04), Vector2(0.13, 0.13), Vector2(0.05, 0.12)], 0.92]]:
			var pts: Array = wing[0]
			var mid := Vector2.ZERO
			for p: Vector2 in pts:
				mid += p / pts.size()
			for i in pts.size():
				var a: Vector2 = pts[i]
				var b: Vector2 = pts[(i + 1) % pts.size()]
				var col := orange * float(wing[1])
				k.vert(Vector3(mid.x * side, 0.002, mid.y), Vector3.UP, col.lightened(0.15))
				k.vert(Vector3(a.x * side, 0, a.y), Vector3.UP, edge if a.x > 0.07 else col)
				k.vert(Vector3(b.x * side, 0, b.y), Vector3.UP, edge if b.x > 0.07 else col)
	return k.commit()


## The camera in the player's hands, seen from behind and above when it is lowered.
static func handheld() -> ArrayMesh:
	var k := MeshKit.new(53)
	var body := Color("33363d")
	var grip := Color("22242a")
	var metal := Color("8f949c")
	var skin := Color("d99b73")
	var sleeve := Color("4f7a6a")
	k.part = Vector2(0, 0)
	k.box_at(Vector3(0, 0, 0), Vector3(0.150, 0.092, 0.050), body)
	k.box_at(Vector3(0, 0.040, 0), Vector3(0.152, 0.016, 0.052), metal)
	k.box_at(Vector3(0.066, -0.004, -0.008), Vector3(0.028, 0.088, 0.066), grip)
	k.box_at(Vector3(0, 0.060, -0.002), Vector3(0.058, 0.034, 0.048), body, 0.0, 0.72)
	k.box_at(Vector3(0, 0.058, 0.026), Vector3(0.034, 0.020, 0.010), grip)
	k.box_at(Vector3(-0.012, -0.010, 0.0265), Vector3(0.082, 0.056, 0.004), Color("5f7f93"))
	k.tube([Vector3(0.052, 0.046, -0.014), Vector3(0.052, 0.058, -0.014)], [0.012, 0.011], 10, Color("c8472f"))
	k.tube([Vector3(-0.050, 0.046, 0.004), Vector3(-0.050, 0.060, 0.004)], [0.016, 0.015], 12, grip)
	k.tube([Vector3(0, -0.004, -0.024), Vector3(0, -0.004, -0.052), Vector3(0, -0.004, -0.053), Vector3(0, -0.004, -0.108), Vector3(0, -0.004, -0.110), Vector3(0, -0.004, -0.128)], [0.040, 0.040, 0.036, 0.036, 0.042, 0.043], 16, grip, body)
	k.tube([Vector3(0, -0.004, -0.076), Vector3(0, -0.004, -0.088)], [0.0375, 0.0375], 16, Color("4f86d8"))
	# Right hand on the grip, left hand cradling the lens.
	for i in 4:
		var y := 0.020 - i * 0.019
		k.tube([Vector3(0.094, y, 0.012), Vector3(0.092, y - 0.002, -0.034), Vector3(0.064, y - 0.003, -0.050)], [0.0115, 0.0110, 0.0095], 7, skin)
	k.tube([Vector3(0.092, 0.012, 0.030), Vector3(0.062, 0.022, 0.036), Vector3(0.040, 0.022, 0.034)], [0.0135, 0.0125, 0.0105], 7, skin)
	k.blob(Vector3(0.098, -0.022, 0.024), Vector3(0.024, 0.046, 0.032), 1, 0.0, skin, skin.darkened(0.15))
	k.tube([Vector3(0.106, -0.050, 0.040), Vector3(0.140, -0.120, 0.130), Vector3(0.190, -0.230, 0.300)], [0.027, 0.034, 0.050], 9, sleeve)
	for i in 4:
		var x := -0.030 + i * 0.019
		k.tube([Vector3(x - 0.012, -0.052, -0.050), Vector3(x, -0.050, -0.088), Vector3(x + 0.006, -0.026, -0.108)], [0.0115, 0.0110, 0.0090], 7, skin)
	k.blob(Vector3(-0.024, -0.060, -0.040), Vector3(0.042, 0.020, 0.034), 1, 0.0, skin, skin.darkened(0.15))
	k.tube([Vector3(-0.044, -0.066, -0.026), Vector3(-0.110, -0.130, 0.080), Vector3(-0.170, -0.240, 0.260)], [0.026, 0.034, 0.050], 9, sleeve)
	# Neck strap
	k.tube([Vector3(-0.076, 0.030, 0.0), Vector3(-0.105, -0.010, 0.030), Vector3(-0.120, -0.090, 0.110)], [0.005, 0.006, 0.006], 5, Color("c98a3d"))
	k.tube([Vector3(0.076, 0.030, 0.0), Vector3(0.120, 0.000, 0.040), Vector3(0.150, -0.070, 0.140)], [0.005, 0.006, 0.006], 5, Color("c98a3d"))
	return k.commit()


## Another photographer. Parts for shaders/player.gdshader: 0 body, 1 legs, 2 arms, 3 head,
## 4 camera. Clear alpha marks cloth in the player's own colour.
static func photographer() -> ArrayMesh:
	var k := MeshKit.new(55)
	var cloth := Color(0.94, 0.94, 0.94, 0.0)
	var fold := Color(0.70, 0.70, 0.70, 0.0)
	var trousers := Color("3d4352")
	var boot := Color("4a3429")
	var skin := Color("d9a47c")
	var hair := Color("4a3024")
	var pack := Color("8a6a43")
	k.part = Vector2(0, 0)
	k.tube([Vector3(0, 0.80, 0), Vector3(0, 0.92, 0), Vector3(0, 1.10, -0.01), Vector3(0, 1.30, 0), Vector3(0, 1.42, 0.01), Vector3(0, 1.47, 0.01)], [0.15, 0.185, 0.18, 0.205, 0.15, 0.07], 9, cloth, fold)
	k.box_at(Vector3(0, 0.86, 0), Vector3(0.34, 0.06, 0.30), Color("2c2a2c"))
	k.box_at(Vector3(0, 1.20, 0.24), Vector3(0.32, 0.40, 0.18), pack, 0.0, 0.86)
	k.box_at(Vector3(0, 1.10, 0.35), Vector3(0.22, 0.18, 0.06), pack.darkened(0.18))
	k.tube([Vector3(-0.17, 1.44, 0.23), Vector3(0.17, 1.44, 0.23)], [0.055, 0.055], 7, Color("c9b48a"))
	for side: float in [-1.0, 1.0]:
		k.beam(Vector3(side * 0.12, 1.40, 0.17), Vector3(side * 0.13, 1.40, -0.15), 0.045, 0.02, pack.darkened(0.25))
		k.beam(Vector3(side * 0.13, 1.40, -0.17), Vector3(side * 0.13, 1.06, -0.18), 0.045, 0.02, pack.darkened(0.25))
	k.tube([Vector3(0, 1.44, 0.0), Vector3(0, 1.53, -0.01)], [0.062, 0.06], 7, skin.darkened(0.1))
	for l: Array in [[-0.10, 0.0], [0.10, 0.5]]:
		k.part = Vector2(1, l[1])
		k.tube([Vector3(l[0], 0.88, 0), Vector3(l[0], 0.50, -0.02), Vector3(l[0], 0.14, 0.01)], [0.105, 0.082, 0.066], 7, trousers, trousers.darkened(0.12))
		k.box_at(Vector3(l[0], 0.06, -0.045), Vector3(0.125, 0.12, 0.27), boot, 0.0, 0.8)
	for a: Array in [[-1.0, 0.5], [1.0, 0.0]]:
		k.part = Vector2(2, a[1])
		k.tube([Vector3(a[0] * 0.19, 1.40, 0), Vector3(a[0] * 0.265, 1.33, 0), Vector3(a[0] * 0.29, 1.10, 0), Vector3(a[0] * 0.29, 0.90, -0.02)], [0.075, 0.078, 0.06, 0.055], 7, cloth, fold)
		k.blob(Vector3(a[0] * 0.29, 0.845, -0.025), Vector3(0.05, 0.065, 0.05), 1, 0.0, skin, skin)
	k.part = Vector2(3, 0)
	k.blob(Vector3(0, 1.63, -0.01), Vector3(0.125, 0.15, 0.135), 2, 0.0, skin, skin)
	k.blob(Vector3(0, 1.655, 0.045), Vector3(0.137, 0.145, 0.115), 1, 0.0, hair, hair)
	k.tube([Vector3(0, 1.675, 0.0), Vector3(0, 1.75, 0.0), Vector3(0, 1.80, 0.01)], [0.148, 0.128, 0.05], 10, cloth, fold)
	k.box_at(Vector3(0, 1.69, -0.18), Vector3(0.20, 0.018, 0.14), fold)
	for side: float in [-1.0, 1.0]:
		k.blob(Vector3(side * 0.048, 1.635, -0.137), Vector3(0.014, 0.019, 0.01), 0, 0.0, Color("20181a"), Color("20181a"))
	k.part = Vector2(4, 0)
	k.box_at(Vector3(0, 1.12, -0.25), Vector3(0.17, 0.105, 0.075), Color("26282d"))
	k.box_at(Vector3(0, 1.18, -0.25), Vector3(0.07, 0.03, 0.06), Color("34373e"))
	k.tube([Vector3(0, 1.12, -0.28), Vector3(0, 1.12, -0.37)], [0.043, 0.048], 9, Color("17181b"), Color("40516a"))
	return k.commit()
