class_name PowerUps
extends Node3D
## Things to pick up in the park. Everybody finds the same six in the same places, and taking one
## takes it from nobody else, so luck and lag decide nothing. None of them gives points. Two can be
## carried, and what is left ends with the photography phase. Wildlife Whisperer and Lucky Moment
## change the animals for everybody and come with the environmental events of Stage 5.

signal changed ## carried or running

const CARRY := 2
const REACH := 1.8
const EXTRA_TIME := 3.0
const KINDS := {
	"golden_lens": {"title": "Golden Lens", "icon": "aperture", "seconds": 20.0, "color": Color("ffcf5a"), "tells": "Focus locks three times as fast"},
	"focus_battery": {"title": "Focus Battery", "icon": "battery", "seconds": 20.0, "color": Color("86e08f"), "tells": "Quicker zoom, and focus follows your subject"},
	"speed_burst": {"title": "Speed Burst", "icon": "speed", "seconds": 7.0, "color": Color("6db3ff"), "tells": "Run a third faster"},
	"prism_filter": {"title": "Prism Filter", "icon": "prism", "seconds": 20.0, "color": Color("d79bff"), "tells": "Photos start with the Prism look in the editor"},
	"subject_compass": {"title": "Subject Compass", "icon": "compass", "seconds": 20.0, "color": Color("ff9d6b"), "tells": "Points to the nearest open objective"},
	"time_fragment": {"title": "Time Fragment", "icon": "clock", "seconds": 0.0, "color": Color("f6f4ea"), "tells": "Three more seconds for you"},
}
const PRISM := {"exposure": 0.1, "contrast": 14, "saturation": 30, "tint": 34, "temperature": -18}
## Beside the paths, from 16 to 88 metres from the start.
const SPOTS: Array[Vector2] = [Vector2(-19, 33), Vector2(-34, 22), Vector2(24, 33), Vector2(44, 5), Vector2(-28, -16), Vector2(2, -43)]

var carried: Array[String] = []
var running := {} ## kind -> when it ends, on the director's clock
var bearing := {} ## for the compass: {angle, distance, title}, angle 0 is straight ahead

var _main: Main
var _items: Array[Dictionary] = [] ## {kind, node, taken}
var _told_full := false
var _next_bearing := 0.0


func _init(main: Main) -> void:
	_main = main


## Which one lies where is shuffled by the round's seed. Ranked modes get a fixed order and no
## Time Fragment, so everybody can plan the same route.
static func layout(seed_value: int, config: MatchConfig) -> Array[String]:
	var kinds: Array[String] = []
	kinds.assign(KINDS.keys())
	if not config.time_fragment:
		kinds.erase("time_fragment")
	if not config.ranked:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("power%d" % seed_value)
		for i in range(kinds.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var k := kinds[i]
			kinds[i] = kinds[j]
			kinds[j] = k
	return kinds


func start(seed_value: int, config: MatchConfig) -> void:
	clear()
	var kinds := layout(seed_value, config)
	for i in kinds.size():
		var node := _token(KINDS[kinds[i]])
		node.position = Vector3(SPOTS[i].x, maxf(_main.park.data.height_at(SPOTS[i].x, SPOTS[i].y), 0.0) + 1.0, SPOTS[i].y)
		add_child(node)
		_items.append({"kind": kinds[i], "node": node, "taken": false})


## The end of photography, or of the round.
func clear() -> void:
	for i in _items:
		i.node.queue_free()
	_items.clear()
	carried.clear()
	running.clear()
	bearing = {}
	_told_full = false
	_apply()
	changed.emit()


## A coloured disc with an icon. On the layer that photographs leave out.
func _token(kind: Dictionary) -> Node3D:
	var root := Node3D.new()
	for part: Array in [["", kind.color, 0.0], [kind.icon, UiKit.INK, 0.001]]:
		var s := Sprite3D.new()
		s.texture = load("res://assets/icons/%s.svg" % part[0]) if part[0] != "" else _disc()
		s.pixel_size = 0.0062 if part[0] == "" else 0.0085
		s.modulate = part[1]
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.shaded = false
		s.render_priority = 1 if part[0] == "" else 2
		s.layers = PhotoCapture.EXTRAS_LAYER
		s.visibility_range_end = 60.0
		root.add_child(s)
	return root


static var _disc_texture: Texture2D

static func _disc() -> Texture2D:
	if _disc_texture == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.66, 0.70, 0.78, 0.80, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0.25), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.25), Color(1, 1, 1, 0.0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 96
		t.height = 96
		_disc_texture = t
	return _disc_texture


func use(place: int) -> void:
	if place >= carried.size():
		return
	var id := carried[place]
	carried.remove_at(place)
	var kind: Dictionary = KINDS[id]
	if id == "time_fragment":
		_main.director.extend(EXTRA_TIME)
		_main.online.net.say({"t": "extra"})
	else:
		running[id] = _main.director.now + kind.seconds
	_apply()
	Sfx.play("preset", -3.0)
	_main.hud.toast(kind.tells, true)
	changed.emit()


func is_on(id: String) -> bool:
	return running.has(id)


## Everything a power-up changes, in one place, so nothing can be left switched on.
func _apply() -> void:
	if _main.player == null:
		return
	_main.player.boost = 1.33 if is_on("speed_burst") else 1.0
	_main.camera.focus_speed = 3.0 if is_on("golden_lens") else 1.0
	_main.camera.powered = is_on("focus_battery")


func _process(_delta: float) -> void:
	if _items.is_empty() or _main.director.phase != MatchDirector.Phase.PHOTOGRAPHY:
		return
	var here := _main.player.global_position
	var lift := 0.0 if Settings.reduced_effects else sin(Time.get_ticks_msec() * 0.0022) * 0.08
	var full := false
	for i in _items:
		if i.taken:
			continue
		(i.node.get_child(0) as Node3D).position.y = lift
		(i.node.get_child(1) as Node3D).position.y = lift
		if Vector2(i.node.position.x - here.x, i.node.position.z - here.z).length() > REACH:
			continue
		if carried.size() >= CARRY:
			full = true
			if not _told_full:
				_main.hud.toast("You carry two already. Use one with %s or %s" % [Settings.key_label("use_1"), Settings.key_label("use_2")], false)
			continue
		i.taken = true
		i.node.visible = false
		carried.append(i.kind)
		Sfx.play("select", -2.0)
		_main.hud.toast("%s. Press %s to use it" % [KINDS[i.kind].title, Settings.key_label("use_%d" % carried.size())], true)
		changed.emit()
	_told_full = full
	for id: String in running.keys():
		if _main.director.now >= running[id]:
			running.erase(id)
			_apply()
			changed.emit()
	if is_on("subject_compass") and _main.director.now >= _next_bearing:
		_next_bearing = _main.director.now + 0.2
		_find_subject(here)
	elif not is_on("subject_compass"):
		bearing = {}


func _find_subject(here: Vector3) -> void:
	bearing = {}
	var near := INF
	for o in _main.round_state.objectives:
		if o.done():
			continue
		for s in _main._all:
			var d := s.global_position.distance_to(here)
			if d < near and o.accepts(s.kind) and not (o.contested and not _main.contest.is_free(s.id, _main.director.since_start())):
				near = d
				bearing = {"at": s.global_position, "title": o.title}


## Angle to the compass target as seen now, 0 is straight ahead, positive to the right.
func compass() -> Dictionary:
	if bearing.is_empty():
		return {}
	var d: Vector3 = Basis(Vector3.UP, -_main.player.yaw) * ((bearing.at as Vector3) - _main.player.global_position)
	return {"angle": atan2(d.x, -d.z), "distance": Vector2(d.x, d.z).length(), "title": bearing.title}
