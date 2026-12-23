class_name EvergreenLayout
extends RefCounted
## The plan of Evergreen Park in metres. +X east, -Z north. The sun sets over the river notch
## to the north, so the spawn meadow looks across the lake at the bridge and the sunset.

const SPAWN := Vector2(-8, 45)
const SUN := Vector3(0.352, 0.205, -0.913)
const RIVER: Array[Vector2] = [Vector2(8, -18), Vector2(18, -38), Vector2(30, -62), Vector2(43, -96), Vector2(50, -128)]
const LAKE := [[Vector2(3, -3), 25.0], [Vector2(19, 8), 18.0], [Vector2(-11, 7), 15.0]]

const LANDMARKS := {
	"gazebo": {"at": Vector2(-32, 9), "yaw": 0.35, "clear": 8.0, "zone": "Lakeside", "label": "the gazebo", "half": Vector3(4.6, 3.3, 4.6), "lift": 3.3, "base": 0.75},
	"bridge": {"at": Vector2(18, -38), "yaw": -0.4636, "clear": 13.0, "zone": "Lakeside", "label": "the stone bridge", "half": Vector3(9.0, 1.9, 1.9), "lift": 2.2, "base": 0.0},
	"dock": {"at": Vector2(-9, 24.5), "yaw": -0.42, "clear": 5.0, "zone": "Lakeside", "label": "the dock", "half": Vector3(2.6, 0.9, 6.6), "lift": 0.9, "base": 0.0, "shift": Vector3(0, 0, -5.8)},
	"fountain": {"at": Vector2(62, -6), "yaw": 0.0, "clear": 8.0, "zone": "Flower Gardens", "label": "the fountain", "half": Vector3(3.2, 1.8, 3.2), "lift": 1.8, "base": 1.3},
	"lookout": {"at": Vector2(66, 46), "yaw": 0.9, "clear": 12.0, "flat": 18.0, "zone": "Lookout Hill", "label": "the lookout tower", "half": Vector3(3.0, 5.2, 3.0), "lift": 5.2, "base": 11.2},
	"playground": {"at": Vector2(28, 54), "yaw": 0.25, "clear": 10.0, "zone": "Playground", "label": "the playground", "half": Vector3(5.0, 2.1, 2.4), "lift": 2.1, "base": 1.1, "shift": Vector3(-1.8, 0, 0)},
	"stones": {"at": Vector2(-64, 34), "yaw": 0.0, "clear": 9.0, "zone": "Old Forest", "label": "the standing stones", "half": Vector3(5.6, 1.7, 5.6), "lift": 1.6, "base": 2.4},
}
const CLEARING := Vector2(-56, -40) ## deer meadow in the forest

const PATHS := [
	{"w": 1.5, "slab": true, "pts": [Vector2(-10, 37), Vector2(-26, 30), Vector2(-39, 20), Vector2(-41, 6), Vector2(-34, -10), Vector2(-22, -27), Vector2(-8, -38), Vector2(6.5, -43.7)]},
	{"w": 1.5, "slab": true, "pts": [Vector2(29.5, -32.3), Vector2(39, -18), Vector2(43, -2), Vector2(42, 16), Vector2(33, 30), Vector2(14, 37), Vector2(-10, 37)]},
	{"w": 1.4, "slab": true, "pts": [Vector2(-8, 62), Vector2(-7, 50), Vector2(-10, 37)]},
	{"w": 1.2, "slab": true, "pts": [Vector2(-10, 37), Vector2(-9, 25)]},
	{"w": 1.1, "slab": true, "pts": [Vector2(-39, 14), Vector2(-35, 11)]},
	{"w": 1.4, "slab": true, "pts": [Vector2(43, -2), Vector2(52, -4), Vector2(57, -6)]},
	{"w": 1.2, "slab": false, "pts": [Vector2(22, 35), Vector2(26, 44), Vector2(28, 52)]},
	{"w": 1.1, "slab": false, "pts": [Vector2(33, 30), Vector2(47, 33), Vector2(56, 40), Vector2(60, 52), Vector2(74, 57), Vector2(76, 53)]},
	{"w": 1.0, "slab": false, "pts": [Vector2(-34, -10), Vector2(-46, -20), Vector2(-54, -34), Vector2(-60, -52), Vector2(-42, -66), Vector2(-20, -58), Vector2(-8, -38)]},
	{"w": 1.0, "slab": false, "pts": [Vector2(-41, 18), Vector2(-54, 24), Vector2(-64, 34), Vector2(-48, 46), Vector2(-26, 43), Vector2(-10, 37)]},
	{"w": 1.0, "slab": false, "pts": [Vector2(62, -14), Vector2(56, -32), Vector2(40, -34), Vector2(29.5, -32.3)]},
	{"w": 1.0, "slab": false, "pts": [Vector2(64, 3), Vector2(60, 20), Vector2(56, 40)]},
]
const BENCHES := [Vector3(-17, 36.2, PI), Vector3(-30.5, 25.4, 2.3), Vector3(22, 36.2, PI + 0.3), Vector3(45.6, 8, -PI * 0.5), Vector3(62, 3.4, PI), Vector3(69.4, -6, -PI * 0.5), Vector3(-30.4, -18.6, 0.9), Vector3(33, 47, 0.4)]
const LAMPS := [Vector2(-13.5, 39.5), Vector2(-5.5, 34), Vector2(-42, 11), Vector2(4, -46.5), Vector2(32, -30), Vector2(45.5, 1.5), Vector2(35.5, 32), Vector2(-7, 27.2)]
const LOGS := [Vector3(-49, -44, 0.7), Vector3(-61, -33, 2.0), Vector3(-34, -61, 0.2)]

var _low := FastNoiseLite.new()
var _mid := FastNoiseLite.new()


func _init() -> void:
	_low.seed = 41
	_low.frequency = 0.017
	_mid.seed = 42
	_mid.frequency = 0.07


func noise(x: float, z: float, scale := 1.0) -> float:
	return _mid.get_noise_2d(x * scale, z * scale)


## Signed distance to the shoreline in metres, negative in the water.
func shore(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d := 1000.0
	for c in LAKE:
		var e := p.distance_to(c[0]) - float(c[1])
		var h := clampf(0.5 + 0.5 * (d - e) / 9.0, 0.0, 1.0)
		d = lerpf(d, e, h) - 9.0 * h * (1.0 - h)
	for i in RIVER.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, RIVER[i], RIVER[i + 1])
		var e := p.distance_to(q) - 4.6
		var h := clampf(0.5 + 0.5 * (d - e) / 7.0, 0.0, 1.0)
		d = lerpf(d, e, h) - 7.0 * h * (1.0 - h)
	return d + _mid.get_noise_2d(x * 1.3, z * 1.3) * 1.5


func forest(x: float, z: float) -> float:
	return smoothstep(28.0, 58.0, -x * 0.72 - z * 0.55 + _low.get_noise_2d(x, z) * 16.0)


func height(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var s := shore(x, z)
	var h := 1.05 + _low.get_noise_2d(x, z) * 1.0 + _mid.get_noise_2d(x, z) * 0.22
	h += forest(x, z) * 2.6
	var hill := Vector2(x, z).distance_to(LANDMARKS.lookout.at)
	h += 10.2 * exp(-hill * hill / (2.0 * 17.0 * 17.0))
	h += smoothstep(88.0, 126.0, r + _low.get_noise_2d(x * 1.7, z * 1.7) * 9.0) * (15.0 + _low.get_noise_2d(z * 1.4, x * 1.4) * 9.0) * smoothstep(2.0, 30.0, s)
	for id in LANDMARKS:
		var l: Dictionary = LANDMARKS[id]
		if l.base > 0.0:
			var d := Vector2(x, z).distance_to(l.at)
			h = lerpf(h, l.base, 1.0 - smoothstep(l.get("flat", l.clear) * 0.55, l.get("flat", l.clear) * 1.25, d))
	if s > 0.0:
		return lerpf(0.10, h, smoothstep(0.0, 8.0, s))
	return 0.10 - smoothstep(0.0, 7.0, -s) * 1.15


static func curve(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points.size() - 1:
		var p0: Vector2 = points[maxi(i - 1, 0)]
		var p1: Vector2 = points[i]
		var p2: Vector2 = points[i + 1]
		var p3: Vector2 = points[mini(i + 2, points.size() - 1)]
		var n := maxi(int(p1.distance_to(p2) / 0.5), 1)
		for j in n:
			out.append(p1.cubic_interpolate(p2, p0, p3, float(j) / n))
	out.append(points[-1])
	return out
