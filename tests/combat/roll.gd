extends Node3D
## The dodge roll (LocoRoll): Aspect runs a moment, rolls (CASE=roll), rolls then attacks mid-
## tumble (CASE=buffer: the swing as the get-up starts), or runs off a ledge (CASE=ledge: the
## auto-jump). Side-on camera; every 2nd physics frame -> OUT/v_####.png, and per frame
## OUT/log.txt: position, Locomotion / Action states, invulnerable, pose_roll.
## Z-targeting (facing held -Z, Parallel): CASE=side (stick +X: the side roll), back (stick +Z:
## the backflip), sidewall / backwall (the same into a wall: dizzy). Logged "hipsup": the hips'
## up vector (the turn's direction).
var out := ""
var p: Actor
var log_f: FileAccess
var n := 0
var skel: Skeleton3D
var _pose := [0.0, 0.0, 0.0]  # head up, chest up, head back (deg) - read after the modifiers
var _hips_up := Vector3.UP

func _read_pose() -> void:
	var hb := skel.get_bone_global_pose(skel.find_bone(&"head")).basis
	var cb := skel.get_bone_global_pose(skel.find_bone(&"chest")).basis
	# (model faces -Z: the head tipped back past the chest's line = turned about +X the other way)
	_hips_up = (p.global_basis * skel.global_basis * skel.get_bone_global_pose(skel.find_bone(&"hips")).basis).y.normalized()
	_pose = [hb.y.normalized().y, cb.y.normalized().y,
		rad_to_deg(cb.y.normalized().signed_angle_to(hb.y.normalized(), cb.x.normalized()))]

func box(pos: Vector3, size: Vector3, col: Color) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	bm.material = m
	mi.mesh = bm
	b.add_child(mi)
	b.position = pos
	add_child(b)

func _ready() -> void:
	out = OS.get_environment("OUT")
	DirAccess.make_dir_recursive_absolute(out)
	log_f = FileAccess.open(out.path_join("log.txt"), FileAccess.WRITE)
	var case := OS.get_environment("CASE") if OS.get_environment("CASE") != "" else "roll"
	if case == "ledge":
		box(Vector3(0, -0.5, 4), Vector3(40, 1, 12), Color(0.35, 0.5, 0.3))  # ends at z = -2
		box(Vector3(0, -3.5, -12), Vector3(40, 1, 16), Color(0.3, 0.42, 0.28))  # 3 m below
	else:
		box(Vector3(0, -0.5, 0), Vector3(40, 1, 40), Color(0.35, 0.5, 0.3))
	if case == "sidewall":
		box(Vector3(1.6, 1.0, 7), Vector3(0.4, 2, 6), Color(0.6, 0.55, 0.5))
	if case == "backwall":
		box(Vector3(0, 1.0, 8.6), Vector3(6, 2, 0.4), Color(0.6, 0.55, 0.5))
	var zcase := case in ["side", "back", "sidewall", "backwall", "sidetarget", "sideunlock"]
	# (CASE=sidetarget: locked on a target 3 m ahead - the side roll circles it; sideunlock: the
	# lock let go mid-roll - it carries on the way it was going)
	var tgt := Node3D.new()
	tgt.position = Vector3(0, 0, 4.0)
	add_child(tgt)
	if case in ["sidetarget", "sideunlock"]:
		box(Vector3(0, 0.4, 4.0), Vector3(0.3, 0.8, 0.3), Color(0.8, 0.3, 0.3))
	for i in 8:
		box(Vector3(-1.2, 0.05, 6 - i * 2), Vector3(0.2, 0.1, 1), Color(0.8, 0.8, 0.75))  # metre marks
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(4.5, 0.9, 3.6)
	cam.fov = 40.0
	add_child(cam)
	cam.look_at(Vector3(0, 0.6, 3.6))
	if case == "guard":
		cam.position = Vector3(2.2, 1.3, 4.6)
		cam.look_at(Vector3(0, 0.9, 7.0))
	if zcase:
		# (from behind and above: the side roll's lean and the flip's arc both show)
		cam.position = Vector3(2.5, 2.2, 13.5) if case.begins_with("side") else Vector3(6.0, 1.2, 7.5)
		cam.look_at(Vector3(0.8 if case.begins_with("side") else 0.0, 0.6, 7.0 if case.begins_with("side") else 8.0))
	p = (load("res://player/player.tscn") as PackedScene).instantiate()
	add_child(p)
	p.scripted = true
	p.global_position = Vector3(0, 0, 7.0)
	await get_tree().process_frame
	if OS.get_environment("STYLE") != "":
		load("res://tests/pixel/char_styles.gd").apply(p, OS.get_environment("STYLE"))
	cam.make_current()  # (over the player's own camera)
	skel = p.find_children("*", "Skeleton3D", true, false)[0]
	if skel.get_node_or_null(^"MotionPose") == null:
		skel.add_child(MotionPose.new(p))
	skel.skeleton_updated.connect(_read_pose)
	var frames := 150 if case == "ledge" else 110
	var run_for := 150 if case == "ledge" else 60
	for i in frames:
		p.intent.move = Vector3(0, 0, -1) if i < run_for else Vector3.ZERO
		if case == "runroll":
			p.intent.move = Vector3(0, 0, -1)
		if zcase:
			p.face_dir = Vector3(0, 0, -1)
			if case in ["sidetarget", "sideunlock"]:
				p.face_dir = Vector3.ZERO
				p.face_target = tgt if not (case == "sideunlock" and i >= 37) else null
			p.facing = Vector3(0, 0, -1) if i < 25 else p.facing
			p.intent.move = Vector3.ZERO
			if i >= 28 and i <= 32:
				p.intent.move = Vector3(1, 0, 0) if case.begins_with("side") else Vector3(0, 0, 1)
		if case == "lunge":
			# (CASE=lunge: running at -Z, swing at 30 with the stick held; at 62 the stick to +X
			# and swing again - it should turn and step that way)
			p.intent.move = Vector3(0, 0, -1) if i < 62 else (Vector3(1, 0, 0) if i < 75 else Vector3.ZERO)
			if i == 30 or i == 62:
				p.intent.press(&"attack")
		if case == "chain":
			# (CASE=chain: stood, attack at 30 and again at 36 - early, mid-swing: buffered, it
			# chains when the cancel window opens)
			p.intent.move = Vector3.ZERO
			if i == 30 or i == 36:
				p.intent.press(&"attack")
		if case == "guard":
			# (CASE=guard: stood, guard held from 20)
			p.intent.move = Vector3.ZERO
			p.intent.hold(&"guard", i >= 20)
			p.call(&"_update_sword", 1.0 / 60.0)  # (scripted: drive() doesn't draw it)
		if case != "ledge" and case != "lunge" and case != "guard" and case != "chain" and i == 30:  # (CASE=runroll: the stick held throughout)
			p.intent.press(&"roll")
		if case == "buffer" and i == 36:
			var r = p.machine(&"Locomotion").current
			if r is LocoRoll:
				r.buffer_attack()
		await get_tree().physics_frame
		var loco: StringName = p.machine(&"Locomotion").current.name
		var act: StringName = p.machine(&"Action").current.name
		log_f.store_line("%d x %.3f face %s z %.3f y %.3f vz %.2f %s %s inv %s roll %s headup %.2f chestup %.2f headback %.0f hipsup %s lift %.2f" % [i, p.global_position.x, p.facing.snapped(Vector3.ONE * 0.01), p.global_position.z, p.global_position.y, p.velocity.z, loco, act, p.has_meta(&"invulnerable"), p.get_meta(&"pose_roll", Vector2.ZERO), _pose[0], _pose[1], _pose[2], _hips_up.snapped(Vector3.ONE * 0.01), float(p.get_meta(&"pose_roll_lift", 0.0))])
		if case == "guard" and i % 10 == 0:
			var sh = p.get(&"_shield")
			if sh:
				var b: Basis = sh.global_basis.orthonormalized()
				var rel: Vector3 = sh.global_position - p.global_position
				print("SHIELD %d normal %s up(z) %s rel %s facing %s" % [i, b.y.snapped(Vector3.ONE * 0.01), b.z.snapped(Vector3.ONE * 0.01), rel.snapped(Vector3.ONE * 0.01), p.facing])
		if i % 2 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("v_%04d.png" % n))
			n += 1
	log_f.close()
	get_tree().quit()
