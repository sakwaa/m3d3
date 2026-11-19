extends Node
## The baker's collision for a level (build path, optimize on): triangles, window boxes, and
## what the opening brushes look like after BuildSimplify's copy.
##   LEVEL=path godot --headless --path . tests/pixel/collision_probe.tscn


func _ready() -> void:
	var data: LevelData = ResourceLoader.load(OS.get_environment("LEVEL"), "", ResourceLoader.CACHE_MODE_IGNORE)
	var simp: LevelData = BuildSimplify.optimized_copy(data).data
	var w := 0
	for br: LevelBrush in simp.brushes:
		if br and br.window:
			w += 1
	print("windows after simplify copy: %d" % w)
	for on in [false, true]:
		LevelBaker.simple_openings = on
		var res := LevelBaker.bake(data, true, true)
		print("simple openings %s: collision tris %d, window boxes %s" % [on, res.stats.collision_tris, res.stats.get("window_boxes")])
		var by: Dictionary = res.stats.collision_by_kind
		for k in by:
			by[k] = roundi(by[k])
		print("   by kind: ", by)
	get_tree().quit()
