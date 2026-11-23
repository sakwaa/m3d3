extends Node
# Jumps for a close-up video: standing, running (landing into the run), walking - every 2nd physics
# frame -> v_####.png plus the player's screen spot / state (OUT/pos.txt).
var out := ""
var n := 0
var log_f: FileAccess
var label := ""
func _move(s: float) -> void:
	Input.action_release(&"move_left")
	if s > 0.0:
		Input.action_press(&"move_left", s)
func _jump() -> void:
	Input.action_press(&"jump")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(&"jump")
func _go(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
		if i % 2 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("v_%04d.png" % n))
			var vp := get_viewport().get_visible_rect().size
			var p = ZoneManager.player
			var sp := get_viewport().get_camera_3d().unproject_position(p.global_position + Vector3.UP * 0.9)
			log_f.store_line("%f %f %s vy %.2f v %.2f %s %s" % [sp.x / vp.x, sp.y / vp.y, label, p.velocity.y, Vector2(p.velocity.x, p.velocity.z).length(), p.machine(&"Locomotion").current.name, p._anim.current_animation])
			n += 1
func _ready() -> void:
	out = OS.get_environment("OUT")
	log_f = FileAccess.open(out.path_join("pos.txt"), FileAccess.WRITE)
	for i in 300:
		await get_tree().process_frame
	ZoneManager.player.teleport(Transform3D(Basis.IDENTITY, Vector3(-3.0, 1.1, -5.2)))
	for i in 60:
		await get_tree().process_frame
	label = "standing_jump"
	await _go(8)
	_jump()
	await _go(60)
	label = "running_jump"
	ZoneManager.player.teleport(Transform3D(Basis.IDENTITY, Vector3(2.0, 1.1, -5.2)))
	_move(1.0)
	await _go(40)
	_jump()
	await _go(50)
	_move(0.0)
	await _go(30)
	label = "walking_jump"
	ZoneManager.player.teleport(Transform3D(Basis.IDENTITY, Vector3(-1.0, 1.1, -5.2)))
	_move(0.35)
	await _go(40)
	_jump()
	await _go(60)
	_move(0.0)
	await _go(20)
	log_f.close()
	get_tree().quit()
