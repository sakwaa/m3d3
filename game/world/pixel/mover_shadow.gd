class_name MoverShadow
extends Node3D
## Moving things' shadows in a pixel room (PixelRoomView.mover_shadows): a small orthographic
## camera looking down the room's sun renders only what moves - actors, animals, the rotor's
## sails (CASTERS: the default layers and PixelRoomView.MOVER_LAYER; never the room itself) - and
## its compositor effect copies the depth as distance along the sun into a texture. The room's
## surfaces read it (pixel_surface: the globals n64_mover_depth / n64_mover_view / n64_mover_info)
## and lose their direct sunlight where something moving is nearer the sun. It follows the view
## (on its own texel grid: no crawling edges), held at the pixel art's frame steps.

const CASTERS := 1 | (1 << 1) | (1 << 14)
## Texels across; metres the map covers round the view; how far up the sun the camera stands.
const SIZE := 2048  # (2 cm texels over COVER: thin legs keep their shadow - was 1024)
const COVER := 40.0
const BACK := 60.0
## Metres a surface may sit behind a mover's depth and still count as lit (no self-shadow acne).
const BIAS := 0.2

var sun := Vector3(0.5, 1.0, 0.3)
var _vp: SubViewport
var _cam: Camera3D
var _tex: Texture2DRD
var _effect: MoverDepthEffect


func _ready() -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		return
	var fmt := RDTextureFormat.new()
	fmt.format = RenderingDevice.DATA_FORMAT_R32_SFLOAT
	fmt.width = SIZE
	fmt.height = SIZE
	fmt.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
	var rid := rd.texture_create(fmt, RDTextureView.new())
	_tex = Texture2DRD.new()
	_tex.texture_rd_rid = rid
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.scaling_3d_scale = 1.0
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.transparent_bg = true
	# (only its depth is read: drawn unshaded - lit, 4 M pixels under the town's lamps cost
	# ~1.4 ms a frame for nothing)
	_vp.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
	_vp.positional_shadow_atlas_size = 0
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = COVER
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.near = 0.05
	_cam.far = BACK * 2.0
	_cam.cull_mask = CASTERS
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.environment = Environment.new()  # (none of the world's: no fog, no grade)
	_effect = MoverDepthEffect.new()
	_effect.target = rid
	_effect.near = _cam.near
	_effect.far = _cam.far
	var comp := Compositor.new()
	comp.compositor_effects = [_effect]
	_cam.compositor = comp
	_vp.add_child(_cam)
	add_child(_vp)
	RenderingServer.global_shader_parameter_set(&"n64_mover_depth", _tex)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"n64_mover_info", Vector4(COVER, BACK * 2.0, 0.0, BIAS))


func _process(_delta: float) -> void:
	var main := get_viewport().get_camera_3d()
	if _cam == null or main == null:
		return
	var to_sun := sun.normalized()
	var up := Vector3.UP if absf(to_sun.y) < 0.99 else Vector3.FORWARD
	var b := Basis.looking_at(-to_sun, up)
	# (the view's middle, on the sun camera's texel grid across its face: shadow edges don't
	# crawl as the view moves)
	# (the middle of what's seen: where the view's centre ray meets the ground at the player's
	# height - the pixel camera itself stands well off along its view)
	var zm := get_tree().root.get_node_or_null(^"ZoneManager")
	var pl: Node3D = zm.get(&"player") if zm else null
	var gy := pl.global_position.y if pl else 0.0
	var fwd := -main.global_basis.z
	var focus := main.global_position
	if absf(fwd.y) > 0.01:
		focus = main.global_position + fwd * ((gy - main.global_position.y) / fwd.y)
	var texel := COVER / float(SIZE)
	var lx := focus.dot(b.x)
	var ly := focus.dot(b.y)
	focus += b.x * (roundf(lx / texel) * texel - lx) + b.y * (roundf(ly / texel) * texel - ly)
	_cam.global_transform = Transform3D(b, focus + to_sun * BACK)
	var view := Projection(_cam.global_transform.affine_inverse())
	RenderingServer.global_shader_parameter_set(&"n64_mover_view", view)
	RenderingServer.global_shader_parameter_set(&"n64_mover_info", Vector4(COVER, BACK * 2.0, 1.0, BIAS))
