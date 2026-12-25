class_name Entries
extends Node
## Deletes what this player entered for judging. Apart from OnlineMatch, because it has to work from
## the main menu, before any park or match is loaded.

signal gone(done: bool)

var url := "http" + NetClient.default_url().trim_prefix("ws")


func _init() -> void:
	process_mode = PROCESS_MODE_ALWAYS # the settings can be open while the game is paused


func forget() -> void:
	NetClient.ask(self, url, {"forget": Settings.entry_code}, func(status: int, _m: Dictionary) -> void:
		if status == 200:
			Settings.forget_entries()
		gone.emit(status == 200))
