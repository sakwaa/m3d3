extends Node
# Climbs the tiers shaft ladder from the bottom, saving frames every 6 (c_##.png). OUT=dir.
func _ready() -> void:
	var out := OS.get_environment("OUT")
	for i in 300:
		await get_tree().process_frame
	var p = ZoneManager.player
	var down := OS.get_environment("DOWN") != ""
	# (DOWN=1: from part way up, climbing down)
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(4.0, -9.45, 6.3)))
	for i in 60:
		await get_tree().process_frame
	var ll: Node = null
	for n in p.find_children("*", "", true, false):
		if n is LocoLadder:
			ll = n
	print("CLIMB mount ", ll.try_mount(Vector3(0, 0, 1)))
	for i in 40:
		await get_tree().process_frame
	if down:
		Input.action_press(&"move_forward")
		for i in 240:
			await get_tree().process_frame
		Input.action_release(&"move_forward")
		Input.action_press(&"move_back")
	else:
		Input.action_press(&"move_forward")
	for i in 180:
		await get_tree().process_frame
		if i % 6 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("c_%02d.png" % (i / 6)))
	get_tree().quit()
