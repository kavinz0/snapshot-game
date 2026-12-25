extends Node
## Player preferences and key bindings. Saved to user://settings.cfg (browser storage on web).

signal changed

var path := "user://settings.cfg"

var mouse_sensitivity := 1.0
var invert_y := false
var camera_motion := 1.0 ## how much the view moves with the body: 1, 0.5 or 0
var reduced_effects := false ## softens the shutter kick, landing dips and pulses, and keeps the view from widening
var volume := 0.8
var effects_volume := 1.0
var music_volume := 0.8 ## music and the sounds of the park
var graphics_profile := "auto"
var soft_flash := false ## a disruption is an even veil instead of static
var challenge_day := "" ## the day that challenge_best belongs to
var challenge_best := 0
var player_name := "" ## what others in a match see
var rank_code := "" ## random; whoever has it has the rank. Another one than entry_code, so nobody can match the two
var entry_code := "" ## random; whoever has it owns the photos entered for judging. "" before the first one

var presets: Array[Dictionary] = Presets.defaults()

const KEPT_ROUNDS := 10
var best_rounds: Array[int] = [] ## this player's highest totals on this device, best first
var rounds_played := 0
var recent_themes: Array[String] = [] ## newest first; what was just played comes up less often

## Every key the player can change. [action, name on the controls screen, default keys]. A key may
## do one job per group; Ctrl is left out of movement on the web because Ctrl+W closes the tab.
const CTRL := KEY_MASK_CTRL
const SHIFT := KEY_MASK_SHIFT
const KEYS := {
	"park": [
		["move_forward", "Move forward", [KEY_W, KEY_UP]], ["move_back", "Move back", [KEY_S, KEY_DOWN]],
		["move_left", "Move left", [KEY_A, KEY_LEFT]], ["move_right", "Move right", [KEY_D, KEY_RIGHT]],
		["sprint", "Sprint", [KEY_SHIFT]], ["walk", "Walk slowly", [KEY_Z]], ["jump", "Jump, vault", [KEY_SPACE]], ["crouch", "Crouch, slide", [KEY_C, KEY_CTRL]],
		["camera_raise", "Raise camera", [KEY_V]], ["shutter", "Take photo", [KEY_ENTER]], ["focus", "Focus", [KEY_R]],
		["flash", "Flash", [KEY_F]], ["grid", "Grid", [KEY_G]], ["lens_reset", "Reset lens", [KEY_X]],
		["zoom_in", "Zoom in", [KEY_EQUAL]], ["zoom_out", "Zoom out", [KEY_MINUS]],
		["target", "Disrupt a player", [KEY_T]], ["use_1", "Use power-up 1", [KEY_1]], ["use_2", "Use power-up 2", [KEY_2]],
		["photo_roll", "Photos so far", [KEY_TAB]], ["pause", "Pause", [KEY_ESCAPE, KEY_P]],
	],
	"editing": [
		["edit_inventory", "All five photos", [KEY_TAB]],
		["edit_photo_1", "Photo 1", [KEY_1]], ["edit_photo_2", "Photo 2", [KEY_2]], ["edit_photo_3", "Photo 3", [KEY_3]],
		["edit_photo_4", "Photo 4", [KEY_4]], ["edit_photo_5", "Photo 5", [KEY_5]],
		["edit_confirm", "Photo done, next", [KEY_ENTER, KEY_KP_ENTER]], ["edit_back", "Back", [KEY_ESCAPE]],
		["edit_prev", "Setting above", [KEY_UP]], ["edit_next", "Setting below", [KEY_DOWN]],
		["edit_less", "Less (Shift: fine)", [KEY_LEFT]], ["edit_more", "More (Shift: fine)", [KEY_RIGHT]],
		["edit_tab_prev", "Previous tab", [KEY_Q]], ["edit_tab_next", "Next tab", [KEY_E]],
		["edit_compare", "Before and after", [KEY_SPACE]],
		["edit_copy", "Copy settings", [CTRL | KEY_C]], ["edit_paste", "Paste settings", [CTRL | KEY_V]],
		["edit_undo", "Undo", [CTRL | KEY_Z]], ["edit_redo", "Redo", [CTRL | SHIFT | KEY_Z, CTRL | KEY_Y]],
		["edit_preset_1", "Preset 1 (Shift: all)", [KEY_6]], ["edit_preset_2", "Preset 2 (Shift: all)", [KEY_7]], ["edit_preset_3", "Preset 3 (Shift: all)", [KEY_8]],
		["edit_reset", "Reset photo", [KEY_R]], ["edit_submit", "Submit all", [CTRL | KEY_ENTER]],
	],
}
const FIXED := {"dev_overlay": [KEY_QUOTELEFT, KEY_F3]}
const MOUSE := {
	"camera_raise": MOUSE_BUTTON_RIGHT, "shutter": MOUSE_BUTTON_LEFT,
	"zoom_in": MOUSE_BUTTON_WHEEL_UP, "zoom_out": MOUSE_BUTTON_WHEEL_DOWN,
}

var _custom := {} ## action -> key code with modifiers, only where it differs from the default


func _enter_tree() -> void:
	_load()
	_bind()


# --- keys -----------------------------------------------------------------------------------

func _bind() -> void:
	for group: Array in KEYS.values():
		for k: Array in group:
			_bind_action(k[0], keys_of(k[0]))
	for pad: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]: # menus with a controller
		var b := InputEventJoypadButton.new()
		b.button_index = pad[1]
		b.device = -1
		if not InputMap.action_has_event(pad[0], b):
			InputMap.action_add_event(pad[0], b)
	for action: String in FIXED:
		_bind_action(action, FIXED[action])


func _bind_action(action: String, codes: Array) -> void:
	if InputMap.has_action(action):
		InputMap.action_erase_events(action)
	else:
		InputMap.add_action(action, 0.2)
	for code: int in codes:
		var e := InputEventKey.new()
		e.physical_keycode = (code & KEY_CODE_MASK) as Key
		e.ctrl_pressed = code & KEY_MASK_CTRL and e.physical_keycode != KEY_CTRL
		e.shift_pressed = code & KEY_MASK_SHIFT and e.physical_keycode != KEY_SHIFT
		e.alt_pressed = code & KEY_MASK_ALT and e.physical_keycode != KEY_ALT
		InputMap.action_add_event(action, e)
	if MOUSE.has(action):
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE[action]
		InputMap.action_add_event(action, m)


## The keys that trigger an action now.
func keys_of(action: String) -> Array:
	if _custom.has(action):
		return [_custom[action]]
	for group: Array in KEYS.values():
		for k: Array in group:
			if k[0] == action:
				return k[2].filter(func(c: int) -> bool: return not (c == KEY_CTRL and OS.has_feature("web")))
	return []


## A key press as one number: the key plus Ctrl, Shift and Alt. Cmd on a Mac counts as Ctrl.
static func code_of(e: InputEventKey) -> int:
	var key := e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
	var code := int(key)
	if (e.ctrl_pressed or e.meta_pressed) and key not in [KEY_CTRL, KEY_META]:
		code |= KEY_MASK_CTRL
	if e.shift_pressed and key != KEY_SHIFT:
		code |= KEY_MASK_SHIFT
	if e.alt_pressed and key != KEY_ALT:
		code |= KEY_MASK_ALT
	return code


## True when this exact key combination is bound to the action.
func pressed(e: InputEventKey, action: String, with_shift := false) -> bool:
	var code := code_of(e)
	return code in keys_of(action) or (with_shift and (code & ~KEY_MASK_SHIFT) in keys_of(action))


static func key_name(code: int) -> String:
	var key := code & KEY_CODE_MASK
	var short := {KEY_ESCAPE: "Esc", KEY_ENTER: "Enter", KEY_KP_ENTER: "Num Enter", KEY_LEFT: "←", KEY_RIGHT: "→", KEY_UP: "↑", KEY_DOWN: "↓", KEY_EQUAL: "=", KEY_MINUS: "-", KEY_CTRL: "Ctrl", KEY_QUOTELEFT: "`"}
	var out := PackedStringArray()
	for m: Array in [[KEY_MASK_CTRL, "Ctrl"], [KEY_MASK_ALT, "Alt"], [KEY_MASK_SHIFT, "Shift"]]:
		if code & m[0]:
			out.append(m[1])
	out.append(short.get(key, OS.get_keycode_string(key as Key)))
	return "+".join(out)


func key_label(action: String) -> String:
	var keys := keys_of(action)
	return key_name(keys[0]) if not keys.is_empty() else ""


## Gives an action a new key. If another action in the same group had it, the two swap, so no
## action is ever left without a key. Returns the name of the swapped action, or "".
func rebind(action: String, code: int) -> String:
	var swapped := ""
	for group: Array in KEYS.values():
		if not group.any(func(k: Array) -> bool: return k[0] == action):
			continue
		for k: Array in group:
			if k[0] != action and code in keys_of(k[0]):
				_custom[k[0]] = keys_of(action)[0]
				swapped = k[1]
	_custom[action] = code
	_bind()
	save()
	return swapped


func reset_keys() -> void:
	_custom.clear()
	_bind()
	save()


# --- saving ---------------------------------------------------------------------------------

## Tests and screenshot tools start from the defaults and never touch the player's own file.
func use_scratch() -> void:
	path = "user://scratch_settings.cfg"
	DirAccess.remove_absolute(path)
	presets = Presets.defaults()
	_custom.clear()
	best_rounds.clear()
	rounds_played = 0
	recent_themes.clear()
	challenge_day = ""
	challenge_best = 0
	entry_code = ""
	rank_code = ""
	Album.folder = OS.get_temp_dir().path_join("snapshot_album_%d/" % OS.get_process_id()) # tests run side by side
	_bind()


func _load() -> void:
	var f := ConfigFile.new()
	if f.load(path) != OK:
		return
	for p in _saved():
		var v: Variant = f.get_value("player", p, get(p))
		if typeof(v) == typeof(get(p)):
			set(p, v)
	if not f.has_section_key("player", "camera_motion") and f.get_value("player", "head_bob", true) is bool and not f.get_value("player", "head_bob", true):
		camera_motion = 0.0 # it used to be a switch
	presets = Presets.clean(f.get_value("editing", "presets", []))
	var totals: Variant = f.get_value("results", "best", [])
	if totals is Array:
		for t: Variant in totals.slice(0, KEPT_ROUNDS):
			if t is int:
				best_rounds.append(clampi(t, 0, RoundScore.MOST))
	best_rounds.sort()
	best_rounds.reverse()
	var played: Variant = f.get_value("results", "played", 0)
	rounds_played = maxi(played if played is int else 0, best_rounds.size())
	recent_themes.clear()
	var themes: Variant = f.get_value("results", "themes", [])
	if themes is Array:
		for id: Variant in themes:
			if id is String and MatchTheme.named(id):
				recent_themes.append(id)
	var saved: Variant = f.get_value("editing", "keys", {})
	for group: Array in KEYS.values():
		for k: Array in group:
			if saved is Dictionary and saved.get(k[0]) is int:
				_custom[k[0]] = saved[k[0]]


func save() -> void:
	var f := ConfigFile.new()
	for p in _saved():
		f.set_value("player", p, get(p))
	f.set_value("editing", "presets", presets)
	f.set_value("editing", "keys", _custom)
	f.set_value("results", "best", best_rounds)
	f.set_value("results", "played", rounds_played)
	f.set_value("results", "themes", recent_themes)
	f.save(path)
	changed.emit()


func played_theme(id: String) -> void:
	recent_themes = MatchTheme.remember(recent_themes, id)
	save()


## Stands for this player where photos are judged, instead of a name. Made up when it is first needed.
func code_for_entries() -> String:
	return _code_for("entry_code")


## Stands for this player in ranked play. Made up with the first search for a match.
func code_for_rank() -> String:
	return _code_for("rank_code")


func _code_for(what: String) -> String:
	if get(what) == "":
		set(what, Crypto.new().generate_random_bytes(16).hex_encode())
		save()
	return get(what)


## After their entries were deleted. The next one gets a new code, so nothing connects the two.
func forget_entries() -> void:
	entry_code = ""
	save()


## After everything about this player in ranked play was deleted.
func forget_rank() -> void:
	rank_code = ""
	save()


## Files a finished round and says where it stands among this player's own rounds.
func record_round(total: int) -> String:
	rounds_played += 1
	var place := 0
	while place < best_rounds.size() and best_rounds[place] >= total:
		place += 1
	var record := best_rounds[0] if not best_rounds.is_empty() else 0
	best_rounds.insert(place, total)
	best_rounds.resize(mini(best_rounds.size(), KEPT_ROUNDS))
	save()
	if rounds_played == 1:
		return "Your first result"
	if place == 0:
		return "New best, %d more than before" % (total - record)
	if place < KEPT_ROUNDS:
		return "%s best of your %d rounds" % [["2nd", "3rd", "4th", "5th", "6th", "7th", "8th", "9th", "10th"][place - 1], rounds_played]
	return "Your best is %d" % record


func _saved() -> Array[String]:
	return ["mouse_sensitivity", "invert_y", "camera_motion", "reduced_effects", "volume", "effects_volume", "music_volume", "graphics_profile", "player_name", "soft_flash", "challenge_day", "challenge_best", "entry_code", "rank_code"]
