class_name EntryQuestion
extends Control
## Asks once more before a photo goes to the judges, because that is final. Says what is saved and
## stays until the match server has answered.

signal answered(yes: bool)

var _heading: Label
var _text: Label
var _problem: Label
var _yes: Button
var _no: Button
var _label := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.04, 0.05, 0.72)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var p := UiKit.panel(UiKit.box(UiKit.PANEL_SOLID, 18, 28, 24))
	p.custom_minimum_size.x = 560
	center.add_child(p)
	var col := UiKit.column(14)
	p.add_child(col)
	_heading = UiKit.label("", 26, 720)
	col.add_child(_heading)
	_text = UiKit.label("Other players will compare it with photos on the same theme once judging opens. They will not see who took it, and your name is not saved.\n\nYou can enter one photo per match and cannot swap it later. You can delete your entries in the settings on this device.", 16, 480)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_text)
	_problem = UiKit.label("", 16, 600, UiKit.AMBER)
	_problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_problem)
	var line := UiKit.row(10)
	line.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(line)
	_no = UiKit.button("Cancel")
	_no.pressed.connect(func() -> void: answered.emit(false))
	line.add_child(_no)
	_yes = UiKit.button("", true)
	_yes.pressed.connect(func() -> void:
		if not _yes.disabled:
			answered.emit(true))
	line.add_child(_yes)
	for pair: Array in [[_yes, _no], [_no, _yes]]: # the keyboard stays inside
		var to: NodePath = pair[0].get_path_to(pair[1])
		for side: String in ["focus_next", "focus_previous", "focus_neighbor_left", "focus_neighbor_right", "focus_neighbor_top", "focus_neighbor_bottom"]:
			pair[0].set(side, to)


func ask(place: int) -> void:
	_heading.text = "Enter photo %d for judging?" % place
	_label = "Enter photo %d" % place
	_problem.visible = false
	_wait(false)
	visible = true
	_yes.grab_focus()


func waiting() -> bool:
	return visible and _yes.disabled


func save() -> void:
	_problem.visible = false
	_wait(true)


func fail(why: String) -> void:
	_problem.text = why
	_problem.visible = true
	_wait(false)


func _wait(on: bool) -> void:
	_yes.disabled = on
	_yes.text = "Saving…" if on else _label
