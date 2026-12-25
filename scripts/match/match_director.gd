class_name MatchDirector
extends Node
## Runs the phases on one clock. Phases end at a moment in time, not after a number of frames, so
## a slow device never gets a longer round. Time a late frame takes comes off the next phase, and
## each phase is entered once and in order, however late. In multiplayer `follow` hands the clock
## to the server.

signal phase_changed(phase: Phase)
signal second_passed(left: int)

enum Phase { TITLE, THEME, COUNTDOWN, PHOTOGRAPHY, EDITING, SUBMITTED, REVIEW }

var phase := Phase.TITLE
var now := 0.0
var ends_at := INF
var config := MatchConfig.named()
var began := 0.0 ## when this round's countdown started
var extra := 0.0 ## seconds of photography this player added
var follow := Callable() ## returns the server's time while a match is online

var _last_second := -1


func enter(next: Phase, seconds := INF) -> void:
	phase = next
	ends_at = now + seconds
	_last_second = -1
	phase_changed.emit(next)


func left() -> float:
	return maxf(ends_at - now, 0.0)


## `at` is the moment the countdown starts. Online it is the same moment for everyone. `reading`
## shows the theme first: until `at`, or, if that is now, until the player says go().
func start_round(c: MatchConfig, at := now, reading := false) -> void:
	config = c
	began = at
	extra = 0.0
	if reading:
		enter(Phase.THEME, at - now if at > now else INF)
	else:
		enter(Phase.COUNTDOWN, at + c.countdown - now)


func go() -> void:
	if phase == Phase.THEME and ends_at == INF:
		began = now
		enter(Phase.COUNTDOWN, config.countdown)


## Seconds since the countdown began: the one clock that animals and photos use.
func since_start() -> float:
	return now - began


## Seconds until photography or editing ends for everybody, whatever this player has added or
## finished early.
func shared_left(of: Phase) -> float:
	return maxf(config.countdown + config.photo_seconds + (config.edit_seconds if of == Phase.EDITING else 0.0) - since_start(), 0.0)


## More photography for this player alone. It comes out of their editing, so the match ends for
## everybody at the same moment.
func extend(seconds: float) -> void:
	if phase == Phase.PHOTOGRAPHY:
		extra += seconds
		ends_at += seconds


## How long the phase that is running lasts in full.
func full() -> float:
	return config.photo_seconds if phase == Phase.PHOTOGRAPHY else config.edit_seconds


func _process(delta: float) -> void:
	now = maxf(now, follow.call()) if follow.is_valid() else now + delta # never backwards
	if ends_at == INF:
		return
	var s := ceili(left())
	if s != _last_second:
		_last_second = s
		second_passed.emit(s)
	if now >= ends_at:
		var late := now - ends_at
		match phase:
			Phase.THEME: enter(Phase.COUNTDOWN, config.countdown - late)
			Phase.COUNTDOWN: enter(Phase.PHOTOGRAPHY, config.photo_seconds - late)
			Phase.PHOTOGRAPHY: enter(Phase.EDITING, config.edit_seconds - late - extra)
			Phase.EDITING: enter(Phase.SUBMITTED, RoundRules.SUBMITTED_SECONDS)
			Phase.SUBMITTED: enter(Phase.REVIEW)
