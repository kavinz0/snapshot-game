class_name MatchBoard
extends Control
## The ranking of a match: everybody's five finished photos and their points.

signal to_lobby
signal to_photos
signal leave

const ABOUT := "Every player's device counted all photos."
const TO_JUDGES := "In My photos you can enter one for judging."

var _rows: VBoxContainer
var _note: Label
var _heading: Label
var _theme: Label
var _shown := {}
var _star := "" ## explains the star behind a result, if there is one
var _main_button: Button
var _lines: Array[Control] = []
var _portraits := Portraits.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_portraits)
	var back := ColorRect.new()
	back.color = UiKit.INK
	back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(back)
	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 28)
	for side: String in ["top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 16)
	add_child(pad)
	var page := UiKit.column(12)
	pad.add_child(page)
	var head := UiKit.row(16)
	_heading = UiKit.label("Match results", 26, 720)
	_heading.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(_heading)
	_theme = UiKit.label("", 18, 560, UiKit.MUTED)
	head.add_child(_theme)
	page.add_child(head)
	_rows = UiKit.column(6)
	_rows.size_flags_vertical = SIZE_EXPAND_FILL
	page.add_child(_rows)
	var foot := UiKit.row(12)
	_note = UiKit.label("", 14, 480, UiKit.MUTED)
	_note.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(_note)
	var photos := UiKit.button("My photos", false, 16)
	photos.pressed.connect(func() -> void: to_photos.emit())
	foot.add_child(photos)
	var out := UiKit.button("Leave", false, 16)
	out.pressed.connect(func() -> void: leave.emit())
	foot.add_child(out)
	_main_button = UiKit.button("Back to the lobby", true, 17)
	_main_button.pressed.connect(func() -> void: to_lobby.emit())
	foot.add_child(_main_button)
	page.add_child(foot)


## The line below the ranking, "" for the usual one.
func hint(text: String) -> void:
	_note.text = (ABOUT if text == "" else text) + _star


func has(ranking: Dictionary) -> bool:
	return is_same(_shown, ranking)


## `rounds` holds what this device counted: slot -> {photos, score}. The points shown are the server's.
func show_ranking(ranking: Dictionary, rounds: Dictionary, me: int, theme := "") -> void:
	if has(ranking):
		return
	_shown = ranking
	_theme.text = theme
	_portraits.draw()
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_lines.clear()
	var unsure := false
	var list: Array = ranking.list
	for e: Dictionary in list:
		var mine := int(e.slot) == me
		if mine:
			_heading.text = "You won the match" if e.place == 1 and list.size() > 1 else "You came %s of %d" % [["1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th"][int(e.place) - 1], list.size()]
		unsure = unsure or not e.sure
		var line := _line(e, rounds.get(int(e.slot), {}), mine)
		_rows.add_child(line)
		_lines.append(line)
	_star = " * Two devices disagreed here, so the lower score stands." if unsure else ""
	hint("")


func _line(e: Dictionary, round_data: Dictionary, mine: bool) -> Control:
	var box := UiKit.panel(UiKit.box(UiKit.RAISED if mine else UiKit.PANEL_SOLID, 12, 16, 7, UiKit.BLUE if mine else UiKit.LINE, 2 if mine else 1))
	box.size_flags_vertical = SIZE_EXPAND_FILL
	box.custom_minimum_size.y = 66
	box.size_flags_stretch_ratio = 1.0
	var r := UiKit.row(14)
	box.add_child(r)
	var place := UiKit.label(str(int(e.place)), 28, 760, UiKit.AMBER if e.place == 1 else UiKit.TEXT)
	place.custom_minimum_size.x = 30
	r.add_child(place)
	r.add_child(_portraits.framed(int(e.slot) % 8, 48.0))
	var names := UiKit.column(0)
	names.size_flags_horizontal = SIZE_EXPAND_FILL
	names.size_flags_vertical = SIZE_SHRINK_CENTER
	r.add_child(names)
	var who := UiKit.label(e.name, 19, 660)
	who.custom_minimum_size.x = 150
	who.clip_text = true
	who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	who.tooltip_text = who.text
	who.mouse_filter = MOUSE_FILTER_STOP
	names.add_child(who)
	if e.has("bot"):
		names.add_child(UiKit.label("%s bot" % BotPersonality.file().tiers[e.bot.tier].title, 13, 600, UiKit.TIERS[e.bot.tier]))
	elif mine:
		names.add_child(UiKit.label("You", 13, 600, UiKit.MUTED))
	var photos: Array = round_data.get("photos", [])
	for i in RoundRules.OBJECTIVES:
		r.add_child(_photo(photos[i] if i < photos.size() else null, int(e.photos[i]) if i < e.photos.size() else 0))
	var total := UiKit.label(str(int(e.total)) + ("" if e.sure else "*"), 32, 760)
	total.custom_minimum_size.x = 84
	total.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.add_child(total)
	return box


func _photo(p: Photo, points: int) -> Control:
	var frame := Control.new()
	frame.custom_minimum_size = Vector2(92, 52)
	var fit := func() -> void: frame.custom_minimum_size.x = clampf(frame.size.y * PhotoEdit.SOURCE_ASPECT, 92.0, 150.0)
	frame.resized.connect(func() -> void: fit.call_deferred())
	if p == null:
		var empty := UiKit.panel(UiKit.box(UiKit.INK, 8, 0, 0))
		empty.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		frame.add_child(empty)
		var no := UiKit.label("No photo", 12, 500, UiKit.MUTED)
		no.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		no.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		frame.add_child(no)
		return frame
	if p.texture == null: # another player's photo: only the small copy travelled
		p.texture = ImageTexture.create_from_image(p.small)
	var v := PhotoView.new()
	v.corner = 7.0
	v.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	frame.add_child(v)
	v.show_photo(p, p.edit)
	var tag := UiKit.panel(UiKit.box(Color(0.05, 0.06, 0.08, 0.78), 6, 6, 1, Color.TRANSPARENT, 0))
	tag.add_child(UiKit.label(str(points), 13, 700))
	frame.add_child(tag)
	tag.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE)
	tag.grow_horizontal = GROW_DIRECTION_BEGIN
	tag.grow_vertical = GROW_DIRECTION_BEGIN
	for edge: String in ["offset_left", "offset_right", "offset_top", "offset_bottom"]:
		tag.set(edge, tag.get(edge) - 4.0)
	return frame


## Last place first, the winner at the end.
func arrive() -> void:
	_main_button.grab_focus.call_deferred()
	if Settings.reduced_effects:
		return
	for i in _lines.size():
		var l := _lines[_lines.size() - 1 - i]
		l.modulate.a = 0.0
		var t := l.create_tween()
		t.tween_interval(0.12 + i * 0.16)
		t.tween_callback(func() -> void: Sfx.play("score", -9.0, 0.9 + i * 0.05))
		t.tween_property(l, "modulate:a", 1.0, 0.18)
	var end := create_tween()
	end.tween_interval(0.2 + _lines.size() * 0.16)
	end.tween_callback(func() -> void: Sfx.play("result", -6.0))
