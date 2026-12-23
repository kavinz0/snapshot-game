class_name PhotoRollView
extends PanelContainer
## Hold Tab during a round to see the shots so far and what each one completed.

var _strip: HBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.INK, 0.90), 16, 16, 14))
	_strip = UiKit.row(10)
	add_child(_strip)
	visible = false


func open(r: PhotoRound) -> void:
	for c in _strip.get_children():
		_strip.remove_child(c)
		c.queue_free()
	if r.photos.is_empty():
		_strip.add_child(UiKit.label("No photos yet", 17, 560, UiKit.MUTED))
	for p in r.photos.slice(-6):
		var col := UiKit.column(6)
		var t := TextureRect.new()
		t.texture = p.texture
		t.custom_minimum_size = Vector2(160, 90)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		col.add_child(t)
		var l := UiKit.label(r.objectives[p.objective].title if p.objective >= 0 else "Spare shot", 12, 520, UiKit.GREEN if p.objective >= 0 else UiKit.MUTED)
		l.custom_minimum_size.x = 160
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(l)
		_strip.add_child(col)
	visible = true
	reset_size()
	UiKit.pin(self, Control.PRESET_CENTER_BOTTOM, Vector2(0, 128))
