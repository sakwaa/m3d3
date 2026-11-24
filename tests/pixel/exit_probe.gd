extends Node
## Walks the player out through a Passage (INJECT for play_override; EXIT=node name) and prints
## the zone it ends up in.
func _ready() -> void:
	for i in 40:
		await get_tree().process_frame
	while Cutscenes.is_playing():
		await get_tree().process_frame
	var zone: Node = ZoneManager.get(&"zone") if ZoneManager.get(&"zone") else get_tree().current_scene
	print("EXIT probe start: scene ", get_tree().current_scene.name, " zone ", zone.name if zone else "-")
	var pass_node := zone.find_child(OS.get_environment("EXIT"), true, false) as Node3D
	var p: Actor = ZoneManager.player
	print("EXIT probe from ", zone.name, " via ", pass_node)
	p.scripted = true
	if OS.get_environment("NEAR") == "1":
		p.global_position = pass_node.global_position + pass_node.global_basis.z * 2.0 + Vector3.UP * 0.2  # (start just inside it)
	for i in 360:
		if not is_instance_valid(pass_node):
			break
		var to := pass_node.global_position - pass_node.global_basis.z * 2.5 - p.global_position
		to.y = 0
		p.intent.move = to.normalized()
		await get_tree().physics_frame
		if i % 60 == 0 and is_instance_valid(pass_node):
			for c in pass_node.get_children(true):
				if c is Area3D:
					print("  t", i, " area mask ", c.collision_mask, " player layer ", p.collision_layer, " in group ", p.is_in_group(&"player"), " overlaps ", (c as Area3D).get_overlapping_bodies().size(), " pos ", p.global_position, " area at ", (c as Area3D).global_position, " busy ", ZoneManager.busy)
	for i in 120:
		await get_tree().physics_frame
	var z2: Node = ZoneManager.get(&"zone")
	print("EXIT probe now in ", z2.name if z2 else "?", " at ", ZoneManager.player.global_position)
	get_tree().quit()
