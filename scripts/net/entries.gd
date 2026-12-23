class_name Entries
extends Node
## Deletes what this player entered for judging. Apart from OnlineMatch, because it has to work from
## the main menu, before any park or match is loaded.

signal gone(done: bool)

var url := "http" + NetClient.default_url().trim_prefix("ws") ## the match server also answers plain requests


func _init() -> void:
	process_mode = PROCESS_MODE_ALWAYS # the settings can be open while the game is paused


func forget() -> void:
	var ask := HTTPRequest.new()
	ask.timeout = 10.0
	add_child(ask)
	ask.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
		ask.queue_free()
		_end(result == HTTPRequest.RESULT_SUCCESS and code == 200))
	if ask.request(url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify({"forget": Settings.entry_code})) != OK:
		ask.queue_free()
		_end(false)


func _end(done: bool) -> void:
	if done:
		Settings.forget_entries()
	gone.emit(done)
