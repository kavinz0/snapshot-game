class_name Portraits
extends SubViewport
## Head and shoulders of the eight photographers, drawn once from the same model that runs through
## the park. Put it into a screen, then ask for a picture per place in the match.

const SIDE := 96

var _row := Node3D.new()


func _init() -> void:
	size = Vector2i(SIDE * 8, SIDE)
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = UPDATE_DISABLED


func _ready() -> void:
	add_child(_row)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = 0.62
	cam.position = Vector3(0, 1.59, 4)
	_row.add_child(cam)
	var soft := Image.create(1, 1, false, Image.FORMAT_RGB8)
	soft.fill(Color(0.35, 1.0, 0.0)) # little sun, much sky
	var light := ImageTexture.create_from_image(soft)
	for i in 8:
		var m := MeshInstance3D.new()
		m.mesh = load(EvergreenPark.DIR + "meshes/photographer.res")
		m.material_override = RemotePlayer.cloth(i, light)
		m.position.x = (i - 3.5) * cam.size
		m.rotation.y = PI - 0.4
		_row.add_child(m)


## Call it when the pictures come into view; the park's light is known by then.
func draw() -> void:
	# Seen from the side the sun is on, so nobody is only an outline.
	_row.rotation.y = atan2(Atmosphere.sun_toward.x, Atmosphere.sun_toward.z)
	render_target_update_mode = UPDATE_ONCE


## A small framed picture for one place. The frame has the player's color.
func framed(slot: int, side: float) -> PanelContainer:
	var tint: Color = RemotePlayer.COLORS[slot]
	var frame := UiKit.panel(UiKit.box(tint.darkened(0.45), 8, 2, 2, tint, 2))
	frame.custom_minimum_size = Vector2(side, side)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var cut := AtlasTexture.new()
	cut.atlas = get_texture()
	cut.region = Rect2(slot * SIDE, 0, SIDE, SIDE)
	var pic := TextureRect.new()
	pic.texture = cut
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)
	return frame
