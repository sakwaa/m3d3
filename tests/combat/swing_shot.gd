extends Node
## Aspect's swings close up in the combat lab (INJECT for tests/pixel/play_override.tscn):
## a dummy 1.6 m ahead, three cuts 35 frames apart (CHAIN=1: pressed 12 frames apart - the
## string: forehand, backhand, chop), every physics frame to
## OUT/s_####.png with Aspect's screen position (OUT/pos.txt) for cropping. Real input.
func _ready() -> void:
	var out := OS.get_environment("OUT")
	DirAccess.make_dir_recursive_absolute(out)
	for i in 40:
		await get_tree().process_frame
	while Cutscenes.is_playing():
		await get_tree().process_frame
	var lab := get_tree().current_scene.get_node(^"CombatLab")
	lab.meter.visible = false
	var p: Actor = ZoneManager.player
	lab._dummy("Dummy", false, false)
	var d: Node3D = lab.spawned[0]
	for i in 10:
		await get_tree().physics_frame
	d.global_position = p.global_position + p.facing * 1.6
	var f := FileAccess.open(out.path_join("pos.txt"), FileAccess.WRITE)
	var vp := get_viewport()
	for i in 110:
		var presses := [5, 17, 29] if OS.get_environment("CHAIN") == "1" else [5, 40, 75]
		if i in presses:
			Input.action_press(&"attack")
		if i - 3 in presses:
			Input.action_release(&"attack")
		if i == 74:
			Input.action_press(&"move_forward", 0.6)
		if i == 77:
			Input.action_release(&"move_forward")
		await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		var cam := vp.get_camera_3d()
		var sp := cam.unproject_position(p.global_position + Vector3.UP * 0.8)
		var scale := float(vp.get_texture().get_width()) / vp.get_visible_rect().size.x
		f.store_line("%d %d %d %s" % [i, int(sp.x * scale), int(sp.y * scale), p.state_of(Actor.ACTION).name])
		vp.get_texture().get_image().save_png(out.path_join("s_%04d.png" % i))
	f.close()
	get_tree().quit()
