extends Node
## Openings' collision in a built zone: rays through each opening's middle along its thin
## (through-the-wall) axis, from both sides. Windows should stop them; a doorway's middle
## (at 1 m up) should let them through (a door leaf, if any, is the door node's own).
##   ZONE=res://... [LEVEL_OVERRIDE=path] godot --path . tests/pixel/opening_rays.tscn


func _ready() -> void:
	var zone: Node = (load(OS.get_environment("ZONE")) as PackedScene).instantiate()
	var lr: LevelRoot = zone.find_children("*", "Node3D", true, false).filter(func(n): return n is LevelRoot)[0]
	if OS.get_environment("LEVEL_OVERRIDE") != "":
		lr.data = ResourceLoader.load(OS.get_environment("LEVEL_OVERRIDE"), "", ResourceLoader.CACHE_MODE_IGNORE)
	add_child(zone)
	for i in 4:
		await get_tree().physics_frame
	var space := (lr as Node3D).get_world_3d().direct_space_state
	var tally := {window_blocked = 0, window_open = 0, door_open = 0, door_blocked = 0}
	var open_windows := []
	var shut_doors := []
	for br: LevelBrush in lr.data.brushes:
		if br == null or br.opening_spec() == null or br.vertices.is_empty():
			continue
		var box := AABB(br.vertices[0], Vector3.ZERO)
		for v in br.vertices:
			box = box.expand(v)
		var xf := lr.global_transform * br.transform
		# The thin horizontal axis of the opening (local x or z).
		var axis := Vector3.RIGHT if box.size.x < box.size.z else Vector3.BACK
		var mid := box.get_center()
		if br.door or br.passage:
			mid.y = box.position.y + 1.0
		var through := (xf.basis * axis).normalized()
		var centre := xf * mid
		var hits := 0
		for s in [1.0, -1.0]:
			var q := PhysicsRayQueryParameters3D.create(centre + through * s * 1.5, centre)
			if not space.intersect_ray(q).is_empty():
				hits += 1
		if br.window:
			tally.window_blocked += 1 if hits > 0 else 0
			tally.window_open += 1 if hits == 0 else 0
			if hits == 0:
				open_windows.append(centre.snapped(Vector3.ONE * 0.1))
		else:
			# Through the middle of the doorway, end to end.
			var q := PhysicsRayQueryParameters3D.create(centre + through * 0.6, centre - through * 0.6)
			var hit := space.intersect_ray(q)
			tally.door_open += 1 if hit.is_empty() else 0
			tally.door_blocked += 0 if hit.is_empty() else 1
			if not hit.is_empty():
				shut_doors.append([centre.snapped(Vector3.ONE * 0.1), (hit.collider as Node).name])
	print("OPENINGS ", tally)
	print("windows with no collision: ", open_windows.slice(0, 10))
	print("doorways blocked (by): ", shut_doors.slice(0, 10))
	get_tree().quit()
