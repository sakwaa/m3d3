extends Node
## Real-time walk probe (no screenshots - no stalls): pixel stage off (as raw_view.gd), then
## holds move_right (or move_left: WALK_DIR=left) for WALK_SECS, logging per frame the camera
## along the view's right in render px (snapped and pre-snap), the player's drawn and
## interpolated place, delta. Saves CSV to WALK_LOG and quits.
var _t := 0.0
var _rows: PackedStringArray = ["t,dt,cam_x,cam_y,pl_ix,pl_iy,pl_x,phys_frac,px"]
var _phase := 0
var _act := &"move_right"
var _imgs: Array[Image] = []

func _ready() -> void:
	process_priority = 100000  # (after the camera director)
	if OS.get_environment("WALK_DIR") == "left":
		_act = &"move_left"
	elif OS.get_environment("WALK_DIR") != "":
		_act = StringName("move_" + OS.get_environment("WALK_DIR"))

func _process(d: float) -> void:
	_t += d
	if _phase == 0 and _t > 1.0:
		if OS.get_environment("KEEP_PX") == "":
			var vo = RenderScale.video_out()
			if vo and vo.get(&"pixel_art") != null:
				vo.set(&"pixel_art", null)
				var rs := get_node_or_null(^"/root/RenderScale")
				if rs:
					rs.call(&"_apply")
				if OS.get_environment("FIX_RESOLVE") != "":
					print("FIX_RESOLVE set ", _fix_resolve(get_tree().root), " materials")
		var vo2 = RenderScale.video_out()
		for kv in OS.get_environment("VO_SET").split(";", false):
			var two := kv.split("=")
			vo2.set(StringName(two[0]), str_to_var(two[1]))
			print("VO_SET ", two[0], " = ", vo2.get(StringName(two[0])))
		_phase = 1
	elif _phase == 1 and _t > float(OS.get_environment("WALK_WAIT") if OS.get_environment("WALK_WAIT") != "" else "2.5"):
		Input.action_press(_act)
		_phase = 2
		_t = 0.0
	elif _phase == 2:
		var cam := (get_tree().get_first_node_in_group(&"player").get(&"director").get(&"view")) as Camera3D
		var pl := get_tree().get_first_node_in_group(&"player") as Node3D
		if cam == null or pl == null:
			return
		var b := cam.global_basis
		var rows := maxf(roundf(float(get_window().size.y) * get_viewport().scaling_3d_scale) / float(RenderScale.pixel_resolve()), 1.0)
		var px := PixelArt.view_height(get_tree()) / rows
		var ip := pl.get_global_transform_interpolated().origin
		_rows.append("%.5f,%.5f,%.4f,%.4f,%.4f,%.4f,%.4f,%.3f,%.6f" % [_t, d,
			cam.global_position.dot(b.x) / px, cam.global_position.dot(b.y) / px,
			ip.dot(b.x) / px, ip.dot(b.y) / px, pl.global_position.dot(b.x) / px,
			Engine.get_physics_interpolation_fraction(), px])
		if OS.get_environment("CAPTURE") != "" and _t > 0.6 and _imgs.size() < int(OS.get_environment("CAPTURE")):
			_imgs.append(get_viewport().get_texture().get_image())
		var secs := float(OS.get_environment("WALK_SECS")) if OS.get_environment("WALK_SECS") != "" else 3.0
		if _t > secs:
			Input.action_release(_act)
			var f := FileAccess.open(OS.get_environment("WALK_LOG"), FileAccess.WRITE)
			f.store_string("\n".join(_rows))
			f.close()
			for i in _imgs.size():
				_imgs[i].save_png(OS.get_environment("WALK_LOG").get_base_dir().path_join("rt/f_%03d.png" % i))
			print("WALK_LOG saved ", _rows.size() - 1, " frames")
			get_tree().quit()


## pixel_surface materials' sampling block to 1 render px (raw view: no stage, camera snaps per pixel).
static func _fix_resolve(root: Node) -> int:
	var n := 0
	var seen := {}
	for g in root.find_children("*", "GeometryInstance3D", true, false):
		var mats: Array = [(g as GeometryInstance3D).material_override]
		if g is MeshInstance3D and (g as MeshInstance3D).mesh:
			var mi := g as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				mats.append(mi.get_surface_override_material(i))
				mats.append(mi.mesh.surface_get_material(i))
		for m in mats:
			if m is ShaderMaterial and not seen.has(m) and m.shader and m.shader.resource_path.contains("pixel_"):
				seen[m] = true
				if m.get_shader_parameter(&"resolve") != null:
					m.set_shader_parameter(&"resolve", 1.0)
					n += 1
	return n
