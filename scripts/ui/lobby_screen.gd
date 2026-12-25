class_name LobbyScreen
extends Control
## Finding people to play with, and the room before a match: who is here, who is ready.

signal enter(code: String, player_name: String)
signal enter_ranked(player_name: String)
signal ready_pressed(on: bool)
signal start_pressed
signal add_bot(tier: String) ## the host of a private match wants company
signal drop_bot(place: int)
signal theme_wanted ## the host wants to choose what the next match is about
signal back

const WIDTH := 640.0

var _name: LineEdit
var _code: LineEdit
var _error: Label
var _entry: Control
var _room: Control
var _ranked: Control ## the way into ranked play, only when the server offers it
var _ranked_button: Button
var _rank_badges: Array[RankBadge] = []
var _rank_title: Label
var _rank_text: Label
var _rank_points := -1
var _queue: Control ## looking for a ranked match
var _waited: Label
var _looking: Label
var _needed: Label
var _seen := {} ## the server's latest word on the queue
var _seen_at := 0
var _copy: Button
var _title: Label
var _letters: Label
var _mode: Label
var _status: Label
var _slots: Array[Dictionary] = []
var _invite_row: Control
var _theme: Label
var _theme_button: Button
var _ready_button: Button
var _start: Button
var _buttons: Array[Button] = []
var _state := {}
var _me := ""
var _heard := 0
var _portraits := Portraits.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_portraits)
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.05, 0.07, 0.55)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var p := UiKit.panel(UiKit.box(UiKit.PANEL_SOLID, 18, 30, 26))
	p.custom_minimum_size.x = WIDTH
	center.add_child(p)
	var both := UiKit.column(0)
	p.add_child(both)
	_entry = _build_entry()
	_room = _build_room()
	_queue = _build_queue()
	for page: Control in [_entry, _room, _queue]:
		both.add_child(page)
	_queue.visible = false


func _field(hint: String, longest: int, width: float) -> LineEdit:
	var f := LineEdit.new()
	f.placeholder_text = hint
	f.max_length = longest
	f.custom_minimum_size = Vector2(width, 48)
	f.context_menu_enabled = false
	f.add_theme_font_override("font", UiKit.font(600))
	f.add_theme_font_size_override("font_size", 18)
	f.add_theme_color_override("font_placeholder_color", UiKit.MUTED.darkened(0.25))
	f.add_theme_stylebox_override("normal", UiKit.box(UiKit.INK, 12, 16, 10))
	f.add_theme_stylebox_override("focus", UiKit.box(Color.TRANSPARENT, 12, 16, 10, UiKit.BLUE, 2))
	return f


func _build_entry() -> Control:
	var col := UiKit.column(14)
	col.add_child(UiKit.label("Play online", 28, 720))
	col.add_child(UiKit.label("Two to eight players, the same park. Two objectives are for everybody, three only for you.", 16, 460, UiKit.MUTED))
	col.add_child(_gap(4))
	col.add_child(UiKit.label("Your name", 14, 580, UiKit.MUTED))
	_name = _field("Photographer", 16, WIDTH)
	_name.text = Settings.player_name
	_name.tooltip_text = "Other players in the match see this. Please do not use your full name."
	_name.text_submitted.connect(func(_t: String) -> void: _go(_code.text if _code.text.length() == 4 else "*"))
	col.add_child(_name)
	_ranked = _build_ranked()
	col.add_child(_ranked)
	var two := UiKit.row(12)
	var quick := UiKit.button("Quick match", true, 18)
	quick.tooltip_text = "Play with anyone who is waiting right now. If nobody comes, bots take the free places"
	quick.pressed.connect(func() -> void: _go("*"))
	var private := UiKit.button("New private match", false, 18)
	private.tooltip_text = "You get a code to give to your friends"
	private.pressed.connect(func() -> void: _go(""))
	for b: Button in [quick, private]:
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		two.add_child(b)
	col.add_child(two)
	var join := UiKit.row(12)
	_code = _field("Code from a friend", 4, 0)
	_code.size_flags_horizontal = SIZE_EXPAND_FILL
	_code.text_changed.connect(func(t: String) -> void:
		_code.text = t.to_upper()
		_code.caret_column = t.length())
	_code.text_submitted.connect(func(_t: String) -> void: _join())
	join.add_child(_code)
	var go := UiKit.button("Join", false, 18)
	go.custom_minimum_size.x = 130
	go.pressed.connect(_join)
	join.add_child(go)
	col.add_child(join)
	_error = UiKit.label("", 15, 560, UiKit.AMBER)
	_error.custom_minimum_size.y = 22
	col.add_child(_error)
	var leave := UiKit.button("Back", false, 16)
	leave.size_flags_horizontal = SIZE_SHRINK_BEGIN
	leave.pressed.connect(func() -> void: back.emit())
	col.add_child(leave)
	_buttons = [quick, private, go]
	return col


func _build_ranked() -> Control:
	var p := UiKit.panel(UiKit.box(UiKit.INK, 12, 14, 9))
	p.visible = false
	var line := UiKit.row(14)
	_rank_badges.append(RankBadge.new(46.0))
	line.add_child(_rank_badges[0])
	var words := UiKit.column(0)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	_rank_title = UiKit.label("", 19, 700)
	_rank_text = UiKit.label("", 14, 540, UiKit.MUTED)
	words.add_child(_rank_title)
	words.add_child(_rank_text)
	line.add_child(words)
	_ranked_button = UiKit.button("Ranked match", false, 18)
	_ranked_button.size_flags_vertical = SIZE_SHRINK_CENTER
	_ranked_button.tooltip_text = "Against players of similar skill, without bots. The result changes your rank"
	_ranked_button.pressed.connect(func() -> void:
		_keep_name()
		show_queue({})
		enter_ranked.emit(_name.text))
	line.add_child(_ranked_button)
	p.add_child(line)
	return p


func _build_queue() -> Control:
	var col := UiKit.column(14)
	var head := UiKit.row(16)
	_rank_badges.append(RankBadge.new(60.0))
	head.add_child(_rank_badges[1])
	var words := UiKit.column(0)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.add_child(UiKit.label("Looking for a ranked match", 26, 720))
	words.add_child(UiKit.label("Players of similar skill, no bots, the same park and light for all", 15, 480, UiKit.MUTED))
	head.add_child(words)
	_waited = UiKit.label("", 34, 720)
	head.add_child(_waited)
	col.add_child(head)
	_looking = UiKit.label("", 18, 600)
	_needed = UiKit.label("", 15, 480, UiKit.MUTED)
	for l: Label in [_looking, _needed]:
		l.custom_minimum_size = Vector2(WIDTH, 26 if l == _looking else 66)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(l)
	var stop := UiKit.button("Stop looking", false, 17)
	stop.size_flags_horizontal = SIZE_SHRINK_BEGIN
	stop.pressed.connect(func() -> void: back.emit())
	col.add_child(stop)
	return col


## What the server knows about this player, see Ranks.profile.
func show_rank(profile: Dictionary) -> void:
	_ranked.visible = profile.get("offered", false)
	if not _ranked.visible:
		return
	var player: Dictionary = profile.player if profile.get("player") else {"points": null, "games": 0}
	_rank_points = Rank.points_of(player)
	for b in _rank_badges:
		b.points = _rank_points
	_rank_title.text = Rank.title(_rank_points)
	_rank_title.add_theme_color_override("font_color", Rank.color(_rank_points) if _rank_points >= 0 else UiKit.TEXT)
	_rank_text.text = Rank.progress(_rank_points) if _rank_points >= 0 else "Placement matches: %d/%d" % [int(player.games), int(profile.placements)]


## How the search goes; {} before the server has said anything.
func show_queue(m: Dictionary) -> void:
	var fresh := not visible or not _queue.visible
	visible = true
	_state = {}
	_entry.visible = false
	_room.visible = false
	_queue.visible = true
	_seen = m
	_seen_at = Time.get_ticks_msec()
	_needed.text = ""
	if m.get("busy", false):
		_looking.text = "Your last match is still running"
		_needed.text = "You left it, so you wait here until it is over. Then the search begins."
	elif m.get("away", false):
		_looking.text = "The server for ranked play does not answer"
		_needed.text = "Still trying."
	elif m.get("t", "") == "cancelled" or m.get("cancelled", false):
		_looking.text = "Somebody did not arrive, so the match was called off"
		_needed.text = "Nobody's rank has changed. Looking again."
	elif not m.has("looking"):
		_looking.text = "Connecting"
	else:
		var others := int(m.looking) - 1
		var near := int(m.near) - 1
		_looking.text = "Nobody else is looking right now" if others == 0 else ("%s looking, %s" % ["1 other is" if others == 1 else "%d others are" % others, ("not close to your skill yet" if others == 1 else "none of them close to your skill yet") if near == 0 else "close to your skill" if others == 1 else "%s of them close to your skill" % ("all" if near == others else str(near))])
		_needed.text = "It takes %d players of similar skill." % int(m.need) + ("" if m.need <= 3 else " The longer it takes, the fewer are needed, but never fewer than 3.")
		if m.waited >= 120.0:
			_needed.text += " Few people are looking right now, so this can take a long time. A quick match starts at once, also with bots."
	tick(0.0)
	if fresh:
		(_queue.get_child(-1) as Button).grab_focus.call_deferred()


func _build_room() -> Control:
	var col := UiKit.column(14)
	var head := UiKit.row(16)
	var left := UiKit.column(2)
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	_title = UiKit.label("Private match", 26, 720)
	left.add_child(_title)
	_mode = UiKit.label("", 15, 480, UiKit.MUTED)
	left.add_child(_mode)
	head.add_child(left)
	_letters = UiKit.label("", 40, 780, UiKit.AMBER)
	head.add_child(_letters)
	var copy := UiKit.button("Copy invite", false, 15)
	copy.size_flags_vertical = SIZE_SHRINK_CENTER
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(invite(_state.get("code", "")))
		copy.text = "Copied"
		await get_tree().create_timer(1.6).timeout
		copy.text = "Copy invite")
	head.add_child(copy)
	_copy = copy
	col.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	for i in 8:
		var box := UiKit.panel(UiKit.box(UiKit.INK, 12, 8, 6))
		box.size_flags_horizontal = SIZE_EXPAND_FILL
		box.custom_minimum_size.y = 52
		var r := UiKit.row(11)
		var pic := _portraits.framed(i, 40.0)
		r.add_child(pic)
		var who := UiKit.label("", 17, 620)
		who.size_flags_horizontal = SIZE_EXPAND_FILL
		who.clip_text = true
		who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		who.mouse_filter = MOUSE_FILTER_STOP # for the tooltip
		var names := UiKit.column(-1)
		names.size_flags_horizontal = SIZE_EXPAND_FILL
		names.alignment = BoxContainer.ALIGNMENT_CENTER
		names.add_child(who)
		var rank := UiKit.label("", 13, 600)
		names.add_child(rank)
		r.add_child(names)
		var note := UiKit.label("", 14, 580, UiKit.MUTED)
		r.add_child(note)
		var out := UiKit.button("×", false, 17)
		out.custom_minimum_size = Vector2(44, 38)
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			var tight: StyleBoxFlat = out.get_theme_stylebox(state).duplicate()
			tight.set_content_margin_all(4)
			out.add_theme_stylebox_override(state, tight)
		out.size_flags_vertical = SIZE_SHRINK_CENTER
		out.pressed.connect(func() -> void: drop_bot.emit(i))
		r.add_child(out)
		box.add_child(r)
		grid.add_child(box)
		_slots.append({"box": box, "pic": pic, "name": who, "rank": rank, "note": note, "out": out})
	col.add_child(grid)
	_invite_row = UiKit.row(10)
	var ask := UiKit.label("Add a bot", 16, 560)
	ask.size_flags_horizontal = SIZE_EXPAND_FILL
	_invite_row.add_child(ask)
	for tier: String in BotPersonality.tiers():
		var b := UiKit.button(BotPersonality.file().tiers[tier].title, false, 15)
		b.tooltip_text = BotPersonality.file().tiers[tier].about
		b.add_theme_color_override("font_color", UiKit.TIERS[tier])
		b.pressed.connect(func() -> void: add_bot.emit(tier))
		_invite_row.add_child(b)
	col.add_child(_invite_row)
	var about := UiKit.row(12)
	about.custom_minimum_size.y = 40
	_theme = UiKit.label("", 16, 560)
	_theme.size_flags_horizontal = SIZE_EXPAND_FILL
	about.add_child(_theme)
	_theme_button = UiKit.button("Choose the theme", false, 15)
	_theme_button.pressed.connect(func() -> void: theme_wanted.emit())
	about.add_child(_theme_button)
	col.add_child(about)
	_status = UiKit.label("", 16, 560)
	_status.custom_minimum_size.y = 24
	col.add_child(_status)
	var foot := UiKit.row(12)
	_ready_button = UiKit.button("I am ready", true, 18)
	_ready_button.size_flags_horizontal = SIZE_EXPAND_FILL
	_ready_button.pressed.connect(func() -> void: ready_pressed.emit(not _mine().get("ready", false)))
	foot.add_child(_ready_button)
	_start = UiKit.button("Start now", false, 16)
	_start.tooltip_text = "Start without waiting for everybody to be ready"
	_start.pressed.connect(func() -> void: start_pressed.emit())
	foot.add_child(_start)
	var leave := UiKit.button("Leave", false, 16)
	leave.pressed.connect(func() -> void: back.emit())
	foot.add_child(leave)
	col.add_child(foot)
	return col


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


static func invite(code: String) -> String:
	var home: Variant = JavaScriptBridge.eval("location.origin + location.pathname") if OS.has_feature("web") else null
	return "%s?join=%s" % [home if home is String else NetClient.SITE.replace("wss", "https").trim_suffix("api/play"), code]


## The code in the page's address, when somebody opened an invite.
static func invited_to() -> String:
	if not OS.has_feature("web"):
		return ""
	var code: Variant = JavaScriptBridge.eval("(new URLSearchParams(location.search).get('join') || '').toUpperCase().replace(/[^A-Z]/g, '').slice(0, 4)")
	return code if code is String and code.length() == 4 else ""


func _keep_name() -> void:
	Settings.player_name = _name.text.strip_edges()
	Settings.save()


func _go(code: String) -> void:
	_keep_name()
	_error.add_theme_color_override("font_color", UiKit.MUTED)
	_error.text = "Looking for the match" if code.length() == 4 else "Connecting"
	for b in _buttons:
		b.disabled = true
	enter.emit(code, _name.text)


func _join() -> void:
	if _code.text.length() == 4:
		_go(_code.text)
	else:
		fail("A code has four letters")


func fail(why: String) -> void:
	_error.add_theme_color_override("font_color", UiKit.AMBER)
	_error.text = why
	for b in _buttons:
		b.disabled = false


## With a room: show it. Without: ask where to go.
func open(room: Dictionary, me: String, code := "") -> void:
	var fresh := not visible or room.is_empty() != _state.is_empty()
	visible = true
	_state = room
	_me = me
	_entry.visible = room.is_empty()
	_room.visible = not room.is_empty()
	_queue.visible = false
	if room.is_empty():
		fail("")
		if code != "":
			_code.text = code
		if fresh:
			(_name if _name.text == "" else _buttons[2 if code != "" else 0]).grab_focus.call_deferred()
		return
	var c := MatchConfig.named(room.mode)
	var ranked: bool = room.has("guests")
	_title.text = "Ranked match" if ranked else "Quick match" if room.open else "Private match"
	for part: Control in [_letters, _copy, _theme.get_parent(), _ready_button, _start]:
		part.visible = not ranked # nobody has a say in a ranked match
	_letters.text = room.code
	if fresh:
		_portraits.draw()
	_mode.text = "Evergreen Park · %s · %s photography, %s editing" % [c.title, MatchConfig.clock_text(c.photo_seconds), MatchConfig.clock_text(c.edit_seconds)]
	for i in 8:
		var s := _slots[i]
		var who: Dictionary = {}
		for p: Dictionary in room.players:
			if int(p.slot) == i:
				who = p
		s.box.visible = not ranked or i < int(room.guests)
		s.pic.modulate.a = 0.25 if who.is_empty() else 1.0
		s.box.modulate.a = 0.5 if who.is_empty() else 1.0
		s.name.text = ("On the way" if ranked else "Free place") if who.is_empty() else OnlineMatch.named(who) + ("  (you)" if who.id == me else "")
		s.name.tooltip_text = "" if who.is_empty() else s.name.text
		s.name.add_theme_color_override("font_color", UiKit.MUTED if who.is_empty() else UiKit.TEXT)
		var note: Array = ["", UiKit.MUTED]
		s.out.visible = who.has("bot") and room.host == me and not room.open and room.phase == "lobby"
		if who.has("bot"):
			note = [BotPersonality.file().tiers[who.bot.tier].title, UiKit.TIERS[who.bot.tier]]
			s.out.tooltip_text = "Send %s away" % who.name
		elif not who.is_empty():
			note = ["Coming back", UiKit.AMBER] if not who.on else (["Playing", UiKit.MUTED] if room.phase != "lobby" and who.in else (["Ready", UiKit.GREEN] if who.ready else ["Host", UiKit.MUTED] if who.id == room.host else ["", UiKit.MUTED]))
		s.rank.visible = ranked and not who.is_empty()
		if s.rank.visible:
			s.rank.text = Rank.title(Rank.points_of(who))
			s.rank.add_theme_color_override("font_color", Rank.color(Rank.points_of(who)))
			if who.on:
				note = ["", UiKit.MUTED]
		s.note.text = note[0]
		s.note.add_theme_color_override("font_color", note[1])
	_invite_row.visible = room.host == me and not room.open and not ranked and room.phase == "lobby" and room.players.size() < 8
	var here := _here()
	if here > _heard and not fresh:
		Sfx.play("select", -6.0)
	_heard = here
	var waiting: bool = room.phase != "lobby"
	var ready_now: bool = _mine().get("ready", false)
	_ready_button.text = "Wait, not ready" if ready_now else "I am ready"
	_ready_button.disabled = waiting
	var wish := MatchTheme.named(room.wish)
	_theme.text = "Theme: %s" % (wish.title if wish else "a surprise")
	_theme_button.visible = room.host == me and not room.open and not waiting and not ranked
	_start.visible = room.host == me and not waiting and not ranked
	_start.disabled = here < 2
	if fresh:
		_ready_button.grab_focus.call_deferred()


func _since() -> float:
	return _seen.waited + (Time.get_ticks_msec() - _seen_at) / 1000.0 * NetClient.speed


func _here() -> int:
	return _state.get("players", []).filter(func(p: Dictionary) -> bool: return p.on).size()


func _people() -> int:
	return _state.get("players", []).filter(func(p: Dictionary) -> bool: return p.on and not p.has("bot")).size()


func _mine() -> Dictionary:
	for p: Dictionary in _state.get("players", []):
		if p.id == _me:
			return p
	return {}


## `now` is the server's clock.
func tick(now: float) -> void:
	if _queue.visible:
		_waited.visible = _seen.has("waited")
		if _waited.visible: # counts on between two messages
			_waited.text = "%d:%02d" % [int(_since()) / 60, int(_since()) % 60]
	if _state.is_empty():
		return
	var text := ""
	if _state.has("guests"):
		var missing := int(_state.guests) - _here()
		text = "Starts in %d" % maxi(ceili(_state.auto - now), 0) if _state.auto > 0.0 else "Waiting for %d more" % missing
	elif _state.phase != "lobby":
		var c := MatchConfig.named(_state.mode)
		var left: float = _state.start + c.countdown + c.photo_seconds + c.edit_seconds - now
		text = "A match is running. You play in the next one, in about %s" % MatchConfig.clock_text(maxf(left, 0.0) + 5.0)
	elif _here() < 2:
		var fill: float = _state.get("fill", 0.0)
		text = ("Looking for players. Bots join in %d if nobody comes" % maxi(ceili(fill - now), 0) if fill > 0.0 else "Waiting for a second player") if _state.open else "Give your friends the code %s, or send them the invite" % _state.code
	elif _state.open and _people() == 1:
		text = ("Nobody else is here right now. Starts with bots in %d" % maxi(ceili(_state.auto - now), 0)) if _state.auto > 0.0 else "Press ready for another round. Bots make room when somebody joins"
	elif _state.auto > 0.0:
		text = "Starts in %d, or as soon as everybody is ready" % maxi(ceili(_state.auto - now), 0)
	else:
		text = "Starts as soon as everybody is ready"
	_status.text = text


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		back.emit()
		get_viewport().set_input_as_handled()
