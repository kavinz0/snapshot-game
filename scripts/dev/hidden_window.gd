extends Node
## macOS stops drawing a window that is covered or on another desktop, and a photo waits for a drawn
## frame. Tests and developer tools add this node, so they draw either way.


func _init() -> void:
	process_priority = 1000
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if not DisplayServer.window_can_draw():
		RenderingServer.force_draw(false, delta)
