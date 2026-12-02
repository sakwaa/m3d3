extends Node
## Captures the game view in real play (HOUR=n: that time of day) (INJECT for play_override): waits out the arrival pan
## (until the camera is the orthographic pixel camera), then puts the player at each SPOTS
## "x,z;x,z" (world; "x,z,y": dropped from y, under a roof) and saves OUT/<NAME>_<n>.png. Unlike pixel_shot, the game's own camera and
## post do everything - effects that depend on the live camera (the horizon bend) show as played.
##   ZONE=... INJECT=res://tests/pixel/play_capture.gd SPOTS="0,0;5,-3" OUT=/abs/dir NAME=plaza godot --path . tests/pixel/play_override.tscn


func _ready() -> void:
	var out := OS.get_environment("OUT")
	var name_ := OS.get_environment("NAME")
	if name_ == "":
		name_ = "cap"
	DirAccess.make_dir_recursive_absolute(out)
	for i in 1800:
		await get_tree().process_frame
		var cam := get_viewport().get_camera_3d()
		if i > 60 and cam and cam.projection == Camera3D.PROJECTION_ORTHOGONAL and ZoneManager.player:
			break
	# HOUR=12: that time of day (else the game's own)
	if OS.get_environment("HOUR") != "":
		GameState.set_time(float(OS.get_environment("HOUR")))
	for i in 45:
		await get_tree().process_frame
	var p: Node3D = ZoneManager.player
	var spots := OS.get_environment("SPOTS").split(";", false)
	var k := 0
	for sp in ([""] if spots.is_empty() else spots):
		if sp != "":
			var xz: PackedStringArray = String(sp).split(",")
			var at := Vector3(float(xz[0]), float(xz[2]) if xz.size() > 2 else 30.0, float(xz[1]))  # ("x,z,y": the ray down from y - under a roof)
			var hit := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 60.0))
			p.global_position = (hit.position if not hit.is_empty() else Vector3(at.x, 2.0, at.z)) + Vector3.UP * 0.1
			p.reset_physics_interpolation()
			for i in 75:
				await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(out.path_join("%s_%d.png" % [name_, k]))
		print("CAPTURE ", name_, " ", k, " at ", p.global_position)
		k += 1
	get_tree().quit()
