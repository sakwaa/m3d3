extends Node
## Brushes in a level: shape, world centre (of its box), size, yaw, segments, tag.
##   LEVEL=path godot --headless --path . tests/pixel/find_stairs.tscn


func _ready() -> void:
	var data: LevelData = ResourceLoader.load(OS.get_environment("LEVEL"), "", ResourceLoader.CACHE_MODE_IGNORE)
	for i in data.brushes.size():
		var b: LevelBrush = data.brushes[i]
		if b == null or b.vertices.is_empty():
			continue
		var box := AABB(b.transform * b.vertices[0], Vector3.ZERO)
		for v in b.vertices:
			box = box.expand(b.transform * v)
		print("BRUSH %d %s centre %s box %s yaw %.1f segments %s tag %s faces %d" % [i, BrushShapes.Shape.keys()[b.shape],
			box.get_center().snapped(Vector3.ONE * 0.1), box.size.snapped(Vector3.ONE * 0.1),
			rad_to_deg(b.transform.basis.get_euler().y), b.segments, b.tag, b.get_face_count()])
	get_tree().quit()
