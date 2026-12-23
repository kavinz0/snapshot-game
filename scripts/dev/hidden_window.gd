extends Node
## macOS stops drawing a window that is covered or on another desktop, and a photo waits for a drawn
## frame. Tests and developer tools add this node, so they draw either way.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Between two frames, as for a visible window. Within a frame the new positions of moving things
	# have not reached the renderer yet, and a photo would show them where they were before.
	get_tree().process_frame.connect(func() -> void:
		if not DisplayServer.window_can_draw():
			RenderingServer.force_draw(false, get_process_delta_time()))
