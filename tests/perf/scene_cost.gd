extends Node
## Frame cost of the evening-rain look, step by step (INJECT for play_override). Uncapped, no
## vsync; each phase sets the weather / hour / toggles, settles WARM s, then measures MEASURE s:
## the GPU and CPU render time summed over every viewport (the main one, the mirror cameras,
## the pixel stage's), the game's own process time, and draw calls. (macOS paces frames at the
## display rate whatever vsync says, so frame time alone shows nothing below the cap.)
##   tools/godot_run.sh --path . --resolution 1920x1080 tests/pixel/play_override.tscn \
##     ZONE=res://zones/market_tactics/plaza.tscn STYLE=wanderer INJECT=res://tests/perf/scene_cost.gd
## Nothing else running (no editor, no other game) or the numbers mean nothing.
const WARM := 1.5
const MEASURE := 4.0  # (x 10 batches of 10 frames)
const PHASES := [
	["clear noon", &"sunny", 12.0, true, true],
	["clear night", &"sunny", 21.0, true, true],
	["rain night", &"rainy", 21.0, true, true],
	["rain night, no wet mirror", &"rainy", 21.0, false, true],
	["rain night, no drips", &"rainy", 21.0, true, false],
	["rain noon", &"rainy", 12.0, true, true],
	["rain night, no lamp lights", &"rainy", 21.0, true, true],
]

var _acc := {}
var _n := 0
var _measuring := false


func _vps() -> Array[RID]:
	var out: Array[RID] = [get_viewport().get_viewport_rid()]
	for v in get_tree().root.find_children("*", "SubViewport", true, false):
		out.append((v as SubViewport).get_viewport_rid())
	for r in out:
		RenderingServer.viewport_set_measure_render_time(r, true)
	return out


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for i in 90:
		await get_tree().process_frame
	print("PERF window %s  scale %.3f" % [str(get_window().size), get_viewport().scaling_3d_scale])
	for ph in PHASES:
		if OS.get_environment("PHASE") != "" and not String(ph[0]).contains(OS.get_environment("PHASE")):
			continue
		GameState.set_weather(ph[1], 0.0)
		GameState.set_time(ph[2])
		PixelRoomView.wet_reflections = ph[3]
		for d in get_tree().root.find_children("RainDrips", "MeshInstance3D", true, false):
			(d as Node3D).visible = ph[4]
		# (the lamps' engine lights - pixel_surface light() - off: what they cost)
		for o in get_tree().root.find_children("*", "OmniLight3D", true, false):
			(o as Light3D).visible = not String(ph[0]).contains("no lamp lights")
		await get_tree().create_timer(WARM).timeout
		# Frames rendered back to back without presenting (RenderingServer.force_draw, as
		# tests/zones/aa_bench): the display's 120 Hz pacing can't cap them. Batches of 10,
		# each ended by a GPU sync; median and p90 of the batch means. The mirror cameras render
		# every forced frame here (UPDATE_ALWAYS) - in game they render at REFLECT_FPS (24).
		for v in get_tree().root.find_children("*", "SubViewport", true, false):
			if v.name in [&"WetReflection", &"Reflection"]:
				(v as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		var ft: Array[float] = []
		var gt: Array[float] = []
		var named := {}
		for v in get_tree().root.find_children("*", "SubViewport", true, false):
			named[(v as SubViewport).get_viewport_rid()] = String(v.name)
		named[get_viewport().get_viewport_rid()] = "main"
		for r in named:
			RenderingServer.viewport_set_measure_render_time(r, true)
		var per := {}
		RenderingServer.force_sync()
		for b in int(MEASURE * 10):
			var t0 := Time.get_ticks_usec()
			for j in 10:
				RenderingServer.force_draw(false)
			RenderingServer.force_sync()
			ft.append((Time.get_ticks_usec() - t0) / 10000.0)
			var g := 0.0
			for r in named:
				var gv := RenderingServer.viewport_get_measured_render_time_gpu(r)
				g += gv
				per[named[r]] = per.get(named[r], 0.0) + gv
			gt.append(g)
		ft.sort()
		gt.sort()
		print("PERF %-28s median %6.3f ms  p90 %6.3f ms  (~%d fps)  gpu %6.3f ms  draws %d  prims %dk" % [ph[0], ft[ft.size() / 2], ft[int(ft.size() * 0.9)],
			int(1000.0 / ft[ft.size() / 2]), gt[gt.size() / 2], int(draws), int(prims / 1000.0)])
		var parts := []
		for k in per:
			if per[k] / gt.size() > 0.01:
				parts.append("%s %.2f" % [k, per[k] / gt.size()])
		print("PERF     gpu by viewport: ", ", ".join(parts))
		if OS.get_environment("PASSES") != "" or ph[0] == "rain night":
			_passes()
	get_tree().quit()


## The last frame's GPU passes (the engine's named timestamps, Metal ones since engine patch
## 0007): the time from each to the next, the biggest first.
func _passes() -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		return
	var n := rd.get_captured_timestamps_count()
	var by := {}
	for i in n - 1:
		var nm := rd.get_captured_timestamp_name(i)
		var dt := (rd.get_captured_timestamp_gpu_time(i + 1) - rd.get_captured_timestamp_gpu_time(i)) / 1000000.0
		if dt > 0.0 and dt < 100.0:
			by[nm] = by.get(nm, 0.0) + dt
	if OS.get_environment("PASSES") == "seq":
		var t0 := rd.get_captured_timestamp_gpu_time(0)
		for i in n:
			print("PERF seq %8.3f  %s" % [(rd.get_captured_timestamp_gpu_time(i) - t0) / 1000000.0, rd.get_captured_timestamp_name(i)])
	var keys := by.keys()
	keys.sort_custom(func(a, b): return by[a] > by[b])
	print("PERF     passes (%d timestamps):" % n)
	for k in keys.slice(0, 14):
		print("PERF       %6.3f ms  %s" % [by[k], k])


