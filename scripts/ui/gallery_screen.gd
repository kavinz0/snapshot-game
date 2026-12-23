class_name GalleryScreen
extends Control
## The player's own finished photographs. Nothing here leaves the device and nothing is invented:
## an empty album says that it is empty.

signal closed
signal play

var _grid: GridContainer
var _scroll: ScrollContainer
var _empty: Control
var _count: Label
var _big: Control
var _view: PhotoView
var _about: Label
var _delete: Button
var _entries: Array = []
var _at := -1
var _waiting: Array = [] ## thumbnails still to load, one a frame


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var dark := ColorRect.new()
	dark.color = Color("101215")
	dark.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(dark)
	var col := UiKit.column(20)
	col.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side: Array in [["offset_left", 56], ["offset_top", 36], ["offset_right", -56], ["offset_bottom", -28]]:
		col.set(side[0], side[1])
	add_child(col)
	var head := UiKit.row(20)
	var words := UiKit.column(2)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.add_child(Brand.wide("YOUR PHOTOGRAPHS", 24, 560, 0.12))
	_count = UiKit.label("", 15, 440, UiKit.MUTED)
	words.add_child(_count)
	head.add_child(words)
	var back := UiKit.button("Back", false, 16)
	back.pressed.connect(_leave)
	head.add_child(back)
	col.add_child(head)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	col.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	for way in ["h_separation", "v_separation"]:
		_grid.add_theme_constant_override(way, 16)
	_scroll.add_child(_grid)

	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	middle.mouse_filter = MOUSE_FILTER_IGNORE
	var none := UiKit.column(16)
	var icon := UiKit.icon("picture", 64, UiKit.MUTED)
	icon.size_flags_horizontal = SIZE_SHRINK_CENTER
	none.add_child(icon)
	none.add_child(UiKit.label("No photographs yet. Finished rounds appear here.", 18, 460, UiKit.MUTED))
	var go := UiKit.button("Play a round", true, 17)
	go.size_flags_horizontal = SIZE_SHRINK_CENTER
	go.pressed.connect(func() -> void: play.emit())
	none.add_child(go)
	middle.add_child(none)
	add_child(middle)
	_empty = middle

	_big = ColorRect.new()
	(_big as ColorRect).color = Color("0b0c0d")
	_big.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_big.visible = false
	add_child(_big)
	var frame := AspectRatioContainer.new()
	frame.ratio = PhotoEdit.SOURCE_ASPECT
	frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side: Array in [["offset_left", 40], ["offset_top", 30], ["offset_right", -40], ["offset_bottom", -96]]:
		frame.set(side[0], side[1])
	_big.add_child(frame)
	_view = PhotoView.new()
	_view.cover = false
	frame.add_child(_view)
	var foot := UiKit.row(12)
	_about = UiKit.label("", 17, 500)
	_about.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(_about)
	for b: Array in [["Previous", func() -> void: _show(_at - 1)], ["Next", func() -> void: _show(_at + 1)], ["Delete", _ask_delete], ["Close", _close_big]]:
		var button := UiKit.button(b[0], false, 15)
		button.pressed.connect(b[1])
		foot.add_child(button)
		if b[0] == "Delete":
			_delete = button
	_big.add_child(foot)
	foot.set_anchors_preset(PRESET_BOTTOM_WIDE)
	foot.offset_left = 40
	foot.offset_right = -40
	foot.offset_top = -72
	foot.offset_bottom = -24


func open() -> void:
	visible = true
	_big.visible = false
	_fill()
	if _entries.is_empty():
		(_empty.get_child(0).get_child(2) as Button).grab_focus()
	else:
		(_grid.get_child(0) as Button).grab_focus()


func _fill() -> void:
	_entries = Album.all()
	_waiting.clear()
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_empty.visible = _entries.is_empty()
	_count.text = "" if _entries.is_empty() else "%d on this device. The newest %d are kept. Nobody else can see them." % [_entries.size(), Album.MOST]
	for i in _entries.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 160)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.tooltip_text = _words(_entries[i])
		b.add_theme_stylebox_override("normal", UiKit.box(UiKit.RAISED, 10, 0, 0))
		b.add_theme_stylebox_override("hover", UiKit.box(Color("5a616c"), 10, 0, 0))
		b.add_theme_stylebox_override("pressed", UiKit.box(Color.WHITE, 10, 0, 0))
		b.add_theme_stylebox_override("focus", UiKit.box(Color.TRANSPARENT, 10, 0, 0, Color.WHITE, 3))
		b.pressed.connect(_show.bind(i))
		_grid.add_child(b)
		_waiting.append([b, _entries[i]])


func _process(_delta: float) -> void:
	if not visible or _waiting.is_empty():
		return
	var next: Array = _waiting.pop_front()
	var p := Album.photo(next[1])
	if p == null or not is_instance_valid(next[0]):
		return
	p.image.clear_mipmaps()
	p.image.resize(480, 270, Image.INTERPOLATE_BILINEAR) # forty full pictures would fill a small graphics chip
	p.texture = ImageTexture.create_from_image(p.image)
	var v := PhotoView.new()
	v.corner = 7.0
	v.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["offset_left", "offset_top"]: # the button's bright ring stays visible around it
		v.set(side, 3)
	for side in ["offset_right", "offset_bottom"]:
		v.set(side, -3)
	(next[0] as Button).add_child(v)
	v.show_photo(p, p.edit)


static func _words(e: Dictionary) -> String:
	return "%s   ·   %d points   ·   %s" % [e.get("objective", ""), int(e.get("score", 0)), e.get("day", "")]


func _show(i: int) -> void:
	if _entries.is_empty():
		return
	_at = posmod(i, _entries.size())
	var p := Album.photo(_entries[_at])
	_about.text = _words(_entries[_at]) if p else "This picture is no longer on the device"
	_view.show_photo(p, p.edit if p else PhotoEdit.new())
	(_view.get_parent() as AspectRatioContainer).ratio = p.edit.shape() if p else PhotoEdit.SOURCE_ASPECT
	_view.refresh.call_deferred()
	_delete.text = "Delete"
	if not _big.visible:
		_big.visible = true
		(_delete.get_parent().get_child(2) as Button).grab_focus()


func _ask_delete() -> void:
	if _delete.text == "Delete":
		_delete.text = "Really delete?"
		return
	Album.remove(_entries[_at].id)
	_fill()
	if _entries.is_empty():
		_close_big()
	else:
		_show(mini(_at, _entries.size() - 1))


func _close_big() -> void:
	_big.visible = false
	_view.show_photo(null, null)
	if _entries.is_empty():
		(_empty.get_child(0).get_child(2) as Button).grab_focus()
	else:
		(_grid.get_child(clampi(_at, 0, _grid.get_child_count() - 1)) as Button).grab_focus()


func _leave() -> void:
	visible = false
	_waiting.clear()
	for c in _grid.get_children(): # pictures leave the memory with the screen
		c.queue_free()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _big.visible:
			_close_big()
		else:
			_leave()
