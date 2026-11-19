extends Node
## Pixel camera smoothness: the player walks DIR (view-relative: up, diag) for 2 s; every
## rendered frame prints the player's interpolated position along the view's right / up in
## pixel-art pixels, its per-frame step, and the pixel_offset sent to the screen. Even steps
## = smooth; alternating / zero steps = jitter at the source.
##   godot --path . tests/pixel/jitter_probe.tscn [DIR=up|diag|right] [LOCK=1]

func _ready() -> void:
	var zone: Node = (load("res://zones/town1/town_1_market_square.tscn") as PackedScene).instantiate()
	zone.set(&"intro", false)
	get_tree().root.add_child.call_deferred(zone)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = zone
	ZoneManager._adopt_current_scene(&"")
	var p := ZoneManager.player
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(50, 1.0, 50)))
	for i in 60:
		await get_tree().process_frame
	p.scripted = true
	var d: CameraDirector = p.director
	var b := d.view.global_basis
	var fwd := Vector3(-b.z.x, 0, -b.z.z).normalized()
	var right := Vector3(b.x.x, 0, b.x.z).normalized()
	var dir := fwd
	match OS.get_environment("DIR"):
		"diag": dir = (fwd + right).normalized()
		"right": dir = right
	if OS.get_environment("LOCK") != "":
		p.intent.hold(&"target", true)
	var last := Vector2.ZERO
	var rows := []
	for f in 120:
		p.intent.move = dir
		await get_tree().process_frame
		var ip: Vector3 = p.get_global_transform_interpolated().origin
		var rr := maxf(roundf(float(get_window().size.y) * get_viewport().scaling_3d_scale) / float(RenderScale.pixel_resolve()), 1.0)
		var px := float(ProjectSettings.get_setting("n64/pixel_art/view_height", 20.0)) / rr
		var vb := d.view.global_basis
		var cam: Vector3 = d._px_cam
		var s := -Vector2(cam.dot(vb.x), cam.dot(vb.y)) / px  # (where a fixed world point is on screen)
		var snap: Vector3 = p.get(&"view_snap")
		var pl := Vector2((ip + snap + Vector3.UP - cam).dot(vb.x), (ip + snap + Vector3.UP - cam).dot(vb.y)) / px  # (the drawn player, from the centre)
		var off: Vector2 = RenderScale.video_out().get(&"pixel_offset")
		if f > 30:
			rows.append(s - last)
		# The drawn player on the window, in pixel-art pixels: (snapped world - camera node) / px
		# minus the picture's slide (pixel_offset is in render pixels: / resolve factor).
		var camn := d.view.global_position
		var drawn := ip + snap + Vector3.UP
		var scr := Vector2((drawn - camn).dot(vb.x), -(drawn - camn).dot(vb.y)) / px - off / float(RenderScale.pixel_resolve())
		if f > 30:
			print("SCR f%d %.3f,%.3f" % [f, scr.x, scr.y])
		if f > 30 and f < 50:
			print("JIT f%d world step %.3f,%.3f  player from centre %.2f,%.2f  player grid frac %.3f,%.3f" % [f, (s - last).x, (s - last).y, pl.x, pl.y,
				fposmod((ip + snap + Vector3.UP).dot(vb.x) / px + 0.5, 1.0) - 0.5, fposmod((ip + snap + Vector3.UP).dot(vb.y) / px + 0.5, 1.0) - 0.5])
		last = s
	var mean := Vector2.ZERO
	for r in rows: mean += r
	mean /= rows.size()
	var dev := 0.0
	for r in rows: dev = maxf(dev, (r - mean).length())
	print("JIT world scroll mean %.3f,%.3f px/frame, worst deviation %.3f px" % [mean.x, mean.y, dev])
	# Smoothness: frame-to-frame change of the scroll step (acceleration), worst.
	var acc := 0.0
	for i in range(1, rows.size()):
		acc = maxf(acc, (rows[i] - rows[i - 1]).length())
	print("JIT worst step change %.3f px/frame" % acc)
	get_tree().quit()
