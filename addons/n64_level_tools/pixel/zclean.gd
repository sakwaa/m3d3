@tool
class_name ZClean
extends RefCounted
## Z-fighting clean-up for a generated level (the setup builders run it last): faces of DIFFERENT
## brushes lying in the same plane (within EPS), facing the same way and overlapping flicker as
## the view moves - a gable wall over a roof's end, a beam's top on the wall's, a gate's face on
## the town wall's. For each such pair:
##  - same look and the smaller face wholly inside the other: the smaller (a duplicate) is hidden
##    - not drawn, still collides (face_bake 2); fewer triangles;
##  - otherwise (different looks, or only partly over each other): the smaller brush is moved
##    NUDGE metres out along that face's normal - the detail laid on top stays on top.
## Two rounds (a nudge can meet something else). No triangles added. Tile terrains, props,
## trees, water and collision-only brushes are left alone.

const EPS := 0.002
const NUDGE := 0.01
const MIN_AREA := 0.005


## Cleans `data` in place: {hidden: faces hidden, nudged: brushes moved, left: pairs still
## coplanar after the rounds}.
static func run(data: LevelData) -> Dictionary:
	var stats := {hidden = 0, nudged = 0, left = 0}
	for round in 2:
		var r := _round(data)
		stats.hidden += r[0]
		stats.nudged += r[1]
		stats.left = r[2]
		if r[0] + r[1] == 0:
			break
	return stats


static func _skip(b: LevelBrush) -> bool:
	return b == null or b.prop != null or b.bake_mode == LevelBrush.BakeMode.COLLISION_ONLY or b.rope_style != null \
		or (b.pixel and (b.pixel.terrain or b.pixel.tree or b.pixel.water))


## [hidden, nudged, pairs found]
static func _round(data: LevelData) -> Array:
	var faces := []  # [normal, d, poly (world), brush index, face index, area, brush volume]
	var vol := {}
	for bi in data.brushes.size():
		var b: LevelBrush = data.brushes[bi]
		if _skip(b):
			continue
		b.ensure_geometry()
		if b.vertices.is_empty():
			continue
		var bb := AABB(b.vertices[0], Vector3.ZERO)
		for v in b.vertices:
			bb = bb.expand(v)
		vol[bi] = bb.get_volume()
		var fs := b.get_faces()
		for fi in fs.size():
			if not b.face_visual(fi):
				continue
			var poly := PackedVector3Array()
			for i in fs[fi]:
				poly.append(b.transform * b.vertices[i])
			var n := _normal(poly)
			if n == Vector3.ZERO:
				continue
			faces.append([n, n.dot(poly[0]), poly, bi, fi, _area3(poly, n), vol[bi]])
	var buckets := {}
	for k in faces.size():
		var f: Array = faces[k]
		var n: Vector3 = f[0]
		var key := Vector4i(roundi(n.x * 50.0), roundi(n.y * 50.0), roundi(n.z * 50.0), roundi(float(f[1]) / (EPS * 2.0)))
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(k)
	var hidden := 0
	var moved := {}  # brush index -> nudge (world)
	var found := 0
	var seen := {}
	for key: Vector4i in buckets:
		var ids: Array = buckets[key].duplicate()
		var nk := Vector4i(key.x, key.y, key.z, key.w + 1)
		if buckets.has(nk):
			ids.append_array(buckets[nk])
		for a in ids.size():
			for c in range(a + 1, ids.size()):
				var fa: Array = faces[ids[a]]
				var fb: Array = faces[ids[c]]
				if fa[3] == fb[3] or (fa[0] as Vector3).dot(fb[0]) < 0.999 or absf(float(fa[1]) - float(fb[1])) > EPS:
					continue
				var pk := Vector2i(mini(ids[a], ids[c]), maxi(ids[a], ids[c]))
				if seen.has(pk):
					continue
				seen[pk] = true
				var ov := _overlap(fa, fb)
				if ov < MIN_AREA:
					continue
				found += 1
				# (the smaller face: a duplicate to hide; the smaller BRUSH: the detail laid on the
				# other - a gable row on a roof's end, a beam on a wall - the one that moves)
				var small: Array = fa if float(fa[5]) <= float(fb[5]) else fb
				var big: Array = fb if small == fa else fa
				var bs: LevelBrush = data.brushes[small[3]]
				var bb: LevelBrush = data.brushes[big[3]]
				if ov >= float(small[5]) * 0.97 and _same_look(bs, bb):
					_hide(bs, small[4])
					hidden += 1
					continue
				var mover: Array = fa if float(fa[6]) <= float(fb[6]) else fb
				if OS.get_environment("ZCLEAN_DEBUG") != "" and (String(bs.tag) + String(bb.tag)).contains(OS.get_environment("ZCLEAN_DEBUG")):
					print("ZCLEAN pair %s(%d, vol %.3f) / %s(%d, vol %.3f) n %s ov %.3f -> move %s" % [bs.tag, small[3], small[6], bb.tag, big[3], big[6], small[0], ov, data.brushes[mover[3]].tag])
				var step := (mover[0] as Vector3) * NUDGE
				var mi: int = mover[3]
				if moved.has(mi) and (moved[mi] as Vector3).dot(step) < -1e-6:
					# (already moved the other way - a box between two ends: its partner moves)
					var other: Array = fb if mover == fa else fa
					mi = other[3]
					step = (other[0] as Vector3) * NUDGE
				if not moved.has(mi):
					moved[mi] = step
				elif (moved[mi] as Vector3).dot(step) < 1e-6 and (moved[mi] as Vector3).dot(step) > -1e-6:
					moved[mi] = (moved[mi] as Vector3) + step  # (a second face, square to the first)
	for bi in moved:
		var b: LevelBrush = data.brushes[bi]
		b.transform = Transform3D(b.transform.basis, b.transform.origin + (moved[bi] as Vector3))
	return [hidden, moved.size(), found]


static func _same_look(a: LevelBrush, b: LevelBrush) -> bool:
	var pa := a.pixel
	var pb := b.pixel
	if pa == null or pb == null:
		return pa == pb
	return pa.image == pb.image and pa.color.is_equal_approx(pb.color) and pa.cap == pb.cap and pa.pattern == pb.pattern


static func _hide(b: LevelBrush, f: int) -> void:
	var fb := b.face_bake
	if fb.size() < b.get_face_count():
		fb.resize(b.get_face_count())  # (new entries 0: as the brush)
	fb[f] = 2  # (collision only: not drawn)
	b.face_bake = fb


static func _normal(poly: PackedVector3Array) -> Vector3:
	for i in range(1, poly.size() - 1):
		var n := (poly[i] - poly[0]).cross(poly[i + 1] - poly[0])
		if n.length() > 1e-6:
			return n.normalized()
	return Vector3.ZERO


static func _area3(poly: PackedVector3Array, n: Vector3) -> float:
	var s := Vector3.ZERO
	for i in poly.size():
		s += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(s.dot(n)) * 0.5


static func _overlap(fa: Array, fb: Array) -> float:
	var n: Vector3 = fa[0]
	var ax := n.abs()
	var drop := 0 if ax.x >= ax.y and ax.x >= ax.z else (1 if ax.y >= ax.z else 2)
	var pa := _to2(fa[2], drop)
	var pb := _to2(fb[2], drop)
	var ra := Rect2(pa[0], Vector2.ZERO)
	for v in pa:
		ra = ra.expand(v)
	var rb := Rect2(pb[0], Vector2.ZERO)
	for v in pb:
		rb = rb.expand(v)
	if not ra.grow(0.001).intersects(rb.grow(0.001)):
		return 0.0
	var area := 0.0
	for poly in Geometry2D.intersect_polygons(pa, pb):
		var s := 0.0
		for i in poly.size():
			s += poly[i].x * poly[(i + 1) % poly.size()].y - poly[(i + 1) % poly.size()].x * poly[i].y
		area += absf(s) * 0.5
	return area / maxf(maxf(ax.x, ax.y), maxf(ax.z, 1e-3))


static func _to2(p: PackedVector3Array, drop: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in p:
		out.append(Vector2(v.y, v.z) if drop == 0 else (Vector2(v.x, v.z) if drop == 1 else Vector2(v.x, v.y)))
	return out
