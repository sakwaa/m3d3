extends Node
## The sentinel family posed in a row on Mossvale's lane (no brain; the models animate), frames to OUT:
##   OUT=dir VIEW_HEIGHT=7 ZONE_SET="pixel_look_up=0.0" ZONE=res://zones/forest_tactics/vale.tscn STYLE=wanderer INJECT=res://tests/combat/sentinel_lineup.gd tools/godot_run.sh --path . tests/pixel/play_override.tscn
func _ready() -> void:
	await get_tree().create_timer(5.0).timeout
	var p = ZoneManager.player
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(8, 1.2, 0.5)))
	p.visible = false
	await get_tree().create_timer(0.5).timeout
	var kinds := ["watcher", "lantern", "bulwark", "mote", "mote"]
	var xs := [3.6, 1.2, -1.2, -3.4, -4.4]
	for i in kinds.size():
		var s := Sentinel.new()
		s.kind = kinds[i]
		s.position = p.global_position + Vector3(xs[i], 0.3, -2.2 + (0.8 if i == 4 else 0.0))
		p.get_parent().add_child(s)
		await get_tree().process_frame
		s.set_physics_process(false)  # (posed: no brain, no moving - the model still animates)
		s.rotation.y = 0.0
	for k in [1.5, 3.0]:
		await get_tree().create_timer(k).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT").path_join("l_%s.png" % k))
	get_tree().quit()
