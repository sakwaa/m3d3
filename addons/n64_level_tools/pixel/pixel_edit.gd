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


## A pixel tree (a cylinder brush whose look draws it as a tree: PixelSurface.tree) standing
## at `at` (level space, its foot), `height` tall, the crown 0.7 of it across.
static func add_tree(data: LevelData, at: Vector3, height: float, style := 0) -> LevelBrush:
	var br := LevelBrush.new()
	br.shape = BrushShapes.Shape.CYLINDER
	br.size = Vector3(height * 0.7, height, height * 0.7)
	br.segments = 8
	br.tag = &"pixel_tree"
	br.ensure_geometry()
	var bb := AABB(br.vertices[0], Vector3.ZERO)
	for v in br.vertices:
		bb = bb.expand(v)
	br.transform = Transform3D(Basis.IDENTITY, at) * Transform3D(Basis.IDENTITY, -Vector3(bb.get_center().x, bb.position.y, bb.get_center().z))
	var ts := PixelSurface.new()
	ts.tree = true
	ts.tree_style = style
	br.pixel = ts
	data.add_brush(br)
	return br


## The pixel trees standing within `radius` of `at` (level space, on the ground plane).
static func trees_near(data: LevelData, at: Vector3, radius: float) -> Array[LevelBrush]:
	var out: Array[LevelBrush] = []
	for b in data.brushes:
		if b and b.pixel and b.pixel.tree:
			var o := b.transform * Vector3.ZERO
			var foot := Vector2(o.x, o.z)
			# (the brush's origin is offset from its foot by the cylinder's own centre: use its bounds)
			if not b.vertices.is_empty():
				var c := Vector3.ZERO
				for v in b.vertices:
					c += v
				c = b.transform * (c / b.vertices.size())
				foot = Vector2(c.x, c.z)
			if foot.distance_to(Vector2(at.x, at.z)) <= radius:
				out.append(b)
	return out


enum Tile { RAISE, LOWER, LEVEL, PAINT }

## The tile-terrain brush under a level-space point (or the first one), or null.
static func terrain_brush(data: LevelData, hit_brush: LevelBrush = null) -> LevelBrush:
	if hit_brush and hit_brush.pixel and hit_brush.pixel.terrain:
		return hit_brush
	for b in data.brushes:
		if b and b.pixel and b.pixel.terrain:
			return b
	return null


## A tile edit round a level-space point: tiles whose middle is within `radius` (metres; at
## least the one under it) raised / lowered by `amount` steps, levelled to `level`, or painted
## `kind`. `done` (tile -> true) keeps a drag from touching a tile twice in one stroke.
## The brush's polygons are rebuilt. True if anything changed.
static func tile_edit(b: LevelBrush, at: Vector3, radius: float, mode: Tile, amount := 1, level := 0, kind := 0, done := {}) -> bool:
	var tt: TileTerrain = b.pixel.terrain
	var lp := b.transform.affine_inverse() * at
	var centre := tt.tile_at(lp)
	var reach := maxi(int(ceil(radius / tt.tile)), 0)
	var changed := false
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var c := centre + Vector2i(dx, dz)
			if not tt.inside(c) or done.has(c):
				continue
			var mid := Vector2((c.x + 0.5) * tt.tile, (c.y + 0.5) * tt.tile)
			if c != centre and mid.distance_to(Vector2(lp.x, lp.z)) > radius:
				continue
			done[c] = true
			var h := tt.height_at(c)
			match mode:
				Tile.RAISE:
					tt.set_tile(c, h + amount)
				Tile.LOWER:
					tt.set_tile(c, h - amount)
				Tile.LEVEL:
					tt.set_tile(c, level)
				Tile.PAINT:
					tt.set_tile(c, h, kind)
			changed = true
	if changed:
		tt.build_into(b)
	return changed


## A new tile terrain (16 x 16 tiles, 2 steps tall) with its corner snapped to the grid near
## `at` (level space), added to `data`.
static func add_terrain(data: LevelData, at: Vector3) -> LevelBrush:
	var tt := TileTerrain.new()
	var b := LevelBrush.new()
	b.tag = &"tile_terrain"
	var s := PixelSurface.new()
	s.terrain = tt
	b.pixel = s
	b.transform = Transform3D(Basis.IDENTITY, Vector3(snappedf(at.x - tt.size.x * tt.tile * 0.5, tt.tile), 0.0,
		snappedf(at.z - tt.size.y * tt.tile * 0.5, tt.tile)))
	tt.build_into(b)
	data.brushes.append(b)
	return b
