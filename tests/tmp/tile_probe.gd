extends Node
# Prints a level's tile terrain heights (rows = z) - env LEVEL.
func _ready() -> void:
	var d: LevelData = ResourceLoader.load(OS.get_environment("LEVEL"), "", ResourceLoader.CACHE_MODE_IGNORE)
	for b in d.brushes:
		if b.pixel and b.pixel.terrain:
			var tt: TileTerrain = b.pixel.terrain
			print("origin ", b.transform.origin)
			for z in tt.size.y:
				var row := ""
				for x in tt.size.x:
					row += "%4.1f" % tt.top_y(Vector2i(x, z))
				print("z%2d %s" % [z, row])
		if String(b.tag) == "vines" or String(b.tag) == "gate":
			var bb := AABB(b.vertices[0], Vector3.ZERO)
			for v in b.vertices:
				bb = bb.expand(b.transform * v)
			print(b.tag, " ", bb)
	get_tree().quit()
