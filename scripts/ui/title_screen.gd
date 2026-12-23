class_name TitleScreen
extends Control
## The main menu. It draws one picture of the park, so nothing of the park has to be loaded for it.

signal play
signal play_online
signal play_challenge
signal open_gallery
signal open_settings
signal open_presets
signal quit

const PAGES := {
	"main": [["play", "PLAY", "play"], ["competitions", "COMPETITIONS", "trophy"], ["gallery", "GALLERY", "picture"], ["settings", "SETTINGS", "gear"], ["quit", "QUIT", "exit"]],
	"play": [["online", "PLAY ONLINE", "people"], ["solo", "SOLO ROUND", "person"], ["practice", "PRACTICE EDITING", "sliders"], ["back", "BACK", "back"]],
	"competitions": [["challenge", "TODAY'S CHALLENGE", "calendar"], ["online", "ONLINE MATCH", "trophy"], ["back", "BACK", "back"]],
	"goodbye": [["stay", "BACK TO THE MENU", "back"]],
}
const WIDTH := 324.0

var page := ""

var _brand: Control
var _list: VBoxContainer
var _note: Label
var _note_box: Control
var _cover: ColorRect
var _came_from := {} ## page -> the entry that was chosen there
var _opening: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var backdrop := Backdrop.new()
	backdrop.show_map(MapInfo.named(""))
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_cover = ColorRect.new()
	_cover.color = StartupScreen.BLACK
	_cover.mouse_filter = MOUSE_FILTER_IGNORE
	_cover.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_cover)

	var brand := UiKit.row(34)
	brand.add_child(Brand.mark(88))
	var post := ColorRect.new()
	post.color = Color(1, 1, 1, 0.55)
	post.custom_minimum_size = Vector2(1, 76)
	post.size_flags_vertical = SIZE_SHRINK_CENTER
	brand.add_child(post)
	var words := UiKit.column(8)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_child(Brand.wide("SNAPSHOT", 38, 460, 0.30))
	words.add_child(Brand.wide("CAPTURE  •  COMPETE  •  CREATE", 12, 460, 0.18, Color("dcdee1")))
	brand.add_child(words)
	add_child(brand)
	UiKit.pin(brand, PRESET_TOP_LEFT, Vector2(62, 88))
	_brand = brand

	_list = UiKit.column(8)
	_list.custom_minimum_size.x = WIDTH
	add_child(_list)
	_list.position = Vector2(62, 264)

	_note_box = UiKit.panel(UiKit.box(Color(0.04, 0.045, 0.055, 0.62), 14, 20, 13, Color(1, 1, 1, 0.16)))
	var line := UiKit.row(18)
	line.add_child(UiKit.icon("camera", 28))
	_note = UiKit.label("", 15, 440, Color("e4e6e8"))
	line.add_child(_note)
	_note_box.add_child(line)
	add_child(_note_box)
	UiKit.pin(_note_box, PRESET_BOTTOM_LEFT, Vector2(52, 44))

	var version := UiKit.label("v" + str(ProjectSettings.get_setting("application/config/version")), 13, 440, Color(1, 1, 1, 0.55))
	add_child(version)
	UiKit.pin(version, PRESET_BOTTOM_RIGHT, Vector2(34, 26))
	open_page("main")
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			open_page("main" if page == "goodbye" else page))


## Once, when the game starts. Any key or click ends it.
func reveal() -> void:
	if Settings.reduced_effects:
		return skip()
	_cover.color.a = 1.0
	_brand.modulate.a = 0.0
	_list.modulate.a = 0.0
	_note_box.modulate.a = 0.0
	_opening = create_tween().set_parallel()
	_opening.tween_property(_cover, "color:a", 0.0, 0.9).set_trans(Tween.TRANS_SINE)
	_opening.tween_property(_brand, "modulate:a", 1.0, 0.45).set_delay(0.35)
	_opening.tween_property(_list, "modulate:a", 1.0, 0.4).set_delay(0.7)
	_opening.tween_property(_note_box, "modulate:a", 1.0, 0.4).set_delay(0.8)


func skip() -> void:
	if _opening:
		_opening.kill()
	_cover.color.a = 0.0
	for c: Control in [_brand, _list, _note_box]:
		c.modulate.a = 1.0


func _input(event: InputEvent) -> void:
	if _opening and _opening.is_running() and event.is_pressed():
		skip()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and page != "main" and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		choose("stay" if page == "goodbye" else "back")


func ids() -> Array:
	return PAGES[page].map(func(e: Array) -> String: return e[0])


func open_page(to: String) -> void:
	page = to
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var made: Array[Button] = []
	for e: Array in PAGES[to]:
		var b := _entry(e)
		_list.add_child(b)
		made.append(b)
	for i in made.size(): # up and down go round, left and right stay
		var b := made[i]
		b.focus_neighbor_top = b.get_path_to(made[i - 1])
		b.focus_neighbor_bottom = b.get_path_to(made[(i + 1) % made.size()])
		b.focus_previous = b.focus_neighbor_top
		b.focus_next = b.focus_neighbor_bottom
		b.focus_neighbor_left = NodePath(".")
		b.focus_neighbor_right = NodePath(".")
	var first := maxi(ids().find(_came_from.get(to, "")), 0)
	if is_visible_in_tree():
		made[first].grab_focus()
	_tell(ids()[first])


func _entry(e: Array) -> Button:
	var b := Button.new()
	b.set_meta("id", e[0])
	b.custom_minimum_size = Vector2(WIDTH, 52 if e == PAGES[page][0] else 44)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", UiKit.box(Color(0.055, 0.062, 0.074, 0.50), 13, 0, 0, Color(1, 1, 1, 0.10)))
	b.add_theme_stylebox_override("hover", UiKit.box(Color(0.10, 0.11, 0.13, 0.72), 13, 0, 0, Color(1, 1, 1, 0.45)))
	b.add_theme_stylebox_override("pressed", UiKit.box(Color(0.20, 0.215, 0.24, 0.90), 13, 0, 0, Color.WHITE, 2))
	b.add_theme_stylebox_override("focus", UiKit.box(Color(0.10, 0.11, 0.13, 0.55), 13, 0, 0, Color.WHITE, 2))
	var line := UiKit.row(22)
	line.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	line.offset_left = 20
	line.offset_right = -18
	line.add_child(UiKit.icon(e[2], 22))
	var name := Brand.wide(e[1], 15, 500, 0.12)
	name.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(name)
	var arrow := UiKit.icon("chevron", 18)
	arrow.modulate.a = 0.0
	line.add_child(arrow)
	b.add_child(line)
	b.focus_entered.connect(func() -> void:
		Sfx.play("zoom_tick", -14.0)
		arrow.modulate.a = 1.0
		_tell(e[0]))
	b.focus_exited.connect(func() -> void: arrow.modulate.a = 0.0)
	b.mouse_entered.connect(b.grab_focus) # one bright entry, never two
	b.button_down.connect(_squeeze.bind(b, 0.975))
	b.button_up.connect(_squeeze.bind(b, 1.0))
	b.pressed.connect(func() -> void:
		Sfx.play("toggle", -8.0)
		choose(e[0]))
	return b


func _squeeze(b: Button, to: float) -> void:
	b.pivot_offset = b.size * 0.5
	if not Settings.reduced_effects:
		b.create_tween().tween_property(b, "scale", Vector2(to, to), 0.07)


func _tell(id: String) -> void:
	var m := MatchConfig.named()
	var best := Challenge.best(Challenge.today())
	_note.text = {
		"play": "%d seconds. Five photographs. One park." % m.photo_seconds,
		"competitions": "Against others, or for your best of the day.",
		"gallery": "Your finished photographs, kept on this device.",
		"settings": "Sound, graphics, keys and comfort.",
		"quit": "See you at the next golden hour.",
		"online": "Two to eight players in the same park, ranked together.",
		"solo": "Five objectives, on your own.",
		"practice": "Try the editor on five photographs, without a clock.",
		"challenge": "Five objectives, the same for everyone today. " + ("Your best: %d" % best if best >= 0 else "You have not played it yet."),
		"back": "Back to the menu.",
		"stay": "You can close this tab now. Everything is saved.",
	}[id]


## `in_browser` is only set by tests.
func choose(id: String, in_browser := OS.has_feature("web")) -> void:
	if page != "goodbye" and id in ids():
		_came_from[page] = id
	match id:
		"play", "competitions": open_page(id)
		"back", "stay": open_page("main")
		"online": play_online.emit()
		"solo": play.emit()
		"challenge": play_challenge.emit()
		"practice": open_presets.emit()
		"gallery": open_gallery.emit()
		"settings": open_settings.emit()
		"quit":
			if in_browser: # a page may not close its own tab
				open_page("goodbye")
			else:
				quit.emit()


## After something on top of the menu has closed.
func back_in_front() -> void:
	open_page(page)
