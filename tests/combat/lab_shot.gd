extends Node
## Combat lab check (INJECT for tests/pixel/play_override.tscn, ZONE = the lab): spawns a
## Wolfos and a shield dummy, Aspect swings twice and rolls; OUT/lab_##.png.
func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT").path_join(name + ".png"))

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_environment("OUT"))
	for i in 40:
		await get_tree().process_frame
	if Cutscenes.is_playing():
		Cutscenes._skip()
	var lab := get_tree().current_scene.get_node_or_null(^"CombatLab")
	print("LAB ", lab)
	var p := ZoneManager.player
	p.scripted = true
	lab._wolfos(1)
	lab._dummy("Shield dummy", true, false)
	for i in 30:
		await get_tree().physics_frame
	await _shot("lab_00")
	for step in [[&"attack", 30], [&"attack", 40], [&"roll", 45]]:
		p.intent.press(step[0])
		for f in step[1]:
			await get_tree().physics_frame
	await _shot("lab_01")
	for i in 90:
		await get_tree().physics_frame
	await _shot("lab_02")
	get_tree().quit()
