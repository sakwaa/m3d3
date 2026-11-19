extends Node
## Edge-hunting test levels from the overworld test room's box: OUT_DIR/box_two.res (the two
## 2 m blocks as they stand, side by side) and OUT_DIR/box_one.res (one 4 x 2 x 2 m block in
## their place). Nothing else (no ground, no other shapes). Unbuilt: build each with
## tests/zones/build_bake.tscn LEVEL_IN=... (the overworld scene hosts it).
##   OUT_DIR=/abs/dir godot --headless --path . tests/pixel/box_void_levels.tscn


func _ready() -> void:
	var src: LevelData = ResourceLoader.load("res://zones/overworld/overworld_level.res", "", ResourceLoader.CACHE_MODE_IGNORE)
	var dir := OS.get_environment("OUT_DIR")
	var two := src.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL) as LevelData
	var keep: Array[LevelBrush] = []
	for i in [1, 2]:
		keep.append((src.brushes[i] as LevelBrush).duplicate(true))
	two.brushes = keep
	print("two blocks: ", ResourceSaver.save(two, dir.path_join("box_two.res")))
	var one := src.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL) as LevelData
	var b := (src.brushes[1] as LevelBrush).duplicate(true) as LevelBrush
	b.size = Vector3(4, 2, 2)
	b.ensure_geometry()
	# (centred where the pair stood: x 3..7, z -4..-2, y 0..2)
	var box := AABB(b.transform * b.vertices[0], Vector3.ZERO)
	for v in b.vertices:
		box = box.expand(b.transform * v)
	b.transform.origin += Vector3(5, 1, -3) - box.get_center()
	var one_list: Array[LevelBrush] = [b]
	one.brushes = one_list
	box = AABB(b.transform * b.vertices[0], Vector3.ZERO)
	for v in b.vertices:
		box = box.expand(b.transform * v)
	print("one block: ", ResourceSaver.save(one, dir.path_join("box_one.res")), " box ", box)
	# box_ground.res: the two blocks and the room's ground platform (brush 0) only.
	var gr := src.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL) as LevelData
	var gl: Array[LevelBrush] = []
	for i in [0, 1, 2]:
		gl.append((src.brushes[i] as LevelBrush).duplicate(true))
	gr.brushes = gl
	print("box and ground: ", ResourceSaver.save(gr, dir.path_join("box_ground.res")))
	get_tree().quit()
