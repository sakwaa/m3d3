extends Node
# A long fall (dropped from HEIGHT m, default 12, a cushioned landing) for a close-up video of the
# flail: every 2nd physics frame -> v_####.png plus the player's screen spot / state (OUT/pos.txt).
var out := ""
var n := 0
var log_f: FileAccess
func _go(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
		if i % 2 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("v_%04d.png" % n))
			var vp := get_viewport().get_visible_rect().size
			var p = ZoneManager.player
			var sp := get_viewport().get_camera_3d().unproject_position(p.global_position + Vector3.UP * 0.9)
			log_f.store_line("%f %f long_fall vy %.2f y %.2f %s %s" % [sp.x / vp.x, sp.y / vp.y, p.velocity.y, p.global_position.y, p.machine(&"Locomotion").current.name, p._anim.current_animation])
			n += 1
func _ready() -> void:
	out = OS.get_environment("OUT")
	log_f = FileAccess.open(out.path_join("pos.txt"), FileAccess.WRITE)
	for i in 300:
		await get_tree().process_frame
	var hgt := float(OS.get_environment("HEIGHT")) if OS.get_environment("HEIGHT") != "" else 12.0
	var p = ZoneManager.player
	p.cushion_landing = true
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(-3.0, 1.1 + hgt, -5.2)))
	await _go(110)
	log_f.close()
	get_tree().quit()
