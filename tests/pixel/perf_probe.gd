extends Node
## Pixel-room performance audit: the zone at the window's size, the camera on the pond, then
## per variant (a feature switched off) the GPU / CPU frame time averaged over FRAMES frames,
## draw calls and primitives; plus the room's geometry by brush (triangles, kind).
##   ZONE=res://zones/overworld/overworld.tscn godot --path . --resolution 1920x1080 tests/pixel/perf_probe.tscn

const FRAMES := 200


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var zone: Node = (load(OS.get_environment("ZONE")) as PackedScene).instantiate()
	zone.set(&"intro", false)
	get_tree().root.add_child.call_deferred(zone)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = zone
	ZoneManager._adopt_current_scene(&"")
	GameState.set_time(12.0)
	GameState.set_weather(&"sunny", 0.0)
	var p: Actor = ZoneManager.player
	p.scripted = true
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(8.0, 0.3, 4.0)))
	(p.director as CameraDirector).pixel_turn(5 - p.director._px_step)
	for i in 120:
		await get_tree().process_frame
	# (uncapped: the wall-clock frame time is the real cost, GPU included)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var level: LevelRoot = null
	for lr in get_tree().root.find_children("*", "Node3D", true, false):
		if lr is LevelRoot:
			level = lr
			break
	var room: Node3D = level.get(&"_pixel_room")
	_geometry(room)
	var vo := RenderScale.video_out()
	var px = vo.get(&"pixel_art") if vo else null
	print("PERF window %s render scale %.3f" % [get_window().size, get_viewport().scaling_3d_scale])
	await _measure("all on", vp)
	# variants: each switched off alone, then back on
	var mats: Array = room.get(&"_materials")
	var set_all := func(param: StringName, v: Variant) -> Array:
		var old := []
		for m in mats:
			old.append((m as ShaderMaterial).get_shader_parameter(param))
			(m as ShaderMaterial).set_shader_parameter(param, v)
		return old
	var put_back := func(param: StringName, old: Array) -> void:
		for i in mats.size():
			(mats[i] as ShaderMaterial).set_shader_parameter(param, old[i])
	# reflection camera
	var rvp: SubViewport = room.get(&"_refl_vp")
	if rvp:
		rvp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		await _measure("no reflection render", vp)
		rvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# live shadow / AO rays on walls (room_rect 0: no maps - no rays, no baked light either)
	var old: Array = set_all.call(&"blur_radius", 0.0)
	var old_ao: Array = set_all.call(&"ao_strength", 0.0)
	await _measure("no live wall shadow / AO rays", vp)
	put_back.call(&"blur_radius", old)
	put_back.call(&"ao_strength", old_ao)
	# grass
	var grass := room.find_children("Grass*", "MultiMeshInstance3D", true, false)
	for g in grass:
		(g as Node3D).visible = false
	await _measure("no grass", vp)
	for g in grass:
		(g as Node3D).visible = true
	# water surfaces
	var water := room.find_children("Water*", "MeshInstance3D", true, false)
	for w in water:
		(w as Node3D).visible = false
	if rvp:
		rvp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await _measure("no water (and no reflection)", vp)
	for w in water:
		(w as Node3D).visible = true
	if rvp:
		rvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# the pixel room's per-frame script (casters, shafts, reflection camera)
	room.set_process(false)
	await _measure("no PixelRoom._process", vp)
	room.set_process(true)
	# the pixel stage
	if vo:
		vo.set(&"pixel_art", null)
		await _measure("no pixel stage (raw 3D)", vp)
		vo.set(&"pixel_art", px)
	# inside the pixel stage
	if px:
		var pal = px.palette
		px.palette = null
		await _measure("stage: no palette", vp)
		px.palette = pal
		var st: int = px.stabilise_frames
		px.stabilise_frames = 0
		await _measure("stage: no stabiliser", vp)
		px.stabilise_frames = st
		var cu: bool = px.cleanup
		px.cleanup = false
		await _measure("stage: no clean-up", vp)
		px.cleanup = cu
		var ol: float = px.outline
		var hl: float = px.highlight
		px.outline = 0.0
		px.highlight = 0.0
		await _measure("stage: no outline / highlight", vp)
		px.outline = ol
		px.highlight = hl
	# baselines: the room hidden; then the room hidden and the stage off; then an empty view
	room.visible = false
	await _measure("room hidden", vp)
	if vo:
		vo.set(&"pixel_art", null)
		await _measure("room hidden, no pixel stage", vp)
		vo.set(&"pixel_art", px)
	var cam := get_viewport().get_camera_3d()
	var old_mask := cam.cull_mask
	cam.cull_mask = 0
	await _measure("nothing drawn (cull mask 0)", vp)
	if vo:
		vo.set(&"enabled", false)
		await _measure("nothing drawn, video output off", vp)
		vo.set(&"enabled", true)
	get_tree().paused = true
	RenderScale.set(&"pause_backdrop", false)
	await _measure("nothing drawn, game paused", vp)
	get_tree().paused = false
	cam.cull_mask = old_mask
	room.visible = true
	get_tree().quit()


func _measure(label: String, vp: RID) -> void:
	for i in 20:
		await get_tree().process_frame
	var gpu := 0.0
	var cpu := 0.0
	var draws := 0.0
	var prims := 0.0
	var proc := 0.0
	var t0 := Time.get_ticks_usec()
	for i in FRAMES:
		await RenderingServer.frame_post_draw
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var n := float(FRAMES)
	var frame := (Time.get_ticks_usec() - t0) / 1000.0 / n
	print("PERF %-34s frame %6.2f ms (%4d fps)  gpu %5.2f ms  render cpu %5.2f ms  process %5.2f ms  draws %4d  prims %6d" % [label, frame, int(1000.0 / frame), gpu / n, cpu / n, proc / n, int(draws / n), int(prims / n)])


func _geometry(room: Node3D) -> void:
	var total := 0
	var rows := []
	for mi in room.find_children("*", "GeometryInstance3D", true, false):
		var tris := 0
		var kind := ""
		if mi is MeshInstance3D and (mi as MeshInstance3D).mesh:
			var m: Mesh = (mi as MeshInstance3D).mesh
			for s in m.get_surface_count():
				var a := m.surface_get_arrays(s)
				tris += (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			kind = "mesh"
		elif mi is MultiMeshInstance3D:
			var mm := (mi as MultiMeshInstance3D).multimesh
			tris = mm.instance_count * 2
			kind = "grass x%d" % mm.instance_count
		total += tris
		rows.append([tris, mi.name, kind])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	print("GEOM %d nodes, %d triangles" % [rows.size(), total])
	for r in rows.slice(0, 14):
		print("GEOM %-12s %7d  %s" % [r[1], r[0], r[2]])
