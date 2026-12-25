class_name ParkData
extends Resource
## Everything the bake produced for one map. The runtime only reads this, so a new map is a new
## ParkData plus its meshes; no gameplay code changes.

const SIZE := 256.0
const CELLS := 128
const STEP := SIZE / CELLS
const HEIGHT_MIN := -4.0 ## keep in step with shaders/atmosphere.gdshaderinc
const HEIGHT_RANGE := 40.0
const WATER_Y := 0.0

@export var display_name := ""
@export var heights := PackedFloat32Array() ## (CELLS + 1)^2, row = z
@export var batches: Array[Dictionary] = [] ## {mesh, far, group, cell, xf}
@export var landmarks: Array[Dictionary] = [] ## {id, xform, boxes}
@export var trunks := PackedVector3Array() ## x, y, z of every reachable trunk
@export var boulders := PackedFloat32Array() ## x, y, z, radius per reachable rock
@export var subjects: Array[Dictionary] = [] ## {id, kind, label, zone, xform, half}
@export var flower_spots := PackedVector3Array() ## where butterflies like to be
@export var spawn := Vector3.ZERO
@export var spawn_yaw := 0.0
@export var sun_dir := Vector3.UP
@export var play_radius := 100.0
@export var ground := PackedByteArray() ## what each square metre is made of, an index into Surface.ALL, SIZE^2, row = z
@export var ways := PackedByteArray() ## where a person can go: 0 nowhere, 1 on foot, 2 wading. Same grid


func height_at(x: float, z: float) -> float:
	var gx := clampf((x / SIZE + 0.5) * CELLS, 0.0, CELLS - 0.001)
	var gz := clampf((z / SIZE + 0.5) * CELLS, 0.0, CELLS - 0.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var w := CELLS + 1
	var top := lerpf(heights[iz * w + ix], heights[iz * w + ix + 1], fx)
	var bottom := lerpf(heights[(iz + 1) * w + ix], heights[(iz + 1) * w + ix + 1], fx)
	return lerpf(top, bottom, fz)


func ground_at(x: float, z: float) -> int:
	var n := int(SIZE)
	var i := clampi(floori(z + SIZE * 0.5), 0, n - 1) * n + clampi(floori(x + SIZE * 0.5), 0, n - 1)
	return ground[i] if i < ground.size() else 0


func is_water(x: float, z: float) -> bool:
	return height_at(x, z) < WATER_Y - 0.05


func normal_at(x: float, z: float) -> Vector3:
	var e := STEP * 0.5
	return Vector3(height_at(x - e, z) - height_at(x + e, z), 2.0 * e, height_at(x, z - e) - height_at(x, z + e)).normalized()
