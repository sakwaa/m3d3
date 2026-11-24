extends Node
## INJECT probe (play_override, ZONE=desert_tactics/mesas): drops the player into the shifting-sand channel (plan (2, -10)) and lets go: they
## should be carried south (plan +z = level -z) and end in the deadly sand (void-out). FLOW
## lines: position over time.
func _ready() -> void:
	for i in 40:
		await get_tree().process_frame
	var p: Actor = ZoneManager.player
	p.scripted = true
	p.global_position = Vector3(-2.0, 2.0, 10.0)
	for i in 20:
		await get_tree().physics_frame
	var z0 := p.global_position.z
	for i in 360:
		p.intent.move = Vector3.ZERO
		await get_tree().physics_frame
		if i == 100:
			for k in p.get_slide_collision_count():
				var c := p.get_slide_collision(k)
				print("FLOW hit ", c.get_collider(), " at ", c.get_position().snappedf(0.05), " n ", c.get_normal().snappedf(0.01))
			var q := PhysicsRayQueryParameters3D.create(p.global_position + Vector3(0, 1.0, 0), p.global_position + Vector3(0, 1.0, -1.5))
			print("FLOW ahead ", p.get_world_3d().direct_space_state.intersect_ray(q))
		if i % 30 == 0:
			print("FLOW t", i, " pos ", p.global_position.snappedf(0.1), " surf ", p.get(&"floor_surface"), " impulse ", p.impulse.snappedf(0.1))
	print("FLOW moved ", snappedf(p.global_position.z - z0, 0.1), " along z")
	get_tree().quit()
