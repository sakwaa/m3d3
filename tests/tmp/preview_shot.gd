extends Node3D
# OUT=png: characters/wanderer_preview.tscn from front, side, back (a plain lit view, as the
# actor editor shows it)
func _ready() -> void:
	for k in 3:
		var sc: Node3D = (load(OS.get_environment("SCENE") if OS.get_environment("SCENE") != "" else "res://characters/wanderer_preview.tscn") as PackedScene).instantiate()
		add_child(sc)
		if OS.get_environment("REST") != "":
			(sc as ActorModel).data.pose = {}
			(sc as ActorModel).apply_pose()
		sc.position.x = k * 1.1
		sc.rotation.y = [PI, PI * 0.5, 0.0][k]
	var cam := Camera3D.new()
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = 2.2
	cam.position = Vector3(1.1, 0.9, 6.0)
	cam.current = true
	var l := DirectionalLight3D.new()
	add_child(l)
	l.rotation = Vector3(-0.7, -0.5, 0.0)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.32, 0.34, 0.38)
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT"))
	get_tree().quit()
