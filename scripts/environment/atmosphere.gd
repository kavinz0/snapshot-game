class_name Atmosphere
extends RefCounted
## Light moods. A mood is only a set of shader globals, so changing weather costs nothing per
## frame. Colours are written in sRGB here and converted once.

static var sun_toward := Vector3(0.3, 0.3, -1.0) ## where the sun stands, for pictures made outside the park

const MOODS := {
	"golden_hour": {
		"sun": [Color("ffc98c"), 1.75],
		"ambient_sky": [Color("c0bbdc"), 1.34],
		"ambient_ground": [Color("c4a184"), 1.35],
		"zenith": [Color("8794cd"), 1.04],
		"mid": [Color("cfa9c0"), 1.02],
		"horizon": [Color("f0ae98"), 0.98],
		"horizon_sun": [Color("ffc06a"), 1.18],
		"fog": Vector4(0.0068, 0.86, 16.0, 0.0),
		"wind": Vector4(0.92, 0.39, 0.55, 1.0),
	},
}


static func apply(mood: String, sun_dir: Vector3) -> void:
	var m: Dictionary = MOODS[mood]
	sun_toward = sun_dir.normalized()
	_global("atm_sun_dir", sun_toward)
	_global("atm_sun_color", _linear(m.sun))
	for key in ["ambient_sky", "ambient_ground", "zenith", "mid", "horizon", "horizon_sun"]:
		_global("atm_" + key, _linear(m[key]))
	_global("atm_fog", m.fog)
	_global("atm_wind", m.wind)
	_global("atm_flash", Vector4.ZERO)


## Moves leaves, water and clouds. The same number gives the same picture on every device.
static func clock(seconds: float) -> void:
	_global("atm_clock", seconds)


static func flash(at: Vector3, power: float) -> void:
	_global("atm_flash", Vector4(at.x, at.y, at.z, power))


static func _global(key: String, value: Variant) -> void:
	RenderingServer.global_shader_parameter_set(key, value)


static func _linear(pair: Array) -> Vector3:
	var c: Color = pair[0].srgb_to_linear()
	return Vector3(c.r, c.g, c.b) * float(pair[1])
