extends Node
## NeighbourPreview on the tactics back lanes (in memory, nothing saved): previews come from
## the green and riverside, all visual only and outside the lanes' own ground. NBPREVIEW PASS / FAIL.
##   tools/godot_run.sh --headless --path . tests/tools/neighbour_preview_test.tscn

func _ready() -> void:
	var scene := (load("res://zones/market_tactics/lanes.tscn") as PackedScene).instantiate()
	var root: LevelRoot
	for n in scene.find_children("*", "", true, false):
		if n is LevelRoot:
			root = n
	root.data = root.data.duplicate(true)
	var before := root.data.brushes.size()
	var res := NeighbourPreview.refresh(root, scene)
	print("added %d from %s; missing %s; brushes %d -> %d" % [res.added.size(), res.zones, res.missing, before, root.data.brushes.size()])
	# (the tactics builder already drew its own previews the same way: most copies should land
	# right on one of them if the lining up is the same)
	var own := {}
	for b in root.data.brushes:
		if b.tag != NeighbourPreview.TAG:
			own[(b.transform.origin).snappedf(0.05)] = true
	var on := 0
	for b: LevelBrush in res.added:
		if own.has(b.transform.origin.snappedf(0.05)):
			on += 1
	# offsets to the nearest same-tag, same-size builder brush
	var offs := {}
	for b: LevelBrush in res.added.slice(0, 40):
		var best := INF
		var bo := Vector3.ZERO
		for o in root.data.brushes:
			if o.tag == NeighbourPreview.TAG or o.size != b.size or o.vertices.size() != b.vertices.size():
				continue
			var d := o.transform.origin.distance_to(b.transform.origin)
			if d < best:
				best = d
				bo = o.transform.origin - b.transform.origin
		var k := bo.snappedf(0.5)
		offs[k] = offs.get(k, 0) + 1
	print("offsets: ", offs)
	print("copies landing on the builder's own previews: %d of %d" % [on, res.added.size()])
	var ok: bool = res.added.size() > 0 and res.zones.size() == 2
	for b: LevelBrush in res.added:
		if b.bake_mode != LevelBrush.BakeMode.VISUAL_ONLY:
			ok = false
	# again: replaces, doesn't pile up
	var res2 := NeighbourPreview.refresh(root, scene)
	print("again %d, brushes %d" % [res2.added.size(), root.data.brushes.size()])
	ok = ok and root.data.brushes.size() == before + res2.added.size() and on >= res.added.size() * 0.9
	print("NBPREVIEW %s" % ("PASS" if ok else "FAIL"))
	scene.free()
	get_tree().quit(0 if ok else 1)
