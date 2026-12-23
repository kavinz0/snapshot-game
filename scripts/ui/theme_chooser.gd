class_name ThemeChooser
extends Control
## Three themes to choose from, or a surprise. Opened from the menu for a round alone and from the
## lobby by the host of a private match. The pictures are only in memory while this is open.

signal closed

const SHOWN := 3
const CARD := Vector2(368, 330)

var _all: Array[MatchTheme] = []
var _from := 0
var _done := Callable()
var _cards: HBoxContainer
var _buttons: Array[Button] = []


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var dark := ColorRect.new()
	dark.color = Backdrop.DEEP
	dark.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(dark)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var col := UiKit.column(8)
	center.add_child(col)
	col.add_child(UiKit.label("Choose a theme", 32, 700))
	col.add_child(UiKit.label("It decides what you are asked to photograph.", 17, 460, UiKit.MUTED))
	var space := MarginContainer.new()
	space.add_theme_constant_override("margin_top", 16)
	space.add_theme_constant_override("margin_bottom", 18)
	_cards = UiKit.row(18)
	_cards.custom_minimum_size.y = CARD.y
	space.add_child(_cards)
	col.add_child(space)
	var foot := UiKit.row(12)
	for b: Array in [["surprise", "Surprise me", choose.bind("")], ["others", "Show others", show_others], ["back", "Back", back]]:
		var made := UiKit.button(b[1], b[0] == "surprise", 17)
		made.set_meta("id", b[0])
		made.pressed.connect(b[2])
		foot.add_child(made)
		_buttons.append(made)
	col.add_child(foot)


## `recent` are the themes played last, which are offered last. `done` gets the choice, "" for a
## surprise.
func open(recent: Array, done := Callable()) -> void:
	_done = done
	_all = MatchTheme.suggest(recent, MatchTheme.playable().size())
	_from = 0
	visible = true
	_fill()
	_cards.get_child(0).grab_focus()


func offered() -> Array:
	return range(SHOWN).map(func(i: int) -> String: return _all[(_from + i) % _all.size()].id)


func show_others() -> void:
	_from = (_from + SHOWN) % _all.size()
	_fill()


func choose(id: String) -> void:
	_close()
	if _done.is_valid():
		_done.call(id)


func back() -> void:
	_close()
	closed.emit()


func _close() -> void:
	visible = false
	_empty()


func _empty() -> void:
	for c in _cards.get_children():
		_cards.remove_child(c)
		c.queue_free()


func _fill() -> void:
	_empty()
	for id: String in offered():
		_cards.add_child(_card(MatchTheme.named(id)))
	var cards := _cards.get_children()
	for list: Array in [cards, _buttons]: # left and right stay in the row, up and down change it
		for i in list.size():
			var b: Button = list[i]
			b.focus_neighbor_left = b.get_path_to(list[maxi(i - 1, 0)])
			b.focus_neighbor_right = b.get_path_to(list[mini(i + 1, list.size() - 1)])
			b.focus_neighbor_top = NodePath(".") if list == cards else b.get_path_to(cards[0])
			b.focus_neighbor_bottom = NodePath(".") if list != cards else b.get_path_to(_buttons[0])


func _card(t: MatchTheme) -> Button:
	var b := Button.new()
	b.set_meta("id", t.id)
	b.custom_minimum_size = CARD
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", UiKit.box(UiKit.PANEL_SOLID, 14, 0, 0))
	b.add_theme_stylebox_override("hover", UiKit.box(UiKit.RAISED, 14, 0, 0))
	b.add_theme_stylebox_override("pressed", UiKit.box(UiKit.INK, 14, 0, 0))
	b.add_theme_stylebox_override("focus", UiKit.box(Color.TRANSPARENT, 14, 0, 0, Color.WHITE, 2))
	var col := UiKit.column(6)
	col.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side: String in ["left", "top", "right", "bottom"]:
		col.set("offset_" + side, 10.0 if side in ["left", "top"] else -10.0)
	b.add_child(col)
	var picture := TextureRect.new()
	picture.texture = load(t.picture)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.custom_minimum_size.y = (CARD.x - 20.0) * 9.0 / 16.0
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	picture.tooltip_text = t.alt
	col.add_child(picture)
	var gap := Control.new()
	gap.custom_minimum_size.y = 2
	gap.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(gap)
	col.add_child(UiKit.label(t.title, 21, 680))
	var line := UiKit.label(t.line, 15, 460, UiKit.MUTED)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	line.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(line)
	b.accessibility_name = "%s. %s %s" % [t.title, t.line, t.alt]
	b.mouse_entered.connect(b.grab_focus) # one bright card, never two
	b.focus_entered.connect(func() -> void: Sfx.play("zoom_tick", -14.0))
	b.pressed.connect(func() -> void:
		Sfx.play("toggle", -8.0)
		choose(t.id))
	return b


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		back()
