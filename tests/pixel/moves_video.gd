extends Node
# In-game showcase of the movement animations on the tree lineup plot (tactics + LEVEL_OVERRIDE):
# a light push walking, building into the run, a running jump; a long drop off a tower (the
# flail) landing into a run at a climbable wall, a jump onto it, climbing, a jump back off it;
# a run and jump at a 2 m ledge (catch, pull up). Every 2nd physics frame -> OUT/v_####.png plus
# the player's screen spot / label / state (OUT/pos.txt).
var out := ""
var n := 0
var log_f: FileAccess
var label := ""
var p: Actor
var nosave := OS.get_environment("NOSAVE") != ""
const G := 1.0  # (the plot's ground)

func _box(center: Vector3, size: Vector3, surface := 0, col := Color(0.55, 0.5, 0.45)) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	if surface:
		cs.set_meta(Surface.META, surface)
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = N64Materials.actor(col)
	b.add_child(mi)
	get_tree().current_scene.add_child(b)
	b.global_position = center

func _frame() -> void:
	await get_tree().physics_frame
	if Engine.get_physics_frames() % 2 == 0:
		await RenderingServer.frame_post_draw
		if not nosave:
			get_viewport().get_texture().get_image().save_png(out.path_join("v_%04d.png" % n))
		var vp := get_viewport().get_visible_rect().size
		var sp := get_viewport().get_camera_3d().unproject_position(p.global_position + Vector3.UP * 0.9)
		log_f.store_line("%f %f %s vy %.2f v %.2f y %.2f %s %s x %.2f z %.2f lock %s" % [sp.x / vp.x, sp.y / vp.y, label, p.velocity.y, Vector2(p.velocity.x, p.velocity.z).length(), p.global_position.y, p.machine(&"Locomotion").current.name, p._anim.current_animation, p.global_position.x, p.global_position.z, str(p.lock.is_locked() if p.lock.has_method("is_locked") else p.lock)])
		n += 1

func _hold(dir: Vector3, frames: int) -> void:
	for i in frames:
		p.intent.move = dir
		await _frame()

func _jump() -> void:
	p.intent.press(&"jump")

func _settle(frames: int) -> void:
	p.intent.move = Vector3.ZERO
	for i in frames:
		await get_tree().physics_frame
		await get_tree().process_frame

func _ready() -> void:
	out = OS.get_environment("OUT")
	log_f = FileAccess.open(out.path_join("pos.txt"), FileAccess.WRITE)
	for i in 240:
		await get_tree().process_frame
	p = ZoneManager.player
	if nosave:
		var ss := p.get_world_3d().direct_space_state
		for zi in range(-14, 15):
			var row := "G %4.1f:" % (zi * 0.5)
			for xi in range(-30, 31):
				var q := PhysicsRayQueryParameters3D.create(Vector3(xi * 0.5, 30, zi * 0.5), Vector3(xi * 0.5, -30, zi * 0.5))
				var h := ss.intersect_ray(q)
				row += ("." if h and absf(h.position.y - 1.0) < 0.05 else ("#" if h else " "))
			print(row)
	p.scripted = true
	p.cushion_landing = false
	const WALL_X := 6.0
	_box(Vector3(WALL_X + 0.5, G + 3.0, 0.5), Vector3(1.0, 6.0, 3.0), Surface.CLIMBABLE, Color(0.5, 0.42, 0.32))  # (face at x = 6, towards -X: the camera's side)
	_box(Vector3(WALL_X + 1.0, G + 1.0, -3.5), Vector3(2.0, 2.0, 3.0))  # (a 2 m ledge, face at x = 6)
	_box(Vector3(-9.0, G + 4.0, 0.5), Vector3(3.0, 8.0, 3.0))  # (the tower: top 9, east edge x = -7.5)
	var east := Vector3(1, 0, 0)
	if OS.get_environment("LIVE") != "":
		# (LIVE=1: just the set - play it yourself, starting by the wall)
		p.scripted = false
		p.teleport(Transform3D(Basis.IDENTITY, Vector3(-2.0, G + 0.1, 0.5)))
		return
	# 1. a light push, building to the run, a running jump
	label = "walk_to_run"
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(-11.0, G + 0.1, 4.0)))
	await _settle(60)
	await _hold(east * 0.2, 70)
	await _hold(east * 0.45, 70)
	for i in 90:
		p.intent.move = east * lerpf(0.45, 1.0, i / 89.0)
		await _frame()
	await _hold(east, 30)
	label = "running_jump"
	_jump()
	await _hold(east, 70)
	await _hold(Vector3.ZERO, 30)
	# 2. off the tower: the flail, landing into a run, a jump onto the wall, climb, jump back off
	label = "long_fall"
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(-9.5, G + 8.1, 0.5)))
	await _settle(90)
	p.cushion_landing = true  # (no fall damage: the hurt reaction would cut the run)
	await _hold(east * 0.5, 20)
	while not p.is_on_floor() or p.global_position.y > G + 1.0:
		p.intent.move = east * 0.5
		await _frame()
	label = "run_to_wall"
	while p.global_position.x < WALL_X - 2.2:
		p.intent.move = east
		await _frame()
	label = "jump_to_climb"
	_jump()
	await _hold(east, 80)
	label = "climb"
	await _hold(east, 40)
	label = "jump_off_wall"
	p.intent.move = -east
	_jump()
	await _hold(-east, 60)
	await _hold(Vector3.ZERO, 30)
	# 3. a 2 m ledge: catch, pull up
	label = "jump_to_ledge"
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(-1.0, G + 0.1, -3.5)))
	await _settle(60)
	while p.global_position.x < WALL_X - 2.4:
		p.intent.move = east
		await _frame()
	_jump()
	await _hold(east, 140)
	await _hold(Vector3.ZERO, 30)
	log_f.close()
	get_tree().quit()
