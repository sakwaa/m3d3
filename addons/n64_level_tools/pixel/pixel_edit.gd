@tool
class_name PixelEdit
extends RefCounted
## Editing operations for pixel-art rooms (Pixel Tools' brushes; also used by test setups):
## sculpting a grid brush's ground, adding a natural pond (a water brush and the bowl under
## it), painting grass in or out. Each changes LevelData / LevelBrush in place; the caller
## records undo and rebuilds the room.

enum Sculpt { RAISE, LOWER, SMOOTH, FLATTEN }


## Sculpts `brush` (a GRID brush) round `at` (level space): vertices within `radius` move by
## `amount` metres at the centre, falling off smoothly. FLATTEN pulls towards `at`'s height;
## SMOOTH towards the average of the vertices within the radius.
static func sculpt(brush: LevelBrush, at: Vector3, radius: float, amount: float, mode: Sculpt) -> bool:
	if brush == null or brush.vertices.is_empty():
		return false
	var xf := brush.transform
	var inv := xf.affine_inverse()
	var verts := brush.vertices
	var avg := 0.0
	var n := 0.0
	if mode == Sculpt.SMOOTH:
		for v in verts:
			var w := xf * v
			if Vector2(w.x - at.x, w.z - at.z).length() < radius:
				avg += w.y
				n += 1.0
		if n < 1.0:
			return false
		avg /= n
	var changed := false
	for i in verts.size():
		var w := xf * verts[i]
		var d := Vector2(w.x - at.x, w.z - at.z).length()
		if d >= radius:
			continue
		var k := smoothstep(radius, 0.0, d)
		match mode:
			Sculpt.RAISE:
				w.y += amount * k
			Sculpt.LOWER:
				w.y -= amount * k
			Sculpt.SMOOTH:
				w.y = lerpf(w.y, avg, clampf(k * 0.5, 0.0, 1.0))
			Sculpt.FLATTEN:
				w.y = lerpf(w.y, at.y, clampf(k, 0.0, 1.0))
		verts[i] = inv * w
		changed = true
	if changed:
		brush.vertices = verts
	return changed


## A natural pond at `centre` (x, z; level space) on `ground` (a GRID brush): the ground sunk
## into a bowl `depth` deep under it, and a water brush (a 48-sided cylinder, its rim pushed
## out by noise) just under ground level, reaching 6% past the shoreline so the bank hides its
## edge. Returns the water brush (added to `data`).
static func add_pond(data: LevelData, ground: LevelBrush, centre: Vector2, radius: float, depth := 0.55, seed := 3) -> LevelBrush:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.9
	noise.seed = seed
	var shore := func(ang: float) -> float:
		return radius * (1.0 + 0.16 * noise.get_noise_2d(cos(ang) * 1.3, sin(ang) * 1.3) + 0.06 * sin(ang * 3.0 + 1.0))
	var ground_y := 0.0
	var gxf := ground.transform
	var gv := ground.vertices
	var best := INF
	for v in gv:
		var w := gxf * v
		var d := Vector2(w.x, w.z).distance_to(centre)
		if d < best:
			best = d
			ground_y = w.y
	for i in gv.size():
		var w := gxf * gv[i]
		var o := Vector2(w.x, w.z) - centre
		var r_edge: float = shore.call(atan2(o.y, o.x))
		var k := o.length() / r_edge
		if k < 1.12:
			w.y = minf(w.y, ground_y + lerpf(-depth, 0.0, smoothstep(0.0, 1.12, k)))
			gv[i] = gxf.affine_inverse() * w
	ground.vertices = gv
	var pond := LevelBrush.new()
	pond.shape = BrushShapes.Shape.CYLINDER
	pond.segments = 48
	pond.size = Vector3(2.0, 0.04, 2.0)
	pond.tag = &"pixel_pond"
	pond.bake_mode = LevelBrush.BakeMode.VISUAL_ONLY
	pond.ensure_geometry()
	var pv := pond.vertices
	var pc := AABB(pv[0], Vector3.ZERO)
	for v in pv:
		pc = pc.expand(v)
	var c0 := pc.get_center()
	for i in pv.size():
		var d := Vector2(pv[i].x - c0.x, pv[i].z - c0.z)
		if d.length() > 0.01:
			var ang := atan2(d.y, d.x)
			var r: float = shore.call(ang) * 1.06
			pv[i] = Vector3(c0.x + cos(ang) * r, pv[i].y, c0.z + sin(ang) * r)
	pond.vertices = pv
	pond.transform.origin = Vector3(centre.x, ground_y - 0.08, centre.y) - c0
	var ws := PixelSurface.new()
	ws.water = true
	pond.pixel = ws
	data.brushes.append(pond)
	return pond


## Paints grass in (`erase` false: tufts gather here as against a wall) or out round `at`.
## Spots closer than half a radius to one already there are skipped (a drag doesn't pile up).
static func paint_grass(data: LevelData, at: Vector3, radius: float, erase: bool) -> bool:
	var spots := data.pixel_grass_spots
	if erase:
		var kept := PackedVector4Array()
		for s in spots:
			if Vector3(s.x, s.y, s.z).distance_to(at) > absf(s.w) + radius * 0.5 or s.w < 0.0:
				kept.append(s)
		kept.append(Vector4(at.x, at.y, at.z, -radius))
		data.pixel_grass_spots = kept
		return true
	for s in spots:
		if s.w > 0.0 and Vector3(s.x, s.y, s.z).distance_to(at) < radius * 0.5:
			return false
	spots.append(Vector4(at.x, at.y, at.z, radius))
	data.pixel_grass_spots = spots
	return true
