extends Node
## Real input (Input.action_press, not scripted intent): attack presses in the combat lab,
## logging Aspect's movement. ENEMY=1 dummy / 2 shield dummy, put NEAR=1 1.3 m ahead; STICK=1 run.
func _press(a: StringName) -> void:
	Input.action_press(a)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(a)

func _ready() -> void:
	for i in 40:
		await get_tree().process_frame
	var w := 0
	while Cutscenes.is_playing() and w < 1500:
		await get_tree().process_frame
		w += 1
	print("CUT waited ", w, " playing ", Cutscenes.is_playing())
	var p := ZoneManager.player
	var lab := get_tree().current_scene.get_node_or_null(^"CombatLab")
	if OS.get_environment("ENEMY") == "1":
		lab._dummy("Dummy", false, false)
	if OS.get_environment("ENEMY") == "2":
		lab._dummy("Shield dummy", true, false)
	for i in 30:
		await get_tree().physics_frame
	if OS.get_environment("NEAR") == "1":
		for n in lab.spawned:
			n.global_position = p.global_position + Vector3(p.facing.x, 0, p.facing.z).normalized() * 1.3
	var z0 := p.global_position
	for i in 100:
		if OS.get_environment("STICK") == "1":
			var hold_to := int(OS.get_environment("HOLD_TO")) if OS.get_environment("HOLD_TO") != "" else 50
			if i < hold_to:
				Input.action_press(&"move_forward")  # (every frame: a lost focus drops held actions)
			elif i == hold_to:
				Input.action_release(&"move_forward")
		var second := int(OS.get_environment("SECOND")) if OS.get_environment("SECOND") != "" else 45
		if i == 5 or (i == second and OS.get_environment("ONE") == ""):
			_press(&"attack")
		await get_tree().physics_frame
		var a = p.machine(&"Action").current
		print("F %d pos %s v %s act %s loco %s move %s vec %s scr %s pm %s" % [i, (p.global_position - z0).snapped(Vector3.ONE * 0.01), p.velocity.snapped(Vector3.ONE * 0.01), a.name, p.machine(&"Locomotion").current.name, p.intent.move.snapped(Vector3.ONE * 0.01), Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back"), p.scripted, p.process_mode])
	get_tree().quit()
