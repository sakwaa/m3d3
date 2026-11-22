extends Node
# Ground feel (Actor._ground_feel): run straight, a turn (speed, bank - the body's up leaning
# into the turn's centre), a reversal (skid), letting go (slide). INJECT for play_override.
func _press(a: Array) -> void:
	for x in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
		Input.action_release(x)
	for x in a:
		Input.action_press(x)


func _ready() -> void:
	for i in 300:
		await get_tree().process_frame
	var p = ZoneManager.player
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(-2, 2.6, -6)))
	for i in 30:
		await get_tree().process_frame
	_press([&"move_right"])
	var sp := []
	for i in 40:
		await get_tree().physics_frame
		sp.append(Vector2(p.velocity.x, p.velocity.z).length())
	print("FEEL accel: speed by frame ", sp.slice(18, 40).map(func(x): return snappedf(x, 0.1)))
	# turn: right -> forward (90 deg)
	_press([&"move_forward"])
	var inside := 0
	var outside := 0
	var minsp := 99.0
	var prev: Vector2 = Vector2(p.velocity.x, p.velocity.z)
	for i in 30:
		await get_tree().physics_frame
		var v := Vector2(p.velocity.x, p.velocity.z)
		minsp = minf(minsp, v.length())
		var turn := prev.angle_to(v)
		prev = v
		if absf(turn) > 0.01 and p.get(&"body"):
			var up: Vector3 = (p.get(&"body") as Node3D).global_basis.y
			var left := Vector2(-v.y, v.x).normalized()  # (the left of the motion in x,z... sign by turn)
			var centre_side := left * signf(turn)
			var lean := Vector2(up.x, up.z).dot(centre_side)
			if lean > 0.01:
				inside += 1
			elif lean < -0.01:
				outside += 1
	print("FEEL turn: min speed %.2f (straight %.2f), bank into turn %d / away %d frames" % [minsp, sp[39], inside, outside])
	for i in 30:
		await get_tree().physics_frame
	# reverse
	var v0 := Vector2(p.velocity.x, p.velocity.z)
	_press([&"move_back"])
	var skid := 0
	var tilt := 0.0
	for i in 40:
		await get_tree().physics_frame
		if p.get(&"_skidding"):
			skid += 1
		tilt = minf(tilt, float(p.get(&"_lean")))
	print("FEEL reverse: from %.2f, skid %d frames, lean back %.2f, now %.2f along the new way" % [v0.length(), skid, tilt, Vector2(p.velocity.x, p.velocity.z).dot(-v0.normalized())])
	# let go
	_press([])
	var t := 0
	for i in 60:
		await get_tree().physics_frame
		if Vector2(p.velocity.x, p.velocity.z).length() > 0.05:
			t += 1
	print("FEEL stop: slide %d frames" % t)
	get_tree().quit()
