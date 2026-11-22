extends Node
# Run, turn and reverse, saving frames around the turn and the skid (p_##.png), cropped later.
var out := ""
var n := 0
func _press(a: Array) -> void:
	for x in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
		Input.action_release(x)
	for x in a:
		Input.action_press(x)
func _go(frames: int, save: bool) -> void:
	for i in frames:
		await get_tree().physics_frame
		if save and i % 2 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("p_%02d.png" % n))
			var mp = ZoneManager.player.find_children("MotionPose", "", true, false)
			var sp: Vector2 = get_viewport().get_camera_3d().unproject_position(ZoneManager.player.global_position + Vector3.UP * 0.9)
			print("POSE ", n, " vp ", get_viewport().get_visible_rect().size, " at ", sp.round(), " skid ", ZoneManager.player.get(&"_skidding"), " roll ", snappedf(ZoneManager.player.get(&"_turn_roll"), 0.01), " mp ", mp.size())
			n += 1
func _ready() -> void:
	out = OS.get_environment("OUT")
	for i in 300:
		await get_tree().process_frame
	ZoneManager.player.teleport(Transform3D(Basis.IDENTITY, Vector3(3, 2.6, -7)))
	for i in 60:
		await get_tree().process_frame
	_press([&"move_right"])
	await _go(60, false)
	_press([&"move_forward"])
	await _go(12, true)
	await _go(40, false)
	_press([&"move_right"])
	await _go(50, false)
	_press([&"move_left"])
	await _go(16, true)
	get_tree().quit()
