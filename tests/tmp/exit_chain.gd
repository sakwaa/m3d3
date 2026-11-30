extends Node
## EXITS="ToKiln,ToEdge": walks out through each Passage in turn (each in the zone reached by the
## last), printing where the player ends up after each.
func _ready() -> void:
	for i in 40:
		await get_tree().process_frame
	for ex in OS.get_environment("EXITS").split(",", false):
		while Cutscenes.is_playing() or ZoneManager.busy:
			await get_tree().process_frame
		for i in 30:
			await get_tree().physics_frame
		var zone: Node = ZoneManager.get(&"zone") if ZoneManager.get(&"zone") else get_tree().current_scene
		var pass_node := zone.find_child(ex, true, false) as Node3D
		var p: Actor = ZoneManager.player
		print("CHAIN in ", zone.name, " at ", p.global_position, " -> ", ex, " at ", pass_node.global_position if pass_node else Vector3.INF)
		p.scripted = true
		var start_zone := zone
		for i in 1500:
			if ZoneManager.get(&"zone") != start_zone or not is_instance_valid(pass_node):
				break
			var mouth := pass_node.global_position + pass_node.global_basis.z * 3.0
			var flat := p.global_position - mouth
			flat.y = 0
			var lateral := (flat - pass_node.global_basis.z * flat.dot(pass_node.global_basis.z)).length()
			var to := (mouth if lateral > 0.6 and flat.dot(pass_node.global_basis.z) > -0.5 else pass_node.global_position - pass_node.global_basis.z * 6.0) - p.global_position
			to.y = 0
			p.intent.move = to.normalized()
			await get_tree().physics_frame
			if i % 120 == 0:
				print("   t", i, " pos ", p.global_position, " vel ", p.velocity)
		p.intent.move = Vector3.ZERO
		for i in 120:
			await get_tree().physics_frame
		var z2: Node = ZoneManager.get(&"zone")
		print("CHAIN now in ", z2.name if z2 else "?", " at ", ZoneManager.player.global_position)
	get_tree().quit()
