class_name StepLoader
extends RefCounted
## Does a list of real pieces of work without freezing the screen, and says how many are done.
## Files load in the background where the platform has threads. The browser build has none, so there
## one small file after the other loads between frames.

signal moved

## Without a screen Godot uses a stand-in renderer that several threads at once confuse.
static var _threads := OS.has_feature("threads") and DisplayServer.get_name() != "headless"
static var budget := 11000 ## microseconds of work before the next frame is drawn

var stage := ""
var problem := "" ## what went wrong, or empty
var kept: Array[Resource] = [] ## holds loaded files until somebody uses them

var _steps: Array[Dictionary] = []
var _done := 0
var _frame_began := 0


func add(name: String, work: Callable) -> void:
	_steps.append({"stage": name, "work": work})


func add_files(name: String, paths: Array) -> void:
	for p: String in paths:
		_steps.append({"stage": name, "file": p})


## Every file below a folder.
static func files_in(folder: String) -> Array:
	var out := []
	for f in ResourceLoader.list_directory(folder):
		if f.ends_with("/"):
			out.append_array(files_in(folder.path_join(f)))
		else:
			out.append(folder.path_join(f))
	return out


## The share of steps that are finished.
func share() -> float:
	return float(_done) / _steps.size() if not _steps.is_empty() else 0.0


func run() -> bool:
	_frame_began = Time.get_ticks_usec()
	for s in _steps: # with threads all files start now; without, asking for one loads it on the spot
		if s.has("file") and _threads and ResourceLoader.exists(s.file):
			ResourceLoader.load_threaded_request(s.file)
	for s in _steps:
		if s.stage != stage:
			stage = s.stage
			moved.emit()
			await _next_frame() # so the name of the stage is on the screen while its work is done
		if s.has("file"):
			if not await _load_file(s.file):
				problem = "%s is missing or damaged" % (s.file as String).get_file()
		else:
			var result: Variant = await (s.work as Callable).call()
			if result is bool and not result:
				problem = "%s did not work" % stage
		if problem != "":
			return false
		_done += 1
		moved.emit()
		if Time.get_ticks_usec() - _frame_began > budget:
			await _next_frame()
	return true


func _load_file(path: String) -> bool:
	if not ResourceLoader.exists(path):
		return false
	var file: Resource
	if _threads:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await _next_frame()
		file = ResourceLoader.load_threaded_get(path)
	else:
		file = load(path)
	if file:
		kept.append(file)
	return file != null


func _next_frame() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	_frame_began = Time.get_ticks_usec()
