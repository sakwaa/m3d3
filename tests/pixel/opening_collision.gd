extends Node
## Doors / windows: colliding triangles per brush, how many are on small faces (trim), and
## the brush's height off the ground. LEVEL=path godot --headless --path . tests/pixel/opening_collision.tscn

func _ready() -> void:
	var data: LevelData = ResourceLoader.load(OS.get_environment("LEVEL"), "", ResourceLoader.CACHE_MODE_IGNORE)
	var rows := []
	var tot := {all = 0, small = 0, high = 0, facing_in = 0}
	for br: LevelBrush in data.brushes:
		if br == null or br.opening_spec() == null or br.bake_mode == LevelBrush.BakeMode.VISUAL_ONLY:
			continue
		var t := 0
		var small := 0
		var lo := INF
		var hi := -INF
		for f in br.get_face_count():
			if not br.face_collides(f):
				continue
			var n := br.face_counts[f] - 2
			t += n
			var r := br.get_face_planar_rect(f)
			if minf(r.size.x, r.size.y) < 0.15:
				small += n
		for v in br.vertices:
			var w := br.transform * v
			lo = minf(lo, w.y)
			hi = maxf(hi, w.y)
		tot.all += t
		tot.small += small
		if lo > 2.0:
			tot.high += t
		rows.append([br.opening_spec().get_class() if br.opening_spec() else "", String(br.tag), t, small, snappedf(lo, 0.1), snappedf(hi, 0.1)])
	rows.sort_custom(func(a, b): return a[2] > b[2])
	for r in rows.slice(0, 12):
		print(r)
	print("openings %d: colliding tris %d, on faces under 15 cm wide %d, wholly above 2 m %d" % [rows.size(), tot.all, tot.small, tot.high])
	get_tree().quit()
