extends Node
## Combat lab take / replay (INJECT for tests/pixel/play_override.tscn, ZONE = the lab): a
## Wolfos, a take of 4 s of real input (run at it, swing, roll), then the replay; prints
## Aspect's and the Wolfos's positions / health every 30 frames in both, to compare.
var lab: Node
var p: Actor

func _ready() -> void:
	for i in 40:
		await get_tree().process_frame
	while Cutscenes.is_playing():
		await get_tree().process_frame
	lab = get_tree().current_scene.get_node(^"CombatLab")
	p = ZoneManager.player
	lab._wolfos(1)
	for i in 20:
		await get_tree().physics_frame
	lab.start_take()
	await _drive("TAKE")
	for i in 30:
		await get_tree().physics_frame
	lab.replay()
	for i in 240:
		await get_tree().physics_frame
		if i % 30 == 0:
			_print("REPLAY", i)
	get_tree().quit()

func _drive(tag: String) -> void:
	for i in 240:
		Input.action_press(&"move_forward", 1.0 if i < 50 or (i > 150 and i < 170) else 0.0)
		if i >= 50 and i <= 150:
			Input.action_release(&"move_forward")
		if i in [55, 75, 95, 160]:
			Input.action_press(&"attack")
		if i in [58, 78, 98, 163]:
			Input.action_release(&"attack")
		if i == 120:
			Input.action_press(&"roll")
		if i == 123:
			Input.action_release(&"roll")
		await get_tree().physics_frame
		if i % 30 == 0:
			_print(tag, i)
	Input.action_release(&"move_forward")

func _print(tag: String, i: int) -> void:
	var w: Actor = lab.spawned[0] if not lab.spawned.is_empty() and is_instance_valid(lab.spawned[0]) else null
	print("%s %3d P %s hp%d %s | W %s hp%d %s" % [tag, i, p.global_position.snapped(Vector3.ONE * 0.01), p.health, p.state_of(Actor.ACTION).name,
		w.global_position.snapped(Vector3.ONE * 0.01) if w else "-", w.health if w else 0, w.state_of(Actor.ACTION).name if w else "-"])
