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
const VIEW := 10.0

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
	_props()
	_waterfalls()
	data.pixel_mode = true
	data.pixel_cap_lift = 1.0
	data.pixel_grass_density = 2.8
	data.pixel_outline = 0.5
	data.pixel_ao = 1.0
	data.pixel_wall_shade = 0.6
	data.pixel_base_fade = 2.2
	data.pixel_grade = Vector3(1.4, 0.95, 0.6)  # (saturation, exposure, vignette)
	data.pixel_bevel = 0.6
	data.pixel_backdrop = Color(0.04, 0.04, 0.06)
	if ResourceLoader.exists(PALETTE) and OS.get_environment("NO_PALETTE") == "":
		data.pixel_palette = load(PALETTE)
	print("tactics level: ", error_string(ResourceSaver.save(data, LEVEL, ResourceSaver.FLAG_COMPRESS)), " brushes ", data.brushes.size())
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
	grass.cap = true
	grass.cap_depth = 0.55
	grass.moss = 0.35
	grass.cap_wear = 0.45
	grass.grime = 0.7
	looks[G] = grass
	var water := PixelSurface.new()
	water.color = Color(0.2, 0.38, 0.78)
	looks[WA] = water
	tt.looks = looks
	for z in D:
		for x in W:
			var h := 3 if z <= 6 else (0 if z <= 9 else 2)  # (north tier, river, south bank)
			var k := G
			if z == 6 and x >= 6:
				h = 1  # (a low sandy bank under the deck)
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
			if (x == 9 or x == 10) and h > 0:
				k = P  # (the path)
			tt.set_tile(Vector2i(x, z), h, k)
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

## The arched stone bridge over the river (path tiles 9-10, rows 7-9): a deck at the south
## bank's height, the arch traced by thin slices under it, parapets, a step up to the north.
func _bridge() -> void:
	var stone := look("rock/stone_blocks_granite", 0.3)
	stone.grime = 0.5
	var x0 := origin.x + 9 * TILE
	var x1 := x0 + 2 * TILE
	var za := origin.z + 7 * TILE
	var zb := origin.z + 10 * TILE
	var deck := 2 * STEP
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
	place(BrushShapes.Shape.STAIRS, Vector3(2 * TILE, STEP, TILE * 0.6), Vector3((x0 + x1) * 0.5, deck, za - TILE * 0.3), look("rock/cobblestone_square", 0.2), 0.0, 2, "steps")


## A plank deck on posts over the sandy bank (x 12-15) at the north tier's height, a rail,
## wooden stairs down to the sand, crates.
func _deck() -> void:
	var wood := look("wood/wood_planks_8", 0.0, 0.0, 0.0, Color(0.85, 0.72, 0.6))
	var post := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.7, 0.58, 0.48))
	var y := 3 * STEP
	var xa := origin.x + 12 * TILE
	var xb := origin.x + 16 * TILE
	var za := origin.z + 6 * TILE
	var zb := origin.z + 7 * TILE + 0.5
	box("deck", Vector3(xa, y - 0.18, za), Vector3(xb, y, zb), wood)
	for px in [xa + 0.15, (xa + xb) * 0.5, xb - 0.35]:
		box("deck", Vector3(px, -0.4, zb - 0.35), Vector3(px + 0.2, y - 0.18, zb - 0.15), post)
		box("deck", Vector3(px, y, zb - 0.15), Vector3(px + 0.15, y + 0.7, zb), post)
	box("deck", Vector3(xa + 0.1, y + 0.55, zb - 0.15), Vector3(xb - 0.1, y + 0.68, zb - 0.02), post)
	place(BrushShapes.Shape.STAIRS, Vector3(1.0, 2 * STEP, 1.6), Vector3(xa - 0.8, STEP, origin.z + 6.5 * TILE), wood, -PI * 0.5, 4, "steps")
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
	var y := 7 * STEP
	var x := origin.x + 4.0 * TILE + 0.15
	var z0 := origin.z
	box("gate", Vector3(x, y, z0 + 0.2), Vector3(x + 0.6, y + 2.0, z0 + 1.6), s)
	box("gate", Vector3(x, y, z0 + 1.6), Vector3(x + 0.6, y + 3.0, z0 + 2.4), s)
	box("gate", Vector3(x, y + 2.3, z0 + 2.4), Vector3(x + 0.6, y + 3.0, z0 + 3.6), s)
	box("gate", Vector3(x, y, z0 + 3.6), Vector3(x + 0.6, y + 3.0, z0 + 4.4), s)
	box("gate", Vector3(x, y, z0 + 4.4), Vector3(x + 0.6, y + 1.6, z0 + 6.0), s)
	var dark := look("", 0.0, 0.0, 0.0, Color(0.05, 0.04, 0.05))
	box("gate", Vector3(x + 0.25, y, z0 + 2.4), Vector3(x + 0.35, y + 2.3, z0 + 3.6), dark, LevelBrush.BakeMode.VISUAL_ONLY)


## Boulders and trees.
func _props() -> void:
	var rock := look("rock/granite_3", 0.4, 0.1, 0.05)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var spots := [Vector2(1.5, 8.0), Vector2(14.5, 9.5), Vector2(6.5, 11.5), Vector2(13.2, 2.4), Vector2(2.2, 12.3), Vector2(7.6, 4.6)]
	var shapes := [BrushShapes.Shape.BLOCK, BrushShapes.Shape.CYLINDER, BrushShapes.Shape.PYRAMID]
	for i in spots.size():
		var sp: Vector2 = spots[i]
		if tt.flooded(Vector2i(floori(sp.x), floori(sp.y))):
			continue
		var sz := rng.randf_range(0.5, 0.9)
		place(shapes[i % 3], Vector3(sz, sz * 0.75, sz), at(sp.x, sp.y) - Vector3(0, 0.05, 0), rock, rng.randf_range(0, TAU), 6, "rock")
	for t in [[Vector2(1.5, 1.5), 4.6], [Vector2(14.0, 1.0), 4.2], [Vector2(13.6, 12.5), 4.0], [Vector2(1.0, 11.0), 3.8], [Vector2(7.5, 2.0), 3.6]]:
		var sp: Vector2 = t[0]
		var ts := PixelSurface.new()
		ts.tree = true
		place(BrushShapes.Shape.CYLINDER, Vector3(float(t[1]) * 0.7, float(t[1]), float(t[1]) * 0.7), at(sp.x, sp.y), ts, 0.0, 8, "pixel_tree")


## Waterfalls where the stream spills off the plateau (TileTerrain.falls).
func _waterfalls() -> void:
	for f: Array in tt.falls():
		var mid: Vector3 = origin + (f[0] as Vector3)
		var dir: Vector3 = f[1]
		var drop: float = f[2]
		var ps := PropSpec.new()
		ps.kind = PropSpec.Kind.WATERFALL
		ps.settings = {height = drop, width = float(f[3]), strands = 1, lean = 0.0, foam_radius = 0.9,
			color = Color(0.2, 0.38, 0.78), pixel_style = true}
		var br := LevelBrush.new()
		br.tag = &"prop"
		br.hand_edited = true
		# (its foot at the lower water, a little out from the edge; it falls towards its +Z)
		br.transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), mid + dir * 0.12 - Vector3(0, drop, 0))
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
			l = "display_name = \"Tactics\"\npixel_view_height = %.1f" % VIEW
		out.append(l)
	var spawn := at(9.9, 4.5)
	var text := "\n".join(out).replace("transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 3)",
		"transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %f, %f, %f)" % [spawn.x, spawn.y, spawn.z])
	DirAccess.make_dir_recursive_absolute("res://zones/tactics")
	var f := FileAccess.open(SCENE, FileAccess.WRITE)
	f.store_string(text)
	f.close()
