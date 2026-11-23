extends Node
# Spring arm clip 2 (tree plot): crouched picking, a wall ring (cling), drop, a ceiling ring
# (hang, lower, climb). Frames -> v_####.png + pos.txt; ARM log lines.
var out := ""
var n := 0
var log_f: FileAccess
var side_ring: Node

func _box(at: Vector3, size: Vector3, surface := 0) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	if surface:
		cs.set_meta(&"n64_surface", surface)
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = N64Materials.actor(Color(0.58, 0.54, 0.5))
	b.add_child(mi)
	get_tree().current_scene.add_child(b)
	b.global_position = at + Vector3.UP * size.y * 0.5

func _go(frames: int) -> void:
	var p = ZoneManager.player
	for i in frames:
		await get_tree().physics_frame
		if i % 2 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("v_%04d.png" % n))
			var vp := get_viewport().get_visible_rect().size
			var sp := get_viewport().get_camera_3d().unproject_position(p.global_position + Vector3.UP * 1.4)
			log_f.store_line("%f %f" % [sp.x / vp.x, sp.y / vp.y])
			n += 1

func _pick_ring(ring: Node) -> void:
	var p = ZoneManager.player
	Input.action_press(&"item_target"); await _go(20)
	var it = p.item_targeting
	for t in it.targets:
		if not t.scanned and t.get_parent() and t.get_parent().get_parent() == ring:
			it.selected = t
	await _go(4); Input.action_release(&"item_target")

func _ready() -> void:
	out = OS.get_environment("OUT")
	log_f = FileAccess.open(out.path_join("pos.txt"), FileAccess.WRITE)
	for i in 300:
		await get_tree().process_frame
	var p = ZoneManager.player
	var g := 1.0
	_box(Vector3(5.0, g, -5.2), Vector3(1.0, 4.0, 1.0))
	var wall_ring := HookTarget.new()
	get_tree().current_scene.add_child(wall_ring)
	wall_ring.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(4.5, g + 2.6, -5.2))
	# a slab overhead on two posts, a ring under it facing down
	_box(Vector3(-3.5, g, -6.5), Vector3(0.4, 4.5, 0.4))
	_box(Vector3(-3.5, g, -3.9), Vector3(0.4, 4.5, 0.4))
	_box(Vector3(-3.5, g + 4.5, -5.2), Vector3(2.0, 0.4, 3.0))
	var ceil_ring := HookTarget.new()
	get_tree().current_scene.add_child(ceil_ring)
	ceil_ring.global_transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-3.5, g + 4.5, -5.2))  # (+Z down)
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(0.5, g + 0.1, -5.2)))
	p.aim_item = p.aim_items[2]  # (the double spring arm)
	var ring2 := HookTarget.new()
	get_tree().current_scene.add_child(ring2)
	ring2.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(5.0, g + 2.6, -5.7))  # (the pillar's far side... facing -z)
	_box(Vector3(4.0, g, 0.5), Vector3(1.0, 4.0, 1.0))
	side_ring = HookTarget.new()
	get_tree().current_scene.add_child(side_ring)
	side_ring.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(3.5, g + 3.0, 0.5))
	for i in 60:
		await get_tree().process_frame
	await _go(10)
	await _pick_ring(wall_ring)
	await _go(60)
	print("ARM wall: ", p.state_of(&"Locomotion").name, " ", p.global_position.snapped(Vector3.ONE * 0.01), " facing ", p.facing.snapped(Vector3.ONE * 0.01))
	# line up a ring off to the side along the wall (the body turns round to it), then put it away
	Input.action_press(&"item_target"); await _go(16)
	for t in p.item_targeting.targets:
		if not t.scanned and t.get_parent() and t.get_parent().get_parent() == side_ring:
			p.item_targeting.selected = t
	await _go(24)
	var sel = p.item_targeting.selected
	print("ARM lining up side: facing ", p.facing.snapped(Vector3.ONE * 0.01), " aimL ", p.get_meta("pose_aim_L", -1), " sel ", sel.global_position if sel else null, " want ", p.get_node("Locomotion/SpringArm")._face_want)
	p.item_targeting.selected = null  # (put away without firing)
	Input.action_release(&"item_target")
	await _go(30)
	# chain to the ceiling ring with the other arm, straight from the wall (lining it up a moment)
	Input.action_press(&"item_target"); await _go(30)
	var it2 = p.item_targeting
	for t in it2.targets:
		if not t.scanned and t.get_parent() and t.get_parent().get_parent() == ceil_ring:
			it2.selected = t
	await _go(30)
	print("ARM lining up: aimR %s aimL %s crouch %s" % [p.get_meta("pose_aim_R", -1), p.get_meta("pose_aim_L", -1), p.get_meta("pose_crouch", -1)])
	Input.action_release(&"item_target")
	var arm = p.get_node(^"Locomotion/SpringArm")
	for i in 40:
		await _go(1)
		if i % 6 == 0:
			print("ARM chain f%d phase %s holding %s side %s at %s" % [i, LocoSpringArm.Phase.keys()[arm.phase], arm._holding, arm._arm_side, p.global_position.snapped(Vector3.ONE * 0.01)])
	await _go(40)
	print("ARM chained to ceiling: ", p.state_of(&"Locomotion").name, " ", p.global_position.snapped(Vector3.ONE * 0.01))
	var sk: Skeleton3D = p.find_children("*", "Skeleton3D", true, false)[0]
	for sd in ["L", "R"]:
		var hb := sk.find_bone("hand_" + sd)
		var sb := sk.find_bone("upper_arm_" + sd)
		print("ARM hang %s: shoulder %s hand %s aim %s" % [sd, (sk.global_transform * sk.get_bone_global_pose(sb).origin).snapped(Vector3.ONE * 0.01), (sk.global_transform * sk.get_bone_global_pose(hb).origin).snapped(Vector3.ONE * 0.01), p.get_meta("pose_aim_" + sd, 0.0)])
	print("ARM claw at ", arm.target, " side ", arm._arm_side)
	Input.action_press(&"jump"); await _go(8); Input.action_release(&"jump")
	await _go(40)
	Input.action_press(&"jump"); await _go(8); Input.action_release(&"jump")
	await _go(40)
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(0.5, g + 0.1, -5.2)))
	await _go(10)
	await _pick_ring(ceil_ring)
	await _go(50)
	print("ARM ceiling: ", p.state_of(&"Locomotion").name, " ", p.global_position.snapped(Vector3.ONE * 0.01), " aimR ", p.get_meta("pose_aim_R", -1), " aimL ", p.get_meta("pose_aim_L", -1), " side ", p.get_node("Locomotion/SpringArm")._arm_side, " phase ", p.get_node("Locomotion/SpringArm").phase)
	Input.action_press(&"move_back"); await _go(40); Input.action_release(&"move_back")
	print("ARM lowered: ", p.global_position.snapped(Vector3.ONE * 0.01))
	Input.action_press(&"move_forward"); await _go(25); Input.action_release(&"move_forward")
	print("ARM raised: ", p.global_position.snapped(Vector3.ONE * 0.01))
	await _go(10)
	log_f.close()
	get_tree().quit()
