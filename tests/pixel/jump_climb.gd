extends Node3D
# Jump -> climb (and OFF: climb -> jump): the player runs at a climbable wall (CASE=wall) or a ledge 2 m up (CASE=ledge),
# jumps and catches it. A side-on camera; every 2nd physics frame -> OUT/v_####.png, and the
# final bone positions each frame -> OUT/bones.txt (as walk_bones.gd).
var out := ""
var p: Actor
var skel: Skeleton3D
var log_f: FileAccess
var n := 0
const B := ["hips", "spine", "chest", "neck", "head", "thigh_L", "shin_L", "foot_L", "thigh_R", "shin_R", "foot_R", "upper_arm_L", "forearm_L", "hand_L", "upper_arm_R", "forearm_R", "hand_R"]

func box(pos: Vector3, size: Vector3, surface: int, col: Color) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.set_meta(Surface.META, surface)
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

func _dump() -> void:
	var ap: AnimationPlayer = p._anim
	var s := "ph 0 gait 0 v %.2f vy %.2f %s" % [Vector2(p.velocity.x, p.velocity.z).length(), p.velocity.y, String(p.machine(&"Locomotion").current.name)]
	for b in B:
		var o := skel.get_bone_global_pose(skel.find_bone(b)).origin
		s += " %s %.4f %.4f %.4f" % [b, o.x, o.y, o.z]
	var mp := skel.get_node_or_null(^"MotionPose")
	if mp:
		s += " DBG hand %.2f air %.2f fam %s reach %.2f infl %.2f" % [mp._hand_t, mp._air, mp._family, mp._reach, skel.get_node(^"ClimbRig").influence]
	log_f.store_line(s)

func _ready() -> void:
	out = OS.get_environment("OUT")
	log_f = FileAccess.open(out.path_join("bones.txt"), FileAccess.WRITE)
	var case := OS.get_environment("CASE") if OS.get_environment("CASE") != "" else "wall"
	box(Vector3(0, -0.5, 0), Vector3(40, 1, 40), 0, Color(0.35, 0.5, 0.3))
	if case == "wall":
		box(Vector3(0, 3, -0.5), Vector3(6, 6, 1), Surface.CLIMBABLE, Color(0.5, 0.45, 0.4))  # face z=0
	else:
		box(Vector3(0, 1.0, -1.0), Vector3(6, 2.0, 2), 0, Color(0.5, 0.45, 0.4))  # face z=0, top y=2
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(5.5, 1.6, 2.0)
	add_child(cam)
	cam.look_at(Vector3(0, 1.4, 2.0))
	cam.current = true
	p = (load("res://player/player.tscn") as PackedScene).instantiate()
	add_child(p)
	p.scripted = true
	p.global_position = Vector3(0, 0, 6.5)
	await get_tree().process_frame
	skel = p.find_children("*", "Skeleton3D", true, false)[0]
	if skel.get_node_or_null(^"MotionPose") == null:
		skel.add_child(MotionPose.new(p))  # (pixel rooms add it; this plain test scene doesn't)
	skel.skeleton_updated.connect(_dump)
	var run := float(OS.get_environment("RUN")) if OS.get_environment("RUN") != "" else 1.0
	var jump_at := int(OS.get_environment("JUMP_AT")) if OS.get_environment("JUMP_AT") != "" else 40
	# OFF=back / up: on the wall, a jump off it (stick away + jump: backwards off; up + jump with
	# nothing above in reach: a free jump) at frame 120
	var off := OS.get_environment("OFF")
	var frames := 200 if off != "" else 140
	for i in frames:
		p.intent.move = Vector3(0, 0, -run) if i < 100 else Vector3.ZERO
		if i == jump_at:
			p.intent.press(&"jump")
		if off != "" and i >= 116 and i < 175:
			p.intent.move = Vector3(0, 0, 1) if off == "back" else Vector3(1, 0, 0)
		if off != "" and i == 120:
			p.intent.press(&"jump")
		await get_tree().physics_frame
		if i % 2 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("v_%04d.png" % n))
			n += 1
	log_f.close()
	get_tree().quit()
