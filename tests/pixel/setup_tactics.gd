extends Node
## A tactics-style test room (zones/tactics), after strategy-RPG maps: a close camera (10 m
## view) over a small, dense set piece on a tile grid (TileTerrain: 1.2 m tiles, 0.6 m steps) -
## few, deep tiers: a high plateau with a stream that falls into the river, a mid tier with a
## plank deck on posts over a sandy bank, the river, an arched stone bridge carrying the
## cobbled path, a gatehouse wall, crates, trees and boulders. Masonry cliffs under ragged
## grass lips; deep shaded sides, the base fading into the dark, a vignette, deep blue water,
## the room's own palette (tools: room_palette).
##   godot --headless --path . tests/pixel/setup_tactics.tscn   (editor closed)
## then tests/zones/build_store.tscn ZONE=res://zones/tactics/tactics.tscn

const LEVEL := "res://zones/tactics/tactics_level.res"
const SCENE := "res://zones/tactics/tactics.tscn"
const PALETTE := "res://zones/tactics/tactics_palette.png"
const TILE := 1.2
const STEP := 0.6
const W := 16
const D := 14
const VIEW := 15.625

const G := TileTerrain.Kind.GRASS
const P := TileTerrain.Kind.PATH
const DI := TileTerrain.Kind.DIRT
const SA := TileTerrain.Kind.SAND
const WA := TileTerrain.Kind.WATER

var data: LevelData
var tt: TileTerrain
var origin := Vector3.ZERO  # (the terrain's corner)


func _ready() -> void:
	data = LevelData.new()
	_terrain()
	_bridge()
	_deck()
	_gatehouse()
	_stone_house(Vector2(12.2, 0.3), Vector2(3.4, 2.9), 2.6)
	_wood_house(Vector2(12.3, 11.05), Vector2(3.4, 2.4), 2.1)
	_props()
	_vines()
	_waterfalls()
	data.pixel_mode = true
	data.pixel_cap_lift = 1.0
	data.pixel_grass_density = 2.8
	data.pixel_outline = 0.5
	data.pixel_ao = 1.0
	data.pixel_wall_shade = 0.5
	data.pixel_sun = Vector3(-0.62, 0.62, 0.48)  # (lower: longer shadows, a lit and a dark side)
	data.pixel_cap_tint = Color(0.66, 0.78, 0.76)  # (a deeper, cooler moss)
	data.pixel_reflection = 0.45  # (the river keeps its deep blue)
	data.pixel_base_fade = 2.2
	data.pixel_grade = Vector3(1.2, 0.95, 0.6)  # (saturation, exposure, vignette)
	data.pixel_bevel = 0.6
	data.pixel_soften = 0.5
	data.pixel_texture_contrast = 0.75  # (mortar and cracks out of black; roofs keep theirs)
	data.pixel_wear_image = "ground/brown_earth_2"  # (a dull earth: dirt_ground went orange)
	data.pixel_backdrop = Color(0.04, 0.04, 0.06)
	if ResourceLoader.exists(PALETTE) and OS.get_environment("NO_PALETTE") == "":
		data.pixel_palette = load(PALETTE)
	# (LEVEL_OUT=/abs/copy.res: the level saved there instead, the zone scene left alone - a
	# copy to try with build_store LEVEL_IN / pixel_shot LEVEL_OVERRIDE while the editor's open)
	var out := OS.get_environment("LEVEL_OUT")
	print("tactics level: ", error_string(ResourceSaver.save(data, out if out != "" else LEVEL, ResourceSaver.FLAG_COMPRESS)), " brushes ", data.brushes.size())
	if out == "":
		_write_scene()
	get_tree().quit()


# --- The ground ------------------------------------------------------------------------------

func _terrain() -> void:
	tt = TileTerrain.new()
	tt.size = Vector2i(W, D)
	tt.tile = TILE
	tt.step = STEP
	tt.base = -2.4
	tt.water_level = 1
	tt.water_drop = 0.22
	var looks: Array[PixelSurface] = []
	looks.resize(WA + 1)
	var grass := PixelSurface.new()
	grass.image = "rock/stone_blocks_granite"  # (masonry cliffs under the grass)
	grass.color = Color(0.94, 0.94, 0.96)  # (greyer stone - a cooler tint went teal in the palette)
	grass.cap = true
	grass.cap_depth = 0.55
	grass.moss = 0.35
	grass.cap_wear = 0.45
	grass.grime = 0.7
	grass.wall_blend = 0.6  # (earth patches over the masonry: its repeat broken up)
	looks[G] = grass
	var water := PixelSurface.new()
	water.color = Color(0.2, 0.38, 0.78)
	looks[WA] = water
	tt.looks = looks
	for z in D:
		for x in W:
			var h := 3 if z <= 6 else (0 if z <= 9 else 2)  # (north tier, river, south bank)
			var k := G
			if z == 6 and x >= 6 and not (x >= 8 and x <= 11):
				h = 1  # (a low sandy bank under the deck - not where the path comes off the bridge)
				k = SA
			if x <= 5 and z <= 6:
				h = 7  # (the plateau)
			if x >= 12 and z <= 3:
				h = 5  # (a north-east rise)
			if x <= 3 and z >= 10:
				h = 3
			if x >= 12 and z >= 11:
				h = 4
			if x == 3 and z <= 6:
				h = 6  # (the stream across the plateau)
				k = WA
			if x >= 8 and x <= 11 and h > 0:
				k = P  # (the path: as wide as the bridge)
			tt.set_tile(Vector2i(x, z), h + 1 if h > 0 else 0, k)  # (the land a step higher: the river deeper, the bridge's arch room)
	var b := LevelBrush.new()
	b.tag = &"tile_terrain"
	var s := PixelSurface.new()
	s.terrain = tt
	b.pixel = s
	origin = Vector3(-W * TILE * 0.5, 0.0, -D * TILE * 0.5)
	b.transform = Transform3D(Basis.IDENTITY, origin)
	tt.build_into(b)
	data.brushes.append(b)


## A point over the grid (tiles from the corner) at the tile's top, level space.
func at(x: float, z: float) -> Vector3:
	var c := Vector2i(floori(x), floori(z))
	return origin + Vector3(x * TILE, tt.top_y(c), z * TILE)


func look(image: String, moss := 0.0, chip := 0.0, rough := 0.0, color := Color.WHITE) -> PixelSurface:
	var s := PixelSurface.new()
	s.image = image
	s.moss = moss
	s.chip = chip
	s.rough = rough
	s.color = color
	return s


## A box between two corners (level space), its vertices in world space (no turn: textures run
## on across neighbouring boxes).
func box(tag: String, a: Vector3, b: Vector3, s: PixelSurface, mode := LevelBrush.BakeMode.VISUAL_AND_COLLISION) -> LevelBrush:
	var br := LevelBrush.new()
	br.shape = BrushShapes.Shape.BLOCK
	var lo := a.min(b)
	var hi := a.max(b)
	br.size = hi - lo
	br.tag = StringName(tag)
	br.bake_mode = mode
	br.ensure_geometry()
	var bb := AABB(br.vertices[0], Vector3.ZERO)
	for v in br.vertices:
		bb = bb.expand(v)
	var vs := br.vertices
	for i in vs.size():
		vs[i] += lo - bb.position
	br.vertices = vs
	br.pixel = s
	data.brushes.append(br)
	return br


## A shaped brush with its foot-middle at `p`, turned by `yaw`.
func place(shape: BrushShapes.Shape, size: Vector3, p: Vector3, s: PixelSurface, yaw := 0.0, segments := 1, tag := "kit") -> LevelBrush:
	var br := LevelBrush.new()
	br.shape = shape
	br.size = size
	br.segments = segments
	br.tag = StringName(tag)
	br.ensure_geometry()
	var bb := AABB(br.vertices[0], Vector3.ZERO)
	for v in br.vertices:
		bb = bb.expand(v)
	br.transform = Transform3D(Basis(Vector3.UP, yaw), p) * Transform3D(Basis.IDENTITY, -Vector3(bb.get_center().x, bb.position.y, bb.get_center().z))
	br.pixel = s
	data.brushes.append(br)
	return br


# --- The kit -------------------------------------------------------------------------------

## The arched stone bridge over the river (path tiles 8-11, rows 7-9): a deck at the south
## bank's height, the arch traced by thin slices under it, parapets, a step up to the north.
func _bridge() -> void:
	var stone := look("rock/stone_blocks_granite", 0.3)
	stone.grime = 0.5
	var x0 := origin.x + 8 * TILE
	var x1 := x0 + 4 * TILE
	var za := origin.z + 7 * TILE
	var zb := origin.z + 10 * TILE
	var deck := 3 * STEP
	box("bridge", Vector3(x0 - 0.1, deck - 0.3, za), Vector3(x1 + 0.1, deck, zb), stone)
	var zc := (za + zb) * 0.5
	var r := (zb - za) * 0.5 - 0.15
	var n := 12
	for i in n:
		var z_lo := za + (zb - za) * i / n
		var z_hi := za + (zb - za) * (i + 1) / n
		var zm := (z_lo + z_hi) * 0.5
		var t := absf(zm - zc) / r
		var curve := -0.2 if t >= 1.0 else -0.2 + (deck - 0.55) * sqrt(1.0 - t * t)
		box("bridge", Vector3(x0, curve, z_lo), Vector3(x1, deck - 0.3, z_hi), stone)
	for xs in [x0 - 0.1, x1 - 0.12]:
		box("bridge", Vector3(xs, deck, za + 0.1), Vector3(xs + 0.22, deck + 0.5, zc - 0.4), stone)
		box("bridge", Vector3(xs, deck, zc + 0.4), Vector3(xs + 0.22, deck + 0.5, zb - 0.1), stone)
	# string course under the parapets, a hair proud, lighter
	var trim := look("rock/stone_blocks_granite", 0.0, 0.0, 0.0, Color(1.25, 1.22, 1.15))
	for xs in [x0 - 0.16, x1 + 0.04]:
		box("bridge", Vector3(xs, deck - 0.34, za), Vector3(xs + 0.12, deck - 0.24, zb), trim)
	# the arch's ring of stones on both faces, following the curve
	var ring := 9
	for i in ring:
		var a0 := PI * float(i) / ring
		var a1 := PI * float(i + 1) / ring
		var am := (a0 + a1) * 0.5
		var pz := zc - cos(am) * (r + 0.06)
		var py := -0.2 + sin(am) * (deck - 0.55 + 0.06)
		for xs in [x0 - 0.06, x1 - 0.06]:
			box("bridge", Vector3(xs, py - 0.1, pz - 0.11), Vector3(xs + 0.12, py + 0.1, pz + 0.11), trim)
	# a pointed cutwater on each face at the river's middle, upstream and down
	for side in [-1.0, 1.0]:
		var cw := place(BrushShapes.Shape.BLOCK, Vector3(0.5, 0.75, 0.5), Vector3(x0 - 0.05 if side < 0.0 else x1 + 0.05, -0.4, zc), stone, PI * 0.25, 1, "bridge")
		cw.pixel = stone
	# (the steps on the bridge's own north end, the full width between the parapets: up from its
	# deck straight onto the path - off the end, over the low bank, they left a trench)
	# (a tile deep, three treads: the ramp they collide as climbs over all but the last - two
	# treads in 0.72 m made it ~53 deg, past the 50 deg a player walks up)
	place(BrushShapes.Shape.STAIRS, Vector3(x1 - x0 - 0.3, STEP, TILE), Vector3((x0 + x1) * 0.5, deck, za + TILE * 0.5), look("rock/cobblestone_square", 0.2), 0.0, 3, "steps")


## A plank deck on posts over the sandy bank (x 12-15) at the north tier's height, a rail,
## wooden stairs down to the sand, crates.
func _deck() -> void:
	var wood := look("wood/wood_planks_8", 0.0, 0.0, 0.0, Color(0.85, 0.72, 0.6))
	var post := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.7, 0.58, 0.48))
	var y := 4 * STEP
	var xa := origin.x + 12 * TILE
	var xb := origin.x + 16 * TILE
	var za := origin.z + 6 * TILE
	var zb := origin.z + 7 * TILE + 0.5
	box("deck", Vector3(xa, y - 0.18, za), Vector3(xb, y, zb), wood)
	for px in [xa + 0.15, (xa + xb) * 0.5, xb - 0.35]:
		box("deck", Vector3(px, -0.6, zb - 0.35), Vector3(px + 0.2, y - 0.18, zb - 0.15), post)
		box("deck", Vector3(px, y, zb - 0.15), Vector3(px + 0.15, y + 0.7, zb), post)
	box("deck", Vector3(xa + 0.1, y + 0.55, zb - 0.15), Vector3(xb - 0.1, y + 0.68, zb - 0.02), post)
	place(BrushShapes.Shape.STAIRS, Vector3(1.0, 2 * STEP, 1.6), Vector3(xa - 0.8, 2 * STEP, origin.z + 6.5 * TILE), wood, -PI * 0.5, 4, "steps")
	var crate := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.95, 0.8, 0.62))
	box("crate", Vector3(xb - 1.4, y, za + 0.15), Vector3(xb - 0.7, y + 0.7, za + 0.85), crate)
	box("crate", Vector3(xb - 0.7, y, za + 0.1), Vector3(xb - 0.1, y + 0.6, za + 0.7), crate)
	box("crate", Vector3(xb - 1.25, y + 0.7, za + 0.25), Vector3(xb - 0.75, y + 1.2, za + 0.75), crate)
	var c2 := at(10.6, 11.5)
	box("crate", c2 + Vector3(0.2, 0, -0.3), c2 + Vector3(0.85, 0.65, 0.35), crate)


## A gatehouse wall along the plateau's east edge: masonry, a dark doorway under a lintel,
## broken lower at its south end.
func _gatehouse() -> void:
	var s := look("rock/stone_blocks_granite", 0.5, 0.25, 0.015)
	s.grime = 0.8
	var y := 8 * STEP
	var x := origin.x + 4.0 * TILE + 0.15
	var z0 := origin.z
	box("gate", Vector3(x, y, z0 + 0.2), Vector3(x + 0.6, y + 2.0, z0 + 1.6), s)
	box("gate", Vector3(x, y, z0 + 1.6), Vector3(x + 0.6, y + 3.0, z0 + 2.4), s)
	box("gate", Vector3(x, y + 2.3, z0 + 2.4), Vector3(x + 0.6, y + 3.0, z0 + 3.6), s)
	box("gate", Vector3(x, y, z0 + 3.6), Vector3(x + 0.6, y + 3.0, z0 + 4.4), s)
	box("gate", Vector3(x, y, z0 + 4.4), Vector3(x + 0.6, y + 1.6, z0 + 6.0), s)
	var dark := look("", 0.0, 0.0, 0.0, Color(0.05, 0.04, 0.05))
	box("gate", Vector3(x + 0.25, y, z0 + 2.4), Vector3(x + 0.35, y + 2.3, z0 + 3.6), dark, LevelBrush.BakeMode.VISUAL_ONLY)
	# stepped buttresses on the east face, either side of the door
	for bz in [z0 + 1.6, z0 + 4.4]:
		box("gate", Vector3(x + 0.6, y, bz - 0.3), Vector3(x + 1.0, y + 1.2, bz + 0.3), s)
		box("gate", Vector3(x + 0.6, y + 1.2, bz - 0.3), Vector3(x + 0.8, y + 2.2, bz + 0.3), s)
	# coping and crenellations along the tall middle
	var cap := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.2, 1.18, 1.12))
	box("gate", Vector3(x - 0.06, y + 3.0, z0 + 1.6), Vector3(x + 0.66, y + 3.12, z0 + 4.4), cap)
	var mz := z0 + 1.65
	while mz < z0 + 4.3:
		box("gate", Vector3(x, y + 3.12, mz), Vector3(x + 0.6, y + 3.45, mz + 0.35), s)
		mz += 0.6


## A roof over a footprint (level space, lo..hi corners at eave height): a gable of two slopes
## meeting at a ridge along x, overhanging by `over`, with gable-end walls filling the
## triangles (`wall` look) and a ridge cap.
func _roof(lo: Vector3, hi: Vector3, rise: float, over: float, tiles: PixelSurface, wall: PixelSurface) -> void:
	var w := hi.x - lo.x + over * 2.0
	var d := hi.z - lo.z + over * 2.0
	var cx := (lo.x + hi.x) * 0.5
	var cz := (lo.z + hi.z) * 0.5
	var y := lo.y - over * rise / (d * 0.5)  # (the eaves run on down past the walls)
	# (RAMP: high at its -Z, sloping down to +Z) front slope, then the back one turned round
	place(BrushShapes.Shape.RAMP, Vector3(w, rise + (lo.y - y), d * 0.5), Vector3(cx, y, cz + d * 0.25), tiles, 0.0, 1, "roof")
	place(BrushShapes.Shape.RAMP, Vector3(w, rise + (lo.y - y), d * 0.5), Vector3(cx, y, cz - d * 0.25), tiles, PI, 1, "roof")
	# gable ends: triangles stepped as boxes (a few rows, narrowing)
	var rows := 4
	for i in rows:
		var t0 := float(i) / rows
		var t1 := float(i + 1) / rows
		var half := (hi.z - lo.z) * 0.5 * (1.0 - t1)
		for xe in [lo.x, hi.x - 0.4]:
			box("gable", Vector3(xe, lo.y + rise * t0, cz - half), Vector3(xe + 0.4, lo.y + rise * t1, cz + half), wall)
	# ridge cap
	var cap := look("wood/wood_weathered_grey", 0.0, 0.0, 0.0, Color(0.75, 0.72, 0.7))
	box("roof", Vector3(lo.x - over, lo.y + rise - 0.02, cz - 0.12), Vector3(hi.x + over, lo.y + rise + 0.14, cz + 0.12), cap)


## An arched opening's dark recess and its frame on a wall facing +z at z (level space): a
## rectangle up to the springing, the arch traced by slices, a stone frame round it.
func _arch_opening(x0: float, x1: float, y0: float, spring: float, z: float, depth: float, frame: PixelSurface, fill: PixelSurface, fill_inset := 0.18) -> void:
	var r := (x1 - x0) * 0.5
	var xc := (x0 + x1) * 0.5
	var n := 6
	box("arch", Vector3(x0, y0, z - depth), Vector3(x1, spring, z - fill_inset), fill, LevelBrush.BakeMode.VISUAL_ONLY)
	for i in n:
		var xa := x0 + (x1 - x0) * i / n
		var xb := x0 + (x1 - x0) * (i + 1) / n
		var t := absf((xa + xb) * 0.5 - xc) / r
		var top := spring + r * sqrt(maxf(1.0 - t * t, 0.0))
		box("arch", Vector3(xa, spring, z - depth), Vector3(xb, top, z - fill_inset), fill, LevelBrush.BakeMode.VISUAL_ONLY)
	# frame: jambs and voussoirs a hair proud
	box("arch", Vector3(x0 - 0.16, y0, z - 0.02), Vector3(x0, spring, z + 0.06), frame)
	box("arch", Vector3(x1, y0, z - 0.02), Vector3(x1 + 0.16, spring, z + 0.06), frame)
	for i in n + 2:
		var a0 := PI * float(i) / (n + 2)
		var a1 := PI * float(i + 1) / (n + 2)
		var am := (a0 + a1) * 0.5
		var pc := Vector3(xc + cos(am) * (r + 0.08), spring + sin(am) * (r + 0.08), z)
		box("arch", pc - Vector3(0.1, 0.1, 0.02), pc + Vector3(0.1, 0.1, 0.06), frame)


## A stone house (refs: the masonry tower) on the tile grid: walls of granite blocks on a
## darker plinth, lighter corner quoins and a string course, an arched wooden door with iron
## straps facing +z, arched windows, a blue slate gable roof.
func _stone_house(t0: Vector2, size: Vector2, wall_h: float) -> void:
	var floor_p := at(t0.x + 0.5, t0.y + 0.5)
	var lo := origin + Vector3(t0.x * TILE, floor_p.y, t0.y * TILE)
	var hi := lo + Vector3(size.x * TILE, wall_h, size.y * TILE)
	var stone := look("rock/stone_blocks_granite", 0.3, 0.05, 0.0, Color(1.08, 1.06, 1.04))
	stone.grime = 0.6
	var trim := look("rock/stone_blocks_granite", 0.0, 0.0, 0.0, Color(1.3, 1.27, 1.2))
	var plinth := look("rock/stone_blocks_granite", 0.5, 0.0, 0.0, Color(0.72, 0.72, 0.74))
	var t := 0.4
	box("house", lo, Vector3(hi.x, hi.y, lo.z + t), stone)
	box("house", Vector3(lo.x, lo.y, hi.z - t), hi, stone)
	box("house", Vector3(lo.x, lo.y, lo.z), Vector3(lo.x + t, hi.y, hi.z), stone)
	box("house", Vector3(hi.x - t, lo.y, lo.z), Vector3(hi.x, hi.y, hi.z), stone)
	box("house", Vector3(lo.x + t, lo.y, lo.z + t), Vector3(hi.x - t, hi.y - 0.2, hi.z - t), stone, LevelBrush.BakeMode.VISUAL_ONLY)  # (filled: no inside)
	# plinth, string course under the eaves, corner quoins
	box("house", lo - Vector3(0.08, 0.0, 0.08), Vector3(hi.x + 0.08, lo.y + 0.35, hi.z + 0.08), plinth)
	box("house", Vector3(lo.x - 0.1, hi.y - 0.22, lo.z - 0.1), Vector3(hi.x + 0.1, hi.y, hi.z + 0.1), trim)
	var qy := lo.y + 0.35
	while qy < hi.y - 0.4:
		var qh := 0.32
		for c in [Vector2(lo.x, lo.z), Vector2(hi.x, lo.z), Vector2(lo.x, hi.z), Vector2(hi.x, hi.z)]:
			var sx := -1.0 if c.x == lo.x else 1.0
			var sz := -1.0 if c.y == lo.z else 1.0
			var a := Vector3(c.x - sx * 0.05, qy, c.y - sz * 0.05)
			var long := 0.5 if int(qy * 3.0) % 2 == 0 else 0.3
			box("house", a.min(a + Vector3(-sx * long, qh, -sz * 0.3) + Vector3(sx * 0.08, 0, sz * 0.08)),
				a.max(a + Vector3(-sx * long, qh, -sz * 0.3) + Vector3(sx * 0.08, 0, sz * 0.08)), trim)
		qy += qh + 0.03
	# the door: arched, planks inset, iron straps
	var dark := look("", 0.0, 0.0, 0.0, Color(0.07, 0.05, 0.05))
	var door := look("wood/wood_planks_8", 0.0, 0.0, 0.0, Color(0.62, 0.42, 0.3))
	var dx := (lo.x + hi.x) * 0.5
	_arch_opening(dx - 0.55, dx + 0.55, lo.y, lo.y + 1.35, hi.z, 0.3, trim, door, 0.1)
	var iron := look("", 0.0, 0.0, 0.0, Color(0.16, 0.17, 0.2))
	for yy in [lo.y + 0.45, lo.y + 1.15]:
		box("house", Vector3(dx - 0.5, yy, hi.z - 0.1), Vector3(dx + 0.25, yy + 0.08, hi.z - 0.05), iron, LevelBrush.BakeMode.VISUAL_ONLY)
	# windows: two arched, each side of the door, and one on the east end
	for wx in [lo.x + 0.75, hi.x - 0.75]:
		_arch_opening(wx - 0.25, wx + 0.25, lo.y + 1.0, lo.y + 1.6, hi.z, 0.3, trim, dark)
		box("house", Vector3(wx - 0.36, lo.y + 0.92, hi.z), Vector3(wx + 0.36, lo.y + 1.0, hi.z + 0.12), trim)  # (sill)
	# corner buttresses on the front, stepped
	for bx in [lo.x + 0.05, hi.x - 0.45]:
		box("house", Vector3(bx, lo.y, hi.z), Vector3(bx + 0.4, lo.y + 1.3, hi.z + 0.35), stone)
		box("house", Vector3(bx, lo.y + 1.3, hi.z), Vector3(bx + 0.4, lo.y + 2.0, hi.z + 0.18), stone)
	# a lean-to porch roof over the door on two brackets
	var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.62, 0.48, 0.36))
	var py := lo.y + 2.05
	for bx in [dx - 0.75, dx + 0.65]:
		box("house", Vector3(bx, py - 0.45, hi.z), Vector3(bx + 0.1, py - 0.05, hi.z + 0.55), wood)
	var porch := look("roof/shingles_3", 0.1, 0.0, 0.0, Color(0.62, 0.8, 1.15))
	porch.contrast = 1.0
	place(BrushShapes.Shape.RAMP, Vector3(1.8, 0.35, 0.75), Vector3(dx, py - 0.05, hi.z + 0.38), porch, 0.0, 1, "roof")
	# the slate roof
	var slate := look("roof/shingles_3", 0.15, 0.0, 0.0, Color(0.62, 0.8, 1.15))
	slate.contrast = 1.0
	_roof(Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), 1.5, 0.35, slate, stone)


## A wooden house (refs: the ramshackle village): plank walls on corner and mid posts, a
## stone footing, a dark door, shuttered windows, a bleached shingle roof, crates by the door.
func _wood_house(t0: Vector2, size: Vector2, wall_h: float) -> void:
	var floor_p := at(t0.x + 0.5, t0.y + 0.5)
	var lo := origin + Vector3(t0.x * TILE, floor_p.y, t0.y * TILE)
	var hi := lo + Vector3(size.x * TILE, wall_h, size.y * TILE)
	var planks := look("wood/wood_weathered_grey", 0.0, 0.0, 0.0, Color(1.45, 1.38, 1.3))  # (lifted, near neutral: no paint flecks)
	planks.grime = 0.6
	var post := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.55, 0.42, 0.32))
	var footing := look("rock/stone_wall_rubble", 0.5)
	box("house", lo - Vector3(0.05, 0.0, 0.05), Vector3(hi.x + 0.05, lo.y + 0.3, hi.z + 0.05), footing)
	box("house", lo + Vector3(0.05, 0.3, 0.05), hi - Vector3(0.05, 0.0, 0.05), planks)
	var ps := [lo.x, (lo.x + hi.x) * 0.5 - 0.1, hi.x - 0.2]
	for px in ps:
		for pz in [lo.z, hi.z - 0.2]:
			box("house", Vector3(px, lo.y + 0.3, pz), Vector3(px + 0.2, hi.y + 0.05, pz + 0.2), post)
	box("house", Vector3(lo.x - 0.02, hi.y - 0.18, hi.z - 0.04), Vector3(hi.x + 0.02, hi.y, hi.z + 0.06), post)  # (top plate)
	var dark := look("", 0.0, 0.0, 0.0, Color(0.06, 0.05, 0.05))
	var dx := lo.x + size.x * TILE * 0.32
	box("house", Vector3(dx - 0.42, lo.y + 0.3, hi.z - 0.12), Vector3(dx + 0.42, lo.y + 1.75, hi.z + 0.02), dark, LevelBrush.BakeMode.VISUAL_ONLY)
	box("house", Vector3(dx - 0.5, lo.y + 1.75, hi.z - 0.04), Vector3(dx + 0.5, lo.y + 1.9, hi.z + 0.08), post)  # (lintel)
	# a window with open shutters
	var wx := hi.x - 0.9
	box("house", Vector3(wx - 0.3, lo.y + 1.0, hi.z - 0.12), Vector3(wx + 0.3, lo.y + 1.5, hi.z + 0.02), dark, LevelBrush.BakeMode.VISUAL_ONLY)
	var shutter := look("wood/boards_weathered_blue", 0.0, 0.0, 0.0, Color(0.9, 0.95, 1.0))
	box("house", Vector3(wx - 0.62, lo.y + 0.98, hi.z), Vector3(wx - 0.32, lo.y + 1.52, hi.z + 0.06), shutter)
	box("house", Vector3(wx + 0.32, lo.y + 0.98, hi.z), Vector3(wx + 0.62, lo.y + 1.52, hi.z + 0.06), shutter)
	# bleached shingle roof, gable ends in planks
	var shingles := look("roof/shingles_1", 0.35, 0.0, 0.0, Color(1.15, 1.08, 0.9))
	shingles.contrast = 1.0
	_roof(Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), 1.1, 0.4, shingles, planks)
	# crates and a barrel by the door
	var crate := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.95, 0.8, 0.62))
	box("crate", Vector3(dx + 0.6, lo.y, hi.z + 0.15), Vector3(dx + 1.2, lo.y + 0.55, hi.z + 0.75), crate)
	place(BrushShapes.Shape.CYLINDER, Vector3(0.5, 0.7, 0.5), Vector3(dx - 0.85, lo.y, hi.z + 0.45), look("wood/wood_planks_5", 0.0, 0.0, 0.0, Color(0.8, 0.62, 0.45)), 0.0, 8, "barrel")


## Boulders and trees.
func _props() -> void:
	var rock := look("rock/granite_3", 0.4, 0.1, 0.05)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var spots := [Vector2(1.5, 8.0), Vector2(14.5, 9.5), Vector2(6.5, 11.5), Vector2(11.4, 4.0), Vector2(2.2, 12.3), Vector2(7.6, 4.6)]
	var shapes := [BrushShapes.Shape.BLOCK, BrushShapes.Shape.CYLINDER, BrushShapes.Shape.PYRAMID]
	for i in spots.size():
		var sp: Vector2 = spots[i]
		if tt.flooded(Vector2i(floori(sp.x), floori(sp.y))):
			continue
		var sz := rng.randf_range(0.5, 0.9)
		place(shapes[i % 3], Vector3(sz, sz * 0.75, sz), at(sp.x, sp.y) - Vector3(0, 0.05, 0), rock, rng.randf_range(0, TAU), 6, "rock")
	for t in [[Vector2(1.5, 1.5), 4.6], [Vector2(11.0, 2.2), 3.4], [Vector2(1.0, 11.0), 3.8], [Vector2(7.5, 2.0), 3.6]]:
		var sp: Vector2 = t[0]
		var ts := PixelSurface.new()
		ts.tree = true
		place(BrushShapes.Shape.CYLINDER, Vector3(float(t[1]) * 0.7, float(t[1]), float(t[1]) * 0.7), at(sp.x, sp.y), ts, 0.0, 8, "pixel_tree")


## A climbable vine wall: a leafy mat up the plateau's east cliff, from the middle tier to the
## plateau beside the gatehouse, clear of the tree (Surface.CLIMBABLE on its faces: LocoClimb, a pull-up at the top).
func _vines() -> void:
	var ivy := look("grass/ground_cover_2", 0.0, 0.0, 0.02, Color(0.42, 0.95, 0.38))  # (a deep leafy green, darker than the grass: reads as a climb)
	var x := origin.x + 6.0 * TILE  # (the plateau's east face)
	var lo := 4 * STEP  # (the middle tier's top)
	var hi := 8 * STEP  # (the plateau's)
	var br := box("vines", Vector3(x - 0.02, lo, origin.z + 4.4), Vector3(x + 0.08, hi - 0.02, origin.z + 6.6), ivy)
	var surf := PackedInt32Array()
	surf.resize(br.get_face_count())
	surf.fill(Surface.Sound.GRASS | Surface.CLIMBABLE)
	br.face_surfaces = surf


## Waterfalls where the stream spills off the plateau (TileTerrain.falls).
func _waterfalls() -> void:
	for f: Array in tt.falls():
		var mid: Vector3 = origin + (f[0] as Vector3)
		var dir: Vector3 = f[1]
		var drop: float = f[2]
		var ps := PropSpec.new()
		ps.kind = PropSpec.Kind.WATERFALL
		ps.settings = {height = drop, width = float(f[3]) - 0.02, strands = 1, lean = 0.0, foam_radius = 0.6,
			color = Color(0.2, 0.38, 0.78), pixel_style = true}
		var br := LevelBrush.new()
		br.tag = &"prop"
		br.hand_edited = true
		# (its foot at the lower water, right at the edge; it falls towards its +Z)
		br.transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), mid - Vector3(0, drop, 0))
		br.prop = ps
		data.brushes.append(br)


## The zone: the pond room's sky, sun and environment; this level; the close camera; a spawn
## on the path north of the bridge.
func _write_scene() -> void:
	var src := FileAccess.get_file_as_string("res://zones/overworld/overworld.tscn")
	var out := PackedStringArray()
	var skip := false
	for l in src.split("\n"):
		if l.begins_with("[node name=\"Passage\"") or l.begins_with("[node name=\"TempleBackDoor\"") or l.begins_with("[node name=\"Lantern\""):
			skip = true
			continue
		if skip and l.begins_with("["):
			skip = false
		if skip:
			continue
		if l.contains("overworld_level.res"):
			l = '[ext_resource type="Resource" path="%s" id="4_jijjx"]' % LEVEL
		elif l.contains("passage.gd") or l.contains("door.gd"):
			continue
		elif l.begins_with("[node name=\"Overworld\""):
			l = l.replace("Overworld", "Tactics")
		elif l.begins_with("zone_id"):
			l = "zone_id = &\"tactics\""
		elif l.begins_with("display_name"):
			l = "display_name = \"Tactics\"\npixel_view_height = %s" % VIEW
		out.append(l)
	var spawn := at(9.9, 4.5)
	var text := "\n".join(out).replace("transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 3)",
		"transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %f, %f, %f)" % [spawn.x, spawn.y, spawn.z])
	DirAccess.make_dir_recursive_absolute("res://zones/tactics")
	var f := FileAccess.open(SCENE, FileAccess.WRITE)
	f.store_string(text)
	f.close()
