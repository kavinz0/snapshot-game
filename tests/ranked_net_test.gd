extends "res://tests/net_test.gd"
## One player of a real ranked match, played by the bot: finds the others through the queue, plays,
## and sees what became of the rank. tools/ranked_net_test.mjs starts several of these.
## Roles: ana and ben play and look for a second match, drop loses the line for a while in the middle,
## leave goes away during photography and tries to get into another match at once.


func _enter() -> void:
	var lobby := main.online.lobby
	net.message.connect(func(m: Dictionary) -> void:
		if m.t == "queue" and lobby._queue.visible:
			var says := lobby._looking.text
			if report.queue.is_empty() or report.queue[-1] != says:
				report.queue.append(says))
	report.queue = []
	main.open_online()
	lobby._name.text = role.capitalize()
	await _wait_for(func() -> bool: return lobby._ranked.visible, 10.0)
	report.before = [lobby._rank_title.text, lobby._rank_text.text]
	lobby._ranked_button.pressed.emit()


func _play() -> void:
	var P := MatchDirector.Phase
	await _enter()
	if not await _wait_for(func() -> bool: return net.online and net.room.has("guests")):
		return
	report.room = [main.online.lobby._title.text, main.online.lobby._slots[net.slot].rank.text]
	if not await _wait_for(func() -> bool: return main.director.phase == P.PHOTOGRAPHY):
		return
	report.slot = net.slot
	report.seed = main.round_state.seed_value
	report.mode = main.director.config.id
	report.code = Settings.rank_code
	report.bots = net.room.players.any(func(p: Dictionary) -> bool: return p.has("bot"))
	if role == "leave":
		await _wait_for(func() -> bool: return main.director.since_start() > 15.0)
		main.pause.open(true, true, main.online.is_ranked())
		report.warned = main.pause._leave.text
		main.pause.quit_to_title.emit()
		await get_tree().process_frame
		report.queue.clear()
		main.open_online()
		main.online.lobby._ranked_button.pressed.emit()
		await _wait_for(func() -> bool: return not report.queue.is_empty() and "still running" in report.queue[-1], 20.0)
		await _wait_for(func() -> bool: return "still running" not in report.queue[-1], 90.0)
		report.profile = main.ranks.profile
		main.ranks.look()
		await main.ranks.changed
		report.profile = main.ranks.profile
		return
	var list := main.round_state.objectives.duplicate()
	for o in list:
		for attempt in 3:
			if main.director.left() < 6.0 or main.director.phase != P.PHOTOGRAPHY or o.done() or await _go_and_take(o):
				break
	await _wait_for(func() -> bool: return main.director.phase == P.EDITING)
	_tracking = false
	await _edit()
	main.submit()
	if not await _wait_for(func() -> bool: return main.online.ranking.has("list") and main.director.phase == P.REVIEW, 90.0):
		return
	report.ranking = main.online.ranking.list
	report.rated = main.online.ranking.rated
	var board := main.online.board
	await _wait_for(func() -> bool: return not main.online.rank_news.is_empty(), 30.0)
	await _wait_for(func() -> bool: return not main.results.revealing())
	main.results._match_button.pressed.emit()
	await _wait_for(func() -> bool: return board.visible, 5.0)
	report.news = main.online.rank_news
	report.says = [board._rank.visible, board._rank_title.text, board._main_button.text]
	report.left = board._lines.size()
	await _wait_for(func() -> bool: return main.ranks.profile.get("player") != null, 10.0)
	report.profile = main.ranks.profile
	report.queue.clear()
	board.to_lobby.emit()
	await _wait_for(func() -> bool: return not report.queue.is_empty(), 15.0)
	report.again = main.online.lobby._queue.visible and main.director.phase == P.TITLE
	if role == "ana": # and somebody who does not want to be remembered
		main.online.net.leave()
		main.pause.open(false)
		main.pause._rank.button.pressed.emit()
		main.pause._rank.button.pressed.emit()
		await main.ranks.gone
		report.deleted = [main.pause._rank.text.text, Settings.rank_code]
