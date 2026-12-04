extends Node
## Z-fighting finder for a built level: every brush's faces in world space (tile terrains as their
## tiles' quads), bucketed by plane; faces from DIFFERENT brushes in the same plane (within EPS),
## facing the same way, whose outlines overlap by more than MIN_AREA, flicker - reported by the
## pair of brush tags, with the total overlap and an example place.
##   LEVEL=res://zones/forest_tactics/hamlet_level.res tools/godot_run.sh --headless --path . tests/pixel/zfight_check.tscn
## [EPS=0.03 metres, apart along the normal, still counted as one plane; MIN_AREA=0.01 m2]

const MIN_AREA := 0.01
var EPS := 0.03


func _ready() -> void:
	if OS.get_environment("EPS") != "":
		EPS = float(OS.get_environment("EPS"))
	var path := OS.get_environment("LEVEL")
	var data: LevelData = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if data == null:
		printerr("no level at ", path)
		get_tree().quit(1)
		return
	var faces := []  # [normal, d, poly (world PackedVector3Array), brush index, tag]
	for bi in data.brushes.size():
		var b: LevelBrush = data.brushes[bi]
		if b == null or b.prop != null or b.bake_mode == LevelBrush.BakeMode.COLLISION_ONLY:
			continue
		if b.pixel and b.pixel.terrain:
			var by_kind: Dictionary = b.pixel.terrain.quads()
			for k in by_kind:
				var tris: PackedVector3Array = by_kind[k]
				for t in range(0, tris.size() - 2, 3):
					_add(faces, PackedVector3Array([b.transform * tris[t], b.transform * tris[t + 1], b.transform * tris[t + 2]]), bi, "terrain")
			continue
		b.ensure_geometry()
		if b.vertices.is_empty():
			continue
		var fs := b.get_faces()
		for f in fs:
			var poly := PackedVector3Array()
			for i in f:
				poly.append(b.transform * b.vertices[i])
			_add(faces, poly, bi, String(b.tag))
	# (bucket by quantised plane)
	var buckets := {}
	for fi in faces.size():
		var fc: Array = faces[fi]
		var n: Vector3 = fc[0]
		var key := "%d,%d,%d,%d" % [roundi(n.x * 20), roundi(n.y * 20), roundi(n.z * 20), roundi(float(fc[1]) / EPS)]
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(fi)
	var pairs := {}  # "tagA | tagB" -> [area, example, count]
	var checked := {}
	for key in buckets:
		var parts: PackedStringArray = String(key).split(",")
		var ids: Array = buckets[key].duplicate()
		# (and the neighbouring distance bucket: two planes EPS apart straddle a bucket edge)
		var nk := "%s,%s,%s,%d" % [parts[0], parts[1], parts[2], int(parts[3]) + 1]
		if buckets.has(nk):
			ids.append_array(buckets[nk])
		for a in ids.size():
			for c in range(a + 1, ids.size()):
				var fa: Array = faces[ids[a]]
				var fb: Array = faces[ids[c]]
				if fa[3] == fb[3]:
					continue
				var pk := "%d-%d" % [mini(ids[a], ids[c]), maxi(ids[a], ids[c])]
				if checked.has(pk):
					continue
				checked[pk] = true
				if (fa[0] as Vector3).dot(fb[0]) < 0.99 or absf(float(fa[1]) - float(fb[1])) > EPS:
					continue
				var area := _overlap(fa, fb)
				if area < MIN_AREA:
					continue
				var tags := [String(fa[4]), String(fb[4])]
				tags.sort()
				var tk := "%s | %s" % tags
				var e: Array = pairs.get(tk, [0.0, Vector3.ZERO, 0, Vector3.ZERO])
				e[0] += area
				if e[2] == 0:
					e[1] = _centre(fa[2])
					e[3] = fa[0]
				e[2] += 1
				pairs[tk] = e
	var keys := pairs.keys()
	keys.sort_custom(func(x, y): return pairs[x][0] > pairs[y][0])
	print("ZFIGHT %s: %d tag pairs" % [path, keys.size()])
	for k in keys:
		var e: Array = pairs[k]
		print("  %-40s %7.2f m2  %4d faces  e.g. at %s normal %s" % [k, e[0], e[2], (e[1] as Vector3).snapped(Vector3.ONE * 0.1), (e[3] as Vector3).snapped(Vector3.ONE * 0.01)])
	get_tree().quit()


func _add(faces: Array, poly: PackedVector3Array, bi: int, tag: String) -> void:
	if poly.size() < 3:
		return
	var n := (poly[1] - poly[0]).cross(poly[2] - poly[0])
	for i in range(2, poly.size() - 1):
		if n.length() > 1e-6:
			break
		n = (poly[i] - poly[0]).cross(poly[i + 1] - poly[0])
	if n.length() < 1e-6:
		return
	n = n.normalized()
	if n.y < -0.5:
		return  # (undersides: never seen from above)
	faces.append([n, n.dot(poly[0]), poly, bi, tag])


func _centre(p: PackedVector3Array) -> Vector3:
	var c := Vector3.ZERO
	for v in p:
		c += v
	return c / p.size()


## Overlap area of two coplanar polygons (projected onto the plane's dominant axes).
func _overlap(fa: Array, fb: Array) -> float:
	var n: Vector3 = fa[0]
	var ax := n.abs()
	var drop := 0 if ax.x >= ax.y and ax.x >= ax.z else (1 if ax.y >= ax.z else 2)
	var pa := _to2(fa[2], drop)
	var pb := _to2(fb[2], drop)
	if not _boxes_meet(pa, pb):
		return 0.0
	var inter := Geometry2D.intersect_polygons(pa, pb)
	var area := 0.0
	for poly in inter:
		area += absf(_area(poly))
	# (projected area back to the plane's own)
	return area / maxf([ax.x, ax.y, ax.z].max(), 1e-3)


func _to2(p: PackedVector3Array, drop: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in p:
		out.append(Vector2(v.y, v.z) if drop == 0 else (Vector2(v.x, v.z) if drop == 1 else Vector2(v.x, v.y)))
	return out


func _boxes_meet(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	var ra := Rect2(a[0], Vector2.ZERO)
	for v in a:
		ra = ra.expand(v)
	var rb := Rect2(b[0], Vector2.ZERO)
	for v in b:
		rb = rb.expand(v)
	return ra.grow(0.001).intersects(rb.grow(0.001))


func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5
