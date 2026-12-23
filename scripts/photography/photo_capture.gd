class_name PhotoCapture
extends Node
## Develops photographs. Nothing here renders until the shutter is pressed; then one frame is
## drawn at a fixed size and with fixed detail, so a photo is the same picture on every device and
## graphics profile. tests/redraw_test.gd compares them.

const EXTRAS_LAYER := 1 << 2 ## other players, their names and power-ups: in the park, never in photos
const BLUR_LAYER := 1 << 9 ## only the developing camera draws this layer
const VIEW_LAYER := 1 << 10 ## plants as the graphics profile allows them, never in photos
const PHOTO_LAYER := 1 << 11 ## the same plants with the detail of every photo, never in the view
const NOT_IN_VIEW := BLUR_LAYER | PHOTO_LAYER

var _view: SubViewport
var _cam: Camera3D
var _blur_mat: ShaderMaterial


func _ready() -> void:
	_view = SubViewport.new()
	_view.size = Framing.PHOTO_SIZE
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.msaa_3d = Viewport.MSAA_4X
	_view.audio_listener_enable_3d = false
	add_child(_view)
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.near = 0.05
	_cam.far = 1100.0
	_cam.cull_mask = 1
	_view.add_child(_cam)
	_cam.current = true
	var quad := MeshInstance3D.new()
	quad.mesh = QuadMesh.new()
	quad.extra_cull_margin = 16000.0
	quad.layers = BLUR_LAYER
	_cam.cull_mask |= BLUR_LAYER | PHOTO_LAYER
	_blur_mat = ShaderMaterial.new()
	_blur_mat.shader = load("res://shaders/lens.gdshader")
	_blur_mat.render_priority = 100
	_blur_mat.set_shader_parameter("taps", 40)
	quad.material_override = _blur_mat
	_cam.add_child(quad)


## Renders and reads back one photo. Call it while the shutter blackout covers the view.
func expose(pose: Framing.Pose) -> Image:
	_cam.global_transform = pose.xform
	_cam.fov = Framing.photo_fov(pose.zoom)
	_blur_mat.set_shader_parameter("focus", pose.focus)
	_blur_mat.set_shader_parameter("zoom", pose.zoom)
	if pose.flash:
		Atmosphere.flash(pose.xform.origin, 26.0)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if pose.flash:
		Atmosphere.flash(Vector3.ZERO, 0.0)
	var img := _view.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img
