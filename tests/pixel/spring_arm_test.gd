extends Node
# Spring arm (LocoSpringArm via ItemTargeting): on the tree lineup plot (LEVEL_OVERRIDE), a pillar with a HookTarget
# 2.5 m up its face, and a tall block with a face painted Hookshot. Equips the spring arm, picks
# with item_target (hold / release), logs the arm's phases and the player. OUT=dir: frames.
var out := ""
var n := 0

func _box(at: Vector3, size: Vector3, surface := 0) -> StaticBody3D:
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
	mi.material_override = N64Materials.actor(Color(0.55, 0.5, 0.45) if not surface else Color(0.5, 0.36, 0.22))
	b.add_child(mi)
	get_tree().current_scene.add_child(b)
	b.global_position = at + Vector3.UP * size.y * 0.5
	return b

func _snap(tag := "") -> void:
	if out == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("s_%03d%s.png" % [n, tag]))
	n += 1

func _pick(seconds: float) -> void:
	Input.action_press(&"item_target")
	for i in int(seconds * 60):
		await get_tree().process_frame
	var it = ZoneManager.player.item_targeting
	print("ARM picker targets ", it.targets.size(), " selected ", it.selected.global_position if it.selected else null)
	Input.action_release(&"item_target")

func _watch(frames: int) -> void:
	var p = ZoneManager.player
	var arm = p.get_node_or_null(^"Locomotion/SpringArm")
	var last := ""
	for i in frames:
		await get_tree().physics_frame
		var st := String(p.state_of(&"Locomotion").name)
		var ph: String = (LocoSpringArm.Phase.keys()[arm.phase] if st == "SpringArm" else "")
		var s := st + " " + ph
		if s != last:
			print("ARM f%d %s at %s" % [i, s, p.global_position.snapped(Vector3.ONE * 0.01)])
			last = s
		if i % 6 == 0:
			await _snap()

func _ready() -> void:
	out = OS.get_environment("OUT")
	for i in 300:
		await get_tree().process_frame
	var p = ZoneManager.player
	var g := 1.0  # (the tree lineup plot's top: LEVEL_OVERRIDE=trees.res)
	# a pillar 4 m ahead with a ring on its near face, 2.5 m up
	var pillar := _box(Vector3(12.0, g, 0.0), Vector3(1.0, 4.0, 1.0))
	var ht := HookTarget.new()
	get_tree().current_scene.add_child(ht)
	ht.global_transform = Transform3D(Basis.IDENTITY, Vector3(12.0, g + 2.5, 0.5))  # (+Z out of the face, towards +z)
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(12.0, g + 0.1, 5.0)))
	p.aim_item = p.aim_items[1]
	for i in 60:
		await get_tree().process_frame
	await _snap("_start")
	await _pick(0.6)
	await _watch(150)
	# drop, then a painted wall: a tall block, its faces Hookshot
	Input.action_press(&"jump")
	for i in 8:
		await get_tree().physics_frame
	Input.action_release(&"jump")
	print("ARM after jump: ", p.state_of(&"Locomotion").name)
	ht.queue_free()
	for i in 90:
		await get_tree().process_frame
	_box(Vector3(7.0, g, 4.5), Vector3(2.0, 3.0, 2.0), Surface.HOOKSHOT)
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(12.0, g + 0.1, 4.5)))
	for i in 60:
		await get_tree().process_frame
	await _pick(0.6)
	await _watch(150)
	print("ARM end at ", p.global_position.snapped(Vector3.ONE * 0.01), " state ", p.state_of(&"Locomotion").name)
	get_tree().quit()
