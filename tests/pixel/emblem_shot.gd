extends Node
# The wanderer's back emblem in pixel art at the project's own settings: walks the player away
# from the camera, stops, saves OUT/emblem_on.png, turns detail_part off (the emblem resolved
# into pixel-art blocks like the rest), saves OUT/emblem_off.png. INJECT for play_override
# (STYLE=wanderer).
func _shot(name: String) -> void:
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT").path_join(name))

func _set_detail(on: bool) -> void:
	for m in ZoneManager.player.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat is ShaderMaterial and (mat as ShaderMaterial).get_shader_parameter(&"alpha_cut"):
				(mat as ShaderMaterial).set_shader_parameter(&"detail_part", on)

func _ready() -> void:
	for i in 240:
		await get_tree().process_frame
	var p = ZoneManager.player
	var cam := get_viewport().get_camera_3d()
	var away := Vector3(cam.global_basis.z.x, 0, cam.global_basis.z.z).normalized() * -1.0
	away = away.rotated(Vector3.UP, deg_to_rad(float(OS.get_environment("TURN")) if OS.get_environment("TURN") != "" else 0.0))
	p.scripted = true
	for i in 200:
		p.facing = away  # (back to the camera)
		await get_tree().physics_frame
	var sp := cam.unproject_position(p.global_position + Vector3.UP * 0.9)
	print("EMBLEM screen ", sp, " vp ", get_viewport().get_visible_rect().size)
	await _shot("emblem_on.png")
	print("EMBLEM vis ", RenderScale._up_rect.is_visible_in_tree(), " layer ", RenderScale._up_rect.get_parent(), " mode ", RenderScale._up_mat.get_shader_parameter(&"mode"), " info ", RenderScale._up_mat.get_shader_parameter(&"info_tex"), " osrc ", RenderScale._up_mat.get_shader_parameter(&"osrc_on"), RenderScale._up_mat.get_shader_parameter(&"osrc_persp"))
	if OS.get_environment("DBG") != "":
		RenderScale._up_mat.set_shader_parameter(&"debug_code", int(OS.get_environment("DBG")))
		await _shot("emblem_dbg.png")
		RenderScale._up_mat.set_shader_parameter(&"debug_code", -1)
	_set_detail(false)
	for i in 30:
		p.facing = away
		await get_tree().physics_frame
	await _shot("emblem_off.png")
	get_tree().quit()
