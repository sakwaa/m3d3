extends Node
## A tactics-style test room (zones/tactics): ground built from a uniform tile grid - 1.2 m
## tiles, 0.6 m height steps - like a strategy map: grass-topped stone columns in tiers
## stepping down to a meandering river, a raised plateau with a ruin, a cobbled path crossing
## the river on a stone bridge, steps between tiers. Tiles of one height and kind merge into
## blocks (greedy rectangles; vertices in world space, so the stone runs on across blocks);
## the blockiness is broken by grass lips spilling over the edges, chipped rims, boulders,
## trees, the ruin's broken walls and the room's grass tufts. A pixel-art room.
##   godot --headless --path . tests/pixel/setup_tactics.tscn   (editor closed)
## then tests/zones/build_store.tscn ZONE=res://zones/tactics/tactics.tscn

const LEVEL := "res://zones/tactics/tactics_level.res"
const SCENE := "res://zones/tactics/tactics.tscn"
const TILE := 1.2
const STEP := 0.6
const W := 22
const D := 18
const BASE := -1.8  # (columns' feet: below everything)
const WATER_Y := 0.38

enum { GRASS, STONE, BED }

var data: LevelData
var h := {}     # Vector2i -> height steps
var kind := {}  # Vector2i -> GRASS / STONE / BED


func _ready() -> void:
	data = LevelData.new()
	_layout()
	_terrain()
	_bridge()
	_stairs()
	_ruin()
	_props()
	data.pixel_mode = true
	data.pixel_cap_lift = 1.08
	data.pixel_grass_density = 2.4
	data.pixel_outline = 0.45
	print("tactics level: ", error_string(ResourceSaver.save(data, LEVEL, ResourceSaver.FLAG_COMPRESS)), " brushes ", data.brushes.size())
	_write_scene()
	get_tree().quit()


# --- The map -------------------------------------------------------------------------------

## The river's middle (in tiles) at column x.
static func river_z(x: float) -> float:
	return 9.0 + 3.0 * sin(x * 0.33) + 0.8 * sin(x * 0.9 + 1.0)


static func tile_pos(c: Vector2i) -> Vector3:
	return Vector3((c.x - W * 0.5) * TILE, 0.0, (c.y - D * 0.5) * TILE)


func _layout() -> void:
	for z in D:
		for x in W:
			var c := Vector2i(x, z)
			var rz := river_z(x + 0.5)
			var dist := absf(z + 0.5 - rz)
			if dist < 1.7:
				h[c] = 0
				kind[c] = BED
				continue
			# tiers rising from the banks; the north bank a tier higher
			var t := 1 + int((dist - 1.7) / 2.3)
			if z + 0.5 < rz:
				t += 1
			t = mini(t, 4)
			# the ruin's plateau (north-west corner)
			if x < 7 and z < 5:
				t = 6 if (x < 6 and z < 4) else 5
			h[c] = t
			kind[c] = GRASS
	# the cobbled path north to south at x 11..12 (over the bridge: below)
	for z in D:
		for x in [11, 12]:
			var c := Vector2i(x, z)
			if kind[c] != BED:
				kind[c] = STONE


func _look(k: int) -> PixelSurface:
	var s := PixelSurface.new()
	match k:
		GRASS:
			s.image = "rock/stone_wall_rubble"  # (the cliff faces; the top is the grass cap)
			s.cap = true
			s.moss = 0.25
		STONE:
			s.image = "rock/cobblestone_square"
			s.moss = 0.15
		BED:
			s.image = "ground/mud"
	return s


## The ground as one tile-terrain brush (TileTerrain): the layout's heights and kinds, the
## river's tiles (height 0) flooded below water level 1.
func _terrain() -> void:
	var tt := TileTerrain.new()
	tt.size = Vector2i(W, D)
	tt.tile = TILE
	tt.step = STEP
	tt.base = BASE
	tt.water_level = 1
	tt.water_drop = STEP - WATER_Y
	for z in D:
		for x in W:
			var c := Vector2i(x, z)
			tt.set_tile(c, h[c], TileTerrain.Kind.PATH if kind[c] == STONE else TileTerrain.Kind.GRASS)
	var b := LevelBrush.new()
	b.tag = &"tile_terrain"
	var s := PixelSurface.new()
	s.terrain = tt
	b.pixel = s
	b.transform = Transform3D(Basis.IDENTITY, tile_pos(Vector2i(0, 0)) - Vector3(TILE * 0.5, 0.0, TILE * 0.5))
	tt.build_into(b)
	data.brushes.append(b)


## (the earlier per-tile columns, kept for comparison) A column per tile, from BASE to its top. (One per tile, not merged rectangles: a big
## block's edge met two small ones' corners mid-way - T-junctions - and hairline cracks there
## showed the grass lip of the hidden walls inside as light seams. Faces two equal neighbours
## press together are dropped by the pixel room; the same look draws as one mesh.)
func _columns() -> void:
	var looks := {GRASS: _look(GRASS), STONE: _look(STONE), BED: _look(BED)}
	for z in D:
		for x in W:
			var c := Vector2i(x, z)
			var lo := tile_pos(c) - Vector3(TILE * 0.5, 0.0, TILE * 0.5)
			var top: float = h[c] * STEP if kind[c] != BED else -0.25
			_box("tile", Vector3(lo.x, BASE, lo.z), Vector3(lo.x + TILE, top, lo.z + TILE), looks[kind[c]])


## A box brush between two corners, its vertices in world space (transform identity: the
## texture runs on across neighbouring boxes).
func _box(tag: String, a: Vector3, b: Vector3, look: PixelSurface, mode := LevelBrush.BakeMode.VISUAL_AND_COLLISION) -> LevelBrush:
	var br := LevelBrush.new()
	br.shape = BrushShapes.Shape.BLOCK
	br.size = (b - a).abs()
	br.tag = StringName(tag)
	br.bake_mode = mode
	br.ensure_geometry()
	var bb := AABB(br.vertices[0], Vector3.ZERO)
	for v in br.vertices:
		bb = bb.expand(v)
	var off := Vector3((a.x + b.x) * 0.5, minf(a.y, b.y), (a.z + b.z) * 0.5) - Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
	var vs := br.vertices
	for i in vs.size():
		vs[i] += off
	br.vertices = vs
	br.pixel = look
	data.brushes.append(br)
	return br


func _water() -> void:
	var s := PixelSurface.new()
	s.water = true
	var lo := tile_pos(Vector2i(0, 0)) - Vector3(TILE * 0.5, 0.0, TILE * 0.5)
	# (a few cm inside the room's edge: its sides lay on the outer cliff faces and fought them)
	_box("pixel_water", Vector3(lo.x + 0.04, -0.3, lo.z + 0.04), Vector3(lo.x + W * TILE - 0.04, WATER_Y, lo.z + D * TILE - 0.04), s, LevelBrush.BakeMode.VISUAL_ONLY)


## The stone bridge where the path crosses the river: a deck at the lower bank's height on
## piers, an arch's gap under it (two piers at the banks, one in the middle).
func _bridge() -> void:
	var zs: Array[int] = []
	for z in D:
		if kind[Vector2i(11, z)] == BED:
			zs.append(z)
	if zs.is_empty():
		return
	var deck_h := maxi(h[Vector2i(11, zs[0] - 1)], h[Vector2i(11, zs[-1] + 1)]) * STEP
	var deck_h2 := mini(h[Vector2i(11, zs[0] - 1)], h[Vector2i(11, zs[-1] + 1)]) * STEP
	var stone := PixelSurface.new()
	stone.image = "rock/stone_blocks_granite"
	stone.moss = 0.3
	stone.chip = 0.08
	stone.rough = 0.01
	var x0 := tile_pos(Vector2i(11, 0)).x - TILE * 0.5
	var z0 := tile_pos(Vector2i(0, zs[0])).z - TILE * 0.5
	var z1 := tile_pos(Vector2i(0, zs[-1])).z + TILE * 0.5
	# deck (at the lower bank's height; steps up to the higher at its end)
	_box("bridge", Vector3(x0 - 0.15, deck_h2 - 0.35, z0), Vector3(x0 + 2 * TILE + 0.15, deck_h2, z1), stone)
	# piers
	for zc in [z0 + 0.35, (z0 + z1) * 0.5, z1 - 0.35]:
		_box("bridge", Vector3(x0, -0.4, zc - 0.35), Vector3(x0 + 2 * TILE, deck_h2 - 0.35, zc + 0.35), stone)
	# parapets with gaps
	for xs in [x0 - 0.15, x0 + 2 * TILE - 0.05]:
		var zz := z0 + 0.2
		while zz < z1 - 0.4:
			_box("bridge", Vector3(xs, deck_h2, zz), Vector3(xs + 0.2, deck_h2 + 0.45, minf(zz + 1.0, z1 - 0.2)), stone)
			zz += 1.5
	# up to the higher bank, if the banks differ
	if deck_h > deck_h2 + 0.01:
		var st := LevelBrush.new()
		st.shape = BrushShapes.Shape.STAIRS
		st.size = Vector3(2 * TILE, deck_h - deck_h2, TILE)
		st.segments = 3
		st.tag = &"steps"
		st.ensure_geometry()
		_place(st, Vector3(x0 + TILE, deck_h2, z0 - TILE * 0.5 if h[Vector2i(11, zs[0] - 1)] * STEP > deck_h2 else z1 + TILE * 0.5),
			0.0 if h[Vector2i(11, zs[0] - 1)] * STEP <= deck_h2 else PI)
		st.pixel = stone


## A brush moved so its bounds' foot-middle sits at `at`, turned by `yaw`.
func _place(br: LevelBrush, at: Vector3, yaw := 0.0) -> void:
	var bb := AABB(br.vertices[0], Vector3.ZERO)
	for v in br.vertices:
		bb = bb.expand(v)
	br.transform = Transform3D(Basis(Vector3.UP, yaw), at) * Transform3D(Basis.IDENTITY, -Vector3(bb.get_center().x, bb.position.y, bb.get_center().z))
	data.brushes.append(br)


## Steps along the path wherever it climbs a tier.
func _stairs() -> void:
	var stone := PixelSurface.new()
	stone.image = "rock/cobblestone_square"
	stone.moss = 0.2
	for z in range(1, D):
		var a := Vector2i(11, z - 1)
		var b := Vector2i(11, z)
		if kind[a] == BED or kind[b] == BED or h[a] == h[b]:
			continue
		var lo: int = mini(h[a], h[b])
		var hi: int = maxi(h[a], h[b])
		var st := LevelBrush.new()
		st.shape = BrushShapes.Shape.STAIRS
		st.size = Vector3(2 * TILE, (hi - lo) * STEP, TILE * 0.9)
		st.segments = 2 * (hi - lo)
		st.tag = &"steps"
		st.ensure_geometry()
		# on the lower tile, rising towards the higher (the shape rises towards -Z)
		var low_c := a if h[a] < h[b] else b
		var p := tile_pos(low_c)
		var toward := -1.0 if low_c == b else 1.0  # (+1: the higher is at +z)
		p.z += toward * TILE * 0.05
		p.x = tile_pos(Vector2i(11, 0)).x + TILE * 0.5
		p.y = lo * STEP
		_place(st, p, 0.0 if toward < 0.0 else PI)
		st.pixel = stone


## A ruin on the plateau: an L of broken granite walls, a doorway gap, a fallen block.
func _ruin() -> void:
	var s := PixelSurface.new()
	s.image = "rock/stone_blocks_granite"
	s.moss = 0.55
	s.chip = 0.3
	s.rough = 0.02
	var top := 6 * STEP
	var o := tile_pos(Vector2i(1, 0)) - Vector3(TILE * 0.5, 0.0, TILE * 0.5)
	# back wall (along x), tallest at the corner, stepping down - broken
	var hs := [2.6, 2.6, 2.2, 1.6, 1.1]
	for i in hs.size():
		_box("ruin", Vector3(o.x + i * TILE, top, o.z + 0.2), Vector3(o.x + (i + 1) * TILE, top + float(hs[i]), o.z + 0.8), s)
	# side wall (along z) with a doorway gap at its second tile
	var hz := [2.6, 0.0, 2.0]
	for j in hz.size():
		if hz[j] > 0.0:
			_box("ruin", Vector3(o.x + 0.2, top, o.z + 0.8 + j * TILE), Vector3(o.x + 0.8, top + float(hz[j]), o.z + 0.8 + (j + 1) * TILE), s)
	# lintel over the doorway
	_box("ruin", Vector3(o.x + 0.2, top + 2.0, o.z + 0.8 + TILE - 0.2), Vector3(o.x + 0.8, top + 2.4, o.z + 0.8 + 2 * TILE + 0.2), s)
	# a fallen block
	var fb := _box("ruin", Vector3(o.x + 3.0, top, o.z + 2.6), Vector3(o.x + 3.9, top + 0.6, o.z + 3.3), s)
	fb.pixel = s


## Boulders and trees breaking up the tiers.
func _props() -> void:
	var rock := PixelSurface.new()
	rock.image = "rock/granite_3"
	rock.rough = 0.05
	rock.moss = 0.4
	rock.chip = 0.1
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var n := 0
	while n < 9:
		var c := Vector2i(rng.randi_range(0, W - 1), rng.randi_range(0, D - 1))
		if kind[c] != GRASS or (c.x >= 10 and c.x <= 13) or (c.x < 7 and c.y < 5):
			continue
		var p := tile_pos(c) + Vector3(rng.randf_range(-0.3, 0.3), h[c] * STEP, rng.randf_range(-0.3, 0.3))
		var s := rng.randf_range(0.45, 0.95)
		var br := LevelBrush.new()
		br.shape = [BrushShapes.Shape.BLOCK, BrushShapes.Shape.CYLINDER, BrushShapes.Shape.PYRAMID][n % 3]
		br.segments = 6
		br.size = Vector3(s, s * rng.randf_range(0.6, 0.9), s * rng.randf_range(0.8, 1.1))
		br.tag = &"rock"
		br.ensure_geometry()
		_place(br, p - Vector3(0.0, 0.05, 0.0), rng.randf_range(0.0, TAU))
		br.pixel = rock
		n += 1
	for t in [[Vector2i(4, 2), 4.4], [Vector2i(18, 2), 5.0], [Vector2i(16, 15), 4.2], [Vector2i(2, 14), 3.8], [Vector2i(8, 6), 3.6]]:
		var c: Vector2i = t[0]
		if kind.get(c, BED) != GRASS:
			continue
		var tb := LevelBrush.new()
		tb.shape = BrushShapes.Shape.CYLINDER
		tb.size = Vector3(float(t[1]) * 0.7, float(t[1]), float(t[1]) * 0.7)
		tb.tag = &"pixel_tree"
		tb.ensure_geometry()
		_place(tb, tile_pos(c) + Vector3(0.0, h[c] * STEP, 0.0))
		var ts := PixelSurface.new()
		ts.tree = true
		tb.pixel = ts


## The zone: the pond room's sky, sun and environment; this level; a spawn on the path.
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
			l = "display_name = \"Tactics\""
		out.append(l)
	var spawn := tile_pos(Vector2i(12, 2)) + Vector3(0.0, h[Vector2i(12, 2)] * STEP, 0.0)
	var text := "\n".join(out).replace("transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 3)",
		"transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %f, %f, %f)" % [spawn.x, spawn.y, spawn.z])
	DirAccess.make_dir_recursive_absolute("res://zones/tactics")
	var f := FileAccess.open(SCENE, FileAccess.WRITE)
	f.store_string(text)
	f.close()
