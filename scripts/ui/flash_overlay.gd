class_name FlashOverlay
extends ColorRect
## What another player's flash does to this screen: overexposed for a moment, then clearing over
## five seconds. One rise and one fall, never a flicker, and movement, timer and objectives stay
## readable above it. The softer version stays below a third and rises slowly.

var _t := INF
var _length := 5.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false


func start(seconds: float) -> void:
	_length = seconds
	_t = 0.0
	visible = true


func stop() -> void:
	_t = INF
	visible = false


static func strength(t: float, length: float, soft: bool) -> float:
	if t < 0.0 or t >= length:
		return 0.0
	if soft:
		return 0.30 * minf(t / 0.6, 1.0) * (1.0 - smoothstep(length * 0.5, length, t))
	return minf(t / 0.10, 1.0) * lerpf(0.94, 0.52, smoothstep(0.5, 1.4, t)) * (1.0 - smoothstep(1.4, length, t))


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	var soft := Settings.soft_flash or Settings.reduced_effects
	color = Color(Color(0.62, 0.60, 0.56) if soft else Color(1.0, 0.98, 0.93), strength(_t, _length, soft))
	visible = _t < _length
