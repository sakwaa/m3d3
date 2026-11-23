extends Node
## ZoneMap check (an INJECT for tests/pixel/play_override.tscn): walks the player along a few
## legs (scripted intent) so the map fills in, saves OUT/walk_##.png with the minimap, prints
## the map's stats, then opens the map screen: OUT/map.png (CHART=1: owns the area's map item
## first - the charted look; ALL=1: everything explored).
##   OUT=dir ZONE=res://zones/... INJECT=tests/map/map_shot.gd tools/godot_run.sh --path . tests/pixel/play_override.tscn

var out := ""


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))


func _ready() -> void:
	out = OS.get_environment("OUT")
	DirAccess.make_dir_recursive_absolute(out)
	for i in 20:
		await get_tree().process_frame
	var p := ZoneManager.player
	var m := ZoneMap.current
	if m == null:
		print("MAP none")
		get_tree().quit(1)
		return
	print("MAP area %s tris %d grid %s cell %.2f aabb %s build %.1f ms" % [m.area, m.triangles, m.size, m.cell, m.aabb, m.build_ms])
	if OS.get_environment("CHART") == "1":
		GameState.give_item(StringName(ZoneMap.MAP_ITEM_PREFIX + m.area))
	if OS.get_environment("ALL") == "1":
		m.reveal_all()
	p.scripted = true
	if Cutscenes.is_playing():
		Cutscenes._skip()
	for i in 30:
		await get_tree().process_frame
	print("MAP cutscene %s" % Cutscenes.is_playing())
	var legs := [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]
	var leg_frames := int(OS.get_environment("LEG")) if OS.get_environment("LEG") != "" else 150
	var n := 0
	for leg in legs:
		for f in leg_frames:
			# (moved by hand: scripted intent stalls after a skipped intro)
			var to: Vector3 = p.global_position + leg * 0.1
			var q := PhysicsRayQueryParameters3D.create(to + Vector3.UP * 3.0, to + Vector3.DOWN * 20.0)
			q.exclude = [p.get_rid()]
			var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty() and hit.position.y < p.global_position.y + 1.0:
				to.y = hit.position.y
				p.global_position = to
				p.facing = leg
			await get_tree().physics_frame
		await _shot("walk_%02d" % n)
		print("MAP walk %d at %s explored %.1f%%" % [n, p.global_position, m.explored_fraction() * 100.0])
		n += 1
	p.intent.move = Vector3.ZERO
	for i in 40:
		await get_tree().process_frame
	var ms: MapScreen = p.find_children("*", "MapScreen", true, false)[0]
	ms.open()
	ms.view.span = float(OS.get_environment("SPAN")) if OS.get_environment("SPAN") != "" else 90.0
	for i in 10:
		await get_tree().process_frame
	await _shot("map")
	ms.view.vp.get_texture().get_image().save_png(out.path_join("map_vp.png"))
	print("MAP anchors %s %s %s %s parent %s" % [ms.anchor_left, ms.anchor_right, ms.anchor_bottom, ms.offset_right, ms.get_parent()])
	print("MAP screen rect %s minimap %s %s" % [ms.get_global_rect(), p.find_children("*", "Minimap", true, false)[0].get_global_rect(), p.find_children("*", "Minimap", true, false)[0].view.get_global_rect()])
	print("MAP view rect %s vp %s cam %s comp %s world %s main %s" % [ms.view.get_global_rect(), ms.view.vp.size, ms.view.cam.global_position, ms.view.cam.compositor, ms.view.vp.world_3d, get_viewport().world_3d])
	ms.view.pitch = 90.0
	ms.view.span = maxf(m.aabb.size.x, m.aabb.size.z) * 0.8
	ms.view.target = m.aabb.get_center()
	for i in 6:
		await get_tree().process_frame
	await _shot("map_top")
	ms.close()
	GameState.to_dict()
	var saved: Dictionary = GameState.maps.get(ZoneManager.zone.scene_file_path, {})
	print("MAP saved %d bytes" % String(saved.get("d", "")).length())
	get_tree().quit()
