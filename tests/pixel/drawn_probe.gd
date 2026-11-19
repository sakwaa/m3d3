extends Node
## Drawn triangles by what they come from (before the never-seen cull), and the biggest brushes.
##   LEVEL=path godot --headless --path . tests/pixel/drawn_probe.tscn
func _ready() -> void:
	var data: LevelData = ResourceLoader.load(OS.get_environment("LEVEL"), "", ResourceLoader.CACHE_MODE_IGNORE)
	var res := LevelBaker.bake(data, true, true)
	print("DRAWN %d by kind %s" % [res.stats.baked_tris, res.stats.drawn_by_kind])
	var rows := []
	for b: LevelBrush in data.brushes:
		if b == null:
			continue
		var t := 0
		var thin := 0
		for f in b.get_face_count():
			t += b.face_counts[f] - 2
			var r := b.get_face_planar_rect(f)
			if minf(r.size.x, r.size.y) < 0.15:
				thin += b.face_counts[f] - 2
		rows.append([t, thin, LevelBaker._collision_kind(b, Vector3.UP), String(b.tag), b.get_face_count()])
	rows.sort_custom(func(a, c): return a[0] > c[0])
	var by := {}
	for r in rows:
		var k: String = r[2]
		var e: Array = by.get_or_add(k, [0, 0, 0])
		e[0] += 1; e[1] += r[0]; e[2] += r[1]
	print("EDITOR brushes by kind [count, tris, tris on faces under 15 cm]: ", by)
	for r in rows.slice(0, 8):
		print("  ", r)
	get_tree().quit()
