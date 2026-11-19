extends Node
## Prints the player model's skeleton bones and the mesh pieces under it (names, bounds).
func _ready() -> void:
	var p: Node3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	add_child(p)
	await get_tree().process_frame
	await get_tree().process_frame
	for sk in p.find_children("*", "Skeleton3D", true, false):
		var s := sk as Skeleton3D
		for i in s.get_bone_count():
			var g := s.get_bone_global_pose(i)
			print("BONE %s parent %d origin %s" % [s.get_bone_name(i), s.get_bone_parent(i), g.origin.snapped(Vector3.ONE * 0.01)])
	for mi in p.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		print("MESH %s path %s aabb %s mat %s" % [m.name, p.get_path_to(m), m.get_aabb(), m.material_override.resource_path if m.material_override else (m.mesh.surface_get_material(0).get_class() if m.mesh and m.mesh.get_surface_count() > 0 and m.mesh.surface_get_material(0) else "-")])
	get_tree().quit()
