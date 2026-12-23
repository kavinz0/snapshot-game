extends Node
## Graphics profiles and dynamic resolution. The 3D view renders at a scaled size while the UI
## stays at native resolution. Profiles never hide a photo subject.

signal profile_changed

const PROFILES := {
	"performance": {"height": 480, "min_height": 360, "msaa": 0, "tree_lod": 26.0, "cover": 26.0, "density": 0.35, "live_blur": false},
	"balanced": {"height": 576, "min_height": 432, "msaa": 0, "tree_lod": 42.0, "cover": 38.0, "density": 0.65, "live_blur": true},
	"quality": {"height": 1080, "min_height": 648, "msaa": 1, "tree_lod": 70.0, "cover": 56.0, "density": 1.0, "live_blur": true},
}
const ORDER := ["performance", "balanced", "quality"]
const BUDGET := 1.0 / 60.0

var profile := "balanced"
var dynamic_resolution := true
var render_height := 576.0

var _slow := 0.0
var _fast := 0.0
var _struggling := 0.0
var _backoff := 4.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_window().size_changed.connect(_apply_scale)
	set_profile("balanced" if Settings.graphics_profile == "auto" else Settings.graphics_profile)


func current() -> Dictionary:
	return PROFILES[profile]


func choose(choice: String) -> void:
	Settings.graphics_profile = choice
	Settings.save()
	if choice != "auto":
		set_profile(choice)


func set_profile(id: String) -> void:
	profile = id
	render_height = PROFILES[id].height
	_struggling = 0.0
	get_viewport().msaa_3d = PROFILES[id].msaa
	_apply_scale()
	profile_changed.emit()


func _apply_scale() -> void:
	var h := float(get_window().size.y)
	get_viewport().scaling_3d_scale = clampf(render_height / maxf(h, 1.0), 0.25, 1.0)


func internal_size() -> Vector2i:
	return Vector2i(Vector2(get_window().size) * get_viewport().scaling_3d_scale)


func _process(delta: float) -> void:
	if not dynamic_resolution or delta > 0.25: # long hitches are loads or tab switches
		return
	var p := current()
	if delta > BUDGET * 1.18:
		_slow += delta
		_fast = 0.0
	else:
		_fast += delta
		_slow = maxf(_slow - delta * 0.5, 0.0)
	if _slow > 0.6:
		_slow = 0.0
		if render_height > p.min_height:
			render_height = maxf(render_height * 0.88, p.min_height)
			_backoff = minf(_backoff * 1.6, 40.0) # do not bounce between two sizes
			_apply_scale()
		else:
			_struggling += 1.0
			if _struggling >= 4.0 and Settings.graphics_profile == "auto" and profile != "performance":
				set_profile(ORDER[ORDER.find(profile) - 1])
	elif _fast > _backoff and render_height < p.height:
		_fast = 0.0
		render_height = minf(render_height * 1.08, p.height)
		_apply_scale()
