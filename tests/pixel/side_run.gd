extends Node
# Runs the player side-on across the view (camera left / right), frames r_##.png every 4.
func _ready() -> void:
	for i in 300:
		await get_tree().process_frame
	var p = ZoneManager.player
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(4, 2.6, -6)))
	for i in 40:
		await get_tree().process_frame
	Input.action_press(&"move_left")
	for i in 64:
		await get_tree().process_frame
		if i >= 24 and i % 4 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT").path_join("r_%02d.png" % (i / 4)))
	get_tree().quit()
