extends Node
## Casts rays down at points of a zone (POINTS="x,z;x,z") and prints what each hits.
func _ready() -> void:
	var zone: Node = (load(OS.get_environment("ZONE")) as PackedScene).instantiate()
	add_child(zone)
	for i in 4:
		await get_tree().physics_frame
	var space := (zone as Node3D).get_world_3d().direct_space_state if zone is Node3D else get_viewport().find_world_3d().direct_space_state
	for pt in OS.get_environment("POINTS").split(";"):
		var v := pt.split_floats(",")
		var q := PhysicsRayQueryParameters3D.create(Vector3(v[0], 20.0, v[1]), Vector3(v[0], -20.0, v[1]))
		var hit := space.intersect_ray(q)
		print("RAY %s -> %s" % [pt, ("y %.3f on %s" % [hit.position.y, hit.collider.get_parent().name if hit.collider.get_parent() else hit.collider.name]) if not hit.is_empty() else "nothing"])
	get_tree().quit()
