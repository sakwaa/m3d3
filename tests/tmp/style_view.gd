extends Node3D
# STYLE=..., OUT=png: the bare player model restyled, a plain camera, three angles side by side
func _ready() -> void:
	var cs = load("res://tests/pixel/char_styles.gd")
	var shots := []
	for k in 3:
		var sc: Node3D = (load("res://characters/player_model.tscn") as PackedScene).instantiate()
		add_child(sc)
		sc.position.x = k * 1.4
		sc.rotation.y = [0.0, PI * 0.5, PI][k]
		if OS.get_environment("STYLE") != "":
			cs.apply(sc, OS.get_environment("STYLE"))
	var cam := Camera3D.new()
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = float(OS.get_environment("CAM_SIZE")) if OS.get_environment("CAM_SIZE") != "" else 2.4
	cam.position = Vector3(1.4, float(OS.get_environment("CAM_Y")) if OS.get_environment("CAM_Y") != "" else 0.9, 5.0)
	cam.current = true
	var l := DirectionalLight3D.new()
	add_child(l)
	l.rotation = Vector3(-0.8, 0.6, 0.0)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.85, 0.85, 0.88)
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 1.0
	add_child(env)
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT"))
	get_tree().quit()
