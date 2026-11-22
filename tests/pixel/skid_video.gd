extends Node
# Skids and a turn for a close-up video: every 2nd physics frame -> v_####.png plus the player's
# screen spot (OUT/pos.txt) for cropping.
var out := ""
var n := 0
var log_f: FileAccess
func _press(a: Array) -> void:
	for x in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
		Input.action_release(x)
	for x in a:
		Input.action_press(x)
func _go(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
		if i % 2 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("v_%04d.png" % n))
			var vp := get_viewport().get_visible_rect().size
			var sp := get_viewport().get_camera_3d().unproject_position(ZoneManager.player.global_position + Vector3.UP * 0.9)
			var p = ZoneManager.player
			log_f.store_line("%f %f %f %f %s" % [sp.x / vp.x, sp.y / vp.y, atan2(p.facing.x, p.facing.z), Vector2(p.velocity.x, p.velocity.z).length(), str(p.get(&"_skidding"))])
			n += 1
func _ready() -> void:
	out = OS.get_environment("OUT")
	log_f = FileAccess.open(out.path_join("pos.txt"), FileAccess.WRITE)
	for i in 300:
		await get_tree().process_frame
	ZoneManager.player.teleport(Transform3D(Basis.IDENTITY, Vector3(5, 2.6, -8)))
	for i in 60:
		await get_tree().process_frame
	await _go(10)
	_press([&"move_right"]); await _go(50)
	_press([&"move_left"]); await _go(60)     # skid, run back
	_press([&"move_right"]); await _go(60)    # skid, run back
	_press([&"move_forward"]); await _go(40)  # turn
	_press([]); await _go(30)                 # slide to a stop
	log_f.close()
	get_tree().quit()
