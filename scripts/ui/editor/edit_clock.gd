class_name EditClock
extends Control
## The big countdown with its bar. It grows and changes colour as time runs out, and beats once a
## second at the end. Words and motion change too, so colour is never the only signal.

const BAR := 472.0

var config := MatchConfig.named()
var _left := 0.0
var _band := 0
var _beat := 0.0
var _grow := 0.0
var _tone := UiKit.TEXT


func _init() -> void:
	custom_minimum_size = Vector2(BAR, 82)
	mouse_filter = MOUSE_FILTER_IGNORE


func show_time(left: float) -> void:
	if ceili(left) != ceili(_left) and left <= 10.0:
		_beat = 1.0 if left <= 5.0 else 0.5
	if ceili(left) != ceili(_left) and ceili(left) in MatchConfig.notices(config.edit_seconds):
		_beat = 1.0
	_left = left
	_band = config.tension(left)


func _process(delta: float) -> void:
	_beat = move_toward(_beat, 0.0, delta * 3.2)
	_grow = lerpf(_grow, [0.0, 0.5, 0.8, 1.0][_band], 1.0 - exp(-delta * 5.0))
	_tone = _tone.lerp([UiKit.TEXT, UiKit.TEXT, UiKit.AMBER, UiKit.RED][_band], 1.0 - exp(-delta * 8.0))
	queue_redraw()


func _draw() -> void:
	var font := UiKit.font(740)
	var beat := 0.0 if Settings.reduced_effects else _beat * _beat * 0.10
	var scale_by := 1.0 + _grow * 0.10 + beat
	var secs := ceili(_left)
	var text := "%02d:%02d" % [secs / 60, secs % 60]
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x
	draw_set_transform(Vector2(size.x * 0.5, 40), 0.0, Vector2.ONE * scale_by)
	draw_string(font, Vector2(-width * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 46, _tone)
	draw_set_transform(Vector2.ZERO)
	var note := "TIME REMAINING" if secs >= 60 else "SECONDS REMAINING"
	var small := UiKit.font(560)
	var w := small.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(small, Vector2((size.x - w) * 0.5, 58), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiKit.MUTED)
	var x := (size.x - BAR) * 0.5
	draw_style_box(UiKit.flat(Color("2c2e3a"), 4), Rect2(x, 68, BAR, 8))
	var share := clampf(_left / config.edit_seconds, 0.0, 1.0)
	if share > 0.0:
		draw_style_box(UiKit.flat(UiKit.BLUE if _band < 2 else _tone, 4), Rect2(x, 68, maxf(BAR * share, 8.0), 8))
