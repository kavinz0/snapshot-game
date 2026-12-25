class_name NetClient
extends Node
## The connection to the match server: keeps it alive, comes back after a drop and keeps this
## device's clock in step with the server's. Knows messages, not the game. See MULTIPLAYER.md.
##
## Vercel may run several copies of the server, and a room lives on one of them. A copy without the
## room says so, and the client knocks again until it reaches the right one.

signal joined ## in a room, the first time or again
signal room_changed(room: Dictionary)
signal message(m: Dictionary) ## locked, results, refused; queue and cancelled while looking for a ranked match
signal moves(list: Array) ## [{slot, time, at, yaw, pitch, flags}]
signal picture(slot: int, number: int, small: Image)
signal closed(why: String) ## for good; a short drop only changes `online`

const PROTOCOL := 4
const PING_EVERY := 3.0
const SILENT := 10.0
const REFUSED := 4000 ## the code with which the server closes after a "no"
const TRIES := 12 ## with growing pauses, about a minute and a half
const KNOCKS := 36 ## for a room that has to exist
const LOOKS := 6 ## for a public match with a free place, before opening one
const SITE := "wss://play-snapshot.vercel.app/api/play"

static var speed := 1.0 ## tests let the clocks of the game and the server run faster

var url := default_url()
var online := false
var seeking := false ## for a ranked match: in the queue, or on the way from there into its room
var room := {} ## the server's latest word on everything
var id := ""
var slot := -1
var kept: Array = [] ## numbers of the photos that the server has, as of the last time we joined
var lost: Array = [] ## {n, id, by}: photos of a subject that somebody else got first
var bots: Array = [] ## places of the bots that this device runs, as of the last time we joined
var entered := 0 ## number of the photo entered for judging, as of the last time we joined
var round_trip := 0.0 ## seconds on the line, without the time this device itself stood still

var _socket: WebSocketPeer
var _token := ""
var _hello := {}
var _wanted := false
var _tries := 0
var _knocks := 0
var _retry_at := 0.0
var _ping_at := 0.0
var _looked := 0.0 ## when we last looked for answers
var _still := 0.0 ## the longest time without looking, since the last ping
var _heard := 0.0
var _greeted := false
var _offset := 0.0 ## server time minus this device's time
var _best_trip := INF
var _samples: Array[Array] = [] ## [round trip, offset]; a Vector2 would round the offset to minutes


static func default_url() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--server="):
			return a.trim_prefix("--server=")
	if OS.has_feature("web"):
		var host: Variant = JavaScriptBridge.eval("location.host")
		var secure: Variant = JavaScriptBridge.eval("location.protocol === 'https:'")
		if host is String and host != "":
			return "%s://%s/api/play" % ["wss" if secure else "ws", host]
	return SITE


func _local() -> float:
	return Time.get_ticks_usec() / 1000000.0 * speed


## The server's clock, in its own seconds.
func server_time() -> float:
	return _local() + _offset


## `code` joins that room, "" opens a private one, "*" finds or opens a public one.
func enter(code: String, player_name: String) -> void:
	leave()
	_hello = {"t": "hello", "v": PROTOCOL, "room": code, "name": player_name, "recent": Settings.recent_themes}
	_wanted = true
	_tries = 0
	_knocks = 0
	_best_trip = INF
	round_trip = 0.0
	_connect()


## Looks for a ranked match. The server finds the others and says which room to go to. `queue` and
## `cancelled` tell how it goes; from "joined" on it is a match like any other.
func enter_ranked(player_name: String) -> void:
	enter("#", player_name)
	_hello.rank = Settings.code_for_rank()
	seeking = true


## A plain request to the match server. `then` gets the status, 0 without an answer, and what it said.
static func ask(from: Node, where: String, body: Dictionary, then: Callable) -> void:
	var r := HTTPRequest.new()
	r.timeout = 10.0
	from.add_child(r)
	r.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, data: PackedByteArray) -> void:
		r.queue_free()
		var said: Variant = JSON.parse_string(data.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS else null
		then.call(code if result == HTTPRequest.RESULT_SUCCESS else 0, said if said is Dictionary else {}))
	if r.request(where, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		r.queue_free()
		then.call(0, {})


func leave() -> void:
	if online:
		say({"t": "leave"})
	seeking = false
	_wanted = false
	online = false
	_token = ""
	id = ""
	slot = -1
	room = {}
	if _socket:
		_socket.close()
		_socket = null


## Not connected right now, but still trying.
func is_trying() -> bool:
	return _wanted


func say(m: Dictionary) -> void:
	if _socket and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send_text(JSON.stringify(m, "", true, true))


func send_bytes(b: PackedByteArray) -> void:
	if online and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send(b)


func send_move(at: Vector3, yaw: float, pitch: float, flags: int, time: float) -> void:
	send_bytes(pack_move(1, at, yaw, pitch, flags, time))


## The bots that this device runs, all in one: pack_move() of each with its place as the first byte.
func send_bot_moves(packed: PackedByteArray) -> void:
	send_bytes(PackedByteArray([5]) + packed)


func send_bot_small(bot: int, number: int, small: Image) -> void:
	send_bytes(PackedByteArray([6, bot, number]) + small.save_webp_to_buffer(false))


static func pack_move(first: int, at: Vector3, yaw: float, pitch: float, flags: int, time: float) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(13)
	b[0] = first
	b.encode_s16(1, clampi(roundi(at.x * 100.0), -32000, 32000))
	b.encode_s16(3, clampi(roundi(at.y * 100.0), -32000, 32000))
	b.encode_s16(5, clampi(roundi(at.z * 100.0), -32000, 32000))
	b.encode_u16(7, roundi(fposmod(yaw, TAU) / TAU * 65535.0))
	b.encode_s8(9, clampi(roundi(pitch / (PI * 0.5) * 127.0), -127, 127))
	b[10] = flags
	b.encode_u16(11, maxi(roundi(time * 1000.0), 0) & 0xffff)
	return b


func send_small(number: int, small: Image) -> void:
	send_bytes(PackedByteArray([3, number]) + small.save_webp_to_buffer(false))


## Lets a test cut the line the way a bad network does, without telling anyone.
func cut() -> void:
	if _socket:
		_socket.close(-1)


func _connect() -> void:
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = 262144
	_socket.outbound_buffer_size = 262144
	_socket.max_queued_packets = 4096
	_greeted = false
	_heard = _local()
	_retry_at = 0.0
	if _socket.connect_to_url(url) != OK:
		_lost()


func _lost() -> void:
	var was := online
	online = false
	_socket = null
	_tries += 1
	if not _wanted:
		return
	if _tries > TRIES or (_token == "" and round_trip == 0.0 and _tries > 3):
		_give_up("The match server cannot be reached")
		return
	_retry_at = _local() + minf(0.4 * pow(1.6, _tries - 1), 12.0)
	if was and not room.is_empty():
		room_changed.emit(room)


func _give_up(why: String) -> void:
	_wanted = false
	online = false
	seeking = false
	_socket = null
	closed.emit(why)


## Hangs up and says hello again at once, somewhere else: "#" is the queue.
func _move_to(place: String) -> void:
	_hello.room = place
	_hello.look = place != "#"
	_token = ""
	id = ""
	room = {}
	online = false
	seeking = true
	_knocks = 0
	_socket.close()
	_socket = null
	_retry_at = _local()


func _process(_delta: float) -> void:
	if _socket == null:
		if _wanted and _retry_at > 0.0 and _local() >= _retry_at:
			_connect()
		return
	_still = maxf(_still, _local() - _looked)
	_looked = _local()
	_socket.poll()
	match _socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _greeted:
				_greeted = true
				var h := _hello.duplicate()
				if _token != "":
					h.token = _token
					h.room = room.code
				elif h.room == "*" and _knocks < LOOKS:
					h.look = true
				say(h)
			while _socket and _socket.get_available_packet_count() > 0:
				_heard = _local()
				var data := _socket.get_packet()
				if _socket.was_string_packet():
					var m: Variant = JSON.parse_string(data.get_string_from_utf8())
					if m is Dictionary:
						_hear(m)
				else:
					_hear_bytes(data)
			if _socket and (online or seeking) and _local() >= _ping_at:
				_ping_at = _local() + (PING_EVERY if _samples.size() >= 5 else 0.15)
				say({"t": "ping", "c": _local(), "trip": round_trip} if seeking else {"t": "ping", "c": _local()})
				_still = 0.0
			if _socket and _local() - _heard > SILENT: # the line is dead but nobody said so
				_socket.close(-1)
				_lost()
		WebSocketPeer.STATE_CLOSED:
			# A server that says no hangs up at once. Both can arrive between two frames, in a browser
			# they usually do, and then only the reason for closing is left to read.
			if _socket.get_close_code() == REFUSED:
				_hear({"t": "no", "why": _socket.get_close_reason()})
			else:
				_lost()
		WebSocketPeer.STATE_CONNECTING:
			if _local() - _heard > SILENT:
				_lost()


func _hear(m: Dictionary) -> void:
	match m.get("t", ""):
		"welcome":
			_token = m.token
			id = m.id
			slot = int(m.slot)
			kept = m.kept
			lost = m.lost
			bots = m.get("bots", []).map(func(n: float) -> int: return int(n))
			entered = int(m.get("entered", 0))
			_tries = 0
			_knocks = 0
			online = true
			seeking = false
			_ping_at = 0.0
			_samples.clear()
			joined.emit()
		"room":
			if _best_trip == INF: # good enough until the first answers arrive
				_offset = m.now - _local()
			room = m
			room_changed.emit(m)
		"pong":
			var trip: float = _local() - m.c
			_samples.append([trip, m.s + trip * 0.5 - _local()])
			if _samples.size() > 12:
				_samples.pop_front()
			var best := _samples[0] # the quickest answer says most about the clock
			for s in _samples:
				if s[0] < best[0]:
					best = s
			_best_trip = best[0]
			_offset = best[1]
			var line := maxf(trip - _still, 0.001)
			round_trip = line if round_trip == 0.0 else lerpf(round_trip, line, 0.25)
		"queue":
			_tries = 0
			if m.has("looking"):
				_hello.erase("left") # the match we left is over
			message.emit(m)
		"go":
			_move_to(m.room)
		"cancelled": # not enough of them came
			_move_to("#")
			message.emit(m)
		"no":
			if seeking and (m.why == "left" or (m.why == "room" and _knocks >= KNOCKS)): # not into that match; the queue says when the next one is possible
				_hello.left = true
				_move_to("#")
				return
			if m.why == "room" and _knocks < KNOCKS:
				_knocks += 1
				_socket.close()
				_socket = null
				_retry_at = _local() + randf_range(0.05, 0.17)
				return
			_give_up({"old": "There is a newer version. Reload the page.", "room": "That match is over" if _token != "" else "There is no match with that code", "full": "That match is full", "left": "That match is over", "away": "Ranked play is not available right now", "busy": "The match server is full. Try again soon."}.get(m.why, "The match server said no"))
		_:
			message.emit(m)


func _hear_bytes(b: PackedByteArray) -> void:
	if b.size() > 5 and b[0] == 2:
		var list := []
		var sent := b.decode_u32(1)
		for i in range(5, b.size() - 12, 13):
			var age := (sent - b.decode_u16(i + 11)) & 0xffff # each player's own time, not the packet's
			list.append({"time": (sent - (age if age < 0x8000 else age - 0x10000)) / 1000.0, "slot": b[i], "at": Vector3(b.decode_s16(i + 1), b.decode_s16(i + 3), b.decode_s16(i + 5)) / 100.0, "yaw": b.decode_u16(i + 7) / 65535.0 * TAU, "pitch": b.decode_s8(i + 9) / 127.0 * PI * 0.5, "flags": b[i + 10]})
		moves.emit(list)
	elif b.size() > 60 and b[0] == 4:
		var img := Image.new()
		if img.load_webp_from_buffer(b.slice(3)) == OK and img.get_size() == PhotoReader.SMALL:
			img.convert(Image.FORMAT_RGB8)
			picture.emit(b[1], b[2], img)
