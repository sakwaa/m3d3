extends Node
## Plays a zone live with another level data file in place of its own (a build_bake copy -
## e.g. a finer lighting grid) without touching the zone. Normal control.
##   godot --path . tests/pixel/play_override.tscn  ZONE=res://...tscn LEVEL_OVERRIDE=/abs/or/res/path.res
## [PROJECT_SET="n64/pixel_art/warp_fov=15.0;...": project settings, this run only;
##  STYLE=wanderer: the player re-made in a char_styles style;
##  VIEW_HEIGHT=12.5: the zone's pixel_view_height, this run only;
##  PX_RESOLVE=1 / MSAA=0: render pixels per art pixel, viewport MSAA, this run only]

func _ready() -> void:
	for kv in OS.get_environment("PROJECT_SET").split(";", false):
		var two := kv.split("=")
		ProjectSettings.set_setting(two[0], str_to_var(two[1]))
	# PX_RESOLVE=n: render pixels per pixel-art pixel this run (1: rendered at the pixel size - no
	# coverage-majority resolve); MSAA=0/2/4: the viewport's MSAA this run.
	var rs0 := get_node_or_null(^"/root/RenderScale")
	if OS.get_environment("PX_RESOLVE") != "" and rs0:
		var vo0 = rs0.call(&"video_out")
		if vo0 and vo0.get(&"pixel_art"):
			vo0.pixel_art.resolve = int(OS.get_environment("PX_RESOLVE"))
	# PX_SET="outline=0.0;highlight=0.0": PixelArt properties this run.
	if OS.get_environment("PX_SET") != "" and rs0:
		var vo1 = rs0.call(&"video_out")
		if vo1 and vo1.get(&"pixel_art"):
			for kv in OS.get_environment("PX_SET").split(";", false):
				var two := kv.split("=")
				vo1.pixel_art.set(two[0], str_to_var(two[1]))
	# LINES=n: the pixel-art lines this run (the window's height: no downsampling).
	if OS.get_environment("LINES") != "":
		ProjectSettings.set_setting("n64/render/target_lines", int(OS.get_environment("LINES")))
	# TAPE=res://game/looks/tape_studio.tres[;prop=value;…]: the video tape look over the pixel
	# stage this run (tilt-shift, bloom...), any of its settings overridden.
	if OS.get_environment("TAPE") != "" and rs0:
		var vo2 = rs0.call(&"video_out")
		if vo2:
			var parts := OS.get_environment("TAPE").split(";")
			var tp: Resource = (load(parts[0]) as Resource).duplicate()
			for kv in parts.slice(1):
				var pr := kv.split("=")
				tp.set(StringName(pr[0]), type_convert(float(pr[1]), typeof(tp.get(StringName(pr[0])))))
			vo2.set(&"tape", tp)
	# MAX_FPS=n: Engine.max_fps this run (0: uncapped - vsync paces it at the display's rate)
	if OS.get_environment("MAX_FPS") != "":
		Engine.max_fps = int(OS.get_environment("MAX_FPS"))
	if OS.get_environment("MSAA") != "":
		get_viewport().msaa_3d = {"0": Viewport.MSAA_DISABLED, "2": Viewport.MSAA_2X, "4": Viewport.MSAA_4X}.get(OS.get_environment("MSAA"), Viewport.MSAA_2X)
		get_viewport().set_meta(&"msaa_forced", true)
	if rs0 and (OS.get_environment("PX_RESOLVE") != "" or OS.get_environment("MSAA") != ""):
		rs0.call(&"_apply")
	var rs := get_node_or_null(^"/root/RenderScale")
	if rs:
		rs.call(&"_apply")  # (worked out at start-up, before these settings)
	var zone: Node = (load(OS.get_environment("ZONE")) as PackedScene).instantiate()
	if OS.get_environment("ZONE_SET") != "":
		# ZONE_SET="pixel_fov=0.0;pixel_pitch=30.0": the zone's own settings, this run only
		for kv in OS.get_environment("ZONE_SET").split(";", false):
			var two := kv.split("=")
			zone.set(StringName(two[0]), str_to_var(two[1]))
	if OS.get_environment("VIEW_HEIGHT") != "":
		zone.set(&"pixel_view_height", float(OS.get_environment("VIEW_HEIGHT")))
	var lo := OS.get_environment("LEVEL_OVERRIDE")
	if lo != "":
		for lr in zone.find_children("*", "Node3D", true, false):
			if lr is LevelRoot:
				lr.set(&"data", ResourceLoader.load(lo, "", ResourceLoader.CACHE_MODE_IGNORE))
				break
	get_tree().root.add_child.call_deferred(zone)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = zone
	ZoneManager._adopt_current_scene(&"")
	if OS.get_environment("STYLE") != "":
		for i in 30:
			await get_tree().process_frame
		if ZoneManager.player:
			load("res://tests/pixel/char_styles.gd").apply(ZoneManager.player, OS.get_environment("STYLE"))
	if OS.get_environment("PLAYER_SCALE") != "" and ZoneManager.player and ZoneManager.player.get(&"body"):
		# PLAYER_SCALE=0.5: the player's model drawn at that size (looks only)
		(ZoneManager.player.get(&"_model") as Node3D).scale *= float(OS.get_environment("PLAYER_SCALE"))
	if OS.get_environment("DUMMIES") != "":
		# DUMMIES="x,z;x,z": combat dummies standing there (targets for ItemTargeting)
		var space := get_viewport().world_3d.direct_space_state
		for kv in OS.get_environment("DUMMIES").split(";", false):
			var xz := kv.split(",")
			var at := Vector3(float(xz[0]), 20.0, float(xz[1]))
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 40.0))
			var d := CombatDummy.new()
			zone.add_child(d)
			d.global_position = hit.position if not hit.is_empty() else Vector3(at.x, 0.0, at.z)
	# WEATHER=id: that weather at once (game/weather.tres: rainy, stormy, mountain_rain...)
	if OS.get_environment("WEATHER") != "":
		GameState.set_weather(StringName(OS.get_environment("WEATHER")), 0.0)
	# SPLASH_LIFT=x: rain splash brightness (RenderScale.splash_lift)
	if OS.get_environment("SPLASH_LIFT") != "":
		RenderScale.splash_lift = float(OS.get_environment("SPLASH_LIFT"))
	# INJECT=path.gd: a script added to the tree this run (a scripted walk, a probe)
	if OS.get_environment("INJECT") != "":
		get_tree().root.add_child((load(OS.get_environment("INJECT")) as GDScript).new())
	queue_free()
