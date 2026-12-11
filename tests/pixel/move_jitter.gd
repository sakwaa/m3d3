extends Node
## Movement-jitter probe (INJECT for tests/pixel/play_override.tscn). Walks the player in a
## straight line (or holds still: MODE=still) and saves each frame at art resolution with the
## pixel camera's place, for tools/jitter/jitter.py - which shifts every frame back by the
## camera's step and diffs it against the last: everything fixed to the world cancels, so what's
## left while walking but not while standing still is something shaking as the camera moves
## (a prop, an effect, a screen pass reading a stale camera). Any new prop or set piece is
## covered without being listed.
##   ZONE=res://zones/market_tactics/plaza.tscn STYLE=wanderer INJECT=res://tests/pixel/move_jitter.gd \
##   OUT=/abs/dir MODE=walk START=-2,10 DIR=1,0 HOUR=21.5 FRAMES=90 \
##   tools/godot_run.sh --path . --resolution 1280x960 tests/pixel/play_override.tscn
## (tools/jitter/run.sh does both runs and the analysis.)

var _cams := []


func _env(k: String, d: String) -> String:
	var v := OS.get_environment(k)
	return v if v != "" else d


func _ready() -> void:
	var out := _env("OUT", "")
	DirAccess.make_dir_recursive_absolute(out)
	for i in 40:
		await get_tree().process_frame
	while Cutscenes.is_playing():
		await get_tree().process_frame
	# (a window a whole number of art pixels tall - 4 window pixels each at 360 lines - so the
	# captures reduce to art pixels exactly; WIN=w,h to change)
	var wv := _env("WIN", "2560,1440").split(",")
	if wv.size() == 2:
		get_window().mode = Window.MODE_WINDOWED
		get_window().size = Vector2i(int(wv[0]), int(wv[1]))
	for i in 20:
		await get_tree().process_frame
	var p: Actor = ZoneManager.player
	if _env("HOUR", "") != "":
		GameState.set_time(float(_env("HOUR", "12")))
	var st := _env("START", "").split(",")
	if st.size() == 2:
		p.global_position = Vector3(float(st[0]), p.global_position.y + 0.5, float(st[1]))
		p.reset_physics_interpolation()
	for i in 90:
		await get_tree().process_frame
	# (the HUD stays put on screen while the world scrolls: hidden, as pixel_shot HIDE_HUD does)
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if not String(n.name).contains("Upscale"):
			n.visible = false
	var dv := _env("DIR", "1,0").split(",")
	# (SPEED: how far the stick is pushed, 0..1 - slow walks show a shake fast ones blur)
	var dir := Vector3(float(dv[0]), 0, float(dv[1])).normalized() * float(_env("SPEED", "1"))
	var walk := _env("MODE", "walk") == "walk"
	var frames := int(_env("FRAMES", "90"))
	# (warm up: up to speed before the first frame)
	p.scripted = true
	for i in 30:
		p.intent.move = dir if walk else Vector3.ZERO
		await get_tree().process_frame
	for i in frames:
		p.intent.move = dir if walk else Vector3.ZERO
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var cam := get_viewport().get_camera_3d()
		var vo = RenderScale.video_out()
		var po: Vector2 = vo.get(&"pixel_offset") if vo else Vector2.ZERO
		_cams.append({"pos": [cam.global_position.x, cam.global_position.y, cam.global_position.z],
			"right": [cam.global_basis.x.x, cam.global_basis.x.y, cam.global_basis.x.z],
			"up": [cam.global_basis.y.x, cam.global_basis.y.y, cam.global_basis.y.z],
			"size": cam.size, "offset": [po.x, po.y], "block": RenderScale.pixel_resolve(),
			"window": [img.get_width(), img.get_height()],
			"player": [p.global_position.x, p.global_position.y, p.global_position.z]})
		img.save_png(out.path_join("f_%03d.png" % i))
	p.intent.move = Vector3.ZERO
	var f := FileAccess.open(out.path_join("cams.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_cams))
	f.close()
	print("JITTER frames ", frames, " -> ", out)
	get_tree().quit()

