class_name PerfOverlay
extends PanelContainer
## Developer readout. Toggle with the ` key (F3 on a full keyboard). Never shown to players.

const WINDOW := 600 ## frames kept for the averages

var frames := PackedFloat32Array()
var _text: Label
var _next := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiKit.box(Color(0, 0, 0, 0.78), 8, 12, 10))
	_text = UiKit.label("", 13, 520)
	add_child(_text)
	visible = false
	position = Vector2(24, 330)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("dev_overlay"):
		visible = not visible
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	frames.append(delta)
	if frames.size() > WINDOW:
		frames = frames.slice(-WINDOW)
	_next -= delta
	if not visible or _next > 0.0:
		return
	_next = 0.25
	var s := stats(frames)
	var r := Graphics.internal_size()
	var active := 0
	for c in get_tree().get_nodes_in_group("photo_subjects"):
		if c is Critter:
			active += 1
	_text.text = "\n".join([
		"FPS %d   average %.1f   1%% low %.1f" % [Engine.get_frames_per_second(), s.average_fps, s.low_1_fps],
		"Frame %.2f ms   worst %.1f ms" % [s.average_ms, s.worst_ms],
		"Draw calls %d   objects %d   triangles %dk" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0],
		"Script peak %.1f ms   physics peak %.1f ms   wildlife %d" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, active],
		"Video memory %.0f MB   memory %.0f MB" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0],
		"Profile %s   3D %d × %d   network: solo" % [Graphics.profile, r.x, r.y],
	])


static func stats(samples: PackedFloat32Array) -> Dictionary:
	if samples.is_empty():
		return {"average_fps": 0.0, "low_1_fps": 0.0, "average_ms": 0.0, "worst_ms": 0.0}
	var sorted := samples.duplicate()
	sorted.sort()
	var total := 0.0
	for v in sorted:
		total += v
	var slow := sorted.slice(-maxi(sorted.size() / 100, 1))
	var slow_total := 0.0
	for v in slow:
		slow_total += v
	return {
		"average_fps": sorted.size() / total, "low_1_fps": slow.size() / slow_total,
		"average_ms": total / sorted.size() * 1000.0, "worst_ms": sorted[-1] * 1000.0,
	}
