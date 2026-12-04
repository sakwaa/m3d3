extends Node
## OoT ledge climbs from the ground (LocoGround._try_ledge_climb): the player walks into blocks
## of each height (Aspect, size 0.91: 1.46 m body - hop to 1.06 m, climb up to 1.52 / 2.07, jump up
## to hang to 2.88; one inside a NoClimbZone, one with its wall painted No ledge grab) and
## should end on top of those in reach - by a hop, a climb up or a jump up to hang then pulling
## up - and stay at the foot of the rest. Prints each case's states and LEDGE PASS / FAIL.
##   tools/godot_run.sh --headless --path . tests/climb/ledge_climb.tscn   (CASE=name: one)

# [name, block height, expect on top, NoClimbZone, wall surface, push seconds]
const CASES := [
	["step 0.3", 0.3, true, false, 0, 2.0],
	["hop 0.5", 0.5, true, false, 0, 2.0],
	["hop 0.9", 0.9, true, false, 0, 2.0],
	["low 1.2", 1.2, true, false, 0, 3.0],
	["high 1.7", 1.7, true, false, 0, 3.0],
	["grab 2.3", 2.3, true, false, 0, 4.5],
	["too high 3.2", 3.2, false, false, 0, 3.0],
	["zone 1.2", 1.2, false, true, 0, 2.5],
	["painted 1.2", 1.2, false, false, Surface.NO_LEDGE, 2.5],
]

var fails := 0


func _ready() -> void:
	var only := OS.get_environment("CASE")
	for c in CASES:
		if only != "" and c[0] != only:
			continue
		await _run(c)
	print("LEDGE %s (%d fails)" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails else 0)


func _box(parent: Node, pos: Vector3, size: Vector3, surface := 0) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.set_meta(Surface.META, surface)
	b.add_child(cs)
	b.position = pos
	parent.add_child(b)


func _run(c: Array) -> void:
	var world := Node3D.new()
	add_child(world)
	var h: float = c[1]
	_box(world, Vector3(0, -0.5, 0), Vector3(30, 1, 30))
	# the block: its front face at z = -1, 4 m wide, 4 m deep
	_box(world, Vector3(0, h * 0.5, -6), Vector3(4, h, 10), c[4])
	if c[3]:
		var z := NoClimbZone.new()
		z.size = Vector3(5, 2, 1.5)
		z.position = Vector3(0, h, -1)
		world.add_child(z)
	var p: Actor = (load("res://player/player.tscn") as PackedScene).instantiate()
	world.add_child(p)
	p.scripted = true
	p.global_position = Vector3(0, 0, 1.5)
	var seen := []
	var t := 0.0
	var top := 0.0
	while t < c[5]:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		# (pushing until it's up there)
		p.intent.move = Vector3(0, 0, -1) if p.global_position.z > -2.0 or p.global_position.y < h - 0.1 else Vector3.ZERO
		var s := String(p.state_of(&"Locomotion").name)
		if seen.is_empty() or seen[-1] != s:
			seen.append(s)
		top = maxf(top, p.global_position.y)
		if OS.get_environment("TRACE") != "":
			print("  %.2f %s y %.2f z %.3f v (%.2f %.2f) floor %s" % [t, s, p.global_position.y, p.global_position.z, p.velocity.y, p.velocity.z, p.is_on_floor()])
	# let it settle
	for i in 30:
		p.intent.move = Vector3.ZERO
		await get_tree().physics_frame
	var on_top := p.global_position.y > h - 0.1 and p.global_position.z < -1.0
	var ok: bool = on_top == c[2]
	if not ok:
		fails += 1
	print("%s %-13s end y %.2f z %.2f  %s" % ["  ok  " if ok else "  FAIL", c[0], p.global_position.y, p.global_position.z, " > ".join(seen)])
	world.queue_free()
	await get_tree().process_frame
