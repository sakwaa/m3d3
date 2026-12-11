@tool
class_name TileTerrain
extends Resource
## Tactics-map ground on a uniform grid (a pixel-art room's PixelSurface.terrain): `size`
## tiles of `tile` metres, each a column `heights` steps of `step` metres tall (from `base`
## up) with a kind (`kinds`: an index into `looks`). Its brush's polygons are made from it
## (tops, the sides where neighbours differ - split at every step, so no T-junctions - and
## the outer walls; build_into) for collision and the editor; the pixel room draws each kind
## with its look, and floods every tile below `water_level` steps (a water surface over it).
## Edited in the editor with Pixel Tools' tile brushes (raise, lower, paint a kind).
## The grid's corner is the brush's origin; x along +X, z along +Z.

## (the desert's: CLAY cracked hardpan, ROCK sandstone, DUNE the deadly sand, FLOW deadly sand
## that runs - their surfaces set by `surfaces`)
enum Kind { GRASS, PATH, DIRT, SAND, STONE, WATER, CLAY, ROCK, DUNE, FLOW }
const KIND_NAMES := ["Grass", "Path", "Dirt", "Sand", "Stone", "Water", "Clay", "Rock", "Dune", "Flow"]
## Flooded tiles' look (a river bed), whatever their kind.
const BED := 99
## A hole: no column at all - a shaft down through the terrain (its neighbours' sides run down
## to the base, the underside left open there). set_tile(c, 0, HOLE).
const HOLE := 98

@export var size := Vector2i(16, 16):
	set(v):
		size = Vector2i(maxi(v.x, 1), maxi(v.y, 1))
		_fit()
		emit_changed()
@export_range(0.25, 4.0, 0.05, "suffix:m") var tile := 1.2:
	set(v):
		tile = v
		emit_changed()
@export_range(0.1, 2.0, 0.05, "suffix:m") var step := 0.6:
	set(v):
		step = v
		emit_changed()
## Where the columns stand on (metres, below the lowest tile).
@export var base := -1.8:
	set(v):
		base = v
		emit_changed()
## Tiles lower than this many steps are under water (0: none).
@export_range(0, 16) var water_level := 1:
	set(v):
		water_level = v
		emit_changed()
## How far under the water level the surface sits (metres): the bank stands a little proud.
@export_range(0.0, 0.5, 0.01, "suffix:m") var water_drop := 0.22:
	set(v):
		water_drop = v
		emit_changed()
## Each kind's look (Kind order); empty entries take the default.
@export var looks: Array[PixelSurface] = []:
	set(v):
		looks = v
		emit_changed()
## How far a waterfall is set back into its cliff (metres): the notch it falls in, the stone
## either side standing in front of the water.
@export_range(0.0, 0.6, 0.01, "suffix:m") var fall_inset := 0.18:
	set(v):
		fall_inset = v
		emit_changed()
@export_storage var heights := PackedInt32Array()
@export_storage var kinds := PackedByteArray()


func _init() -> void:
	_fit()


func _fit() -> void:
	var n := size.x * size.y
	if heights.size() != n:
		var h := PackedInt32Array()
		h.resize(n)
		h.fill(2)
		heights = h
	if kinds.size() != n:
		var k := PackedByteArray()
		k.resize(n)
		kinds = k


func index(c: Vector2i) -> int:
	return c.y * size.x + c.x


func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < size.x and c.y < size.y


func height_at(c: Vector2i) -> int:
	return heights[index(c)] if inside(c) else -1


func kind_at(c: Vector2i) -> int:
	return kinds[index(c)] if inside(c) else 0


func set_tile(c: Vector2i, h: int, k := -1) -> void:
	if not inside(c):
		return
	var hs := heights
	hs[index(c)] = clampi(h, 0, 32)
	heights = hs
	if k >= 0:
		var ks := kinds
		ks[index(c)] = k
		kinds = ks
	emit_changed()


## The tile under a point (brush space).
func tile_at(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / tile), floori(p.z / tile))


func top_y(c: Vector2i) -> float:
	if is_hole(c):
		return base
	return height_at(c) * step


func water_y() -> float:
	return water_level * step - water_drop


## A tile's water surface (metres): a Water tile's a step over its own floor (a stream on an
## upper tier), else the terrain's water level.
func water_y_at(c: Vector2i) -> float:
	if kind_at(c) == Kind.WATER:
		return (height_at(c) + 1) * step - water_drop
	return water_y()


func flooded(c: Vector2i) -> bool:
	if is_hole(c):
		return false
	return height_at(c) < water_level or kind_at(c) == Kind.WATER


func is_hole(c: Vector2i) -> bool:
	return inside(c) and kinds[index(c)] == HOLE


## The look of a kind: the terrain's own, else the default.
func look(k: int) -> PixelSurface:
	if k >= 0 and k < looks.size() and looks[k] != null:
		return looks[k]
	return default_look(k)


static var _defaults := {}

static func default_look(k: int) -> PixelSurface:
	if _defaults.has(k):
		return _defaults[k]
	var s := PixelSurface.new()
	match k:
		Kind.GRASS:
			s.image = "rock/stone_wall_rubble"  # (the cliff faces; the top is the room's grass cap)
			s.cap = true
			s.moss = 0.25
		Kind.PATH:
			s.image = "rock/cobblestone_square"
			s.moss = 0.15
		Kind.DIRT:
			s.image = "ground/dirt_ground_px"
		Kind.SAND:
			s.image = "ground/sand_2_px"
		Kind.STONE:
			s.image = "rock/stone_blocks_granite"
			s.moss = 0.3
		Kind.CLAY:
			s.image = "ground/brown_earth_1_px"
		Kind.ROCK:
			s.image = "rock/sandstone_2"
		Kind.DUNE, Kind.FLOW:
			s.image = "ground/sand_ripples_px"
		BED:
			s.image = "ground/mud"
	_defaults[k] = s
	return s


## The faces, grouped by look: {kind: [quads (4 brush-space corners each) ...]}. A flooded
## tile's faces belong to its kind too (the bed); its side faces split at every step.
func quads() -> Dictionary:
	var out := {}
	var add := func(k: int, q: Array) -> void:
		if not out.has(k):
			out[k] = []
		out[k].append(q)
	for z in size.y:
		for x in size.x:
			var c := Vector2i(x, z)
			if is_hole(c):
				continue
			var k := BED if flooded(c) else kind_at(c)
			var y := top_y(c)
			# (a fall's side is notched: the tile's top and face set back by fall_inset there)
			var cut := {}
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if is_fall(c, d):
					cut[d] = fall_inset
			var x0: float = x * tile + cut.get(Vector2i(-1, 0), 0.0)
			var z0: float = z * tile + cut.get(Vector2i(0, -1), 0.0)
			var x1: float = x * tile + tile - cut.get(Vector2i(1, 0), 0.0)
			var z1: float = z * tile + tile - cut.get(Vector2i(0, 1), 0.0)
			add.call(k, [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), y])
			for d: Vector2i in cut:
				_notch(c, d, add)
			# sides: down to each lower neighbour (the room's edge: to the base), a quad per step
			for nb in [[Vector2i(1, 0), Vector3(x1, 0, z0), Vector3(x1, 0, z1)], [Vector2i(-1, 0), Vector3(x0, 0, z1), Vector3(x0, 0, z0)],
					[Vector2i(0, 1), Vector3(x1, 0, z1), Vector3(x0, 0, z1)], [Vector2i(0, -1), Vector3(x0, 0, z0), Vector3(x1, 0, z0)]]:
				var n: Vector2i = c + nb[0]
				var open := not inside(n) or is_hole(n)  # (the room's edge, or a hole: down to the base)
				var lo := base if open else top_y(n)
				if lo >= y - 0.001:
					continue
				var a: Vector3 = nb[1]
				var b: Vector3 = nb[2]

				# (split at the step heights - a neighbour across may break the wall at any of them)
				var ys: Array[float] = [y]
				var s := floorf((y - 0.001) / step) * step
				while s > lo + 0.001:
					ys.append(s)
					s -= step
				if open:
					ys.append(base)
				else:
					ys.append(lo)
				for i in ys.size() - 1:
					var hi := ys[i]
					var lw := ys[i + 1]
					add.call(k, [Vector3(a.x, hi, a.z), Vector3(b.x, hi, b.z), Vector3(b.x, lw, b.z), Vector3(a.x, lw, a.z), y])
	return out


## A notch's sides and floor (a fall's slot, `d` from tile `c`): the neighbours either side
## exposed down the slot's depth (their kind's look), the lower neighbour's floor carried in.
func _notch(c: Vector2i, d: Vector2i, add: Callable) -> void:
	var n := c + d
	var lo := top_y(n)
	var y := top_y(c)
	var lat := Vector2i(d.y, d.x)  # (across the fall)
	var e := Vector3(c.x * tile, 0, c.y * tile) + Vector3(tile, 0, tile) * 0.5 + Vector3(d.x, 0, d.y) * tile * 0.5  # (the edge's middle)
	var back := -Vector3(d.x, 0, d.y) * fall_inset
	for sgn in [-1, 1]:
		var m: Vector2i = c + lat * int(sgn)
		var mk: int = BED if (inside(m) and flooded(m)) else kind_at(m)
		var top: float = minf(top_y(m), maxf(y, water_y_at(c))) if inside(m) else y
		if top <= lo + 0.001:
			continue
		var side: Vector3 = Vector3(lat.x, 0, lat.y) * float(sgn) * tile * 0.5
		var p0 := e + side
		var p1 := e + side + back
		var q := [Vector3(p0.x, top, p0.z), Vector3(p1.x, top, p1.z), Vector3(p1.x, lo, p1.z), Vector3(p0.x, lo, p0.z), top,
			-Vector3(lat.x, 0, lat.y) * float(sgn)]
		add.call(mk, q)
	# the floor of the slot at the lower neighbour's height
	var a := e + Vector3(lat.x, 0, lat.y) * tile * 0.5
	var b := e - Vector3(lat.x, 0, lat.y) * tile * 0.5
	add.call(BED if flooded(n) else kind_at(n), [Vector3(a.x, lo, a.z), Vector3(b.x, lo, b.z), Vector3(b.x + back.x, lo, b.z + back.z),
		Vector3(a.x + back.x, lo, a.z + back.z), lo, Vector3.UP])


## Whether water spills from tile `c` over its `d` side to lower water (a fall there).
func is_fall(c: Vector2i, d: Vector2i) -> bool:
	var n := c + d
	return fall_inset > 0.0 and flooded(c) and inside(n) and flooded(n) and water_y_at(n) < water_y_at(c) - 0.05


## The water surfaces' quads (brush space), by height: {y: [quads]} over each flooded tile.
func water_quads() -> Dictionary:
	var out := {}
	for z in size.y:
		for x in size.x:
			var c := Vector2i(x, z)
			if flooded(c):
				var y := water_y_at(c)
				var x0 := x * tile + (fall_inset if is_fall(c, Vector2i(-1, 0)) else 0.0)
				var z0 := z * tile + (fall_inset if is_fall(c, Vector2i(0, -1)) else 0.0)
				var x1 := x * tile + tile - (fall_inset if is_fall(c, Vector2i(1, 0)) else 0.0)
				var z1 := z * tile + tile - (fall_inset if is_fall(c, Vector2i(0, 1)) else 0.0)
				if not out.has(y):
					out[y] = []
				out[y].append([Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)])
				# (a fall's notch: the lower water carried in under it - else a dark gap at its foot)
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if not is_fall(c, d):
						continue
					var ly := water_y_at(c + d)
					var e := Vector3(x * tile, 0, z * tile) + Vector3(tile, 0, tile) * 0.5 + Vector3(d.x, 0, d.y) * tile * 0.5
					var lat := Vector3(d.y, 0, d.x) * tile * 0.5
					var back := -Vector3(d.x, 0, d.y) * fall_inset
					if not out.has(ly):
						out[ly] = []
					out[ly].append([Vector3(e.x + lat.x, ly, e.z + lat.z), Vector3(e.x - lat.x, ly, e.z - lat.z),
						Vector3(e.x - lat.x + back.x, ly, e.z - lat.z + back.z), Vector3(e.x + lat.x + back.x, ly, e.z + lat.z + back.z)])
	return out


## Where water spills down to lower water: [middle of the edge (brush space, at the upper
## surface), direction it falls (x / z unit), drop (metres), width] per edge.
func falls() -> Array:
	var out := []
	for z in size.y:
		for x in size.x:
			var c := Vector2i(x, z)
			if not flooded(c):
				continue
			var y := water_y_at(c)
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				if not inside(n) or not flooded(n):
					continue
				var ny := water_y_at(n)
				if ny < y - 0.05:
					var mid := Vector3((x + 0.5 + d.x * 0.5) * tile, y, (z + 0.5 + d.y * 0.5) * tile) - Vector3(d.x, 0, d.y) * fall_inset
					out.append([mid, Vector3(d.x, 0, d.y), y - ny, tile])
	return out


## Each kind's surface (Surface: a sound and flags, e.g. the deadly sand's VOID) given to its
## faces (LevelBrush.face_surfaces; 0 = from the look). Index by Kind.
@export var surfaces := PackedInt32Array():
	set(v):
		surfaces = v
		emit_changed()


## The brush's polygons from the grid (every face, outward; the underside one big quad), each
## kind's faces with its surface (`surfaces`).
func build_into(b: LevelBrush) -> void:
	var bl := BrushShapes.Builder.new()
	var all := quads()
	var fs := PackedInt32Array()
	for k in all:
		for q: Array in all[k]:
			bl.face(q, _outward(q))
			fs.append(surfaces[k] if k >= 0 and k < surfaces.size() else 0)
	var w := size.x * tile
	var d := size.y * tile
	if not kinds.has(HOLE):
		bl.face([Vector3(0, base, 0), Vector3(w, base, 0), Vector3(w, base, d), Vector3(0, base, d)], Vector3.DOWN)
	else:
		# (the underside in runs along each row, open under the holes)
		for z in size.y:
			var x := 0
			while x < size.x:
				if is_hole(Vector2i(x, z)):
					x += 1
					continue
				var x0 := x
				while x < size.x and not is_hole(Vector2i(x, z)):
					x += 1
				bl.face([Vector3(x0 * tile, base, z * tile), Vector3(x * tile, base, z * tile), Vector3(x * tile, base, z * tile + tile), Vector3(x0 * tile, base, z * tile + tile)], Vector3.DOWN)
	b.vertices = bl.verts
	b.face_indices = bl.indices
	b.face_counts = bl.counts
	var has_surface := false
	for v in fs:
		if v != 0:
			has_surface = true
			break
	if has_surface:
		fs.resize(bl.counts.size())  # (the underside's faces: none)
		b.face_surfaces = fs
	elif not b.face_surfaces.is_empty():
		b.face_surfaces = PackedInt32Array()
	b.hand_edited = true


## A quad's outward normal: up for a top, else away from its tile ((b - a) x (a-low - a)
## points out for the side quads as they're made).
static func _outward(q: Array) -> Vector3:
	if q.size() > 5:
		return q[5]  # (given: a notch's sides)
	var n := ((q[1] as Vector3) - (q[0] as Vector3)).cross((q[3] as Vector3) - (q[0] as Vector3))
	if absf(n.y) > 0.5:
		return Vector3.UP
	return Vector3(n.x, 0.0, n.z).normalized()




## Triangles of quads (Godot's front faces: clockwise seen from outside).
static func triangles(qs: Array, xf: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for q: Array in qs:
		var a: Vector3 = xf * (q[0] as Vector3)
		var b: Vector3 = xf * (q[1] as Vector3)
		var c: Vector3 = xf * (q[2] as Vector3)
		var d: Vector3 = xf * (q[3] as Vector3)
		var o := _outward(q)
		var tri := [a, b, c, a, c, d]
		# (clockwise from outside: (b - a) x (c - a) points into the solid)
		if (b - a).cross(c - a).dot(xf.basis * o) > 0.0:
			tri = [a, c, b, a, d, c]
		for v in tri:
			out.append((v * 1024.0).round() / 1024.0)
	return out
