extends Node
## Player preferences and key bindings. Saved to user://settings.cfg (browser storage on web).

signal changed

const PATH := "user://settings.cfg"

var mouse_sensitivity := 1.0
var invert_y := false
var head_bob := true
var reduced_effects := false ## softens the shutter kick and landing dips
var volume := 0.8
var graphics_profile := "auto"

## action -> events. On the web Ctrl is never bound to movement: Ctrl+W closes the tab.
const KEYS := {
	"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN], "move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT], "jump": [KEY_SPACE], "crouch": [KEY_C, KEY_CTRL],
	"camera_raise": [KEY_V], "shutter": [KEY_ENTER], "focus": [KEY_R], "flash": [KEY_F], "grid": [KEY_G], "lens_reset": [KEY_X],
	"zoom_in": [KEY_EQUAL], "zoom_out": [KEY_MINUS],
	"photo_roll": [KEY_TAB], "pause": [KEY_ESCAPE, KEY_P], "dev_overlay": [KEY_QUOTELEFT, KEY_F3],
}
const MOUSE := {
	"camera_raise": MOUSE_BUTTON_RIGHT, "shutter": MOUSE_BUTTON_LEFT,
	"zoom_in": MOUSE_BUTTON_WHEEL_UP, "zoom_out": MOUSE_BUTTON_WHEEL_DOWN,
}


func _enter_tree() -> void:
	_bind()
	_load()


func _bind() -> void:
	for action: String in KEYS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action, 0.2)
		for key: Key in KEYS[action]:
			if key == KEY_CTRL and OS.has_feature("web"):
				continue
			var e := InputEventKey.new()
			e.physical_keycode = key
			InputMap.action_add_event(action, e)
		if MOUSE.has(action):
			var m := InputEventMouseButton.new()
			m.button_index = MOUSE[action]
			InputMap.action_add_event(action, m)


func _load() -> void:
	var f := ConfigFile.new()
	if f.load(PATH) != OK:
		return
	for p in _saved():
		set(p, f.get_value("player", p, get(p)))


func save() -> void:
	var f := ConfigFile.new()
	for p in _saved():
		f.set_value("player", p, get(p))
	f.save(PATH)
	changed.emit()


func _saved() -> Array[String]:
	return ["mouse_sensitivity", "invert_y", "head_bob", "reduced_effects", "volume", "graphics_profile"]
