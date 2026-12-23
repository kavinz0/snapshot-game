class_name ResultsScreen
extends Control
## The end of a round. The five photos are developed one after another while their points are
## counted up, then the best one stays on screen with the reasons behind its score.

signal again(same: bool)
signal quit_to_title
signal to_ranking
signal enter(photo: Photo, objective: Objective) ## for judging

const EACH := 0.72 ## seconds one photo gets during the reveal
const COUNT_UP := 0.48
const BONUS := 0.55
const FOOTER := 116.0
const HEADER := 70.0

var score: RoundScore

var _photos: Array[Photo] = []
var _objectives: Array[Objective] = []
var _selected := -1
var _time := INF ## runs from 0 during the reveal, INF when everything is shown
var _beat := -1 ## the photo the reveal last arrived at
var _grow := 1.0 ## bars of the open photo
var _open := ""
var _standing := ""

var _big := EditStage.new()
var _pair := BeforeAfter.new()
var _flash := ColorRect.new()
var _cards: Array[PhotoCard] = []
var _stars: Array[StarRow] = []
var _numbers: Array[Label] = []
var _best: Array[PanelContainer] = []
var _heading: Label
var _summary: Label
var _total: Label
var _rank: Label
var _sum: Label
var _title: Label
var _points: Label
var _status: Label
var _facts: Label
var _rows := {}
var _list: VBoxContainer
var _first_button: Button
var _match_button: Button
var _again: Button ## the same round once more
var _enter_button: Button
var _question := EntryQuestion.new()
var _entered := 0 ## number of the photo that was entered, -1 when it happened in another window


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = UiKit.INK
	back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(back)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side: Array in [["left", 28], ["right", 28], ["top", 14], ["bottom", 18]]:
		m.add_theme_constant_override("margin_" + side[0], side[1])
	add_child(m)
	var page := UiKit.column(12)
	m.add_child(page)
	page.add_child(_header())

	var body := UiKit.row(18)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	page.add_child(body)
	_big.size_flags_horizontal = SIZE_EXPAND_FILL
	_big.size_flags_vertical = SIZE_EXPAND_FILL
	_big.locked = true
	body.add_child(_big)
	_flash.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_flash.mouse_filter = MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	_big.add_child(_flash)
	_big.add_child(_pair)
	_pair.position = Vector2(14, 12)
	_pair.changed.connect(_compare)
	var panel := _panel()
	body.add_child(panel)
	var fit := func() -> void: # leave exactly the room a full-height photo needs
		panel.custom_minimum_size.x = clampf(size.x - 56.0 - 18.0 - (size.y - 32.0 - HEADER - 24.0 - FOOTER) * PhotoEdit.SOURCE_ASPECT, 340.0, 680.0)
	resized.connect(fit)
	fit.call()
	page.add_child(_footer())
	add_child(_question)
	_question.answered.connect(func(yes: bool) -> void:
		if yes:
			_question.save()
			enter.emit(_photos[_selected], _objectives[_selected])
		else:
			_question.visible = false
			_enter_button.grab_focus())


# --- building -------------------------------------------------------------------------------

func _header() -> Control:
	var head := UiKit.row(16)
	head.custom_minimum_size.y = HEADER
	var left := UiKit.column(0)
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	_heading = UiKit.label("Results", 26, 720)
	left.add_child(_heading)
	_summary = UiKit.label("", 14, 500, UiKit.MUTED)
	left.add_child(_summary)
	head.add_child(left)
	var notes := UiKit.column(0)
	notes.alignment = BoxContainer.ALIGNMENT_CENTER
	_rank = UiKit.label("", 16, 660, UiKit.AMBER)
	_sum = UiKit.label("", 14, 500, UiKit.MUTED)
	for l: Label in [_rank, _sum]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		notes.add_child(l)
	head.add_child(notes)
	_total = UiKit.label("0", 58, 760)
	_total.custom_minimum_size.x = 118
	_total.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_total)
	return head


func _panel() -> Control:
	var panel := UiKit.panel(UiKit.box(UiKit.PANEL_SOLID, 14, 12, 12))
	var col := UiKit.column(6)
	panel.add_child(col)
	var top := UiKit.row(10)
	_title = UiKit.label("", 17, 680)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.max_lines_visible = 2
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(_title)
	_points = UiKit.label("", 38, 740)
	top.add_child(_points)
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_left", 8)
	inset.add_theme_constant_override("margin_right", 8)
	var words := UiKit.column(0)
	words.add_child(top)
	_status = UiKit.label("", 14, 580)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(_status)
	inset.add_child(words)
	col.add_child(inset)
	_list = UiKit.column(2)
	col.add_child(_list)
	for c: Array in PhotoScore.CATEGORIES:
		var row := CategoryRow.new(c[1], c[2])
		row.pressed.connect(func() -> void:
			_open_category("" if _open == c[0] else c[0])
			Sfx.play("select", -8.0))
		_list.add_child(row)
		_rows[c[0]] = row
	var gap := Control.new()
	gap.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(gap)
	_facts = UiKit.label("", 13, 460, UiKit.MUTED)
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var edge := inset.duplicate() as MarginContainer
	for c in edge.get_children():
		edge.remove_child(c)
		c.free()
	edge.add_child(_facts)
	col.add_child(edge)
	return panel


func _footer() -> Control:
	var foot := UiKit.row(18)
	var strip := UiKit.row(6)
	strip.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(strip)
	for i in RoundRules.OBJECTIVES:
		var c := PhotoCard.new(FOOTER)
		c.size_flags_horizontal = SIZE_EXPAND_FILL
		c.badge = str(i + 1)
		c.pressed.connect(func() -> void:
			select(i)
			Sfx.play("select", -5.0))
		var line := UiKit.row(6)
		var stars := StarRow.new(13)
		line.add_child(stars)
		var number := UiKit.label("", 15, 720)
		number.size_flags_horizontal = SIZE_EXPAND_FILL
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(number)
		c.set_footer(line)
		var tag := UiKit.panel(UiKit.box(UiKit.AMBER, 6, 7, 1, Color.TRANSPARENT, 0))
		tag.add_child(UiKit.label("Best photo", 12, 700, UiKit.INK))
		c.add_child(tag)
		tag.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT, PRESET_MODE_MINSIZE)
		tag.grow_horizontal = GROW_DIRECTION_BEGIN
		tag.offset_left -= 10
		tag.offset_right -= 10
		tag.offset_top += 10
		tag.offset_bottom += 10
		strip.add_child(c)
		_cards.append(c)
		_stars.append(stars)
		_numbers.append(number)
		_best.append(tag)
	var buttons := UiKit.column(8)
	buttons.custom_minimum_size.x = 236
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_first_button = UiKit.button("New round", true)
	_first_button.pressed.connect(func() -> void: again.emit(false))
	buttons.add_child(_first_button)
	_match_button = UiKit.button("", true)
	_match_button.pressed.connect(func() -> void: to_ranking.emit())
	_match_button.visible = false
	buttons.add_child(_match_button)
	var others := UiKit.row(8)
	buttons.add_child(others)
	var retry := UiKit.button("Same round", false, 14)
	_again = retry
	retry.tooltip_text = "Play again with the same five objectives"
	retry.pressed.connect(func() -> void: again.emit(true))
	var home := UiKit.button("Menu", false, 14)
	home.tooltip_text = "Back to the main menu"
	home.pressed.connect(func() -> void: quit_to_title.emit())
	_enter_button = UiKit.button("", false, 14)
	_enter_button.tooltip_text = "Let other players judge this photo"
	_enter_button.add_theme_color_override("font_disabled_color", UiKit.MUTED) # "Photo 3 entered" has to stay readable
	_enter_button.visible = false
	_enter_button.pressed.connect(func() -> void: _question.ask(_selected + 1))
	for b: Button in [_enter_button, retry, home]:
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		for state in ["normal", "hover", "pressed", "focus"]:
			var s := b.get_theme_stylebox(state) as StyleBoxFlat
			s.content_margin_left = 12
			s.content_margin_right = 12
		others.add_child(b)
	foot.add_child(buttons)
	return foot


## In a match with others the ranking takes the place of a new round. "" is a round alone.
func match_button(text: String, ready_now: bool) -> void:
	_first_button.visible = text == ""
	_again.visible = text == ""
	_match_button.visible = text != ""
	_match_button.text = text
	_match_button.disabled = not ready_now


## One photo of a match with others can go to the judges. `number` is the one that did, or 0.
func offer_entry(offered: bool, number: int) -> void:
	_entered = number
	_enter_button.visible = offered
	if not offered or number != 0:
		_question.visible = false
	_name_entry()


## It was not saved. The question stays, so the player can try again.
func entry_failed(why: String) -> void:
	if _question.waiting():
		_question.fail(why)


## The player is being asked, so nothing may take this screen away.
func asking() -> bool:
	return _question.visible


func _name_entry() -> void:
	if _entered == 0:
		_enter_button.text = "Enter photo %d" % (_selected + 1)
		_enter_button.disabled = _selected < 0 or _photos[_selected] == null
		return
	_enter_button.disabled = true
	_enter_button.text = "Already entered"
	for i in _photos.size():
		if _photos[i] and _photos[i].number == _entered:
			_enter_button.text = "Photo %d entered" % (i + 1)


# --- opening --------------------------------------------------------------------------------

## `standing` is how this round compares with the player's own earlier ones.
func open(r: PhotoRound, result: RoundScore, time_left: float, metres: float, standing: String) -> void:
	score = result
	_photos = r.selection()
	_objectives = r.objectives
	_standing = standing
	var sent := "sent in with %.1f s left" % time_left if time_left > 0.0 else "sent in at zero"
	_heading.text = "Results, %s" % r.theme.title if r.theme else "Results"
	_summary.text = "%d of %d objectives   ·   %d of %d camera uses   ·   %d m on foot   ·   %s" % [r.completed(), r.objectives.size(), RoundRules.CAMERA_USES - r.uses_left, RoundRules.CAMERA_USES, roundi(metres), sent]
	for i in _photos.size():
		_cards[i].show_photo(_photos[i], _edit(i))
	_open_category("")
	_question.visible = false
	_selected = -1
	_beat = -1
	_time = 0.0
	_first_button.grab_focus.call_deferred()
	if Settings.reduced_effects:
		finish()
	else:
		_show_time()


func revealing() -> bool:
	return _time < INF


## Jumps to the end of the reveal.
func finish() -> void:
	_time = INF
	_show_time()
	select(maxi(score.best, 0))
	Sfx.play("result", -3.0)
	if not Settings.reduced_effects: # the total lands
		_total.pivot_offset = _total.size * Vector2(1.0, 0.5)
		var land := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		land.tween_property(_total, "scale", Vector2.ONE, 0.45).from(Vector2.ONE * 1.22)
		land.parallel().tween_property(_total, "modulate", Color.WHITE, 0.9).from(UiKit.AMBER)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if revealing():
		_time += minf(delta, 0.1)
		if _time > _photos.size() * EACH + (BONUS if score.bonus > 0 else 0.0) + 0.25:
			finish()
		else:
			_show_time()
	elif _grow < 1.0:
		_grow = minf(_grow + delta / 0.32, 1.0)
		_fill(ease(_grow, 0.35))


## Everything on screen follows from the time, so skipping ahead can never leave a wrong number.
func _show_time() -> void:
	var at := mini(int(_time / EACH), _photos.size()) if revealing() else _photos.size()
	var sum := 0
	for i in _photos.size():
		var share := ease(clampf((_time - i * EACH) / COUNT_UP, 0.0, 1.0), 0.35) if revealing() else 1.0
		var s := score.scores[i]
		var points := roundi(s.total * share) if s else 0
		sum += points
		_numbers[i].text = str(points) if i < at or (i == at and share > 0.0) else ""
		_stars[i].value = PhotoScore.stars(points) if s else 0.0
		_cards[i].modulate.a = 1.0 if i <= at else 0.35
		_best[i].visible = not revealing() and i == score.best
	var extra := score.bonus
	if revealing():
		extra = roundi(score.bonus * clampf((_time - _photos.size() * EACH) / (BONUS - 0.1), 0.0, 1.0))
	_total.text = str(sum + extra)
	_sum.text = "%d of 500 for photos, %d for time" % [sum, extra] if extra > 0 or not revealing() else "%d of 500 for photos" % sum
	_rank.text = "" if revealing() else _standing
	if revealing() and at != _beat:
		_beat = at
		if at < _photos.size():
			select(at)
			Sfx.play("shutter" if _photos[at] else "empty", -9.0)
			if _photos[at]:
				Sfx.play("score", -7.0, 1.0 + at * 0.122)
				_flash.color.a = 0.55
				create_tween().tween_property(_flash, "color:a", 0.0, 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if revealing() and at < _photos.size():
		_fill(ease(clampf((_time - at * EACH) / COUNT_UP, 0.0, 1.0), 0.35))


func _edit(i: int) -> PhotoEdit:
	return _photos[i].edit if _photos[i] else PhotoEdit.new()


func select(i: int) -> void:
	_selected = clampi(i, 0, _photos.size() - 1)
	for j in _cards.size():
		_cards[j].chosen = j == _selected
	var p := _photos[_selected]
	var s := score.scores[_selected]
	_pair.visible = p != null
	_compare(false)
	_title.text = _objectives[_selected].title
	_name_entry()
	_list.visible = s != null
	_facts.text = _describe(p) if p else ""
	if s:
		_status.text = "Objective met" if s.shown else "Objective missed, so %d points count as %d" % [s.before_half, s.total]
		for id: String in _rows:
			_rows[id].show_score(s, id)
	else:
		_status.text = "No photo, so there are no points for this one"
	_status.add_theme_color_override("font_color", UiKit.GREEN if s and s.shown else UiKit.AMBER)
	_open_category(_open)
	_grow = 1.0 if Settings.reduced_effects else 0.0
	_fill(_grow)


func _fill(share: float) -> void:
	var s := score.scores[_selected]
	_points.text = str(roundi(s.total * share)) if s else "0"
	if s:
		for id: String in _rows:
			_rows[id].fill(share)


func _open_category(id: String) -> void:
	_open = id
	for k: String in _rows:
		_rows[k].open(k == id, id != "")
	_facts.visible = id == ""


func _compare(original: bool) -> void:
	_pair.original = original
	_big.show_photo(_photos[_selected], _edit(_selected), original, false)


## Plain facts from the capture and the edit.
func _describe(p: Photo) -> String:
	return "Taken after %.1f s at %.1f× zoom%s. %s" % [p.taken_at, p.pose.zoom, " with flash" if p.pose.flash else "", _describe_edit(p.edit)]


func _describe_edit(e: PhotoEdit) -> String:
	if e.untouched():
		return "Not edited."
	for p in Settings.presets:
		if not p.look.is_empty() and e.same_look(p.look):
			return "Edited with %s%s." % [p.name, " and cropped" if e.has_crop() else ""]
	var ids := e.look.keys() # the strongest changes; all ten would not fit
	ids.sort_custom(func(a: String, b: String) -> bool: return absf(e.look[a]) / PhotoEdit.ADJUSTMENTS[a].span > absf(e.look[b]) / PhotoEdit.ADJUSTMENTS[b].span)
	var parts := PackedStringArray(["cropped"] if e.has_crop() else [])
	for id: String in ids.slice(0, 2):
		parts.append("%s %s" % [PhotoEdit.ADJUSTMENTS[id].label.to_lower(), PhotoEdit.show_value(id, e.look[id])])
	return "Edited: %s%s." % [", ".join(parts), " and %d more" % (ids.size() - 2) if ids.size() > 2 else ""]


func _input(event: InputEvent) -> void: # before the focused button, or Space would press it
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	if asking():
		if event.is_action_pressed("pause"):
			if not _question.waiting():
				_question.answered.emit(false)
			get_viewport().set_input_as_handled()
		return
	if revealing(): # any key or click moves straight to the end
		if event is InputEventKey or event is InputEventMouseButton:
			finish()
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey):
		return
	var key := (event as InputEventKey).physical_keycode
	if key >= KEY_1 and key <= KEY_5:
		select(key - KEY_1)
		Sfx.play("select", -5.0)
		get_viewport().set_input_as_handled()
	elif Settings.pressed(event, "edit_compare") and _photos[_selected]:
		_compare(not _pair.original)
		get_viewport().set_input_as_handled()
