class_name PhotoInventory
extends Control
## All five photos at once, as they look now. Sits under the clock, so the time stays visible.

signal chosen(index: int)
signal closed

var at := 0

var _cards: Array[PhotoCard] = []
var _notes: Array[Label] = []
var _hints: HBoxContainer


func _init() -> void:
	visible = false
	var shade := ColorRect.new()
	shade.color = UiKit.INK
	shade.set_anchors_preset(PRESET_FULL_RECT)
	add_child(shade)
	var col := UiKit.column(16)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.set_anchors_preset(PRESET_FULL_RECT)
	col.offset_left = 20
	col.offset_right = -20
	col.offset_bottom = -16
	add_child(col)
	for r in 2:
		var line := UiKit.row(16)
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(line)
		for k in (3 if r == 0 else 2):
			var i := r * 3 + k
			var cell := UiKit.column(2)
			var card := PhotoCard.new(200)
			card.badge = str(i + 1)
			card.pressed.connect(func() -> void: chosen.emit(i))
			card.mouse_entered.connect(func() -> void: move_to(i))
			cell.add_child(card)
			var note := UiKit.label("", 14, 500, UiKit.MUTED)
			note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			note.clip_text = true
			note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			cell.add_child(note)
			line.add_child(cell)
			_cards.append(card)
			_notes.append(note)
	_hints = UiKit.row(26)
	_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(_hints)
	resized.connect(_fit)


func _fit() -> void: # cards keep the shape of a photo at any window size
	var tall := (size.y - 16.0 - 16.0 * 2.0 - 28.0) * 0.5 - 24.0
	var wide := minf((size.x - 40.0 - 32.0) / 3.0, (tall - 10.0) * PhotoEdit.SOURCE_ASPECT + 10.0)
	for c in _cards:
		c.custom_minimum_size = Vector2(maxf(wide, 60.0), minf(maxf(tall, 60.0), (wide - 10.0) / PhotoEdit.SOURCE_ASPECT + 10.0))


func open(session: EditSession, titles: Array[String], back_hint: String) -> void:
	for i in _cards.size():
		_cards[i].show_photo(session.photos[i], session.edits[i])
		_cards[i].done = session.confirmed[i]
		var state := "missed" if session.photos[i] == null else ("done" if session.confirmed[i] else ("edited" if not session.edits[i].untouched() else "not edited"))
		_notes[i].text = "%s, %s" % [titles[i], state] if titles[i] != "" else state.capitalize()
		_notes[i].tooltip_text = _notes[i].text
	for c in _hints.get_children():
		_hints.remove_child(c)
		c.queue_free()
	for h: Array in [["%s %s" % [Settings.key_label("edit_less"), Settings.key_label("edit_more")], "Choose"], [Settings.key_label("edit_confirm"), "Open in the editor"], [Settings.key_label("edit_inventory"), "Close"], [Settings.key_label("edit_back"), back_hint]]:
		_hints.add_child(UiKit.key_hint(h[0], h[1]))
	visible = true
	_fit()
	move_to(session.selected)


func move_to(i: int) -> void:
	at = clampi(i, 0, _cards.size() - 1)
	for k in _cards.size():
		_cards[k].chosen = k == at


## Handles a key while open. Returns true if it was used.
func handle(e: InputEventKey) -> bool:
	for i in _cards.size():
		if Settings.pressed(e, "edit_photo_%d" % (i + 1)):
			chosen.emit(i)
			return true
	if Settings.pressed(e, "edit_less"): move_to(at - 1)
	elif Settings.pressed(e, "edit_more"): move_to(at + 1)
	elif Settings.pressed(e, "edit_prev"): move_to(at - 3 if at >= 3 else at)
	elif Settings.pressed(e, "edit_next"): move_to(at + 3 if at < 3 else at)
	elif Settings.pressed(e, "edit_confirm"): chosen.emit(at)
	elif Settings.pressed(e, "edit_inventory"): closed.emit()
	else: return false
	return true
