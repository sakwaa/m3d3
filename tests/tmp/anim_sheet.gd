extends Node3D
# SCENE (an ActorModel scene), ANIMS="Walk:0,10,20;Run:0,8", YAW (degrees), OUT=png: a sheet
# of the model posed at those animation frames - one row per animation.
func _ready() -> void:
	var path := OS.get_environment("SCENE") if OS.get_environment("SCENE") != "" else "res://characters/wanderer_preview.tscn"
	var rows := OS.get_environment("ANIMS").split(";", false)
	var yaw := deg_to_rad(float(OS.get_environment("YAW")) if OS.get_environment("YAW") != "" else 30.0)
	var cols := 0
	for r in rows.size():
		var spec := rows[r].split(":")
		var frames := spec[1].split_floats(",")
		cols = maxi(cols, frames.size())
		for c in frames.size():
			var m := (load(path) as PackedScene).instantiate() as ActorModel
			add_child(m)
			m.position = Vector3(c * 1.1, -r * 2.0, 0.0)
			m.rotation.y = PI + yaw
			for i in m.data.animations.size():
				if String(m.data.animations[i].name) == spec[0]:
					m.anim_index = i
			m.data = m.data.duplicate()  # (each its own pose)
			m.show_frame(frames[c])
	var cam := Camera3D.new()
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = 2.0 * rows.size() + 0.2
	cam.position = Vector3((cols - 1) * 0.55, 0.9 - (rows.size() - 1) * 1.0, 6.0)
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
