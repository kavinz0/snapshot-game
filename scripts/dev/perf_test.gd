class_name PerfTest
extends Node
## Repeatable stress run over the real game: the same seven stops, the same turns, camera raised at
## half of them, and three real photos. Prints one JSON line. Development only.
##   native:  tools/perf.sh [performance|balanced|quality]
##   browser: open the game with ?perf or ?perf=performance
## Seven other players run circles around the camera and every duck is out of reach, like the
## busiest online match; at the last stop the camera is disrupted. Add "alone"
## (native: a third word, browser: &alone) to leave them out and see what they cost, or "bots" to have
## this device also think for seven bots, the most one can be asked to run.

const STOPS := [
	["spawn", -6.0, 47.0, false], ["dock", -7.0, 22.0, true], ["garden", 51.0, 6.0, false],
	["forest", -45.0, -30.0, true], ["playground", 20.0, 62.0, false], ["hilltop", 66.0, 46.0, true],
	["disrupted", -7.0, 22.0, true],
]
const SECONDS_PER_STOP := 1.2

var main: Main
var report := {}
var crew: BotCrew
var _thinking := []
var _walking := []
var _stopped := false
var _bots := 0
var _uncovered := 0 ## frames in which the window was on the screen. Below 1, the frame rates mean little
var _others: Array[RemotePlayer] = []
var _clock := 0.0
var _next_move := 0.0


func _init(m: Main) -> void:
	main = m


static func _option() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("(new URLSearchParams(location.search).has('perf') ? 'perf=' + (new URLSearchParams(location.search).get('perf') || '') : '')", true))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("perf="):
			return a
	return ""


static func _asked(word: String) -> bool:
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("new URLSearchParams(location.search).has('%s')" % word, true))
	return word in OS.get_cmdline_user_args()


static func requested() -> bool:
	return _option() != ""


func _ready() -> void:
	var profile := _option().get_slice("=", 1) if "=" in _option() else ""
	Graphics.dynamic_resolution = profile == ""
	if profile != "":
		Graphics.set_profile(profile)
	main.start_round(7)
	main.director.enter(MatchDirector.Phase.PHOTOGRAPHY, 600.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main._had_mouse = false
	main.player.active = false
	if _asked("bots"):
		crew = BotCrew.new(main)
		add_child(crew)
		for i in 7:
			var b := crew.add(i + 1, ["casual", "skilled", "expert"][i % 3], BotPersonality.styles()[i % 6], 100 + i)
			b.set_physics_process(false) # called below, with a watch in hand
			b.body.set_physics_process(false)
	if not _asked("alone"):
		for i in 7:
			_others.append(RemotePlayer.new(i + 1, "Player %d" % (i + 2), load(EvergreenPark.DIR + "light.res")))
			main.world.add_child(_others[i])
			main.contest.hear("duck_%d" % i, i + 1, 600.0)
	await _settle(40)
	var all := PackedFloat32Array()
	var stops := []
	var peak_calls := 0
	var peak_tris := 0
	for stop: Array in STOPS:
		main.player.place(Vector3(stop[1], main.park.data.height_at(stop[1], stop[2]) + 0.05, stop[2]), 0.0)
		main.camera.set_raised(stop[3], true)
		if stop[0] == "disrupted":
			main.interference.start(600.0)
		await _settle(12)
		var samples := PackedFloat32Array()
		var t := 0.0
		while t < SECONDS_PER_STOP:
			var before := Time.get_ticks_usec()
			await get_tree().process_frame
			var dt := (Time.get_ticks_usec() - before) / 1e6
			t += dt
			samples.append(dt)
			_uncovered += 1 if DisplayServer.window_can_draw() else 0
			main.player.yaw = t / SECONDS_PER_STOP * TAU
			peak_calls = maxi(peak_calls, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			peak_tris = maxi(peak_tris, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		all.append_array(samples)
		var s := PerfOverlay.stats(samples)
		stops.append({"stop": stop[0], "fps": snappedf(s.average_fps, 0.1), "low": snappedf(s.low_1_fps, 0.1), "worst_ms": snappedf(s.worst_ms, 0.1)})
	main.interference.stop()
	var shots := [] # where no duck is, because one out of reach refuses the photo
	main.player.place(Vector3(20.0, main.park.data.height_at(20.0, 62.0) + 0.05, 62.0), 0.0)
	main.camera.set_raised(true, true)
	for i in 3:
		while main._exposing or main.director.now < main._next_shot + 0.1:
			await get_tree().process_frame
		var worst := 0.0
		var had := main.round_state.photos.size()
		main.shoot()
		while main.round_state.photos.size() == had and main._exposing:
			var before := Time.get_ticks_usec()
			await get_tree().process_frame
			worst = maxf(worst, (Time.get_ticks_usec() - before) / 1000.0)
		shots.append(snappedf(worst, 0.1))
	var developing := await _developing()
	var editing := await _editing()
	var results := await _results()
	var total := PerfOverlay.stats(all)
	report = {
		"profile": Graphics.profile, "players": _others.size() + 1, "bots": _bots,
		"bot_ms": _spread(_thinking), "bot_body_ms": _spread(_walking), "internal": str(Graphics.internal_size()), "window": str(get_window().size),
		"gpu": RenderingServer.get_video_adapter_name(), "os": OS.get_name(), "frames": all.size(), "uncovered": snappedf(float(_uncovered) / all.size(), 0.01),
		"average_fps": snappedf(total.average_fps, 0.1), "low_1_fps": snappedf(total.low_1_fps, 0.1), "worst_ms": snappedf(total.worst_ms, 0.1),
		"peak_draw_calls": peak_calls, "peak_triangles": peak_tris,
		"video_mb": roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"shutter_worst_ms": shots, "developing": developing, "editing": editing, "results": results, "stops": stops,
	}
	print("[perf] ", JSON.stringify(report))
	if not OS.has_feature("web"):
		get_tree().quit()


## The others report where they are ten times a second, as in a match.
func _process(delta: float) -> void:
	_clock += delta
	if _clock >= _next_move:
		_next_move = _clock + 0.1
		for i in _others.size():
			var turn := _clock * 5.0 / (4.0 + i * 1.4) + i * 0.9
			var here := main.player.position + Vector3(cos(turn), 0, sin(turn)) * (4.0 + i * 1.4)
			here.y = main.park.data.height_at(here.x, here.z)
			_others[i].heard({"time": _clock, "at": here, "yaw": -turn + PI, "pitch": 0.0, "flags": 1 if i % 3 == 0 else 0})
	for r in _others:
		r.draw_at(_clock, delta)


## What all bots together need in one of the 60 steps per second.
static func _spread(ms: Array) -> Dictionary:
	if ms.is_empty():
		return {}
	ms.sort()
	return {"mean": snappedf(ms.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / ms.size(), 0.01), "p99": snappedf(ms[int(ms.size() * 0.99)], 0.01), "most": snappedf(ms[-1], 0.01)}


func _physics_process(delta: float) -> void:
	if crew == null or crew.bots.is_empty() or _stopped:
		return
	var a := Time.get_ticks_usec()
	for b in crew.bots:
		b._physics_process(delta)
	var c := Time.get_ticks_usec()
	for b in crew.bots:
		b.body._physics_process(delta)
	_thinking.append((c - a) / 1000.0)
	_walking.append((Time.get_ticks_usec() - c) / 1000.0)


## The photos of the bots, developed one after another while the player edits.
func _developing() -> Dictionary:
	if crew == null:
		return {}
	_stopped = true
	_bots = crew.bots.size()
	var samples := PackedFloat32Array()
	var n := 0
	for b in crew.bots:
		for p in b.round_state.photos:
			main.develop_small(p)
			for f in 8:
				var before := Time.get_ticks_usec()
				await get_tree().process_frame
				samples.append((Time.get_ticks_usec() - before) / 1e6)
			n += 1
	crew.clear()
	return {"photos": n, "worst_ms": snappedf(PerfOverlay.stats(samples).worst_ms, 0.1)} if n else {}


## The editor under load: a slider moving on every frame, then a new photo or preset every few.
func _editing() -> Dictionary:
	var five: Array[Photo] = []
	for i in 5:
		five.append(main.round_state.photos[i % main.round_state.photos.size()])
	main.round_state.photos.clear()
	main.director.enter(MatchDirector.Phase.EDITING, 600.0)
	while not main.editor.visible:
		await get_tree().process_frame
	main.editor.open(EditSession.new(five), main.round_state.objectives)
	main.director.ends_at = main.director.now + 9.0 # the busiest seconds: pulses, music, edge
	await _settle(30)
	var out := {}
	for part in ["sliders", "switching"]:
		var samples := PackedFloat32Array()
		var t := 0.0
		var n := 0
		while t < 2.5:
			var before := Time.get_ticks_usec()
			if part == "sliders":
				main.editor._adjust(["exposure", "contrast", "sharpness", "vignette"][(n / 40) % 4], n % 90 * (0.02 if (n / 40) % 4 == 0 else 1.0))
			elif n % 12 == 0:
				main.editor._choose(n / 12 % 5)
				main.editor._use_preset(n / 12 % 3, n % 48 == 0)
			await get_tree().process_frame
			var dt := (Time.get_ticks_usec() - before) / 1e6
			t += dt
			n += 1
			samples.append(dt)
		var s := PerfOverlay.stats(samples)
		out[part] = {"fps": snappedf(s.average_fps, 0.1), "low": snappedf(s.low_1_fps, 0.1), "worst_ms": snappedf(s.worst_ms, 0.1)}
	out["draw_calls"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	return out


## Counting the points of five edited photos in one go, then the reveal on screen.
func _results() -> Dictionary:
	var session := main.editor.session
	for i in 5:
		main.round_state.objectives[i].photo = session.photos[i]
	session.submit(5.0)
	var r := main.round_state
	r.photos.assign(session.photos)
	var before := Time.get_ticks_usec()
	var score := RoundScore.of(r.selection(), r.objectives, 5.0)
	var out := {"counting_ms": snappedf((Time.get_ticks_usec() - before) / 1000.0, 0.1)}
	main.director.enter(MatchDirector.Phase.TITLE)
	main.title.visible = false
	main._show_world(false) # last: a hidden menu shows the park
	main.results.visible = true
	main.results.open(r, score, 5.0, 0.0, "")
	var samples := PackedFloat32Array()
	while main.results.revealing():
		before = Time.get_ticks_usec()
		await get_tree().process_frame
		samples.append((Time.get_ticks_usec() - before) / 1e6)
	var s := PerfOverlay.stats(samples)
	out.merge({"fps": snappedf(s.average_fps, 0.1), "low": snappedf(s.low_1_fps, 0.1), "worst_ms": snappedf(s.worst_ms, 0.1), "draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))})
	return out


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
