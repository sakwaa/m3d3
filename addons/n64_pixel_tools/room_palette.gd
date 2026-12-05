extends Node
## Builds a pixel-art room's palette from the room as the game draws it (child process of
## the Pixel Tools' "Build palette"): opens the zone with the room's palette off, renders its
## centre from two diagonal views (noon, sunny, player hidden), crops the letterbox, and
## saves PixelPalette's 32 colours. Arguments (after --): zone scene, output PNG[, hours].
## Hours ("12,22"): the views at each of these hours, the hour's tint off (it goes on after the
## palette) - a palette for the room's own night colours too (the desert's had no cool darks:
## its moonlit sand snapped to mauves and pinks).
##   godot --path . --resolution 1280x960 addons/n64_pixel_tools/room_palette.tscn -- res://zones/x.tscn res://game/pixel/x_palette.png [12,22]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("room_palette: zone scene and output PNG expected after --")
		get_tree().quit(1)
		return
	var zone: Node = (load(args[0]) as PackedScene).instantiate()
	zone.set(&"intro", false)
	var centre := Vector3.ZERO
	for lr in zone.find_children("*", "Node3D", true, false):
		if lr is LevelRoot and lr.data and lr.data.pixel_mode:
			lr.data.pixel_palette = null  # (the room as drawn before any palette)
			var box := AABB()
			var first := true
			for b in lr.data.brushes:
				if b and not b.vertices.is_empty():
					for v in b.vertices:
						box = AABB(b.transform * v, Vector3.ZERO) if first else box.expand(b.transform * v)
						first = false
			centre = box.get_center()
	get_tree().root.add_child.call_deferred(zone)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = zone
	ZoneManager._adopt_current_scene(&"")
	GameState.set_time(12.0)
	GameState.set_weather(&"sunny", 0.0)
	# (a dark backdrop, no sky or fog: the palette is the room's surfaces - the stage leaves
	# the sky out of the palette)
	for we in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var env := (we as WorldEnvironment).environment.duplicate() as Environment
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.07, 0.09, 0.14)
		env.fog_enabled = false
		env.volumetric_fog_enabled = false
		(we as WorldEnvironment).environment = env
		(we as Node).set_process(false)
	var p: Actor = ZoneManager.player
	p.scripted = true
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(centre.x, centre.y + 0.3, centre.z)))
	var shots: Array[Image] = []
	var d: CameraDirector = p.director
	var hours := PackedFloat64Array([12.0])
	if args.size() > 2:
		hours = args[2].split_floats(",")
	PixelArt.no_time_tint = hours.size() > 1
	for hour in hours:
		GameState.set_time(hour)
		await _views(p, d, shots)
	# (the picture inside the letterbox, one sample per game pixel)
	var img := shots[0]
	var rect := _picture_rect(img)
	var block := maxi(roundi(float(rect.size.y) / float(ProjectSettings.get_setting("n64/render/target_lines", 360))), 1)
	var arr: Array[Image] = []
	arr.assign(shots)
	var pal: Image = load("res://addons/n64_pixel_tools/PixelPalette.cs").new().Build(arr, block, rect, 32)
	var out := args[1]
	var err := pal.save_png(ProjectSettings.globalize_path(out))
	print("PIXEL palette %s: %d colours, %s" % [out, pal.get_width(), error_string(err)])
	get_tree().quit(0 if err == OK else 1)


func _views(p: Actor, d: CameraDirector, shots: Array[Image]) -> void:
	for step in [1, 5]:
		d.pixel_turn(step - d._px_step)
		for i in 90:
			await get_tree().process_frame
		for g in (p as Node).find_children("*", "VisualInstance3D", true, false):
			(g as VisualInstance3D).visible = false
		for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
			if not String(n.name).contains("Upscale"):
				n.visible = false
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		shots.append(get_viewport().get_texture().get_image())
		for g in (p as Node).find_children("*", "VisualInstance3D", true, false):
			(g as VisualInstance3D).visible = true


## The non-black rectangle (inside the letterbox bars).
static func _picture_rect(img: Image) -> Rect2i:
	var w := img.get_width()
	var h := img.get_height()
	var y0 := 0
	while y0 < h / 2 and img.get_pixel(w / 2, y0).get_luminance() < 0.004:
		y0 += 1
	var x0 := 0
	while x0 < w / 2 and img.get_pixel(x0, h / 2).get_luminance() < 0.004:
		x0 += 1
	return Rect2i(x0, y0, w - 2 * x0, h - 2 * y0)
