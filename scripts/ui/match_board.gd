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
var _late := {} ## slot -> {entry, frames}: lines whose photos this device is still counting
var _portraits := Portraits.new()
var _rank: PanelContainer ## what a ranked match did to this player's rank
var _rank_badge := RankBadge.new(48.0)
var _rank_title: Label
var _rank_bar: ProgressBar
var _rank_text: Label
var _rank_change: Label
var _parts: HBoxContainer
var _told := {}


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
	_rank = _build_rank()
	page.add_child(_rank)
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


func _build_rank() -> PanelContainer:
	var p := UiKit.panel(UiKit.box(UiKit.PANEL_SOLID, 12, 16, 5))
	p.visible = false
	var line := UiKit.row(16)
	line.add_child(_rank_badge)
	var words := UiKit.column(3)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.custom_minimum_size.x = 300
	_rank_title = UiKit.label("", 18, 700)
	words.add_child(_rank_title)
	var progress := UiKit.row(10)
	_rank_bar = ProgressBar.new()
	_rank_bar.custom_minimum_size = Vector2(170, 7)
	_rank_bar.size_flags_vertical = SIZE_SHRINK_CENTER
	_rank_bar.show_percentage = false
	_rank_bar.max_value = float(Rank.file().division_points)
	_rank_bar.add_theme_stylebox_override("background", UiKit.flat(Color(1, 1, 1, 0.14), 3))
	progress.add_child(_rank_bar)
	_rank_text = UiKit.label("", 14, 580, UiKit.MUTED)
	progress.add_child(_rank_text)
	words.add_child(progress)
	line.add_child(words)
	_parts = UiKit.row(18)
	_parts.size_flags_horizontal = SIZE_EXPAND_FILL
	_parts.alignment = BoxContainer.ALIGNMENT_END
	line.add_child(_parts)
	_rank_change = UiKit.label("", 32, 760)
	_rank_change.custom_minimum_size.x = 84
	_rank_change.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rank_change.size_flags_horizontal = SIZE_SHRINK_END | SIZE_EXPAND
	line.add_child(_rank_change)
	p.add_child(line)
	return p


## {} while the server is still saving. Every number here is the server's.
func show_rank(m: Dictionary) -> void:
	if not m.is_empty() and is_same(m, _told):
		return
	_told = m
	var after := Rank.points_of(m, "after")
	var before := Rank.points_of(m, "before")
	_rank_badge.points = after
	_rank_badge.visible = not m.is_empty() and not m.has("why")
	_rank_change.text = ""
	_parts.visible = false
	_rank_bar.get_parent().visible = after >= 0
	if m.is_empty():
		_rank_title.text = "Saving your rank"
	elif m.has("why"):
		_rank_title.text = "Your new rank could not be saved, so nothing has changed" if m.why == "failed" else "The devices did not agree on a result, so nobody's rank changes"
	elif after < 0:
		_rank_title.text = "Placement match %d of %d" % [int(m.placement), int(Rank.file().placements)]
	else:
		_rank_title.text = {"placed": "Placed in %s", "promotion": "Promoted to %s", "demotion": "Down to %s", "shield": "%s, kept this once"}.get(m.step, "%s") % Rank.title(after)
		_rank_text.text = Rank.progress(after)
		_rank_bar.add_theme_stylebox_override("fill", UiKit.flat(Rank.color(after), 3))
		var rr: int = Rank.of(after).rr
		_rank_bar.visible = Rank.of(after).next != ""
		_rank_bar.value = rr
		if before >= 0:
			_show_change(m, before, after)
			if m.step == "" and is_visible_in_tree() and not Settings.reduced_effects:
				_rank_bar.value = Rank.of(before).rr
				create_tween().tween_property(_rank_bar, "value", float(rr), 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _show_change(m: Dictionary, before: int, after: int) -> void:
	_rank_change.text = "%+d" % (after - before)
	_rank_change.add_theme_color_override("font_color", UiKit.GREEN if after > before else UiKit.RED if after < before else UiKit.MUTED)
	_parts.visible = true
	for c in _parts.get_children():
		_parts.remove_child(c)
		c.queue_free()
	var list := []
	for key: String in ["result", "opponents", "photos", "objectives", "consistency"]:
		list.append([key.capitalize(), int(m.parts[key])])
	if after - before != int(m.change): # the division was kept, or there is nothing below
		list.append(["Protected", after - before - int(m.change)])
	for e: Array in list:
		var one := UiKit.column(0)
		one.alignment = BoxContainer.ALIGNMENT_CENTER
		var value := UiKit.label("%+d" % e[1] if e[1] != 0 else "0", 16, 680, UiKit.MUTED if e[1] == 0 else UiKit.TEXT)
		var what := UiKit.label(e[0], 12, 520, UiKit.MUTED)
		for l: Label in [value, what]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			one.add_child(l)
		_parts.add_child(one)


## The line below the ranking, "" for the usual one.
func hint(text: String) -> void:
	_note.text = (ABOUT if text == "" else text) + _star


func has(ranking: Dictionary) -> bool:
	return is_same(_shown, ranking)


## `rounds` holds what this device counted: slot -> {photos, score}. The points shown are the server's.
func show_ranking(ranking: Dictionary, rounds: Dictionary, me: int, theme := "") -> void:
	if has(ranking):
		_fill(rounds)
		return
	_shown = ranking
	_late.clear()
	var ranked := ranking.has("rated")
	_rank.visible = ranked
	_main_button.text = "Find another match" if ranked else "Back to the lobby"
	show_rank({})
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
		var line := _line(e, rounds.get(int(e.slot), {}), mine, 1 if ranked and list.size() > 6 else 7)
		_rows.add_child(line)
		_lines.append(line)
	_star = " * Two devices disagreed here, so the lower score stands." if unsure else ""
	hint("")


func _line(e: Dictionary, round_data: Dictionary, mine: bool, pad: int) -> Control:
	var box := UiKit.panel(UiKit.box(UiKit.RAISED if mine else UiKit.PANEL_SOLID, 12, 16, pad, UiKit.BLUE if mine else UiKit.LINE, 2 if mine else 1))
	box.size_flags_vertical = SIZE_EXPAND_FILL
	box.custom_minimum_size.y = 52 + 2 * pad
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
	if e.get("gone", false):
		names.add_child(UiKit.label("Left", 13, 600, UiKit.MUTED))
	elif e.has("bot"):
		names.add_child(UiKit.label("%s bot" % BotPersonality.file().tiers[e.bot.tier].title, 13, 600, UiKit.TIERS[e.bot.tier]))
	elif mine:
		names.add_child(UiKit.label("You", 13, 600, UiKit.MUTED))
	var frames: Array[Control] = []
	for i in RoundRules.OBJECTIVES:
		frames.append(_photo(e, i, round_data))
		r.add_child(frames[i])
	if round_data.is_empty():
		_late[int(e.slot)] = {"entry": e, "frames": frames}
	var total := UiKit.label(str(int(e.total)) + ("" if e.sure else "*"), 32, 760)
	total.custom_minimum_size.x = 84
	total.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.add_child(total)
	return box


## The photos of everybody whose points this device has counted only now.
func _fill(rounds: Dictionary) -> void:
	for slot: int in _late.keys():
		if not rounds.has(slot):
			continue
		var line: Dictionary = _late[slot]
		_late.erase(slot)
		for i in line.frames.size():
			var old: Control = line.frames[i]
			var row := old.get_parent()
			var at := old.get_index()
			row.remove_child(old)
			old.queue_free()
			var now := _photo(line.entry, i, rounds[slot])
			row.add_child(now)
			row.move_child(now, at)


## Photo number i of an entry, or why there is none. `round_data` is empty while this device counts.
func _photo(e: Dictionary, i: int, round_data: Dictionary) -> Control:
	var photos: Array = round_data.get("photos", [])
	var p: Photo = photos[i] if i < photos.size() else null
	var points := int(e.photos[i]) if i < e.photos.size() else 0
	var frame := Control.new()
	frame.custom_minimum_size = Vector2(92, 52)
	var fit := func() -> void: frame.custom_minimum_size.x = clampf(frame.size.y * PhotoEdit.SOURCE_ASPECT, 92.0, 150.0)
	frame.resized.connect(func() -> void: fit.call_deferred())
	if p == null:
		var empty := UiKit.panel(UiKit.box(UiKit.INK, 8, 0, 0))
		empty.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		frame.add_child(empty)
		var no := UiKit.label("No photo" if points == 0 else ("Counting" if round_data.is_empty() else "Not received"), 12, 500, UiKit.MUTED)
		no.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		no.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		frame.add_child(no)
		if points == 0:
			return frame
	else:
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
