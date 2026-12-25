class_name BotCrew
extends Node
## The bots that this device runs: puts them into the park, develops their photos and gives them time
## to edit. Developing waits for the editing phase, when the park is not on the screen, so that
## nobody's game stutters because a bot pressed the shutter.

signal shot(bot: BotController, photo: Photo)
signal developed(bot: BotController, photo: Photo)
signal edited(bot: BotController) ## or sent in, see finished()

const BETWEEN := 0.25 ## seconds between two developed photos

var bots: Array[BotController] = []
var hurry := false ## all people have finished, so nobody should have to wait

var _main: Main
var _busy := false
var _next := 0.0


func _init(main: Main) -> void:
	_main = main


func add(slot: int, tier: String, style: String, seed_value: int, objectives: Array[Objective] = []) -> BotController:
	var b := BotController.new(_main, slot, BotPersonality.make(tier, style, slot), seed_value)
	for o in (objectives if not objectives.is_empty() else _main.round_state.objectives):
		var mine := o.copy()
		b.round_state.objectives.append(mine)
	_main.world.add_child(b)
	b.body.place(start_of(slot), _main.park.data.spawn_yaw)
	b.camera.rest()
	b.photographed.connect(func(p: Photo) -> void: shot.emit(b, p))
	bots.append(b)
	return b


## Not everybody on the same spot.
func start_of(slot: int) -> Vector3:
	var data := _main.park.data
	var side := Vector3.RIGHT.rotated(Vector3.UP, data.spawn_yaw)
	var at := data.spawn + side * (slot % 4 - 1.5) * 1.1 - side.cross(Vector3.UP) * (slot / 4) * 1.2
	return Vector3(at.x, data.height_at(at.x, at.z), at.z)


func at(slot: int) -> BotController:
	for b in bots:
		if b.slot == slot:
			return b
	return null


## Only those in these places go on here.
func keep(slots: Array) -> void:
	for b: BotController in bots.duplicate():
		if b.slot not in slots:
			b.queue_free()
			bots.erase(b)


## Where they all are, for NetClient.send_bot_moves().
func moves(time: float) -> PackedByteArray:
	var out := PackedByteArray()
	for b in bots:
		out.append_array(NetClient.pack_move(b.slot, b.body.global_position, b.body.yaw, b.body.pitch, RemotePlayer.flags_of(b.body, b.camera.raised), time))
	return out


func clear() -> void:
	for b in bots:
		b.queue_free()
	bots.clear()


func _process(delta: float) -> void:
	var d := _main.director
	var left := d.shared_left(MatchDirector.Phase.EDITING)
	if bots.is_empty() or d.phase < MatchDirector.Phase.EDITING or d.shared_left(MatchDirector.Phase.PHOTOGRAPHY) > 0.0:
		return
	if not _busy and not _main._exposing and d.now >= _next:
		_develop_next()
	for b in bots:
		if b.session == null:
			if b.round_state.photos.all(func(p: Photo) -> bool: return p.small != null):
				b.edit_photos()
		elif not b.session.locked and b.editing.step(delta, left, hurry):
			b.time_bonus_left = b.session.time_left
			edited.emit(b)


func _develop_next() -> void:
	for b in bots:
		for p in b.round_state.photos:
			if p.small == null:
				_busy = true
				await _main.develop_small(p)
				_busy = false
				_next = _main.director.now + BETWEEN
				if is_instance_valid(b) and b in bots:
					developed.emit(b, p)
				return
