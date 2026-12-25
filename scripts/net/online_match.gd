class_name OnlineMatch
extends Node
## Plays a round together with others. The server says when a match starts and who won; this file
## starts the same round on this device, tells the server what the player does, draws the others and
## recounts everybody's points, so no browser has to be believed about its own score.

const MOVE_EVERY := 0.1
const SAVE_EVERY := 2.0
const PICTURE_WAIT := 9.0
const COUNT_BUDGET := 5000 ## microseconds a frame for counting points

var net := NetClient.new()
var crew: BotCrew ## the bots that this device runs
var lobby: LobbyScreen
var board: MatchBoard
var playing := false ## a match with others is running on this device
var ranking := {} ## the official result, once it is there
var rank_news := {} ## what a ranked match did to this player's rank

var _main: Main
var _number := -1 ## which match of this room
var _others := {} ## slot -> RemotePlayer
var _pictures := {} ## slot -> {photo number -> Image}
var _names := {}
var _next_move := 0.0
var _next_save := 0.0
var _saved := ""
var _locked := {}
var _locked_at := 0.0
var _jobs: Array[Dictionary] = []
var _rounds := {} ## slot -> {round, score, photos}
var _safe_until := -1.0
var _jammed_until := -1.0 ## match time; until then the shutter is locked
var _entered := 0 ## number of the photo that this player entered for judging, -1: in another window
var _rest_until := -1.0 ## match time; until then this player cannot disrupt anybody
var _badge: PanelContainer
var _badge_text: Label


func _init(main: Main) -> void:
	_main = main
	crew = BotCrew.new(main)


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_process(false) # until build() has made its screens; frames may pass in between
	add_child(net)
	add_child(crew)
	crew.shot.connect(_send_bot_photo)
	crew.developed.connect(func(b: BotController, p: Photo) -> void: net.send_bot_small(b.slot, p.number, p.small))
	crew.edited.connect(_send_bot_edits)
	net.room_changed.connect(_on_room)
	net.joined.connect(_on_joined)
	net.message.connect(_on_message)
	net.moves.connect(func(list: Array) -> void:
		for m: Dictionary in list:
			if _others.has(m.slot):
				_others[m.slot].heard(m))
	net.picture.connect(func(slot: int, number: int, small: Image) -> void: (_pictures.get_or_add(slot, {}) as Dictionary)[number] = small)
	net.closed.connect(_on_closed)
	_main.director.phase_changed.connect(_on_phase)


func build(ui: Node) -> void:
	lobby = LobbyScreen.new()
	lobby.visible = false
	lobby.enter.connect(func(code: String, player_name: String) -> void: net.enter(code, player_name))
	lobby.enter_ranked.connect(func(player_name: String) -> void: net.enter_ranked(player_name))
	_main.ranks.changed.connect(func() -> void: lobby.show_rank(_main.ranks.profile))
	lobby.ready_pressed.connect(func(on: bool) -> void: net.say({"t": "ready", "on": on}))
	lobby.start_pressed.connect(func() -> void: net.say({"t": "start"}))
	lobby.add_bot.connect(func(tier: String) -> void: _wish_bots(tier))
	lobby.drop_bot.connect(func(place: int) -> void: _wish_bots("", place))
	lobby.theme_wanted.connect(func() -> void: _main.themes.open(Settings.recent_themes, func(id: String) -> void: net.say({"t": "theme", "id": id})))
	lobby.back.connect(func() -> void:
		net.leave()
		lobby.visible = false
		_main.go_title())
	ui.add_child(lobby)
	board = MatchBoard.new()
	board.visible = false
	board.to_lobby.connect(show_lobby)
	board.to_photos.connect(func() -> void:
		board.visible = false
		_main.results.visible = true)
	board.leave.connect(func() -> void:
		leave()
		_main.go_title())
	ui.add_child(board)
	_main.results.enter.connect(_enter_photo)
	_badge = UiKit.panel(UiKit.box(UiKit.PANEL_SOLID, 10, 14, 7, UiKit.AMBER))
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_text = UiKit.label("", 14, 600)
	_badge.add_child(_badge_text)
	_badge.visible = false
	ui.add_child(_badge)
	UiKit.pin(_badge, Control.PRESET_CENTER_BOTTOM, Vector2(0, 12))
	set_process(true)


func show_lobby() -> void:
	board.visible = false
	_end()
	_main.go_title()
	_main.title.visible = false
	if is_ranked(): # that room is done; the next match is with others
		net.enter_ranked(Settings.player_name)
		lobby.show_queue({})
	else:
		lobby.open(net.room, net.id)


func is_ranked() -> bool:
	return net.room.has("guests")


func leave() -> void:
	net.leave()
	_end()
	_number = -1
	lobby.visible = false
	board.visible = false


## The running match is over for this device, or was left.
func _end() -> void:
	playing = false
	_main.director.follow = Callable()
	crew.clear()
	for p: RemotePlayer in _others.values():
		p.queue_free()
	_others.clear()


# --- what the server says -------------------------------------------------------------------

func _me(room: Dictionary) -> Dictionary:
	for p: Dictionary in room.get("players", []):
		if p.id == net.id:
			return p
	return {}


func _on_room(room: Dictionary) -> void:
	_show_badge()
	for p: Dictionary in room.players:
		_names[int(p.slot)] = named(p)
	crew.hurry = room.players.all(func(p: Dictionary) -> bool: return p.has("bot") or p.done or not p.in or not p.on)
	if playing and int(room.match) == _number:
		_main.contest.sync(room.taken)
	if room.phase == "match" and int(room.match) != _number and _me(room).get("in", false):
		_begin(room)
	elif playing or _main.results.visible or board.visible:
		_tell_results()
	elif not room.get("over", false):
		lobby.open(room, net.id)
		_main.title.visible = false
	for slot: int in _others: # whoever lost the connection stands still, then disappears
		if not room.players.any(func(p: Dictionary) -> bool: return int(p.slot) == slot and p.on):
			_others[slot].forget()


## A bot is never called like a person.
static func named(p: Dictionary) -> String:
	return "%s (bot)" % p.name if p.has("bot") else p.name


func _begin(room: Dictionary) -> void:
	_end()
	_number = int(room.match)
	_entered = 0
	ranking = {}
	rank_news = {}
	_locked = {}
	_pictures.clear()
	_rounds.clear()
	_jobs.clear()
	_saved = ""
	_safe_until = -1.0
	_jammed_until = -1.0
	_rest_until = -1.0
	lobby.visible = false
	board.visible = false
	_main.themes.visible = false
	_main.title.visible = false
	playing = true
	_main.director.follow = net.server_time
	_main.director.now = net.server_time()
	var drawn: Array[String] = []
	drawn.assign(room.shared)
	_main.start_round(int(room.seed), MatchConfig.named(room.mode), room.start, drawn, net.slot, MatchTheme.named(room.theme))
	for p: Dictionary in room.players:
		if p.id != net.id and p.in:
			var r := RemotePlayer.new(int(p.slot), named(p), load(EvergreenPark.DIR + "light.res"))
			r.park = _main.park.data
			_others[int(p.slot)] = r
			_main.world.add_child(r)
	if _main.player: # not everybody on the same spot
		_main.player.place(crew.start_of(net.slot), _main.park.data.spawn_yaw)


func _on_joined() -> void: # again, after a drop: hand over what was missed
	if playing:
		crew.keep(net.bots) # somebody else may have taken over; for the others the server asks again
		for p in missing(net.kept, net.lost):
			_send_photo(p)
		if net.entered > 0:
			_entered = net.entered
		elif _main.results.asking(): # the answer was lost with the line
			_main.results.entry_failed("The connection was lost. Please try again.")
	_saved = ""
	if playing and _main.director.phase in [MatchDirector.Phase.SUBMITTED, MatchDirector.Phase.REVIEW]:
		_send_final()


## Photos the server never got. Those that somebody else was faster with are given back.
func missing(kept: Array, lost: Array) -> Array[Photo]:
	for l: Dictionary in lost:
		_main.photo_lost(int(l.n), _faster(int(l.by)))
	var there := kept.map(func(n: float) -> int: return int(n))
	for n: int in there:
		_main.photo_counts(n)
	return _main.round_state.photos.filter(func(p: Photo) -> bool: return p.number not in there)


func _faster(slot: int) -> String:
	return "Your own photo" if slot == net.slot else _names.get(slot, "Somebody")


func _on_message(m: Dictionary) -> void:
	if m.has("as"):
		_bot_hears(m)
		return
	match m.t:
		"queue", "cancelled":
			if not playing:
				lobby.show_queue(m)
		"rank":
			rank_news = m
			_main.ranks.look()
			_tell_results()
		"take":
			if playing:
				_run_bot(m)
		"taken":
			if playing:
				_main.contest.hear(m.id, int(m.by), m.until)
				if int(m.by) == net.slot:
					_main.photo_counts(int(m.n))
				else:
					_main.subject_taken(m.id, _faster(int(m.by)))
		"lost":
			if playing:
				_main.contest.hear(m.id, int(m.by), m.until)
				_main.photo_lost(int(m.n), _faster(int(m.by)))
		"locked":
			if int(m.match) == _number and _locked.is_empty():
				_locked = m
				_locked_at = net.server_time()
				_plan_counting()
		"results":
			if int(m.match) == _number:
				ranking = m
				_tell_results()
		"entered":
			if playing:
				if m.ok or m.why == "already":
					_entered = int(m.n) if m.ok else -1
					_tell_results()
				else:
					_main.results.entry_failed("The photo could not be saved. Please try again.")
		"refused":
			if playing:
				if not m.get("flash", false): # the match does not know this photo, so it must not stay in the list here either
					_main.photo_refused(int(m.n), m.why)
				elif _main.director.phase == MatchDirector.Phase.PHOTOGRAPHY:
					_main.hud.toast({"still safe": "That player is still safe", "too far away": "Too far away", "not ready yet": "Not ready yet", "disrupted": "Your own camera is disrupted"}.get(m.why, "The disruption missed"), false)
		"flashed":
			if playing:
				_on_flashed(m)


func _on_closed(why: String) -> void:
	if playing: # the round goes on with the clock it has
		_tell_results()
		return
	net.room = {}
	lobby.open({}, "")
	lobby.fail(why)
	board.visible = false
	_main.title.visible = false


# --- what this player does ------------------------------------------------------------------

func photo_taken(p: Photo) -> void:
	if not playing:
		return
	if p.claim != "": # nobody may press the shutter at it again before the server has answered
		var c := _main.contest
		c.hear(p.claim, net.slot, p.taken_at + c.config.countdown + c.config.exhaust_seconds)
	if net.online: # otherwise it goes out when the connection is back, see missing()
		_send_photo(p)


func _send_photo(p: Photo) -> void:
	net.say(_shot_of(p))
	net.send_small(p.number, p.small)


func _shot_of(p: Photo) -> Dictionary:
	var m := {"t": "shot", "n": p.number, "at": p.taken_at + _main.director.config.countdown, "pose": pack_pose(p.pose)}
	if p.claim != "":
		m.on = p.claim
	return m


## The other way round: what the park showed when somebody took this photo. Null if it cannot be read.
func _photo_of(s: Dictionary) -> Photo:
	var pose := read_pose(s.pose)
	if pose == null:
		return null
	var photo := Photo.new()
	photo.pose = pose
	photo.number = int(s.n)
	photo.taken_at = s.at - _main.director.config.countdown
	photo.claim = s.get("on", "")
	_main.wildlife.clock = s.at
	_main.wildlife.settle()
	photo.sightings = _main.look_from(pose)
	return photo


static func pack_pose(p: Framing.Pose) -> String:
	var b := p.xform.basis
	var o := p.xform.origin
	return Marshalls.raw_to_base64(PackedFloat32Array([b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, o.x, o.y, o.z, p.zoom, p.focus, 1.0 if p.flash else 0.0]).to_byte_array())


static func read_pose(text: String) -> Framing.Pose:
	var raw := Marshalls.base64_to_raw(text)
	if raw.size() != 15 * 4:
		return null
	var f := raw.to_float32_array()
	var p := Framing.Pose.new()
	var sent := Basis(Vector3(f[0], f[1], f[2]), Vector3(f[3], f[4], f[5]), Vector3(f[6], f[7], f[8]))
	var straight := sent.orthonormalized()
	# An honest one stays exactly as it is: rounding it again would move a few pixels.
	p.xform = Transform3D(sent if sent.is_equal_approx(straight) else straight, Vector3(f[9], f[10], f[11]))
	p.zoom = clampf(f[12], Framing.ZOOM_MIN, Framing.ZOOM_MAX)
	p.focus = f[13]
	p.flash = f[14] > 0.5
	return p


static func pack_edits(s: EditSession) -> Dictionary:
	var out := {}
	for i in s.photos.size():
		if s.photos[i] and not s.edits[i].untouched():
			out[str(s.photos[i].number)] = pack_edit(s.edits[i])
	return out


static func pack_edit(e: PhotoEdit) -> Dictionary:
	return {"look": e.look, "crop": [e.crop.position.x, e.crop.position.y, e.crop.size.x, e.crop.size.y], "aspect": e.aspect, "angle": e.angle}


## An edit from the network. What no editor could have made becomes an untouched value.
static func read_edit(d: Dictionary) -> PhotoEdit:
	var e := PhotoEdit.new()
	e.set_look(PhotoEdit.clean_look(d.get("look", {})))
	e.set_angle(d.get("angle", 0.0))
	var c: Array = d.get("crop", [0, 0, 1, 1])
	var r := Rect2(c[0], c[1], c[2], c[3])
	var small := PhotoEdit.largest(d.get("aspect", 0.0)) * PhotoEdit.MIN_CROP
	if Rect2(-0.001, -0.001, 1.002, 1.002).encloses(r) and r.size.x > small.x - 0.001 and r.size.y > small.y - 0.001:
		e.aspect = d.get("aspect", 0.0)
		e.crop = r
	return e


func _send_final() -> void:
	var s := _main.editor.session
	if s:
		net.say({"t": "submit", "left": s.time_left, "edits": pack_edits(s)})


# --- bots that this device runs -------------------------------------------------------------

## The server asks for it at the start, after a drop, and when the device that ran the bot is gone.
func _run_bot(m: Dictionary) -> void:
	var b := crew.at(int(m.slot))
	if b == null:
		b = crew.add(int(m.slot), m.tier, m.style, _main.round_state.seed_value + m.shots.size(), _main.sets[int(m.slot)])
		var before: Array[Photo] = []
		for s: Dictionary in m.shots:
			before.append(_photo_of(s))
		b.take_over(before, int(m.number), Vector2(m.at.x, m.at.z) if m.at else Vector2.INF)
		_main.wildlife.clock = _main.director.since_start()
		_main.wildlife.settle()
	for l: Dictionary in m.lost:
		b.give_back(int(l.n))
	for p in b.round_state.photos:
		if not m.shots.any(func(s: Dictionary) -> bool: return int(s.n) == p.number):
			_send_bot_photo(b, p)
		elif p.small and not m.shots.any(func(s: Dictionary) -> bool: return int(s.n) == p.number and s.seen):
			net.send_bot_small(b.slot, p.number, p.small)
	if b.session:
		_send_bot_edits(b)


func _send_bot_photo(b: BotController, p: Photo) -> void:
	if not net.online:
		return
	var m := _shot_of(p)
	m.as = b.slot
	net.say(m)


func _send_bot_edits(b: BotController) -> void:
	net.say({"t": "submit" if b.finished() else "edit", "as": b.slot, "left": b.time_bonus_left, "edits": pack_edits(b.session)})


## The server took a photo of a bot back: somebody was faster, or it did not count.
func _bot_hears(m: Dictionary) -> void:
	var b := crew.at(int(m.as))
	if b and m.t in ["lost", "refused"]:
		b.give_back(int(m.n))
		if m.t == "lost":
			_main.contest.hear(m.id, int(m.by), m.until)


## The host changes who else is there: one more bot of a tier, or one less.
func _wish_bots(more: String, less := -1) -> void:
	var of := []
	for p: Dictionary in net.room.get("players", []):
		if p.has("bot") and int(p.slot) != less:
			of.append(p.bot.tier)
	if more != "":
		of.append(more)
	net.say({"t": "bots", "of": of})


# --- photos for the judges ------------------------------------------------------------------

func _enter_photo(photo: Photo, objective: Objective) -> void:
	if net.online:
		net.say({"t": "enter", "n": photo.number, "for": objective.id, "by": Settings.code_for_entries()})
	else:
		_main.results.entry_failed("Not connected right now. Please try again in a moment.")


func _on_phase(phase: MatchDirector.Phase) -> void:
	if not playing:
		return
	if phase == MatchDirector.Phase.SUBMITTED:
		_send_final()
	elif phase == MatchDirector.Phase.REVIEW:
		_tell_results()
	elif phase == MatchDirector.Phase.EDITING:
		for p: RemotePlayer in _others.values():
			p.forget()


func _process(delta: float) -> void:
	_show_badge()
	if not playing:
		_count()
		return
	var d := _main.director
	if d.phase in [MatchDirector.Phase.COUNTDOWN, MatchDirector.Phase.PHOTOGRAPHY]:
		var t := d.since_start()
		for p: RemotePlayer in _others.values():
			p.draw_at(t, delta)
		if d.now >= _next_move and t >= 0.0:
			_next_move = d.now + MOVE_EVERY
			var me := _main.player
			var flags := RemotePlayer.flags_of(me, _main.camera.raised)
			net.send_move(me.global_position, me.yaw, me.pitch, flags, t)
			if not crew.bots.is_empty():
				net.send_bot_moves(crew.moves(t))
	elif d.phase == MatchDirector.Phase.EDITING and d.now >= _next_save and _main.editor.session:
		_next_save = d.now + (SAVE_EVERY if d.left() > 2.5 else 0.4)
		var now := JSON.stringify(pack_edits(_main.editor.session), "", true, true)
		if now != _saved and net.online:
			_saved = now
			net.say({"t": "edit", "edits": pack_edits(_main.editor.session)})
	_count()


# --- disrupting another player --------------------------------------------------------------

## The player this camera points at: near the middle, close enough and not behind anything.
## {player, seen, why}; `why` is empty when a flash would work.
func aim() -> Dictionary:
	var pose := _main.camera.pose()
	var best := {}
	for p: RemotePlayer in _others.values():
		if not p.visible:
			continue
		var m := Framing.measure(pose, Transform3D(Basis.IDENTITY, p.chest()), Vector3(0.35, 0.9, 0.35))
		if not m.ok or m.depth <= 0.5 or m.depth > 60.0 or (m.seen as Rect2).get_center().length() > 0.55:
			continue
		if not best.is_empty() and best.depth < m.depth:
			continue
		m.player = p
		m.label = p.title
		m.why = ""
		if _main.director.since_start() < p.safe_until:
			m.why = "still safe"
		elif m.depth > _main.director.config.flash_reach:
			m.why = "too far away"
		elif not _main.clear_line(pose.xform.origin, p.chest()):
			continue
		best = m
	return best


func flash_player() -> void:
	var rest := rest_left()
	if jammed_left() > 0.0:
		_main.hud.toast("Your own camera is disrupted", false)
		return
	if rest > 0.0:
		Sfx.play("empty")
		_main.hud.toast("Ready again in %d second%s" % [ceili(rest), "" if rest <= 1.0 else "s"], false)
		return
	var a := aim()
	if a.is_empty() or a.why != "":
		_main.hud.toast("No player in the middle of the frame" if a.is_empty() else "%s is %s" % [a.label, a.why], false)
	elif not net.online:
		_main.hud.toast("Not connected right now", false)
	else:
		net.say({"t": "flash", "slot": a.player.slot})


func _on_flashed(m: Dictionary) -> void:
	var by: String = _names.get(int(m.by), "Somebody")
	var c := _main.director.config
	if _others.has(int(m.slot)):
		_others[int(m.slot)].safe_until = m.safe
		_others[int(m.slot)].jammed_until = m.until
	if crew.at(int(m.slot)):
		crew.at(int(m.slot)).jammed_until = m.until
	if int(m.by) == net.slot:
		_rest_until = m.ready
		_main.round_state.use_camera()
		_main.hud.update_round(_main.round_state)
		_main.finder_view.close_shutter()
		_main.finder_view.open_shutter()
		_main.camera.kick()
		_main.camera.targeting = false
		Sfx.play("shutter", -1.0)
		_main.hud.toast("You disrupted %s" % _names.get(int(m.slot), "a player"), true)
		if _others.has(int(m.slot)):
			_others[int(m.slot)].shown_until = m.until
	if int(m.slot) == net.slot:
		_safe_until = m.safe
		_jammed_until = m.until
		_main.interference.start(c.flash_seconds)
		Sfx.play("jammed", -3.0)
		_main.hud.toast("%s disrupted your camera" % by, false)


## Seconds until this camera works again.
func jammed_left() -> float:
	return maxf(_jammed_until - _main.director.since_start(), 0.0) if playing and _main.director.phase == MatchDirector.Phase.PHOTOGRAPHY else 0.0


## 1 when this player can disrupt somebody, rising from 0 after they have.
func charge() -> float:
	return clampf(1.0 - rest_left() / _main.director.config.flash_rest, 0.0, 1.0)


func rest_left() -> float:
	return maxf(_rest_until - _main.director.since_start(), 0.0)


## Seconds during which nobody can disrupt this player.
func safe_left() -> float:
	return maxf(_safe_until - _main.director.since_start(), 0.0) if playing else 0.0


func alone() -> bool:
	return _others.is_empty()


# --- counting everybody's points ------------------------------------------------------------

func _plan_counting() -> void:
	for p: Dictionary in _locked.players:
		var r := PhotoRound.new()
		for o: Objective in _main.sets[int(p.slot)]:
			r.objectives.append(o.copy())
		_jobs.append({"slot": int(p.slot), "round": r, "shots": (p.shots as Array).duplicate(), "edits": p.edits, "left": float(p.left), "score": null})


## A little every frame. The animals go back to the moment of each photo; the park is not drawn now.
func _count() -> void:
	if _jobs.is_empty() or _main.director.phase in [MatchDirector.Phase.COUNTDOWN, MatchDirector.Phase.PHOTOGRAPHY]:
		return
	var until := Time.get_ticks_usec() + COUNT_BUDGET
	while not _jobs.is_empty() and Time.get_ticks_usec() < until:
		var j: Dictionary = _jobs[0]
		if not j.shots.is_empty():
			if not _judge_shot(j):
				return
		elif j.score == null:
			var five: Array[Photo] = (j.round as PhotoRound).selection()
			for p in five:
				if p and j.edits.has(str(p.number)):
					p.edit = read_edit(j.edits[str(p.number)])
			j.photos = five
			j.score = RoundScore.new(five, j.round.objectives, j.left)
		elif (j.score as RoundScore).step(2):
			_rounds[j.slot] = j
			_jobs.pop_front()
	if _jobs.is_empty():
		var of := []
		for slot: int in _rounds:
			var s: RoundScore = _rounds[slot].score
			of.append({"slot": slot, "total": s.total, "exact": s.exact, "photos": s.scores.map(func(x: PhotoScore) -> int: return x.total if x else 0)})
		net.say({"t": "scores", "of": of})
		_tell_results()


## False while the small copy is still on its way.
func _judge_shot(j: Dictionary) -> bool:
	var s: Dictionary = j.shots[0]
	var n := int(s.n)
	var small: Image
	if j.slot == net.slot:
		for p in _main.round_state.photos:
			if p.number == n:
				small = p.small
	else:
		small = _pictures.get(j.slot, {}).get(n)
	if small == null and net.server_time() < _locked_at + PICTURE_WAIT:
		return false
	j.shots.pop_front()
	var photo := _photo_of(s) if small else null
	if photo == null:
		return true
	photo.small = small
	(j.round as PhotoRound).file(photo, _main.park.data)
	photo.number = n
	return true


# --- telling the player ---------------------------------------------------------------------

func _tell_results() -> void:
	if not (_main.results.visible or board.visible):
		return
	var offered: bool = net.room.get("entries", false) and (net.online or net.is_trying())
	_main.results.offer_entry(offered, _entered)
	if not ranking.is_empty():
		var first := not board.has(ranking)
		board.show_ranking(ranking, _rounds, net.slot, _main.round_state.theme.title if _main.round_state.theme else "")
		board.hint(MatchBoard.TO_JUDGES if offered and _entered == 0 else "")
		if not rank_news.is_empty():
			board.show_rank(rank_news)
		_main.results.match_button("See the ranking", true)
		if first and _main.results.visible and not _main.results.revealing() and not _main.results.asking():
			open_board()
	elif not net.online and not net.is_trying():
		_main.results.match_button("Connection lost", false)
	else:
		var busy: Array = net.room.get("players", []).filter(func(p: Dictionary) -> bool: return p.in and not p.done and p.on)
		_main.results.match_button("Waiting for %s" % (busy[0].name if busy.size() == 1 else "%d players" % busy.size()) if not busy.is_empty() else "Counting points", false)


func open_board() -> void:
	if ranking.is_empty():
		return
	_main.results.visible = false
	board.visible = true
	board.arrive()


func _show_badge() -> void:
	var text := ""
	if playing or lobby.visible or board.visible:
		if net.is_trying() and not net.online and not net.room.is_empty():
			text = "Connection lost. Coming back" + ".".repeat(1 + int(Time.get_ticks_msec() / 400) % 3)
		elif playing and net.online and net.round_trip > 0.4:
			text = "Slow connection"
	_badge.visible = text != ""
	if text != "" and text != _badge_text.text:
		_badge_text.text = text
		_badge.reset_size()
