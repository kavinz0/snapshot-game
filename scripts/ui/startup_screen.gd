class_name StartupScreen
extends ColorRect
## The first thing anybody sees: mark, name, one thin bar. In the browser the page itself shows the
## same picture while the game downloads (web/shell.html), and this screen continues its bar.

const BLACK := Color("0b0c0d")
const WIDTH := 560.0

var leaving := false

var _bar := Control.new()
var _text: Label
var _goal := 0.0
var _shown := 0.0
var _from := 0.0 ## what the page has already filled


func _init() -> void:
	color = BLACK
	set_anchors_preset(PRESET_FULL_RECT)
	if OS.has_feature("web"):
		_from = float(JavaScriptBridge.eval("window.snapshotShare || 0", true))
	_goal = _from
	_shown = _from


func _ready() -> void:
	var col := UiKit.column(0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.set_anchors_preset(PRESET_FULL_RECT)
	add_child(col)
	var mark := Brand.mark(116)
	mark.size_flags_horizontal = SIZE_SHRINK_CENTER
	col.add_child(mark)
	for piece: Array in [[26, Brand.wide("SNAPSHOT", 32, 420, 0.42)], [54, _bar], [14, UiKit.label("Loading assets...", 16, 420, Color("a3a6ab"))]]:
		var gap := Control.new()
		gap.custom_minimum_size.y = piece[0]
		col.add_child(gap)
		col.add_child(piece[1])
		(piece[1] as Control).size_flags_horizontal = SIZE_SHRINK_CENTER
	_text = col.get_child(-1)
	_bar.custom_minimum_size = Vector2(WIDTH, 5)
	_bar.draw.connect(_draw_bar)
	if _from == 0.0 and not Settings.reduced_effects: # in the browser the page has faded in already
		col.modulate.a = 0.0
		create_tween().tween_property(col, "modulate:a", 1.0, 0.25)


func _draw_bar() -> void:
	_bar.draw_style_box(UiKit.flat(Color(1, 1, 1, 0.20), 2), Rect2(Vector2.ZERO, _bar.size))
	if _shown > 0.005:
		_bar.draw_style_box(UiKit.flat(Color.WHITE, 2), Rect2(0, 0, _bar.size.x * _shown, _bar.size.y))


func progress(share: float) -> void:
	_goal = _from + (1.0 - _from) * share


func fail(why: String) -> void:
	_text.text = "SNAPSHOT could not start: %s. Reload to try again." % why
	_text.add_theme_color_override("font_color", UiKit.RED)


func _process(delta: float) -> void:
	if _shown != _goal:
		_shown = move_toward(_shown, _goal, maxf(delta * 4.0, (_goal - _shown) * 0.35))
		_bar.queue_redraw()


func leave() -> void:
	leaving = true
	mouse_filter = MOUSE_FILTER_IGNORE
	_shown = 1.0
	_bar.queue_redraw()
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.3)
	t.tween_callback(queue_free)
