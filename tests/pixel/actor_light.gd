extends Node
# The player at a few spots (tiers: meadow, cave under the shaft, by a brazier, dark corner),
# a frame each: al_<k>.png. OUT=dir.
func _ready() -> void:
	for i in 300:
		await get_tree().process_frame
	var p = ZoneManager.player
	var k := 0
	for spot in [Vector3(0, 2.7, 0), Vector3(3.2, -9.4, 5.0), Vector3(2.4, -9.4, 8.2), Vector3(-3.0, -9.4, 0.0)]:
		p.teleport(Transform3D(Basis.IDENTITY, spot))
		for i in 120:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT").path_join("al_%d.png" % k))
		print("AL ", k, " ", p.global_position.snapped(Vector3.ONE * 0.1), " under ", RenderScale.under_amount)
		k += 1
	get_tree().quit()
