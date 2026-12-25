extends Node
## Uses the editing screen the way a player does: real mouse and key events, real layout, no park.
##   tools/gd.sh 55 --headless res://tests/edit_test.tscn -- controls
##   tools/gd.sh 55 --headless res://tests/edit_test.tscn -- layout

const SIZES := [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1280, 960), Vector2i(1534, 720), Vector2i(1280, 1024), Vector2i(1706, 720)]

var ed: EditScreen
var view: SubViewport
var _failed := 0
var _submits := 0
var _pauses := 0
var _closes := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
	print("%s %s" % ["ok  " if ok else "FAIL", what])


func _ready() -> void:
	Settings.use_scratch()
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args[0] == "controls":
		await _keys()
		await _mouse()
		await _no_dead_buttons()
		await _time()
		await _workshop()
		await _rebinding()
		await _cost()
		await _preview()
		await _results_controls()
		await _entering()
		await _deleting()
		await _invited()
		_standing()
	if args.is_empty() or args[0] == "layout":
		await _layout()
	if args.is_empty() or args[0] == "online":
		await _online()
	print("[edit] %d failed" % _failed)
	get_tree().quit(1 if _failed else 0)


## All of them, or every second one: `online 0` and `online 1` can run side by side.
func _sizes() -> Array:
	var args := OS.get_cmdline_user_args()
	return SIZES if args.size() < 2 else range(int(args[1]), SIZES.size(), 2).map(func(i: int) -> Vector2i: return SIZES[i])


# --- a player -------------------------------------------------------------------------------

func _photos(missing: Array = []) -> Array[Photo]:
	var out: Array[Photo] = []
	for i in 5:
		if i in missing:
			out.append(null)
			continue
		var p := Photo.new()
		p.number = i + 1
		p.objective = i
		p.image = Image.create(960, 540, false, Image.FORMAT_RGB8)
		p.image.fill(Color.from_hsv(i / 5.0, 0.5, 0.6))
		p.image.generate_mipmaps()
		p.small = PhotoReader.shrink(p.image)
		p.texture = ImageTexture.create_from_image(p.image)
		out.append(p)
	return out


func _objectives(title := "Photograph the gazebo") -> Array[Objective]:
	var out: Array[Objective] = []
	for i in 5:
		var o := Objective.new()
		o.title = title
		out.append(o)
	return out


func _open(size := Vector2i(1366, 768), missing: Array = [], title := "Photograph the gazebo") -> void:
	if view:
		view.queue_free()
		await get_tree().process_frame
	view = SubViewport.new()
	view.size = size
	add_child(view)
	ed = EditScreen.new()
	_submits = 0
	_pauses = 0
	_closes = 0
	ed.submit_pressed.connect(func() -> void:
		_submits += 1
		ed.session.submit(9.0)
		ed.show_submitted())
	ed.pause_wanted.connect(func() -> void: _pauses += 1)
	ed.workshop_closed.connect(func() -> void: _closes += 1)
	view.add_child(ed)
	ed.open(EditSession.new(_photos(missing)), _objectives(title))
	await _frames(3)


func _frames(n := 1) -> void:
	for i in n:
		await get_tree().process_frame


func key(code: int, times := 1) -> void:
	for i in times:
		for down in [true, false]:
			var e := InputEventKey.new()
			e.physical_keycode = (code & KEY_CODE_MASK) as Key
			e.keycode = e.physical_keycode
			e.ctrl_pressed = code & KEY_MASK_CTRL
			e.shift_pressed = code & KEY_MASK_SHIFT
			e.pressed = down
			view.push_input(e, true)
	await _frames()


func _move(at: Vector2, held := false) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	view.push_input(e, true)


func _button(at: Vector2, down: bool, which := MOUSE_BUTTON_LEFT, twice := false) -> void:
	var e := InputEventMouseButton.new()
	e.position = at
	e.global_position = at
	e.button_index = which
	e.pressed = down
	e.double_click = twice
	e.factor = 1.0
	view.push_input(e, true)


func click(at: Variant, twice := false) -> void:
	var p: Vector2 = at if at is Vector2 else (at as Control).get_global_rect().get_center()
	_move(p)
	_button(p, true, MOUSE_BUTTON_LEFT, twice)
	_button(p, false)
	await _frames()


func wheel(at: Vector2, up: bool) -> void:
	_move(at)
	for down in [true, false]:
		_button(at, down, MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN)
	await _frames()


func drag(from: Vector2, to: Vector2, steps := 12) -> void:
	_move(from)
	_button(from, true)
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / steps), true)
		await _frames()
	_button(to, false)
	await _frames()


func _on_track(id: String, v: float) -> Vector2:
	var s: EditSlider = ed.panel.sliders[id]
	return s.global_position + Vector2(s._x(v), s.size.y * 0.5)


func val(id: String) -> float:
	return ed.session.current().value(id)


# --- tests ----------------------------------------------------------------------------------

func _keys() -> void:
	print("\n# Keyboard")
	await _open()
	for i: int in [2, 3, 4, 5, 1]:
		await key(KEY_0 + i)
		check(ed.session.selected == i - 1 and ed._heading.text == "PHOTO %d OF 5" % i, "%d shows photo %d" % [i, i])
	await key(KEY_RIGHT)
	check(is_equal_approx(val("exposure"), 0.2), "→ raises exposure by 0.2")
	await key(KEY_MASK_SHIFT | KEY_RIGHT)
	check(is_equal_approx(val("exposure"), 0.3), "Shift → adds a fine 0.1")
	await key(KEY_LEFT, 2)
	check(is_equal_approx(val("exposure"), -0.1), "← lowers it")
	await key(KEY_DOWN, 2)
	await key(KEY_LEFT, 4)
	check(val("highlights") == -20.0, "↓ ↓ picks highlights, ← ← ← ← makes it −20")
	await key(KEY_UP, 3)
	await key(KEY_RIGHT)
	check(val("grain") == 5.0, "↑ past the top wraps to grain")
	await key(KEY_MASK_CTRL | KEY_C)
	await key(KEY_3)
	await key(KEY_MASK_CTRL | KEY_V)
	check(val("highlights") == -20.0 and ed.session.selected == 2, "Ctrl+C, 3, Ctrl+V copies the look to photo 3")
	await key(KEY_MASK_CTRL | KEY_Z)
	check(ed.session.current().untouched(), "Ctrl+Z takes it back")
	await key(KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_Z)
	check(val("highlights") == -20.0, "Ctrl+Shift+Z brings it back")
	await key(KEY_MASK_CTRL | KEY_Z)
	await key(KEY_MASK_CTRL | KEY_Y)
	check(val("highlights") == -20.0, "Ctrl+Y does the same")
	await key(KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_V)
	check(ed.session.edits.all(func(e: PhotoEdit) -> bool: return e.value("highlights") == -20.0), "Ctrl+Shift+V pastes on all five")
	await key(KEY_SPACE)
	check(ed._original and ed._pair.original and ed.stage._original, "Space shows the original")
	await key(KEY_RIGHT)
	check(not ed._original, "changing something shows the edit again")
	await key(KEY_SPACE, 2)
	check(not ed._original, "Space twice is back where it was")
	await key(KEY_E)
	check(ed.panel.tab == 1, "E opens Presets")
	await key(KEY_E)
	check(ed.panel.tab == 2 and ed.stage._framing, "E opens Tools with the crop frame")
	await key(KEY_DOWN)
	await key(KEY_RIGHT, 3)
	check(ed.session.current().angle == 3.0, "arrows rotate on the Tools tab")
	await key(KEY_Q, 2)
	check(ed.panel.tab == 0 and not ed.stage._framing, "Q goes back")
	for i in 3:
		await key(KEY_6 + i)
		check(ed.session.current().same_look(Settings.presets[i].look) and ed._quick[i].chosen, "%d uses %s" % [6 + i, Settings.presets[i].name])
	await key(KEY_MASK_SHIFT | KEY_6)
	check(ed.session.edits.all(func(e: PhotoEdit) -> bool: return e.same_look(Settings.presets[0].look)), "Shift+6 uses it on all five")
	await key(KEY_R)
	check(ed.session.current().untouched(), "R resets this photo")
	await key(KEY_EQUAL)
	check(ed.stage.zoom > 1.0, "= zooms in")
	await key(KEY_MINUS, 2)
	check(ed.stage.zoom == 1.0, "- zooms out")

	await key(KEY_TAB)
	check(ed.inventory.visible, "Tab opens all five photos")
	await key(KEY_TAB)
	check(not ed.inventory.visible, "Tab closes them")
	await key(KEY_TAB)
	await key(KEY_1)
	check(not ed.inventory.visible and ed.session.selected == 0, "a number there opens that photo")
	await key(KEY_ESCAPE)
	check(ed.inventory.visible, "Esc goes back to the photos")
	await key(KEY_RIGHT)
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(ed.session.selected == 4 and not ed.inventory.visible, "arrows and Enter pick photo 5")
	await key(KEY_ESCAPE, 2)
	check(_pauses == 1, "Esc from the photos asks for the pause menu")
	await key(KEY_TAB)
	await key(KEY_1)
	for i in 5:
		await key(KEY_ENTER)
	check(ed.session.confirmed.all(func(c: bool) -> bool: return c) and _submits == 0, "Enter five times marks all five as done, and does not submit yet")
	await key(KEY_ENTER)
	check(_submits == 1 and ed.session.locked, "one more Enter submits")
	var frozen := ed.session.edits.map(func(e: PhotoEdit) -> Array: return [e.look.duplicate(), e.angle])
	for k: int in [KEY_RIGHT, KEY_6, KEY_MASK_SHIFT | KEY_7, KEY_R, KEY_MASK_CTRL | KEY_Z, KEY_MASK_CTRL | KEY_V, KEY_3, KEY_TAB, KEY_ENTER, KEY_MASK_CTRL | KEY_ENTER]:
		await key(k)
	await click(ed._submit)
	await click(_on_track("tint", 60))
	check(frozen == ed.session.edits.map(func(e: PhotoEdit) -> Array: return [e.look, e.angle]) and _submits == 1, "after submitting, no key or click changes anything")


func _mouse() -> void:
	print("\n# Mouse")
	await _open()
	await click(_on_track("contrast", 50))
	check(absf(val("contrast") - 50.0) <= 1.0 and ed.panel._chosen[0] == 1, "click on a track sets it there (%d) and picks the row" % val("contrast"))
	await drag(_on_track("contrast", 50), _on_track("contrast", -30))
	check(absf(val("contrast") + 30.0) <= 1.0, "drag follows the pointer (%d)" % val("contrast"))
	await key(KEY_MASK_CTRL | KEY_Z)
	check(absf(val("contrast") - 50.0) <= 1.0, "a drag undoes as one step (%d)" % val("contrast"))
	await drag(_on_track("saturation", 0), _on_track("saturation", 100) + Vector2(400, -300))
	check(val("saturation") == 100.0, "leaving the track holds at the end")
	await wheel(_on_track("tint", 0), true)
	await wheel(_on_track("tint", 0), true)
	await wheel(_on_track("tint", 0), false)
	check(val("tint") == 1.0, "wheel moves a slider in fine steps")
	await click(_on_track("saturation", 100), true)
	check(val("saturation") == 0.0, "double-click returns a slider to zero")

	var mid := ed.stage.global_position + ed.stage.size * 0.5
	await wheel(mid + Vector2(120, 60), true)
	await wheel(mid + Vector2(120, 60), true)
	check(ed.stage.zoom > 1.3 and ed._zoom_note.visible, "wheel on the photo zooms (%d%%)" % (ed.stage.zoom * 100))
	var pan := ed.stage._pan
	await drag(mid, mid + Vector2(60, 40))
	check(ed.stage._pan != pan, "dragging pans the zoomed photo")
	await drag(mid, mid + Vector2(4000, 4000))
	var r := ed.stage.photo_rect()
	check(r.position.x <= 0.5 and r.position.y <= 0.5, "panning stops at the photo's edge")
	await click(mid, true)
	check(ed.stage.zoom == 1.0, "double-click fits it again")
	await click(mid, true)
	check(ed.stage.zoom == 2.5, "and zooms in when it already fits")
	await key(KEY_2)
	check(ed.stage.zoom == 1.0, "the next photo starts fitted")

	await click(ed.panel._tab_buttons[2])
	var f := ed.stage._frame_px()
	var o := ed.stage.global_position
	await drag(o + f.end, o + f.end - Vector2(200, 60))
	var e := ed.session.current()
	check(e.crop.size.x < 0.9 and absf(e.shape() - PhotoEdit.SOURCE_ASPECT) < 0.01 and e.crop.position.length() < 0.01, "dragging a corner crops, keeps the shape and holds the far corner (%s)" % e.crop)
	await click(ed.panel._aspects[1])
	f = ed.stage._frame_px()
	await drag(o + f.position, o + f.position + Vector2(20, 110))
	check(absf(e.shape() - PhotoEdit.SOURCE_ASPECT) > 0.1, "a free crop can take any shape (%.2f)" % e.shape())
	f = ed.stage._frame_px()
	var size := e.crop.size
	await drag(o + f.get_center(), o + f.get_center() + Vector2(90, 30))
	check(e.crop.size.is_equal_approx(size) and e.crop.position.x > 0.05, "dragging inside moves the frame")
	await click(ed.panel._aspects[3])
	check(absf(e.shape() - 1.0) < 0.01 and ed.panel._aspects[3].button_pressed, "1:1 makes it square")
	var s := ed.panel._angle
	await click(s.global_position + Vector2(s._x(12.0), s.size.y * 0.5))
	check(absf(e.angle - 12.0) <= 0.5, "rotation slider (%s)" % e.angle)
	await click(ed.panel._clear)
	check(not e.has_crop() and ed.panel._clear.disabled, "undo crop and rotation")
	await click(ed._undo)
	check(e.has_crop(), "and undo brings the crop back")


## Presses every button on every tab in a fresh editor. Each must change something.
func _no_dead_buttons() -> void:
	print("\n# Every button does something")
	var dead := []
	var pressed := 0
	for tab in 3:
		await _open()
		ed.panel.open_tab(tab)
		await _frames(2)
		var count := _buttons_now().size()
		for n in count:
			await _open()
			ed.panel.open_tab(tab)
			# A photo with an edit, a step to undo, one to redo, a clipboard and a crop: all enabled.
			ed.session.adjust("contrast", 33)
			ed.session.shape("Crop", func(e: PhotoEdit) -> void: e.set_crop(Rect2(0.1, 0.1, 0.6, 0.6)))
			ed.session.copy()
			ed.session.seal()
			ed.session.adjust("tint", 9)
			ed.session.undo()
			await _frames(2)
			var b: BaseButton = _buttons_now()[n]
			if b.disabled:
				dead.append("%s is disabled when it should work" % _name_of(b))
				continue
			var before := _state()
			await click(b)
			pressed += 1
			if _state() == before and not _is_current(b):
				dead.append("tab %d: %s" % [tab, _name_of(b)])
	check(dead.is_empty(), "%d buttons pressed, without effect: %s" % [pressed, dead])


func _buttons_now() -> Array:
	return ed.find_children("*", "BaseButton", true, false).filter(func(b: BaseButton) -> bool: return b.is_visible_in_tree())


func _name_of(b: BaseButton) -> String:
	if b is PhotoCard:
		return "card %s %s" % [b.badge, b.caption]
	var l := b.find_children("*", "Label", true, false)
	return (b as Button).text if (b as Button).text != "" else (l[0].text if not l.is_empty() else b.tooltip_text)


## Buttons for what is already showing: this photo, this tab, After, the crop shape in use.
func _is_current(b: BaseButton) -> bool:
	return b == ed._film[ed.session.selected] or b == ed.panel._tab_buttons[ed.panel.tab] or b == ed._pair._halves[1] or (b is Button and (b as Button).toggle_mode)


func _state() -> Array:
	return [ed.session.selected, ed.panel.tab, ed._original, ed.stage.zoom, ed.session.copied, ed.session.clipboard.duplicate(), ed.session._at, ed.session._history.size(), ed._submit_text.text, _submits, ed.inventory.visible,
		ed.session.edits.map(func(e: PhotoEdit) -> Array: return [e.look.duplicate(), e.crop, e.angle, e.aspect]), Settings.presets.map(func(p: Dictionary) -> Dictionary: return p.look.duplicate()), ed._toast_text.text]


func _time() -> void:
	print("\n# The clock")
	await _open()
	var seen := []
	for left: float in [29.0, 15.0, 8.0, 4.2]:
		ed.set_time(left)
		await _frames(2)
		seen.append("%s %s" % [ed._pill_text.text, "edge" if ed._edge.visible else "no edge"])
	check(seen == ["TIME RUNNING no edge", "TIME RUNNING no edge", "HURRY edge", "SUBMITTING IN 5 edge"], "words and the screen edge follow the time: %s" % [seen])
	await click(ed._submit)
	check(_submits == 0 and "4 photos not opened" in ed._submit_note.text, "submitting too early warns once: %s" % ed._submit_note.text)
	await click(ed._submit)
	check(_submits == 1, "and a second press submits")
	check(ed._pill_text.text == "SUBMITTED", "the pill says submitted")
	await _open()
	ed.session.submit(0.0)
	ed.show_submitted()
	check(ed._pill_text.text == "TIME IS UP" and "submitted for you" in ed._toast_text.text, "at zero it says the photos went in by themselves")
	await _open(Vector2i(1366, 768), [0, 1, 2, 3, 4])
	await key(KEY_RIGHT)
	await key(KEY_6)
	await key(KEY_ENTER)
	check(_submits == 1, "a round without photos can be submitted with Enter")


func _workshop() -> void:
	print("\n# Preset workshop")
	await _open()
	ed.close()
	ed.open_workshop(_photos())
	await _frames(3)
	check(not ed.clock.visible and ed._name_bar.visible and not ed.panel._tab_buttons[1].visible, "no clock, a name field, only sliders")
	await click(_on_track("tint", 40))
	check(absf(Settings.presets[0].look.get("tint", 0.0) - 40.0) <= 1.0 and ed.session.edits[4].value("tint") == ed.session.edits[0].value("tint"), "a slider changes the preset on every sample")
	await key(KEY_MASK_CTRL | KEY_C)
	await click(ed._quick[1])
	check(ed.slot == 1 and ed._name.text == "Cool Tone", "clicking a preset edits that one")
	await key(KEY_MASK_CTRL | KEY_V)
	check(ed.session.current().same_look(Settings.presets[0].look) and ed.session.edits[1].same_look(Settings.presets[1].look), "copy and paste works between presets")
	await click(ed._name)
	ed._name.text = "R6 & Σnow☃"
	await key(KEY_R)
	check(not ed.session.current().untouched(), "typing a name does not trigger shortcuts")
	await key(KEY_ENTER)
	ed._name.release_focus()
	await _frames()
	check(not ed._name.has_focus() and "☃" not in Settings.presets[1].name and Settings.presets[1].name.begins_with("R6 &"), "the name is saved without characters the font lacks: %s" % Settings.presets[1].name)
	var again := ConfigFile.new()
	again.load(Settings.path)
	check(again.get_value("editing", "presets")[1].name == Settings.presets[1].name, "and is on disk")
	var original: Button = ed._name_bar.get_child(2)
	await click(original)
	check(Settings.presets[1] == Presets.defaults()[1], "back to original")
	await key(KEY_ESCAPE)
	check(_closes == 1, "Esc leaves the workshop")
	Settings.use_scratch()


func _rebinding() -> void:
	print("\n# Changing keys")
	await _open()
	var menu := ControlsMenu.new()
	view.add_child(menu)
	menu.open()
	menu._show_group("editing")
	await _frames(2)
	ed.visible = false
	await click(menu._buttons["edit_reset"])
	check(menu._waiting == "edit_reset", "clicking a key waits for a new one")
	await key(KEY_MASK_CTRL | KEY_W)
	check(menu._waiting == "edit_reset" and "browser" in menu._note.text, "Ctrl+W is refused")
	await key(KEY_G)
	check(Settings.key_label("edit_reset") == "G" and menu._buttons["edit_reset"].text == "G", "G is taken")
	await click(menu._buttons["edit_compare"])
	await key(KEY_ESCAPE)
	check(menu.visible and Settings.key_label("edit_compare") == "Space", "Esc keeps the old key")
	menu.close()
	ed.visible = true
	ed.session.adjust("tint", 20)
	await key(KEY_R)
	check(val("tint") == 20.0, "the old key does nothing now")
	await key(KEY_G)
	check(val("tint") == 0.0, "the new key resets the photo")
	menu.queue_free()
	Settings.use_scratch()


## Script time for one slider step with everything on screen updated.
func _cost() -> void:
	await _open()
	var t := Time.get_ticks_usec()
	for i in 400:
		ed._adjust("contrast", (i % 100) + 1)
	var each := (Time.get_ticks_usec() - t) / 400.0
	print("\n# A slider step costs %.0f µs of script on this computer" % each)


# --- layout ---------------------------------------------------------------------------------

## Worst realistic data at every size: nothing outside the window, nothing on top of something
## else, and no text cut unless it is meant to be and can be read in a tooltip.
func _layout() -> void:
	var longest := ""
	var data: ParkData = load("res://assets/parks/evergreen/park.res")
	var subjects: Array[PhotoSubject] = []
	for s in data.subjects:
		var x := PhotoSubject.new()
		x.kind = s.kind
		x.zone = s.zone
		x.half = s.half
		x.position = s.xform.origin
		subjects.append(x)
	for i in 200:
		for o in ObjectiveGenerator.generate(i, data.spawn, subjects):
			if UiKit.font(480).get_string_size(o.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x > UiKit.font(480).get_string_size(longest, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x:
				longest = o.title
	print("longest objective: ", longest)
	for name in ["WWWWWWWWWWWW", "Wintermorgen", "Moody Forest"]:
		Settings.presets[["WWWWWWWWWWWW", "Wintermorgen", "Moody Forest"].find(name)].name = name
	Settings.rebind("edit_photo_1", KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_K)
	for size: Vector2i in _sizes():
		for state in ["adjust", "presets", "tools", "missed", "inventory", "urgent", "armed", "submitted", "workshop"]:
			await _open(size, [4] if state != "missed" else [0, 1, 2, 3, 4], longest)
			ed.session.adjust("exposure", -1.9)
			ed.session.adjust("temperature", -100)
			match state:
				"presets": ed.panel.open_tab(1)
				"tools":
					ed.panel.open_tab(2)
					ed.session.shape("Rotation", func(e: PhotoEdit) -> void: e.set_angle(-44.5))
				"inventory": await key(KEY_TAB)
				"urgent": ed.set_time(4.9)
				"armed":
					ed.set_time(9.0)
					await click(ed._submit)
				"submitted":
					ed.session.submit(0.0)
					ed.show_submitted()
				"workshop":
					ed.close()
					ed.open_workshop(_photos())
			await _frames(3)
			ed._rating._tip.text = "The edit goes further than the photo needs"
			ed._rating.reset_size()
			var wrong := _audit(size)
			check(wrong.is_empty(), "%dx%d %s%s" % [size.x, size.y, state, "" if wrong.is_empty() else ": " + "; ".join(wrong)])
		await _results(size, longest)


func _audit(size: Vector2i) -> PackedStringArray:
	var out := _fit_problems(ed.inventory if ed.inventory.visible else ed, size)
	# Things that must not touch each other.
	var parts := [ed._heading.get_parent().get_parent(), ed.clock if ed.clock.visible else ed._name_bar, ed._pill, ed.stage, ed.panel, ed._film[0].get_parent(), ed._copy.get_parent().get_parent(), ed._quick[0].get_parent().get_parent().get_parent(), ed._submit]
	if not ed.inventory.visible:
		for i in parts.size():
			for j in i:
				if parts[i].is_visible_in_tree() and parts[j].is_visible_in_tree() and (parts[i] as Control).get_global_rect().grow(-1.0).intersects((parts[j] as Control).get_global_rect().grow(-1.0)):
					out.append("%s overlaps %s" % [_label_of(parts[i]), _label_of(parts[j])])
	for tool: Control in [ed._undo.get_parent(), ed._pair, ed._toast, ed._rating]:
		for other: Control in [ed._undo.get_parent(), ed._pair, ed._toast, ed._zoom_note, ed._rating]:
			if tool != other and tool.is_visible_in_tree() and other.is_visible_in_tree() and tool.modulate.a > 0.0 and other.modulate.a > 0.0 and tool.get_global_rect().intersects(other.get_global_rect()):
				out.append("%s overlaps %s" % [_label_of(tool), _label_of(other)])
	if size == Vector2i(1534, 720) and absf(ed.stage.size.x / ed.stage.size.y - PhotoEdit.SOURCE_ASPECT) > 0.02:
		out.append("the photo does not fill its space: %s" % ed.stage.size)
	out.append_array(_hanging(ed.stage, ed._pair))
	if ed._film[0].size.x < 74.0:
		out.append("filmstrip cards are only %d wide" % ed._film[0].size.x)
	return out


## Anything under `root` that leaves the screen or cannot show all of its text.
func _fit_problems(root: Control, size: Vector2i) -> PackedStringArray:
	var out := PackedStringArray()
	var room := Rect2(Vector2.ZERO, size).grow(0.6)
	for c: Control in root.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or c.modulate.a == 0.0 or c.size == Vector2.ZERO or c is PhotoView and c.get_parent() is EditStage:
			continue
		var r := c.get_global_rect()
		if not room.encloses(r):
			out.append("%s sticks out: %s" % [_label_of(c), r])
		if c is Label and c.autowrap_mode == TextServer.AUTOWRAP_OFF and c.text != "":
			var font: Font = c.get_theme_font("font")
			var w := font.get_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x
			if w > c.size.x + 1.0 and not (c.clip_text and _has_tooltip(c)):
				out.append("text cut: %s (%d of %d px)" % [c.text, c.size.x, w])
		if c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF and c.get_line_count() * c.get_line_height() > c.size.y + 2.0:
			out.append("text too tall: " + c.text)
		if c is Button and not c is OptionButton and c.text != "":
			var w: float = c.get_theme_font("font").get_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x
			if w > c.size.x - 4.0:
				out.append("button text cut: %s" % c.text)
	return out


## The lobby, the ranking and the menu with a full match, the longest names and the widest numbers.
func _online() -> void:
	for size: Vector2i in _sizes():
		if view:
			view.queue_free()
		view = SubViewport.new()
		view.size = size
		add_child(view)
		await _theme_screens(size)
		var lobby := LobbyScreen.new()
		view.add_child(lobby)
		lobby.open({}, "", "WWWW")
		lobby.fail("The match server cannot be reached")
		await _audit_online(lobby, size, "finding a match")
		var people := []
		for i in 8:
			people.append({"id": str(i), "slot": i, "name": "WWWWWWWWWWWWWWWW" if i % 2 == 0 else "Jo", "on": i != 3, "ready": i == 2, "in": i < 6, "done": false})
		var room := {"code": "WMWM", "open": false, "mode": "platinum", "host": "0", "phase": "lobby", "auto": 0.0, "now": 0.0, "match": 1, "seed": 1, "start": 0.0, "wish": "little_discoveries", "theme": "", "players": people}
		for phase: String in ["lobby", "match"]:
			room.phase = phase
			lobby.open(room, "0")
			lobby.tick(1.0)
			await _audit_online(lobby, size, "a full lobby, " + phase)
		room.phase = "lobby"
		for i in range(2, people.size()): # one seat is free, so the host can still ask for more
			people[i].bot = {"tier": ["casual", "skilled", "expert"][i % 3], "style": "wildlife"}
			people[i].merge({"name": "Exposure", "on": true}, true)
		room.players = people.slice(0, 7)
		for open: bool in [false, true]:
			room.open = open
			lobby.open(room, "0")
			lobby.tick(1.0)
			await _audit_online(lobby, size, "a lobby with bots, " + ("anyone" if open else "the host"))
			var says := lobby._slots[3]
			check(says.name.text == "Exposure (bot)" and says.note.text == "Casual", "a bot says so in its seat: %s %s" % [says.name.text, says.note.text])
			var needs: float = says.name.get_theme_font("font").get_string_size(says.name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, says.name.get_theme_font_size("font_size")).x
			check(says.name.size.x >= needs, "with room for all of it: %.0f of %.0f" % [says.name.size.x, needs])
			check(lobby._invite_row.visible != open and says.out.visible != open, "only the host of a private match chooses them")
		var alone := room.duplicate()
		alone.players = [people[0]]
		alone.open = true
		for fill: float in [15.0, 0.0]:
			alone.fill = fill
			lobby.open(alone, "0")
			lobby.tick(1.0)
			check(lobby._status.text.contains("Bots join in 14") == (fill > 0.0), "alone: %s" % lobby._status.text)
		await _ranked_lobby(lobby, people, size)
		lobby.free()
		var board := MatchBoard.new()
		view.add_child(board)
		people[0].name = "Photographer" # what the game calls somebody who types nothing
		for n: int in [8, 2]:
			var list := []
			var rounds := {}
			for i in n:
				list.append({"slot": i, "name": people[i].name, "place": i + 1, "total": 510 - i, "exact": 0.0, "photos": [100, 100, 100, 100, 100], "sure": i != 1})
				if people[i].has("bot"):
					list[i].bot = people[i].bot
				rounds[i] = {"photos": _photos([2] if i == 1 else [])}
			board.show_ranking({"list": list}, rounds, 0)
			await _audit_online(board, size, "ranking of %d" % n)
			for line: Control in board._lines:
				for who: Label in line.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text.begins_with("Photographer")):
					var wide: float = who.get_theme_font("font").get_string_size(who.text, HORIZONTAL_ALIGNMENT_LEFT, -1, who.get_theme_font_size("font_size")).x
					check(who.size.x >= wide, "your name is not cut: \"%s\", %.0f of %.0f" % [who.text, who.size.x, wide])
			board.hint(MatchBoard.TO_JUDGES)
			await _audit_online(board, size, "ranking of %d with the way to the judges" % n)
			check("lower" in board._note.text and "judging" in board._note.text, "the star is still explained: " + board._note.text)
			board.hint("")
			check("judging" not in board._note.text and "lower" in board._note.text, "without a hint it is as before")
			await _ranked_board(board, list, rounds, size)
			await _late_photos(board, list, rounds, size)
		board.free()
		for live: bool in [false, true]:
			var menu := PauseMenu.new()
			view.add_child(menu)
			Settings.entry_code = "ab".repeat(16)
			Settings.rank_code = "cd".repeat(16)
			menu.open(true, live, live)
			await _audit_online(menu, size, "menu in a match" if live else "pause menu")
			check(menu._entries.visible and menu._rank.visible != live, "nothing can be deleted from a rank that is being played for")
			check(("last" in menu._leave.text) == live, "whoever leaves a ranked match is told what it costs: " + menu._leave.text)
			menu.free()
			Settings.entry_code = ""
			Settings.rank_code = ""


## Looking for a ranked match, and its room.
func _ranked_lobby(lobby: LobbyScreen, people: Array, size: Vector2i) -> void:
	lobby.open({}, "")
	lobby.show_rank({"offered": false})
	check(not lobby._ranked.visible, "a server without a database offers no ranked play")
	var player := {"points": 778, "games": 40}
	for p: Variant in [null, {"points": null, "games": 2}, player]:
		lobby.show_rank({"offered": true, "placements": 5, "player": p})
		await _audit_online(lobby, size, "the way into ranked play")
		check(lobby._ranked.visible and lobby._rank_text.text == ("78 / 100 RR" if p == player else "Placement matches: %d/5" % (2 if p else 0)), "%s: %s" % [lobby._rank_title.text, lobby._rank_text.text])
	var asked := []
	lobby.enter_ranked.connect(func(who: String) -> void: asked.append(who))
	lobby._name.text = "Mira"
	lobby._ranked_button.pressed.emit()
	check(asked == ["Mira"], "the button looks for a match")
	for m: Array in [
		[{"waited": 0, "looking": 1, "near": 1, "need": 8}, ["Nobody else"], ["8"]],
		[{"waited": 20, "looking": 5, "near": 3, "need": 6}, ["4 others are looking", "2 of them"], ["6"]],
		[{"waited": 40, "looking": 4, "near": 4, "need": 4}, ["3 others are looking, all of them close"], []],
		[{"waited": 200, "looking": 2, "near": 1, "need": 3}, ["1 other is looking", "not close"], ["3", "long time"]],
		[{"busy": true}, ["still running"], []],
		[{"away": true}, ["does not answer"], []],
		[{"cancelled": true}, ["called off"], []]]:
		lobby.show_queue(m[0])
		await _audit_online(lobby, size, "looking for a ranked match")
		check(lobby._queue.visible and not lobby._entry.visible and not lobby._room.visible, "the queue has its own page")
		check(m[1].all(func(t: String) -> bool: return t in lobby._looking.text) and m[2].all(func(t: String) -> bool: return t in lobby._needed.text), "%s / %s" % [lobby._looking.text, lobby._needed.text])
	lobby.show_queue({"waited": 75, "looking": 1, "near": 1, "need": 3})
	lobby.tick(0.0)
	check(lobby._waited.text == "1:15", "and says how long it has been: " + lobby._waited.text)
	var eight := people.duplicate(true)
	for i in eight.size():
		eight[i].erase("bot")
		eight[i].merge({"name": "WWWWWWWWWWWWWWWW", "points": null if i == 2 else 1499 - i * 100, "on": i < 6}, true)
	var room := {"code": "ABCDEFGH", "open": false, "guests": 8, "over": false, "mode": "diamond", "host": "0", "phase": "lobby", "auto": 0.0, "now": 0.0, "match": 0, "seed": 1, "start": 0.0, "wish": "", "theme": "", "players": eight.slice(0, 6)}
	lobby.open(room, "0")
	lobby.tick(1.0)
	await _audit_online(lobby, size, "a ranked room")
	check(lobby._title.text == "Ranked match" and "2 more" in lobby._status.text, "%s: %s" % [lobby._title.text, lobby._status.text])
	check(lobby._slots[0].rank.text == "Diamond I" and lobby._slots[2].rank.text == "Unranked", "everybody's rank: %s, %s" % [lobby._slots[0].rank.text, lobby._slots[2].rank.text])
	check(not (lobby._ready_button.visible or lobby._start.visible or lobby._theme_button.visible or lobby._letters.visible or lobby._copy.visible or lobby._invite_row.visible), "nothing to decide, and no code to hand on")
	check(lobby._slots[6].name.text == "On the way", "a place that is still empty belongs to somebody: " + lobby._slots[6].name.text)
	room.auto = 5.0
	room.guests = 6
	lobby.open(room, "0")
	lobby.tick(1.0)
	check(lobby._status.text == "Starts in 4", lobby._status.text)
	await _audit_online(lobby, size, "a ranked room of six")
	check(range(8).all(func(i: int) -> bool: return lobby._slots[i].name.is_visible_in_tree() == (i < 6)), "and there are no more places than players")
	room.players[0].merge({"name": "Photographer", "points": 1000}, true) # what the game calls somebody who types nothing
	lobby.open(room, "0")
	await _audit_online(lobby, size, "a ranked room with the usual name")
	var mine: Label = lobby._slots[0].name
	var wide: float = mine.get_theme_font("font").get_string_size(mine.text, HORIZONTAL_ALIGNMENT_LEFT, -1, mine.get_theme_font_size("font_size")).x
	check(mine.size.x >= wide, "your name is not cut: \"%s\", %.0f of %.0f" % [mine.text, mine.size.x, wide])
	room.erase("guests")
	room.phase = "lobby"
	lobby.open(room, "0")
	check(lobby._ready_button.visible and lobby._start.visible and lobby._letters.visible and lobby._copy.visible and lobby._slots[7].box.visible and not lobby._slots[0].rank.visible, "an ordinary room afterwards has everything again")


## The rank below the ranking, for everything the server can say.
func _ranked_board(board: MatchBoard, list: Array, rounds: Dictionary, size: Vector2i) -> void:
	check(not board._rank.visible, "no rank in a match that is not ranked")
	list[-1].gone = true
	await _frames(2)
	board.show_ranking({"list": list, "rated": true}, rounds, 0)
	check(board._rank.visible and "Saving" in board._rank_title.text, board._rank_title.text)
	await _audit_online(board, size, "ranked, saving")
	check(board._lines[-1].find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == "Left"), "whoever left is marked")
	var parts := {"result": -20, "opponents": -12, "photos": -4, "objectives": -3, "consistency": 2}
	for m: Array in [
		[{"placement": 2, "before": null, "after": null, "change": null, "parts": null, "step": ""}, "Placement match 2 of 5", ""],
		[{"placement": 5, "before": null, "after": 640, "change": null, "parts": null, "step": "placed"}, "Placed in Gold III", ""],
		[{"placement": 0, "before": 778, "after": 799, "change": 21, "parts": parts, "step": ""}, "Gold II", "+21"],
		[{"placement": 0, "before": 790, "after": 811, "change": 21, "parts": parts, "step": "promotion"}, "Promoted to Gold I", "+21"],
		[{"placement": 0, "before": 1500, "after": 1478, "change": -22, "parts": parts, "step": "demotion"}, "Down to Diamond I", "-22"],
		[{"placement": 0, "before": 1210, "after": 1200, "change": -28, "parts": parts, "step": "shield"}, "Diamond III", "-10"],
		[{"placement": 0, "before": 2300, "after": 2321, "change": 21, "parts": parts, "step": ""}, "Apex", "+21"],
		[{"why": "failed"}, "could not be saved", ""], [{"why": "open"}, "did not agree", ""]]:
		board.show_rank(m[0])
		await _audit_online(board, size, "ranked, " + m[1])
		check(m[1] in board._rank_title.text and board._rank_change.text == m[2], "%s %s" % [board._rank_title.text, board._rank_change.text])
		check(board._parts.visible == (m[2] != ""), "with what it is made of")
	check(board._main_button.text == "Find another match", board._main_button.text)
	list[-1].erase("gone")
	board.show_ranking({"list": list}, rounds, 0)
	await _frames(2)
	check(not board._rank.visible and board._main_button.text == "Back to the lobby", "the next ordinary match has none")


## A slow device is still counting when the ranking of the server is already here.
func _late_photos(board: MatchBoard, list: Array, rounds: Dictionary, size: Vector2i) -> void:
	var says := func(text: String) -> int: return board._lines[1].find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text == text).size()
	var ranking := {"list": list}
	board.show_ranking(ranking, {0: rounds[0]}, 0)
	await _audit_online(board, size, "a ranking before everything is counted")
	check(says.call("No photo") == 0 and says.call("Counting") == 5 and says.call("100") == 5, "photos with points are not called missing: %d, %d, %d" % [says.call("No photo"), says.call("Counting"), says.call("100")])
	board.show_ranking(ranking, rounds, 0)
	await _audit_online(board, size, "a ranking counted late")
	var seen := board._lines[1].find_children("*", "PhotoView", true, false).size()
	check(seen == 4 and says.call("Counting") == 0, "the photos appear as soon as they are counted: %d" % seen)
	check(says.call("Not received") == 1, "one of them never got here, and has its points all the same")


## Every theme with the longest objectives it can ask for, alone and online.
func _theme_screens(size: Vector2i) -> void:
	var chooser := ThemeChooser.new()
	view.add_child(chooser)
	chooser.open([])
	for i in 2:
		await _audit_online(chooser, size, "choosing a theme: " + ", ".join(chooser.offered()))
		chooser.show_others()
	chooser.free()
	var intro := ThemeIntro.new()
	view.add_child(intro)
	for t in MatchTheme.playable():
		var longest := t.pool()
		longest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.title.length() > b.title.length())
		var list: Array[Objective] = []
		for c: Dictionary in longest.slice(0, 5):
			var o := Objective.new()
			o.title = c.title
			o.icon = c.icon
			o.shared = list.size() < 2
			list.append(o)
		for alone: bool in [true, false]:
			intro.open(t, list, MatchConfig.named(), alone)
			intro.tick(7.2)
			await _audit_online(intro, size, "%s, %s" % [t.title, "alone" if alone else "online"])
	intro.free()


func _audit_online(root: Control, size: Vector2i, what: String) -> void:
	await _frames(4)
	var wrong := _fit_problems(root, size)
	check(wrong.is_empty(), "%dx%d %s%s" % [size.x, size.y, what, "" if wrong.is_empty() else ": " + "; ".join(wrong)])


## The Before / After switch belongs on the photo or above it, never across its top edge.
func _hanging(stage: EditStage, pair: Control) -> PackedStringArray:
	var top := stage.photo_rect().position.y
	return PackedStringArray(["the switch hangs over the top of the photo"] if pair.is_visible_in_tree() and top > pair.position.y and top < pair.position.y + pair.size.y else [])


## The results with the most text they can hold: every objective missed, every slider moved, cropped.
func _results(size: Vector2i, title: String) -> void:
	var screen := await _open_results(size, _worst_round(title), 29.9)
	var wrong := PackedStringArray()
	screen.match_button("Waiting for WWWWWWWWWWWWWWWW", false)
	screen.offer_entry(true, 0)
	for state in ["reveal", "ends", "composition", "lighting", "missing", "question", "problem"]:
		match state:
			"reveal":
				screen._time = ResultsScreen.EACH * 2.4
				screen._show_time()
			"ends": screen.finish()
			"missing": screen.select(4)
			"question":
				screen.select(0)
				screen._enter_button.pressed.emit()
			"problem":
				screen._question._yes.pressed.emit()
				screen.entry_failed("The photo could not be saved. Please try again.")
			_: screen._open_category(state)
		await _frames(2)
		var found := _fit_problems(screen, size)
		found.append_array(_hanging(screen._big, screen._pair))
		for f in found:
			wrong.append("%s: %s" % [state, f])
	if size.x < 1600 and screen._big.size.x > screen._big.size.y * PhotoEdit.SOURCE_ASPECT + 6.0:
		wrong.append("the photo does not fill its space: %s" % screen._big.size)
	check(wrong.is_empty(), "%dx%d results%s" % [size.x, size.y, "" if wrong.is_empty() else ": " + "; ".join(wrong)])


func _worst_round(title: String) -> PhotoRound:
	var r := PhotoRound.new()
	r.objectives = _objectives(title)
	r.photos = _photos([4])
	r.photos.pop_back()
	for p in r.photos:
		p.objective = -1
		p.pose = Framing.Pose.new()
		p.pose.zoom = 5.0
		p.pose.flash = true
		p.taken_at = 29.9
		p.subject = {"kind": "x", "label": "The Standing Stones", "sharp": 0.5, "clear": 1.0, "issue": "", "rect": Rect2(-0.4, -0.4, 0.8, 0.8)}
		p.sightings = [p.subject] as Array[Dictionary]
		for id: String in PhotoEdit.ADJUSTMENTS:
			p.edit.adjust(id, PhotoEdit.ADJUSTMENTS[id].max)
		p.edit.set_aspect(1.0)
	return r


func _open_results(size: Vector2i, r: PhotoRound, left: float) -> ResultsScreen:
	await _open(size)
	ed.queue_free()
	var screen := ResultsScreen.new()
	view.add_child(screen)
	screen.open(r, RoundScore.of(r.selection(), r.objectives, left), left, 9999.0, "New best, 480 more than before")
	await _frames(1)
	return screen


## One photo goes to the judges: offered only in a match, asked once more, then final.
func _entering() -> void:
	print("\n# Entering a photo")
	var r := PhotoRound.new()
	r.objectives = _objectives()
	r.photos = _photos([4])
	r.photos.pop_back()
	for i in 4:
		r.photos[i].number = i + 4 # numbers count camera uses, not places
		r.objectives[i].photo = r.photos[i]
		r.photos[i].pose = Framing.Pose.new()
	var screen := await _open_results(Vector2i(1280, 720), r, 9.0)
	screen.finish()
	var sent := []
	screen.enter.connect(func(p: Photo, o: Objective) -> void: sent.append([p, o]))
	check(not screen._enter_button.is_visible_in_tree(), "a round alone offers nothing")
	screen.match_button("See the ranking", true)
	screen.offer_entry(true, 0)
	screen.select(2)
	await _frames(2)
	check(screen._enter_button.is_visible_in_tree() and screen._enter_button.text == "Enter photo 3" and not screen._enter_button.disabled, "a match does: " + screen._enter_button.text)
	screen.select(4)
	check(screen._enter_button.disabled, "a missed photo cannot be entered")
	screen.select(2)
	screen._enter_button.pressed.emit()
	await _frames(2)
	var ask := screen._question
	check(ask.visible and sent.is_empty() and "3" in ask._heading.text, "first a question: " + ask._heading.text)
	check("name" in ask._text.text and "one photo" in ask._text.text.to_lower(), "that says what is saved and that it is one photo: " + ask._text.text)
	check(view.gui_get_focus_owner() == ask._yes, "the keyboard is on the answer")
	screen.entry_failed("The connection was lost.")
	check(not ask._problem.visible, "a lost line is no problem before anything was sent")
	for i in 4:
		await key(KEY_TAB)
		check(ask.is_ancestor_of(view.gui_get_focus_owner()), "and Tab stays inside it")
	await key(KEY_1)
	check(screen._selected == 2, "number keys do not change the photo behind it")
	await key(KEY_ESCAPE)
	check(not ask.visible and sent.is_empty() and view.gui_get_focus_owner() == screen._enter_button, "Esc goes back without entering")
	screen._enter_button.pressed.emit()
	ask._no.pressed.emit()
	check(not ask.visible and sent.is_empty(), "and so does the other button")
	screen._enter_button.pressed.emit()
	ask._yes.pressed.emit()
	check(sent.size() == 1 and sent[0][0] == r.photos[2] and sent[0][1] == r.objectives[2], "yes sends the photo and what it was for")
	check(ask.visible and ask._yes.disabled and "Saving" in ask._yes.text, "and waits: " + ask._yes.text)
	ask._yes.pressed.emit()
	check(sent.size() == 1, "a second press sends nothing more")
	screen.offer_entry(true, 0) # any news of the room meanwhile
	check(ask.visible and ask._yes.disabled, "other news does not end the waiting")
	screen.entry_failed("Not connected right now.")
	check(ask.visible and not ask._yes.disabled and ask._problem.visible and ask._problem.text == "Not connected right now.", "a problem is named and can be tried again")
	ask._yes.pressed.emit()
	check(sent.size() == 2 and not ask._problem.visible, "which sends it again")
	screen.offer_entry(true, 6)
	check(not ask.visible and screen._enter_button.disabled and screen._enter_button.text == "Photo 3 entered", "then it is done: " + screen._enter_button.text)
	screen.select(0)
	check(screen._enter_button.disabled and screen._enter_button.text == "Photo 3 entered", "for good, whichever photo is open")
	screen.offer_entry(true, -1)
	check(screen._enter_button.disabled and screen._enter_button.text == "Already entered", "the same player in a second window: " + screen._enter_button.text)
	screen.offer_entry(false, 0)
	check(not screen._enter_button.visible, "without a database nothing is offered")
	screen.offer_entry(true, 0)
	screen.select(1)
	screen._enter_button.pressed.emit()
	screen.open(r, screen.score, 1.0, 1.0, "")
	check(not ask.visible, "the next round does not start with an old question")


## Whoever follows an invite wants to join that friend, not strangers.
func _invited() -> void:
	print("\n# Following an invite")
	await _open()
	ed.queue_free()
	for known: String in ["", "Mira"]:
		for code: String in ["ABCD", ""]:
			Settings.player_name = known
			var lobby := LobbyScreen.new()
			lobby.visible = false
			view.add_child(lobby)
			var went := []
			lobby.enter.connect(func(to: String, _name: String) -> void: went.append(to))
			lobby.open({}, "", code)
			await _frames(2)
			await key(KEY_ENTER)
			check(went == [code if code else "*"], "Enter with %s and %s goes to %s" % ["a name" if known else "no name", "an invite" if code else "none", went])
			lobby.free()
	Settings.player_name = ""


func _deleting() -> void:
	print("\n# Deleting what was entered")
	await _open()
	ed.queue_free()
	var menu := PauseMenu.new()
	view.add_child(menu)
	var asked := [0]
	menu.forget_entries.connect(func() -> void: asked[0] += 1)
	menu.open(false)
	check(not menu._entries.visible, "nothing entered, nothing to delete")
	Settings.entry_code = "ab".repeat(16)
	menu.open(false)
	var plain := menu._entries_button.text
	check(menu._entries.visible and "judging" in menu._entries_text.text, "%s: %s" % [menu._entries_text.text, plain])
	menu._entries_button.pressed.emit()
	check(asked[0] == 0 and "really" in menu._entries_button.text.to_lower(), "asks first: " + menu._entries_button.text)
	menu.open(false)
	check(menu._entries_button.text == plain, "and forgets the question when the menu opens again")
	menu._entries_button.pressed.emit()
	menu._entries_button.pressed.emit()
	check(asked[0] == 1 and menu._entries_button.disabled, "the second press deletes: " + menu._entries_button.text)
	menu.entries_gone(false)
	check(not menu._entries_button.disabled and "again" in menu._entries_text.text, "a problem is named: " + menu._entries_text.text)
	menu._entries_button.grab_focus()
	menu._entries_button.pressed.emit()
	menu._entries_button.pressed.emit()
	menu.entries_gone(true)
	check(asked[0] == 2 and not menu._entries_button.visible and "deleted" in menu._entries_text.text, "and success too: " + menu._entries_text.text)
	check(view.gui_get_focus_owner() != null and view.gui_get_focus_owner().is_visible_in_tree(), "the keyboard still has a place")
	Settings.entry_code = ""
	menu.open(false)
	check(not menu._rank.visible, "never played ranked, nothing to delete")
	var ranked := [0]
	menu.forget_rank.connect(func() -> void: ranked[0] += 1)
	Settings.rank_code = "cd".repeat(16)
	menu.open(false)
	check(menu._rank.visible and "rank" in menu._rank.text.text.to_lower() and not menu._entries.visible, menu._rank.text.text)
	menu._rank.button.pressed.emit()
	menu._rank.button.pressed.emit()
	check(ranked[0] == 1 and asked[0] == 2, "the rank has a question of its own")
	menu.rank_gone("in a match")
	check("match" in menu._rank.text.text and menu._rank.button.visible, menu._rank.text.text)
	menu.rank_gone("")
	check("deleted" in menu._rank.text.text and not menu._rank.button.visible, menu._rank.text.text)
	menu.free()
	Settings.rank_code = ""


## The stars in the editor: they follow the edit, keep up with a moving slider, and agree with the
## real score on a photo that nothing else has touched.
func _preview() -> void:
	await _open()
	var sample: Dictionary = SamplePhotos.load_all()[1]
	var photo: Photo = sample.photo
	photo.texture = ed.session.photos[0].texture
	ed.session.photos[0] = photo
	ed._objectives[0] = sample.objective
	ed._refresh()
	var settle := func() -> int:
		var n := 0
		while ed._rating.busy() and n < 600:
			await get_tree().process_frame
			n += 1
		return n
	var took: int = await settle.call()
	check(ed._rating.visible and took < 60 and absf(ed._rating._stars.value - PhotoScore.stars(SamplePhotos.score(sample).before_half)) <= 0.5, "the preview gives %.1f stars after %d frames: %s" % [ed._rating._stars.value, took, ed._rating._tip.text])
	var plain := ed._rating._stars.value
	for i in 30: # a drag: a new value every frame
		ed.session.adjust("exposure", i * 0.02)
		await get_tree().process_frame
	await settle.call()
	check(ed._rating._stars.value > plain and is_equal_approx(ed._rating._edit.value("exposure"), 0.6), "brighter is better here: %.1f stars" % ed._rating._stars.value)
	var lit := ed._rating._stars.value
	ed.session.adjust("tint", 100)
	await settle.call()
	check(ed._rating._stars.value < lit and "pink" in ed._rating._tip.text, "too much of something is named: " + ed._rating._tip.text)
	ed.session.submit(1.0)
	ed._refresh()
	check(not ed._rating.visible, "it leaves when the photos are locked")


## Counting up, skipping it, and looking around afterwards.
func _results_controls() -> void:
	var r := _worst_round("Photograph the gazebo")
	for i in 3: # three met, one missed, one without a photo
		r.photos[i].objective = i
		r.objectives[i].photo = r.photos[i]
		r.photos[i].edit = PhotoEdit.new()
	var screen := await _open_results(Vector2i(1366, 768), r, 12.0)
	var pressed := [0]
	screen.again.connect(func(_same: bool) -> void: pressed[0] += 1)
	var rising := true
	var last := 0
	for i in 43:
		screen._time = i * 0.1
		screen._show_time()
		var shown := int(screen._total.text)
		rising = rising and shown >= last and shown <= screen.score.total
		last = shown
	check(rising and last == screen.score.total and screen.revealing(), "the total only ever counts up, and ends at %d" % screen.score.total)
	screen._time = 1.0
	await key(KEY_ENTER)
	check(not screen.revealing() and pressed[0] == 0, "Enter skips the counting and does not start a round")
	var sum := 0
	for n in screen._numbers:
		sum += int(n.text)
	check(sum == screen.score.photo_points and int(screen._total.text) == sum + screen.score.bonus and screen.score.bonus == 6, "five photo scores and the time bonus add up on screen: %d + %d" % [sum, screen.score.bonus])
	check(screen._selected == screen.score.best and screen._best[screen.score.best].visible and screen._best.filter(func(t: Control) -> bool: return t.visible).size() == 1, "the best photo is marked and open")
	var row: CategoryRow = screen._rows.lighting
	await click(row)
	check(row._lines.visible and row._lines.get_child_count() == 5 and not screen._rows.color._lines.visible, "a category opens and lists its five lines")
	await click(row)
	check(not row._lines.visible and row._reason.visible, "and closes again")
	await key(KEY_4)
	check(screen._selected == 3 and "count as" in screen._status.text and int(screen._points.text) <= screen.score.scores[3].total, "a missed objective says that it counts half: " + screen._status.text)
	await key(KEY_5)
	check(not screen._list.visible and screen._points.text == "0", "an objective without a photo shows no points")
	await key(KEY_1)
	await key(KEY_SPACE)
	check(screen._pair.original and pressed[0] == 0, "Space compares before and after")
	Settings.reduced_effects = true
	screen.open(r, screen.score, 0.0, 10.0, "")
	check(not screen.revealing() and screen._total.text == str(screen.score.total), "reduced effects show the result at once")
	Settings.reduced_effects = false
	await click(screen._first_button)
	check(pressed[0] == 1, "New round starts a round")


func _standing() -> void:
	Settings.use_scratch()
	var said := []
	for t in [300, 350, 320, 350, 100]:
		said.append(Settings.record_round(t))
	check(said == ["Your first result", "New best, 50 more than before", "2nd best of your 3 rounds", "2nd best of your 4 rounds", "5th best of your 5 rounds"], "own rounds are ranked: %s" % [said])
	for i in 10:
		Settings.record_round(200 + i)
	check(Settings.best_rounds.size() == 10 and Settings.record_round(1) == "Your best is 350", "only the ten best are kept")
	var kept := Settings.best_rounds.duplicate()
	Settings.best_rounds.clear()
	Settings._load()
	check(Settings.best_rounds == kept and Settings.rounds_played == 16, "they are still there after a restart")
	Settings.use_scratch()


func _has_tooltip(c: Control) -> bool:
	return c.tooltip_text != "" or (c.get_parent() is Control and (c.get_parent() as Control).tooltip_text != "")


func _label_of(c: Control) -> String:
	if c is Label or c is Button:
		return "\"%s\"" % c.text
	var l := c.find_children("*", "Label", true, false)
	return "%s(%s)" % [c.get_class(), l[0].text if not l.is_empty() else ""]
