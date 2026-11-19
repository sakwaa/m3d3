extends Node
## A level file's baked triangles by visibility band (near / far stand-in / always), and its
## collision triangles by surface. LEVEL=path godot --headless --path . tests/pixel/level_bands.tscn

func _ready() -> void:
	var data: LevelData = ResourceLoader.load(OS.get_environment("LEVEL"), "", ResourceLoader.CACHE_MODE_IGNORE)
	var bands := {}
	for m in data.baked_meshes():
		var r: Vector2 = m.get_meta(&"range", Vector2.ZERO)
		var k := "always" if r == Vector2.ZERO else ("far stand-in (from %.0f m)" % r.x if r.x > 0.0 else "near (to %.0f m)" % r.y)
		bands[k] = bands.get(k, 0) + m.get_faces().size() / 3
	print("drawn: ", bands)
	var col := 0
	for p in data.baked_collision_parts:
		col += p.get_faces().size() / 3
	print("collision tris: %d in %d parts" % [col, data.baked_collision_parts.size()])
	get_tree().quit()
