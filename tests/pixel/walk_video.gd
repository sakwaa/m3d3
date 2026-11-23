extends Node
# The analog gait: walking right (side-on) at increasing stick strengths, light push to full -
# every 2nd physics frame -> v_####.png plus the player's screen spot / gait (OUT/pos.txt).
# STRENGTHS="0.3,0.5" overrides the pushes; FRAMES each (default 80).
var out := ""
var n := 0
var log_f: FileAccess
func _press(a: StringName, s: float) -> void:
	for x in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
		Input.action_release(x)
	if s > 0.0:
		Input.action_press(a, s)
func _go(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
		if i % 2 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("v_%04d.png" % n))
			var vp := get_viewport().get_visible_rect().size
			var p = ZoneManager.player
			var sp := get_viewport().get_camera_3d().unproject_position(p.global_position + Vector3.UP * 0.9)
			var ap: AnimationPlayer = p._anim
			log_f.store_line("%f %f m %.2f v %.2f gait %.2f rate %.2f %s %s ph %.3f" % [sp.x / vp.x, sp.y / vp.y, p.intent.move.length(), Vector2(p.velocity.x, p.velocity.z).length(), p.gait, ap.speed_scale, p.machine(&"Locomotion").current.name, ap.current_animation, fposmod(ap.current_animation_position / maxf(ap.current_animation_length, 0.01), 1.0)])
			n += 1
func _ready() -> void:
	out = OS.get_environment("OUT")
	log_f = FileAccess.open(out.path_join("pos.txt"), FileAccess.WRITE)
	for i in 300:
		await get_tree().process_frame
	ZoneManager.player.teleport(Transform3D(Basis.IDENTITY, Vector3(-3.0, 1.1, -5.2)))
	for i in 60:
		await get_tree().process_frame
	var frames := int(OS.get_environment("FRAMES")) if OS.get_environment("FRAMES") != "" else 80
	var ss := OS.get_environment("STRENGTHS")
	var strengths := [0.3, 0.45, 0.6, 0.75, 1.0]
	if ss != "":
		strengths = Array(ss.split(",")).map(func(x): return float(x))
	await _go(6)
	for s in strengths:
		_press(&"move_right", s)
		await _go(frames)
	_press(&"move_right", 0.0)
	await _go(30)
	log_f.close()
	get_tree().quit()
