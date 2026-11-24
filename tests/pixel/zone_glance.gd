extends Node
## A quick look at a zone (INJECT for tests/pixel/play_override.tscn): after the intro, a shot
## of the default view, then turned a step each way (CameraDirector.pixel_turn):
## OUT/glance_0.png, _1, _2. WALK=x,z: first walks there (scripted, 2 s) for another spot.
func _shot(n: String) -> void:
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT").path_join(n + ".png"))

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_environment("OUT"))
	for i in 40:
		await get_tree().process_frame
	while Cutscenes.is_playing():
		await get_tree().process_frame
	var p: Actor = ZoneManager.player
	await _shot("glance_0")
	p.director.pixel_turn(1)
	await _shot("glance_1")
	p.director.pixel_turn(-2)
	await _shot("glance_2")
	get_tree().quit()
