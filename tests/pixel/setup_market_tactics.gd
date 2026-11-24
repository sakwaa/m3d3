extends Node
## The market square at tactics scale (user, 2026-11-23): three small maps from their plans,
## references/zones/market_tactics_{plaza,green,lanes}.json (plan PNGs beside them,
## tools/zone_plan/plan_tactics.py) - zones/market_tactics/{plaza,green,lanes}.tscn, linked by
## passages. Real-time play on a tactics look: 1 m tiles, 0.5 m height steps (TileTerrain),
## small 1-2 storey houses (2.2 m a storey: plaster and timber under red shingles, or stone
## under slate), stairs, low walls and fences, and the props on the grid - crates, barrels,
## sacks, stalls, a well, lamps, carts, benches, trees, a flower bed. The kit follows the
## Tactics room's (tests/pixel/setup_tactics.gd); the room settings are its too.
##   tools/godot_run.sh --headless --path . tests/pixel/setup_market_tactics.tscn   (MAP=plaza
##   one only; LEVEL_OUT=/abs/dir: only the levels, saved there)
## Built in the plan's coordinates (x east, z south, y the plan's heights, tile corners on whole
## metres); then the level turned 180 degrees so the plan's south faces the default camera.

## Outside the town wall (user, 2026-11-23): the districts round it from the town plan
## (maps/town1/00-overview) - Riverside west (the river, the bridge, the bell tower), the Hillside
## east (the amphitheatre home, the fountain, the shrine, the Old Forest gate), Mill Row north
## (the mill on the river), Kiln Street south (the inn, the potter's kiln) - each through a gate in
## the wall. Plan extras: ground rects marked "beyond" run on past the map's edge (the river, the
## hill, fields) - every map's, so the neighbours agree; "features" (set pieces: _features_all).
const MAPS := ["plaza", "green", "lanes", "riverside", "hillside", "mill", "kiln"]
## The maps inside the town wall.
const TOWN := ["plaza", "green", "lanes"]
## Exit names ("to" in a plan, lower case, its start) -> map.
const NAMES := {"plaza": "plaza", "green": "green", "lanes": "back lanes", "riverside": "riverside", "hillside": "hillside", "mill": "mill row", "kiln": "kiln street"}
const DIR := "res://zones/market_tactics"
const PALETTE := "res://zones/tactics/tactics_palette.png"
const VIEW := 15.625
const STEP := 0.5
const STOREY := 2.2
const Y0 := 1.0  # (the plan's y 0 is tile height 2: room under it for the river, plan y -1)
const WATER_LEVEL := 2  # (steps: plan y < 0 floods - the surface at plan y -0.22)
const MARGIN := 14  # (tiles round the map: the town goes on past its edge - walls, the lanes out, the next map's near part)
## The loading lanes between maps (m: edge to edge) - the Passage's trigger at their middle.
const GAP := 4.0
const CORRIDOR := GAP
const LANE_W := 3.0
## The town's layout: each map's centre (plan x east, z south) - the lanes west, the green in
## the middle, the plaza east (its west exit, z 1, meets the green's east one, z 0).
## Outside: Riverside west of the lanes, the Hillside east of the plaza, Mill Row north of the
## green and the plaza, Kiln Street south of the green - each a lane (GAP) from its town map, the
## wall across the lane's middle.
const LAYOUT := {"green": Vector2(0, 0), "plaza": Vector2(27, -1), "lanes": Vector2(-25, 0),
	"riverside": Vector2(-51, -2), "hillside": Vector2(57, -3), "mill": Vector2(14, -25), "kiln": Vector2(0, 25)}
## How far past the edge the next map is shown (m): its near part, drawn only (no collision).
const PREVIEW := 8.0
## ...and through the town wall (it hides most of it): less, for the triangle budget.
const PREVIEW_WALL := 5.0
const TOWN_WALL_H := 3.2

const G := TileTerrain.Kind.GRASS
const P := TileTerrain.Kind.PATH
const DI := TileTerrain.Kind.DIRT
const ST := TileTerrain.Kind.STONE
const SA := TileTerrain.Kind.SAND

var plan: Dictionary
var plans := {}  # every map's plan
var me := ""
var data: LevelData
var tt: TileTerrain
var origin := Vector3.ZERO
var rng := RandomNumberGenerator.new()
var _house_n := 0


func _ready() -> void:
	var only := OS.get_environment("MAP")
	for m in MAPS:
		if only != "" and only != m:
			continue
		_build(m)
	get_tree().quit()


func _build(m: String) -> void:
	for k in MAPS:
		plans[k] = JSON.parse_string(FileAccess.get_file_as_string("res://references/zones/market_tactics_%s.json" % k))
	plan = plans[m]
	me = m
	data = LevelData.new()
	rng.seed = hash(m)
	_house_n = 0
	_terrain()
	_steps_all()
	_walls_all()
	_houses_all()
	_props_all()
	_features_all()
	_exits_floor()
	_town_walls()
	_outskirts()
	_previews()
	var turn := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	for b in data.brushes:
		b.transform = turn * b.transform
	data.pixel_mode = true
	data.pixel_cap_lift = 1.0
	data.pixel_grass_density = 2.8
	data.pixel_outline = 0.5
	data.pixel_ao = 1.0
	data.pixel_wall_shade = 0.5
	data.pixel_sun = Vector3(-0.62, 0.62, 0.48)
	data.pixel_cap_tint = Color(0.66, 0.78, 0.76)
	data.pixel_reflection = 0.45
	data.pixel_base_fade = 2.2
	data.pixel_grade = Vector3(1.2, 0.95, 0.6)
	data.pixel_bevel = 0.6
	data.pixel_soften = 0.5
	data.pixel_texture_contrast = 0.75
	data.pixel_wear_image = "ground/brown_earth_2"
	data.pixel_backdrop = Color(0.04, 0.04, 0.06)
	_lamp_lights()
	if ResourceLoader.exists(PALETTE) and OS.get_environment("NO_PALETTE") == "":
		data.pixel_palette = load(PALETTE)
	DirAccess.make_dir_recursive_absolute(DIR)
	var out := OS.get_environment("LEVEL_OUT")
	var path := (out.path_join("%s_level.res" % m)) if out != "" else "%s/%s_level.res" % [DIR, m]
	# (what was changed in the editor since the last build stays: RegenKeep)
	print("market tactics %s kept from the editor: %s" % [m, RegenKeep.rebuild(data, "%s/%s_level.res" % [DIR, m])])
	print("market tactics %s: %s, %d brushes" % [m, error_string(ResourceSaver.save(data, path, ResourceSaver.FLAG_COMPRESS)), data.brushes.size()])
	if out == "":
		_write_scene(m)


# --- Helpers ---------------------------------------------------------------------------------

func _size() -> Vector2i:
	return Vector2i(int(plan["size"][0]), int(plan["size"][1]))


func _in(r: Array, x: float, z: float) -> bool:
	return x >= float(r[0]) and x <= float(r[2]) and z >= float(r[1]) and z <= float(r[3])


## The plan's height at a point (the top ground rect holding it).
func ground_y(x: float, z: float) -> float:
	var y := 0.0
	for g in plan["ground"]:
		if _in(g["rect"], x, z):
			y = float(g["y"])
	return y


## Plan point -> level space (before the turn), at the plan height `y`.
func pt(x: float, z: float, y: float) -> Vector3:
	return Vector3(x, y + Y0, z)


func look(image: String, moss := 0.0, chip := 0.0, rough := 0.0, color := Color.WHITE) -> PixelSurface:
	var s := PixelSurface.new()
	s.image = image
	s.moss = moss
	s.chip = chip
	s.rough = rough
	s.color = color
	return s


## A box between two corners (level space).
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


## A shaped brush with its foot-middle at `p` (level space), turned by `yaw`.
func place(shape: BrushShapes.Shape, size: Vector3, p: Vector3, s: PixelSurface, yaw := 0.0, segments := 1, tag := "kit", mode := LevelBrush.BakeMode.VISUAL_AND_COLLISION) -> LevelBrush:
	var br := LevelBrush.new()
	br.shape = shape
	br.size = size
	br.segments = segments
	br.tag = StringName(tag)
	br.bake_mode = mode
	br.ensure_geometry()
	var bb := AABB(br.vertices[0], Vector3.ZERO)
	for v in br.vertices:
		bb = bb.expand(v)
	br.transform = Transform3D(Basis(Vector3.UP, yaw), p) * Transform3D(Basis.IDENTITY, -Vector3(bb.get_center().x, bb.position.y, bb.get_center().z))
	br.pixel = s
	data.brushes.append(br)
	return br


## A prop brush (PropSpec kind) at `p` (level space), facing +Z turned by `yaw`.
func prop(kind: PropSpec.Kind, p: Vector3, settings: Dictionary, yaw := 0.0) -> LevelBrush:
	var ps := PropSpec.new()
	ps.kind = kind
	ps.settings = settings
	var br := LevelBrush.new()
	br.tag = &"prop"
	br.hand_edited = true
	br.transform = Transform3D(Basis(Vector3.UP, yaw), p)
	br.prop = ps
	data.brushes.append(br)
	return br


# --- The ground ------------------------------------------------------------------------------

## The tiles: each takes the top ground rect holding its middle (the stairs' tiles at their
## foot's height - the stairs brush climbs on them); outside the map, grass at the base height.
func _terrain() -> void:
	var sz := _size()
	tt = TileTerrain.new()
	tt.size = sz + Vector2i(MARGIN * 2, MARGIN * 2)
	tt.tile = 1.0
	tt.step = STEP
	tt.base = -3.0
	tt.water_level = WATER_LEVEL
	tt.water_drop = 0.22
	var looks: Array[PixelSurface] = []
	looks.resize(TileTerrain.Kind.WATER + 1)
	var grass := PixelSurface.new()
	grass.image = "rock/stone_blocks_granite"
	grass.color = Color(0.94, 0.94, 0.96)
	grass.cap = true
	grass.cap_depth = 0.55
	grass.moss = 0.35
	grass.cap_wear = 0.45
	grass.grime = 0.7
	grass.wall_blend = 0.6
	looks[G] = grass
	var cob := look("rock/cobblestone_square", 0.2)
	cob.grime = 0.5
	looks[P] = cob
	var flag := look("rock/stone_blocks_granite", 0.25, 0.0, 0.0, Color(1.12, 1.1, 1.05))
	flag.grime = 0.5
	looks[ST] = flag
	looks[DI] = look("ground/brown_earth_2", 0.1, 0.0, 0.0, Color(1.05, 0.98, 0.9))
	looks[SA] = look("ground/sand_beach")
	var water := PixelSurface.new()
	water.color = Color(0.2, 0.38, 0.78)
	looks[TileTerrain.Kind.WATER] = water
	tt.looks = looks
	# (water: a sand bed under the terrain's water level - plan y -1)
	var kinds := {"cobble": P, "flagstone": ST, "grass": G, "dirt": DI, "stone": ST, "plank": ST, "sand": SA, "water": SA}
	var hw := sz.x * 0.5
	var hd := sz.y * 0.5
	for j in tt.size.y:
		for i in tt.size.x:
			var x := -hw - MARGIN + i + 0.5
			var z := -hd - MARGIN + j + 0.5
			var h := 0.0
			var k := G
			var src := plan
			var lx := x
			var lz := z
			if not (absf(x) < hw and absf(z) < hd):
				# (outside: the next map's ground where it lies, a loading lane, the town's cobbles up
				# to its wall, else any map's ground marked "beyond" (the river, the hill), else grass)
				src = {}
				if _town().grow(-0.2).has_point(Vector2(x, z) + LAYOUT[me]):
					k = P
				else:
					for m2 in MAPS:
						var o2: Vector2 = LAYOUT[m2] - LAYOUT[me]
						for g in plans[m2]["ground"]:
							if g.get("beyond", false) and _in(g["rect"], x - o2.x, z - o2.y):
								h = float(g["y"])
								k = kinds.get(g["look"], G)
				for m2 in MAPS:
					if m2 == me:
						continue
					var o: Vector2 = LAYOUT[m2] - LAYOUT[me]
					var s2: Vector2 = Vector2(plans[m2]["size"][0], plans[m2]["size"][1]) * 0.5
					if absf(x - o.x) < s2.x and absf(z - o.y) < s2.y:
						src = plans[m2]
						lx = x - o.x
						lz = z - o.y
				var lane := _lane_at(x, z)
				if lane.size() > 0:
					h = lane[0]
					k = P
			if not src.is_empty():
				for g in src["ground"]:
					if _in(g["rect"], lx, lz):
						h = float(g["y"])
						k = kinds.get(g["look"], G)
				for s in src.get("steps", []):
					if _in(s["rect"], lx, lz):
						h = float(s["from_y"])
			tt.set_tile(Vector2i(i, j), roundi((h + Y0) / STEP), k)
	var b := LevelBrush.new()
	b.tag = &"tile_terrain"
	var s := PixelSurface.new()
	s.terrain = tt
	b.pixel = s
	origin = Vector3(-hw - MARGIN, 0.0, -hd - MARGIN)
	b.transform = Transform3D(Basis.IDENTITY, origin)
	tt.build_into(b)
	data.brushes.append(b)


## A loading lane / alley tile at (x, z) outside the map: [height] or [].
func _lane_at(x: float, z: float) -> Array:
	var sz := _size()
	for e in plan.get("exits", []):
		var info := _exit_frame(e)
		var c: Vector3 = info[0]
		var out: Vector3 = info[1]
		var along := (x - c.x) * out.x + (z - c.z) * out.z
		var across := absf((x - c.x) * out.z - (z - c.z) * out.x)
		if along > 0.0 and along < GAP + 0.5 and across < LANE_W * 0.5:
			return [c.y - Y0]
	return []


## Stairs climbing `dir` (n -Z, s +Z, e +X, w -X), a step every 0.5 m.
func _steps_all() -> void:
	var stone := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.1, 1.08, 1.04))
	for s in plan.get("steps", []):
		var r: Array = s["rect"]
		var rise := float(s["to_y"]) - float(s["from_y"])
		var n := maxi(roundi(rise / STEP), 1)
		var w := float(r[2]) - float(r[0])
		var d := float(r[3]) - float(r[1])
		var c := pt((float(r[0]) + float(r[2])) * 0.5, (float(r[1]) + float(r[3])) * 0.5, float(s["from_y"]))
		match String(s["dir"]):
			"n":
				place(BrushShapes.Shape.STAIRS, Vector3(w, rise, d), c, stone, 0.0, n, "stairs")
			"s":
				place(BrushShapes.Shape.STAIRS, Vector3(w, rise, d), c, stone, PI, n, "stairs")
			"e":
				place(BrushShapes.Shape.STAIRS, Vector3(d, rise, w), c, stone, -PI * 0.5, n, "stairs")
			"w":
				place(BrushShapes.Shape.STAIRS, Vector3(d, rise, w), c, stone, PI * 0.5, n, "stairs")


## Low walls (stone, a coping on top) and fences (posts and two rails).
func _walls_all() -> void:
	var stone := look("rock/stone_wall_stacked", 0.35, 0.05)
	var coping := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.15, 1.12, 1.06))
	var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.7, 0.55, 0.4))
	for w in plan.get("walls", []):
		var r: Array = w["rect"]
		var y0 := float(w["y0"])
		var h := float(w["h"])
		if String(w.get("look", "stone")) == "fence":
			var along_x := float(r[2]) - float(r[0]) > float(r[3]) - float(r[1])
			var length := (float(r[2]) - float(r[0])) if along_x else (float(r[3]) - float(r[1]))
			var cz := (float(r[1]) + float(r[3])) * 0.5
			var cx := (float(r[0]) + float(r[2])) * 0.5
			var posts := maxi(int(length / 1.0), 1)
			for i in posts + 1:
				var t := float(r[0]) + length * i / posts if along_x else float(r[1]) + length * i / posts
				var c := pt(t, cz, y0) if along_x else pt(cx, t, y0)
				box("fence", c - Vector3(0.07, 0, 0.07), c + Vector3(0.07, h, 0.07), wood)
			for ry in [h * 0.4, h * 0.85]:
				if along_x:
					box("fence", pt(float(r[0]), cz - 0.04, y0 + ry), pt(float(r[2]), cz + 0.04, y0 + ry + 0.1), wood)
				else:
					box("fence", pt(cx - 0.04, float(r[1]), y0 + ry), pt(cx + 0.04, float(r[3]), y0 + ry + 0.1), wood)
			continue
		box("wall", pt(float(r[0]), float(r[1]), y0), pt(float(r[2]), float(r[3]), y0 + h - 0.12), stone)
		box("wall", pt(float(r[0]) - 0.05, float(r[1]) - 0.05, y0 + h - 0.12), pt(float(r[2]) + 0.05, float(r[3]) + 0.05, y0 + h), coping)


# --- Houses ----------------------------------------------------------------------------------

## Each house: plaster and timber under red shingles (two storeys, mostly) or stone under slate
## (one storey); flat-roofed sheds in planks. The door and windows on the door's side.
func _houses_all() -> void:
	for h in plan.get("houses", []):
		_house(h)
		_house_n += 1


func _house(h: Dictionary) -> void:
	var r: Array = h["rect"]
	var base := float(h.get("base_y", 0.0))
	var storeys := int(h["storeys"])
	var lo := pt(float(r[0]), float(r[1]), base)
	var hi := pt(float(r[2]), float(r[3]), base) + Vector3(0, STOREY * storeys, 0)
	var roof := String(h["roof"])
	var door: Array = h["door"]
	var side := String(door[2])
	if roof == "flat":
		_shed(lo, hi, side, door)
		return
	# (look "stone" / "lime" says; "plaster" - the market's - every other one-storey house stone)
	var lk := String(h.get("look", "plaster"))
	var stone := lk == "stone" or (lk == "plaster" and storeys == 1 and _house_n % 2 == 1)
	var wall: PixelSurface
	var trim: PixelSurface
	if stone:
		wall = look("rock/stone_blocks_granite", 0.3, 0.05, 0.0, Color(1.06, 1.04, 1.02))
		wall.grime = 0.6
		trim = look("rock/stone_blocks_granite", 0.0, 0.0, 0.0, Color(1.3, 1.27, 1.2))
	else:
		# (plaster in a warm limewash, a little different each house)
		var tint: Color = [Color(1.12, 1.06, 0.94), Color(1.08, 1.02, 0.96), Color(1.14, 1.1, 1.0), Color(1.04, 0.98, 0.9)][_house_n % 4]
		wall = look("rock/travertine", 0.15, 0.0, 0.0, tint)
		wall.grime = 0.55
		trim = look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.5, 0.36, 0.26))
	var plinth := look("rock/stone_wall_rubble", 0.45, 0.0, 0.0, Color(0.85, 0.84, 0.86))
	# body, plinth
	box("house", lo, hi, wall)
	box("house", lo - Vector3(0.06, 0, 0.06), Vector3(hi.x + 0.06, lo.y + 0.3, hi.z + 0.06), plinth)
	if not stone:
		# timber: corner posts, a beam between storeys, the top plate
		for cx in [lo.x, hi.x - 0.16]:
			for cz in [lo.z, hi.z - 0.16]:
				box("house", Vector3(cx - 0.02, lo.y + 0.3, cz - 0.02), Vector3(cx + 0.18, hi.y, cz + 0.18), trim)
		for k in storeys:
			var by := lo.y + STOREY * (k + 1) - 0.16
			box("house", Vector3(lo.x - 0.03, by, lo.z - 0.03), Vector3(hi.x + 0.03, by + 0.16, hi.z + 0.03), trim)
	else:
		box("house", Vector3(lo.x - 0.08, hi.y - 0.2, lo.z - 0.08), Vector3(hi.x + 0.08, hi.y, hi.z + 0.08), trim)
	_facade(lo, hi, side, door, storeys, trim)
	# roof: ridge along the long way the plan says
	var tiles: PixelSurface
	if stone:
		tiles = look("roof/shingles_3", 0.15, 0.0, 0.0, Color(0.62, 0.8, 1.15))
	else:
		tiles = look("roof/red_shingles_1", 0.12, 0.0, 0.0, [Color(1.0, 0.95, 0.9), Color(1.05, 0.9, 0.85), Color(0.95, 0.92, 0.9)][_house_n % 3])
	tiles.contrast = 1.0
	var span := (hi.z - lo.z) if roof == "gable_ew" else (hi.x - lo.x)
	_roof(lo, hi, roof == "gable_ns", clampf(span * 0.45, 1.0, 1.9), 0.3, tiles, wall)
	# a chimney on the bigger ones
	if storeys == 2 and _house_n % 2 == 0:
		var chim := look("brick/brick_3", 0.2, 0.0, 0.0, Color(0.9, 0.82, 0.78))
		var cx := lo.x + 0.6
		var cz := lo.z + 0.6
		box("chimney", Vector3(cx, hi.y, cz), Vector3(cx + 0.5, hi.y + 1.6, cz + 0.5), chim)


## A door (a dark recess under a lintel, a wooden leaf), windows either side and above, on the
## house's `side` face. Door at the plan's point along that face.
func _facade(lo: Vector3, hi: Vector3, side: String, door: Array, storeys: int, trim: PixelSurface) -> void:
	var dark := look("", 0.0, 0.0, 0.0, Color(0.07, 0.05, 0.05))
	var leaf := look("wood/wood_planks_8", 0.0, 0.0, 0.0, Color(0.6, 0.4, 0.28))
	var shutter := look("wood/boards_weathered_blue", 0.0, 0.0, 0.0, Color(0.95, 1.0, 1.05))
	var ns := side == "n" or side == "s"
	# the face plane and the run along it
	var face := lo.z if side == "n" else (hi.z if side == "s" else (lo.x if side == "w" else hi.x))
	var out := -1.0 if side == "n" or side == "w" else 1.0
	var a0 := lo.x if ns else lo.z
	var a1 := hi.x if ns else hi.z
	var dpos := float(door[0]) if ns else float(door[1])
	dpos = clampf(dpos, a0 + 0.7, a1 - 0.7)
	# (a box on the face: along a..b, up y0..y1, from `inset` into the wall to `proud` out of it)
	var on_face := func(tag: String, a: float, b: float, y0: float, y1: float, inset: float, proud: float, s: PixelSurface, mode := LevelBrush.BakeMode.VISUAL_ONLY) -> void:
		var f0 := face - out * inset
		var f1 := face + out * proud
		if ns:
			box(tag, Vector3(a, y0, f0), Vector3(b, y1, f1), s, mode)
		else:
			box(tag, Vector3(f0, y0, a), Vector3(f1, y1, b), s, mode)
	on_face.call("door", dpos - 0.45, dpos + 0.45, lo.y + 0.3, lo.y + 2.0, 0.12, 0.01, dark)
	on_face.call("door", dpos - 0.4, dpos + 0.4, lo.y + 0.3, lo.y + 1.9, 0.1, 0.02, leaf)
	on_face.call("door", dpos - 0.55, dpos + 0.55, lo.y + 2.0, lo.y + 2.14, 0.02, 0.08, trim)  # (lintel)
	# a step at the door
	var step := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.1, 1.08, 1.04))
	on_face.call("door", dpos - 0.55, dpos + 0.55, lo.y, lo.y + 0.12, 0.0, 0.35, step, LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	# windows: either side of the door downstairs if there's room, along the upper storey
	var wins := []
	for wx in [a0 + 0.75, a1 - 0.75]:
		if absf(wx - dpos) > 1.2:
			wins.append([wx, lo.y + 0.95])
	for k in range(1, storeys):
		var n := maxi(int((a1 - a0) / 1.6), 1)
		for i in n:
			wins.append([a0 + (a1 - a0) * (i + 0.5) / n, lo.y + STOREY * k + 0.7])
	for wv in wins:
		var wx: float = wv[0]
		var wy: float = wv[1]
		on_face.call("window", wx - 0.25, wx + 0.25, wy, wy + 0.6, 0.12, 0.01, dark)
		on_face.call("window", wx - 0.55, wx - 0.27, wy - 0.02, wy + 0.62, 0.0, 0.05, shutter)
		on_face.call("window", wx + 0.27, wx + 0.55, wy - 0.02, wy + 0.62, 0.0, 0.05, shutter)
		on_face.call("window", wx - 0.32, wx + 0.32, wy - 0.08, wy, 0.0, 0.1, trim)  # (sill)


## A gable roof over lo..hi (eaves at hi.y): ridge along z (`ridge_z`) or x, overhanging by
## `over`, gable ends in the wall look, a ridge cap.
func _roof(lo: Vector3, hi: Vector3, ridge_z: bool, rise: float, over: float, tiles: PixelSurface, wall: PixelSurface) -> void:
	var cx := (lo.x + hi.x) * 0.5
	var cz := (lo.z + hi.z) * 0.5
	var y0 := hi.y
	# (RAMP: high at its -Z, down to +Z; the second turned round)
	var along := (hi.z - lo.z + over * 2.0) if ridge_z else (hi.x - lo.x + over * 2.0)
	var across := (hi.x - lo.x + over * 2.0) if ridge_z else (hi.z - lo.z + over * 2.0)
	var drop := over * rise / ((across - over * 2.0) * 0.5)
	var y := y0 - drop
	var hgt := rise + drop
	if ridge_z:
		# (a quarter turn +: the high side to -X - the east half rises west to the ridge)
		place(BrushShapes.Shape.RAMP, Vector3(along, hgt, across * 0.5), Vector3(cx + across * 0.25, y, cz), tiles, PI * 0.5, 1, "roof")
		place(BrushShapes.Shape.RAMP, Vector3(along, hgt, across * 0.5), Vector3(cx - across * 0.25, y, cz), tiles, -PI * 0.5, 1, "roof")
	else:
		place(BrushShapes.Shape.RAMP, Vector3(along, hgt, across * 0.5), Vector3(cx, y, cz + across * 0.25), tiles, 0.0, 1, "roof")
		place(BrushShapes.Shape.RAMP, Vector3(along, hgt, across * 0.5), Vector3(cx, y, cz - across * 0.25), tiles, PI, 1, "roof")
	var rows := 4
	for i in rows:
		var t0 := float(i) / rows
		var t1 := float(i + 1) / rows
		if ridge_z:
			var half := (hi.x - lo.x) * 0.5 * (1.0 - t1)
			for ze in [lo.z, hi.z - 0.3]:
				box("gable", Vector3(cx - half, y0 + rise * t0, ze), Vector3(cx + half, y0 + rise * t1, ze + 0.3), wall)
		else:
			var half := (hi.z - lo.z) * 0.5 * (1.0 - t1)
			for xe in [lo.x, hi.x - 0.3]:
				box("gable", Vector3(xe, y0 + rise * t0, cz - half), Vector3(xe + 0.3, y0 + rise * t1, cz + half), wall)
	var cap := look("wood/wood_weathered_grey", 0.0, 0.0, 0.0, Color(0.7, 0.62, 0.58))
	if ridge_z:
		box("roof", Vector3(cx - 0.12, y0 + rise - 0.02, lo.z - over), Vector3(cx + 0.12, y0 + rise + 0.14, hi.z + over), cap)
	else:
		box("roof", Vector3(lo.x - over, y0 + rise - 0.02, cz - 0.12), Vector3(hi.x + over, y0 + rise + 0.14, cz + 0.12), cap)


## A plank shed under a flat roof with a lip (the plan's "flat").
func _shed(lo: Vector3, hi: Vector3, side: String, door: Array) -> void:
	var planks := look("wood/wood_weathered_grey", 0.0, 0.0, 0.0, Color(1.4, 1.32, 1.22))
	planks.grime = 0.6
	var post := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.55, 0.42, 0.32))
	hi.y = lo.y + 2.0
	box("house", lo - Vector3(0.05, 0, 0.05), Vector3(hi.x + 0.05, lo.y + 0.25, hi.z + 0.05), look("rock/stone_wall_rubble", 0.5))
	box("house", lo + Vector3(0.05, 0.25, 0.05), hi - Vector3(0.05, 0, 0.05), planks)
	for cx in [lo.x, hi.x - 0.18]:
		for cz in [lo.z, hi.z - 0.18]:
			box("house", Vector3(cx, lo.y + 0.25, cz), Vector3(cx + 0.18, hi.y, cz + 0.18), post)
	box("roof", Vector3(lo.x - 0.25, hi.y, lo.z - 0.25), Vector3(hi.x + 0.25, hi.y + 0.2, hi.z + 0.25), look("wood/wood_planks_5", 0.2, 0.0, 0.0, Color(0.75, 0.6, 0.45)))
	_facade(lo, hi, side, door, 1, post)


# --- Props -----------------------------------------------------------------------------------

func _props_all() -> void:
	var crate := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.95, 0.8, 0.62))
	var band := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.55, 0.42, 0.32))
	var barrel := look("wood/wood_planks_5", 0.0, 0.0, 0.0, Color(0.8, 0.62, 0.45))
	var iron := look("", 0.0, 0.0, 0.0, Color(0.18, 0.18, 0.2))
	var sack := look("fabric/parchment_1", 0.0, 0.0, 0.0, Color(0.95, 0.85, 0.65))
	var stone := look("rock/stone_wall_stacked", 0.3)
	var cap := look("rock/stone_blocks_granite", 0.1, 0.0, 0.0, Color(1.15, 1.12, 1.06))
	var water := look("", 0.0, 0.0, 0.0, Color(0.16, 0.3, 0.55))
	var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.6, 0.46, 0.34))
	var shingle := look("roof/red_shingles_1", 0.1, 0.0, 0.0, Color(1.0, 0.92, 0.88))
	var lamp_glass := look("", 0.0, 0.0, 0.0, Color(1.0, 0.82, 0.45))
	var flowers := look("grass/ground_cover_2", 0.0, 0.0, 0.0, Color(0.9, 1.05, 0.7))
	var bloom := [look("", 0, 0, 0, Color(0.95, 0.35, 0.3)), look("", 0, 0, 0, Color(0.98, 0.85, 0.35)), look("", 0, 0, 0, Color(0.85, 0.5, 0.85))]
	for p in plan.get("props", []):
		var kind := String(p["kind"])
		var y := float(p.get("y", 0.0))
		var at := Vector2.ZERO
		var r: Array = []
		if p.has("rect"):
			r = p["rect"]
			at = Vector2((float(r[0]) + float(r[2])) * 0.5, (float(r[1]) + float(r[3])) * 0.5)
		else:
			at = Vector2(float(p["at"][0]), float(p["at"][1]))
		var c := pt(at.x, at.y, y)
		match kind:
			"crate":
				var s := rng.randf_range(0.62, 0.78)
				var yaw := rng.randf_range(-0.25, 0.25)
				place(BrushShapes.Shape.BLOCK, Vector3(s, s, s), c, crate, yaw, 1, "crate")
				place(BrushShapes.Shape.BLOCK, Vector3(s + 0.03, 0.08, s + 0.03), c + Vector3(0, s * 0.45, 0), band, yaw, 1, "crate", LevelBrush.BakeMode.VISUAL_ONLY)
			"barrel":
				place(BrushShapes.Shape.CYLINDER, Vector3(0.56, 0.82, 0.56), c, barrel, 0.0, 8, "barrel")
				for hy in [0.15, 0.62]:
					place(BrushShapes.Shape.CYLINDER, Vector3(0.6, 0.06, 0.6), c + Vector3(0, hy, 0), iron, 0.0, 8, "barrel", LevelBrush.BakeMode.VISUAL_ONLY)
			"sack":
				place(BrushShapes.Shape.CYLINDER, Vector3(0.5, 0.5, 0.42), c, sack, rng.randf_range(0, TAU), 6, "sack")
				place(BrushShapes.Shape.PYRAMID, Vector3(0.3, 0.22, 0.3), c + Vector3(0, 0.5, 0), sack, 0.0, 6, "sack", LevelBrush.BakeMode.VISUAL_ONLY)
			"stall":
				var w := absf(float(r[2]) - float(r[0]))
				var d := absf(float(r[3]) - float(r[1]))
				var long_x := w >= d
				prop(PropSpec.Kind.STALL, c, {size = Vector2(maxf(w, d), minf(w, d) + 0.4), goods_seed = rng.randi_range(1, 99),
					cloth_color = [Color(0.25, 0.32, 0.6), Color(0.62, 0.22, 0.18), Color(0.3, 0.5, 0.3), Color(0.7, 0.55, 0.2)][rng.randi_range(0, 3)]},
					0.0 if long_x else PI * 0.5)
			"well":
				place(BrushShapes.Shape.CYLINDER, Vector3(1.5, 0.75, 1.5), c, stone, 0.0, 10, "well")
				place(BrushShapes.Shape.CYLINDER, Vector3(1.62, 0.1, 1.62), c + Vector3(0, 0.75, 0), cap, 0.0, 10, "well")
				place(BrushShapes.Shape.CYLINDER, Vector3(1.05, 0.05, 1.05), c + Vector3(0, 0.62, 0), water, 0.0, 10, "well", LevelBrush.BakeMode.VISUAL_ONLY)
				for sx in [-0.62, 0.52]:
					box("well", c + Vector3(sx, 0.75, -0.06), c + Vector3(sx + 0.1, 2.1, 0.06), wood)
				box("well", c + Vector3(-0.65, 1.75, -0.04), c + Vector3(0.65, 1.83, 0.04), wood, LevelBrush.BakeMode.VISUAL_ONLY)
				place(BrushShapes.Shape.RAMP, Vector3(1.7, 0.4, 0.6), c + Vector3(0, 2.05, 0.3), shingle, 0.0, 1, "well")
				place(BrushShapes.Shape.RAMP, Vector3(1.7, 0.4, 0.6), c + Vector3(0, 2.05, -0.3), shingle, PI, 1, "well")
			"lamp":
				box("lamp", c + Vector3(-0.06, 0, -0.06), c + Vector3(0.06, 2.2, 0.06), iron)
				box("lamp", c + Vector3(-0.08, 0, -0.08), c + Vector3(0.08, 0.3, 0.08), iron)
				box("lamp", c + Vector3(-0.16, 2.2, -0.16), c + Vector3(0.16, 2.55, 0.16), lamp_glass, LevelBrush.BakeMode.VISUAL_ONLY)
				place(BrushShapes.Shape.PYRAMID, Vector3(0.42, 0.22, 0.42), c + Vector3(0, 2.55, 0), iron, 0.0, 4, "lamp", LevelBrush.BakeMode.VISUAL_ONLY)
			"cart":
				var w := absf(float(r[2]) - float(r[0]))
				var d := absf(float(r[3]) - float(r[1]))
				var long_x := w >= d
				var lx := maxf(w, d) - 0.3
				var lz := minf(w, d) - 0.3
				var yaw := 0.0 if long_x else PI * 0.5
				place(BrushShapes.Shape.BLOCK, Vector3(lx, 0.35, lz), c + Vector3(0, 0.45, 0), wood, yaw, 1, "cart")
				for sd: float in [-1.0, 1.0]:
					var off := Vector3(0, 0, sd * (lz * 0.5 + 0.05)).rotated(Vector3.UP, yaw)
					_disc(c + off + Vector3(0, 0.4, 0), 0.4, 0.1, Vector3(1, 0, 0).rotated(Vector3.UP, yaw), wood)
				# shafts
				var fwd := Vector3(1, 0, 0).rotated(Vector3.UP, yaw)
				for sd in [-0.3, 0.3]:
					var o := Vector3(0, 0, sd).rotated(Vector3.UP, yaw)
					place(BrushShapes.Shape.BLOCK, Vector3(1.0, 0.06, 0.06), c + fwd * (lx * 0.5 + 0.45) + o + Vector3(0, 0.45, 0), wood, yaw, 1, "cart", LevelBrush.BakeMode.VISUAL_ONLY)
				place(BrushShapes.Shape.BLOCK, Vector3(0.5, 0.4, 0.5), c + Vector3(0, 0.8, 0), crate, yaw + 0.2, 1, "cart")
			"bench":
				var w := absf(float(r[2]) - float(r[0]))
				var d := absf(float(r[3]) - float(r[1]))
				var yaw := 0.0 if w >= d else PI * 0.5
				var lx := maxf(w, d) - 0.2
				place(BrushShapes.Shape.BLOCK, Vector3(lx, 0.08, 0.42), c + Vector3(0, 0.42, 0), wood, yaw, 1, "bench")
				for sd in [-0.4, 0.4]:
					place(BrushShapes.Shape.BLOCK, Vector3(0.1, 0.42, 0.38), c + Vector3(sd * lx, 0, 0).rotated(Vector3.UP, yaw), stone, yaw, 1, "bench")
			"tree":
				var ts := PixelSurface.new()
				ts.tree = true
				var hgt := 4.6 if y == 0.0 else 3.6
				place(BrushShapes.Shape.CYLINDER, Vector3(hgt * 0.7, hgt, hgt * 0.7), c, ts, 0.0, 8, "pixel_tree")
			"bed":
				place(BrushShapes.Shape.CYLINDER, Vector3(2.0, 0.3, 2.0), c, stone, 0.0, 10, "bed")
				place(BrushShapes.Shape.CYLINDER, Vector3(1.75, 0.12, 1.75), c + Vector3(0, 0.3, 0), flowers, 0.0, 10, "bed", LevelBrush.BakeMode.VISUAL_ONLY)
				for i in 9:
					var a := TAU * i / 9.0 + rng.randf_range(-0.2, 0.2)
					var rr := rng.randf_range(0.2, 0.72)
					var fp := c + Vector3(cos(a) * rr, 0.42, sin(a) * rr)
					box("bed", fp - Vector3(0.09, 0, 0.09), fp + Vector3(0.09, 0.14, 0.09), bloom[i % 3], LevelBrush.BakeMode.VISUAL_ONLY)
			"pot":
				_pot(c)
			"postbox":
				var red := look("", 0, 0, 0, Color(0.78, 0.16, 0.12))
				box("postbox", c + Vector3(-0.06, 0, -0.06), c + Vector3(0.06, 1.0, 0.06), iron)
				box("postbox", c + Vector3(-0.22, 1.0, -0.16), c + Vector3(0.22, 1.55, 0.16), red)
				box("postbox", c + Vector3(-0.26, 1.55, -0.2), c + Vector3(0.26, 1.63, 0.2), iron, LevelBrush.BakeMode.VISUAL_ONLY)
				box("postbox", c + Vector3(-0.12, 1.38, 0.15), c + Vector3(0.12, 1.42, 0.17), look("", 0, 0, 0, Color(0.05, 0.04, 0.04)), LevelBrush.BakeMode.VISUAL_ONLY)
			"line":
				_line(pt(float(r[0]), float(r[1]), y), pt(float(r[2]), float(r[3]), y), wood)
			"rack":
				# (drying racks: end posts, three shelves, pots on them)
				var a := pt(float(r[0]), float(r[1]), y)
				var b := pt(float(r[2]), float(r[3]), y)
				for e: Vector3 in [a, b]:
					box("rack", e - Vector3(0.06, 0, 0.06) + (b - a).normalized() * 0.06, e + Vector3(0.06, 1.6, 0.06) + (b - a).normalized() * 0.06, wood)
				for sy in [0.35, 0.85, 1.35]:
					box("rack", a.min(b) + Vector3(0, sy, 0), a.max(b) + Vector3(0, sy + 0.05, 0) + ((b - a).normalized().cross(Vector3.UP) * 0.45).abs(), wood)
					var n := int(a.distance_to(b) / 0.7)
					for i in n:
						var pp := a.lerp(b, (i + 0.5) / n) + Vector3(0, sy + 0.05, 0) + ((b - a).normalized().cross(Vector3.UP) * 0.22).abs()
						if rng.randf() < 0.75:
							place(BrushShapes.Shape.CYLINDER, Vector3(0.26, 0.3, 0.26), pp, look("", 0, 0, 0, Color(0.82, 0.55, 0.4) * rng.randf_range(0.9, 1.1)), 0.0, 6, "rack", LevelBrush.BakeMode.VISUAL_ONLY)


## A clay pot (jars, the potter's).
func _pot(c: Vector3) -> void:
	var clay := look("", 0, 0, 0, Color(0.82, 0.5, 0.34))
	place(BrushShapes.Shape.CYLINDER, Vector3(0.42, 0.5, 0.42), c, clay, 0.0, 8, "pot")
	place(BrushShapes.Shape.CYLINDER, Vector3(0.3, 0.08, 0.3), c + Vector3(0, 0.5, 0), clay, 0.0, 8, "pot", LevelBrush.BakeMode.VISUAL_ONLY)


## A washing (or yarn) line from `a` to `b`: a post at each end, the line, cloths hanging.
func _line(a: Vector3, b: Vector3, wood: PixelSurface) -> void:
	for e: Vector3 in [a, b]:
		box("line", e - Vector3(0.05, 0, 0.05), e + Vector3(0.05, 1.9, 0.05), wood)
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.UP).normalized().abs() * 0.02
	box("line", a.min(b) + Vector3(0, 1.8, 0) - side, a.max(b) + Vector3(0, 1.83, 0) + side, look("", 0, 0, 0, Color(0.85, 0.8, 0.7)), LevelBrush.BakeMode.VISUAL_ONLY)
	var cols := [Color(0.75, 0.25, 0.22), Color(0.3, 0.4, 0.7), Color(0.85, 0.7, 0.3), Color(0.92, 0.9, 0.85), Color(0.4, 0.6, 0.35), Color(0.6, 0.3, 0.6)]
	var n := int(a.distance_to(b) / 0.85)
	for i in n:
		var p := a.lerp(b, (i + 0.5) / n)
		var w := dir.abs() * rng.randf_range(0.2, 0.3)
		var hgt := rng.randf_range(0.4, 0.7)
		box("line", p - w + Vector3(0, 1.8 - hgt, 0) - side, p + w + Vector3(0, 1.8, 0) + side, look("fabric/parchment_1", 0, 0, 0, cols[rng.randi_range(0, cols.size() - 1)]), LevelBrush.BakeMode.VISUAL_ONLY)


# --- Set pieces (the plan's "features") ------------------------------------------------------

## A shaped brush centred on `xf`'s origin, turned by its basis (any axis).
func place_xf(shape: BrushShapes.Shape, size: Vector3, xf: Transform3D, s: PixelSurface, segments := 1, tag := "kit", mode := LevelBrush.BakeMode.VISUAL_ONLY) -> LevelBrush:
	var br := LevelBrush.new()
	br.shape = shape
	br.size = size
	br.segments = segments
	br.tag = StringName(tag)
	br.bake_mode = mode
	br.ensure_geometry()
	var bb := AABB(br.vertices[0], Vector3.ZERO)
	for v in br.vertices:
		bb = bb.expand(v)
	br.transform = xf * Transform3D(Basis.IDENTITY, -bb.get_center())
	br.pixel = s
	data.brushes.append(br)
	return br


func _features_all() -> void:
	for f in plan.get("features", []):
		var y := float(f.get("y", 0.0))
		var at := Vector2.ZERO
		if f.has("at"):
			at = Vector2(float(f["at"][0]), float(f["at"][1]))
		var c := pt(at.x, at.y, y)
		match String(f["kind"]):
			"amphitheatre":
				_amphitheatre(c, f["radii"])
			"fountain":
				_fountain(c)
			"bridge":
				_bridge(f["rect"], y, String(f.get("dir", "ew")) == "ew", String(f.get("look", "stone")) == "wood")
			"jetty":
				_jetty(f["rect"], y)
			"boat":
				_boat(at, String(f.get("dir", "ns")) == "ns")
			"belltower":
				_belltower(c)
			"waterwheel":
				_waterwheel(at, float(f.get("r", 1.4)))
			"kiln":
				_kiln(c, float(f.get("r", 1.3)))
			"gateway":
				var col: Array = f.get("color", [0.62, 0.48, 0.36])
				_gateway(c, String(f["dir"]), String(f.get("look", "wood")) == "stone", Color(col[0], col[1], col[2]))
			"hedge":
				var r: Array = f["rect"]
				var hedge := look("grass/ground_cover_2", 0.0, 0.0, 0.0, Color(0.5, 0.72, 0.42))
				box("hedge", pt(float(r[0]), float(r[1]), y), pt(float(r[2]), float(r[3]), y + float(f.get("h", 1.2))), hedge)
			"forest":
				_forest(f["rect"], int(f.get("n", 10)), y)


## The old amphitheatre (Aspect's home): tiers in a half ring opening west round a plank stage,
## each a step higher (`radii`: the rings' edges, m); a stone wall behind the stage with its
## door, a patched awning off it over a bedroll, crates and a pot.
func _amphitheatre(c: Vector3, radii: Array) -> void:
	var seat := look("rock/stone_blocks_granite", 0.3, 0.05, 0.0, Color(1.06, 1.03, 0.98))
	seat.grime = 0.6
	var n := 9
	for i in radii.size() - 1:
		var r0 := float(radii[i])
		var r1 := float(radii[i + 1])
		var h := STEP * (i + 1)
		for k in n:
			var a := -PI * 0.5 + PI * (k + 0.5) / n
			var d := Vector3(cos(a), 0, sin(a))
			place(BrushShapes.Shape.BLOCK, Vector3(r1 - r0, h, PI * r1 / n * 1.06), c + d * (r0 + r1) * 0.5, seat, -a, 1, "amphitheatre")
	var planks := look("wood/wood_planks_8", 0.0, 0.0, 0.0, Color(0.85, 0.7, 0.55))
	var wall := look("rock/stone_wall_stacked", 0.4, 0.1, 0.0, Color(0.98, 0.96, 0.92))
	var cap := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.12, 1.1, 1.04))
	var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.6, 0.46, 0.34))
	box("stage", c + Vector3(-2.2, 0, -1.9), c + Vector3(1.0, 0.4, 1.9), planks)
	box("stage", c + Vector3(-2.6, 0, -2.4), c + Vector3(-2.2, 2.8, 2.4), wall)
	box("stage", c + Vector3(-2.66, 2.8, -2.46), c + Vector3(-2.14, 2.95, 2.46), cap)
	# the door in the stage wall
	box("stage", c + Vector3(-2.27, 0.4, -0.45), c + Vector3(-2.18, 2.2, 0.45), look("", 0, 0, 0, Color(0.07, 0.05, 0.05)), LevelBrush.BakeMode.VISUAL_ONLY)
	box("stage", c + Vector3(-2.22, 0.4, -0.4), c + Vector3(-2.14, 2.1, 0.4), look("wood/wood_planks_8", 0, 0, 0, Color(0.6, 0.4, 0.28)), LevelBrush.BakeMode.VISUAL_ONLY)
	box("stage", c + Vector3(-2.2, 2.2, -0.55), c + Vector3(-2.1, 2.34, 0.55), wood, LevelBrush.BakeMode.VISUAL_ONLY)
	# the home: an awning of patched cloth off the wall on two poles, a bedroll, things kept
	var cloth := look("fabric/parchment_1", 0.0, 0.0, 0.0, Color(0.78, 0.6, 0.45))
	place(BrushShapes.Shape.RAMP, Vector3(3.4, 0.6, 1.7), c + Vector3(-1.35, 2.3, 0.4), cloth, PI * 0.5, 1, "home", LevelBrush.BakeMode.VISUAL_ONLY)
	for pz in [-1.25, 2.05]:
		box("home", c + Vector3(-0.55, 0.4, pz - 0.05), c + Vector3(-0.45, 2.35, pz + 0.05), wood)
	box("home", c + Vector3(-2.1, 0.4, 0.5), c + Vector3(-1.2, 0.56, 1.7), look("fabric/parchment_1", 0, 0, 0, Color(0.45, 0.55, 0.75)), LevelBrush.BakeMode.VISUAL_ONLY)
	var crate := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.95, 0.8, 0.62))
	place(BrushShapes.Shape.BLOCK, Vector3(0.6, 0.6, 0.6), c + Vector3(-1.75, 0.4, -1.4), crate, 0.2, 1, "home")
	place(BrushShapes.Shape.BLOCK, Vector3(0.45, 0.45, 0.45), c + Vector3(-1.75, 1.0, -1.4), crate, -0.1, 1, "home")
	_pot(c + Vector3(-1.0, 0.4, -1.5))


## A fountain: a round stone basin, a pedestal with a bowl, water in both.
func _fountain(c: Vector3) -> void:
	var stone := look("rock/stone_blocks_granite", 0.3, 0.0, 0.0, Color(1.08, 1.06, 1.0))
	var cap := look("rock/stone_blocks_granite", 0.1, 0.0, 0.0, Color(1.2, 1.17, 1.1))
	var water := look("", 0.0, 0.0, 0.0, Color(0.28, 0.48, 0.8))
	place(BrushShapes.Shape.CYLINDER, Vector3(2.6, 0.55, 2.6), c, stone, 0.0, 12, "fountain")
	place(BrushShapes.Shape.CYLINDER, Vector3(2.8, 0.1, 2.8), c + Vector3(0, 0.55, 0), cap, 0.0, 12, "fountain", LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.CYLINDER, Vector3(2.25, 0.05, 2.25), c + Vector3(0, 0.47, 0), water, 0.0, 12, "fountain", LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.CYLINDER, Vector3(0.45, 1.3, 0.45), c, stone, 0.0, 8, "fountain")
	place(BrushShapes.Shape.CYLINDER, Vector3(1.2, 0.18, 1.2), c + Vector3(0, 1.3, 0), cap, 0.0, 10, "fountain", LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.CYLINDER, Vector3(0.95, 0.04, 0.95), c + Vector3(0, 1.45, 0), water, 0.0, 10, "fountain", LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.CYLINDER, Vector3(0.16, 0.45, 0.16), c + Vector3(0, 1.45, 0), look("", 0, 0, 0, Color(0.6, 0.78, 0.95)), 0.0, 6, "fountain", LevelBrush.BakeMode.VISUAL_ONLY)


## A bridge over the plan rect, its deck's top at `y` (the banks' height): stone - a cobbled deck,
## parapets, a deeper band under its edges; wood - planks, posts down into the water, a rail.
func _bridge(r: Array, y: float, ew: bool, wood: bool) -> void:
	var x0 := float(r[0])
	var z0 := float(r[1])
	var x1 := float(r[2])
	var z1 := float(r[3])
	var deck := look("wood/wood_planks_8", 0.0, 0.0, 0.0, Color(0.85, 0.72, 0.6)) if wood else look("rock/cobblestone_square", 0.2)
	var side := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.6, 0.46, 0.34)) if wood else look("rock/stone_blocks_granite", 0.3, 0.05, 0.0, Color(1.05, 1.03, 0.98))
	var trim := look("rock/stone_blocks_granite", 0.0, 0.0, 0.0, Color(1.22, 1.19, 1.12))
	box("bridge", pt(x0, z0, y - 0.3), pt(x1, z1, y), deck)
	# the long sides: (a, b) along the crossing, `s0` / `s1` the sides' lines
	for sd in [0, 1]:
		var lo: Vector3
		var hi: Vector3
		var t := 0.12 if wood else 0.25
		if ew:
			var zs := z0 if sd == 0 else z1 - t
			lo = pt(x0, zs, y)
			hi = pt(x1, zs + t, y)
		else:
			var xs := x0 if sd == 0 else x1 - t
			lo = pt(xs, z0, y)
			hi = pt(xs + t, z1, y)
		if wood:
			var n := 4
			for i in n + 1:
				var p := lo.lerp(Vector3(hi.x, lo.y, hi.z), float(i) / n)
				box("bridge", p - Vector3(0.06, 1.3, 0.06), p + Vector3(0.06, 0.9, 0.06), side)
			box("bridge", lo + Vector3(0, 0.8, 0), hi + Vector3(0, 0.9, 0), side, LevelBrush.BakeMode.VISUAL_ONLY)
		else:
			box("bridge", lo, hi + Vector3(0, 0.55, 0), side)
			box("bridge", lo - Vector3(0.04, -0.55, 0.04), hi + Vector3(0.04, 0.63, 0.04), trim, LevelBrush.BakeMode.VISUAL_ONLY)
			# (the arch's band under the edge, deeper at the ends)
			box("bridge", lo + Vector3(0, -0.75, 0), hi + Vector3(0, -0.3, 0), side, LevelBrush.BakeMode.VISUAL_ONLY)


## A plank jetty on posts over the water, its top at `y`.
func _jetty(r: Array, y: float) -> void:
	var planks := look("wood/wood_planks_8", 0.0, 0.0, 0.0, Color(0.8, 0.68, 0.56))
	var post := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.55, 0.42, 0.32))
	var lo := pt(float(r[0]), float(r[1]), y - 0.15)
	var hi := pt(float(r[2]), float(r[3]), y)
	box("jetty", lo, hi, planks)
	for px in [lo.x + 0.1, hi.x - 0.2]:
		for pz in [lo.z + 0.1, hi.z - 0.2]:
			box("jetty", Vector3(px, Y0 - 1.0, pz), Vector3(px + 0.15, hi.y + 0.4, pz + 0.15), post)


## A rowing boat on the water at `at` (long along z if `ns`).
func _boat(at: Vector2, ns: bool) -> void:
	var hull := look("wood/wood_planks_5", 0.0, 0.0, 0.0, Color(0.75, 0.58, 0.42))
	var inside := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.45, 0.34, 0.26))
	var yaw := 0.0 if ns else PI * 0.5
	var c := pt(at.x, at.y, -0.42)
	place(BrushShapes.Shape.BLOCK, Vector3(1.0, 0.38, 2.4), c, hull, yaw, 1, "boat", LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.BLOCK, Vector3(0.8, 0.05, 2.1), c + Vector3(0, 0.3, 0), inside, yaw, 1, "boat", LevelBrush.BakeMode.VISUAL_ONLY)
	for e in [-1.0, 1.0]:
		place(BrushShapes.Shape.PYRAMID, Vector3(1.0, 0.38, 0.6), c + Vector3(0, 0, e * 1.5).rotated(Vector3.UP, yaw), hull, yaw, 4, "boat", LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.BLOCK, Vector3(0.9, 0.06, 0.25), c + Vector3(0, 0.3, 0), hull, yaw, 1, "boat", LevelBrush.BakeMode.VISUAL_ONLY)


## The bell tower: a stone shaft, an open belfry on four posts with the bell, a slate spire,
## a door and slit windows facing the river (east).
func _belltower(c: Vector3) -> void:
	var stone := look("rock/stone_blocks_granite", 0.35, 0.05, 0.0, Color(1.04, 1.02, 1.0))
	stone.grime = 0.7
	var cap := look("rock/stone_blocks_granite", 0.1, 0.0, 0.0, Color(1.25, 1.22, 1.15))
	var dark := look("", 0, 0, 0, Color(0.06, 0.05, 0.05))
	var slate := look("roof/shingles_3", 0.15, 0.0, 0.0, Color(0.62, 0.8, 1.15))
	var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.55, 0.42, 0.32))
	box("belltower", c + Vector3(-1.6, 0, -1.6), c + Vector3(1.6, 0.4, 1.6), look("rock/stone_wall_rubble", 0.45))
	box("belltower", c + Vector3(-1.45, 0, -1.45), c + Vector3(1.45, 5.2, 1.45), stone)
	box("belltower", c + Vector3(-1.6, 5.2, -1.6), c + Vector3(1.6, 5.42, 1.6), cap)
	for sx in [-1.45, 1.05]:
		for sz in [-1.45, 1.05]:
			box("belltower", c + Vector3(sx, 5.42, sz), c + Vector3(sx + 0.4, 7.0, sz + 0.4), stone)
	box("belltower", c + Vector3(-1.2, 6.7, -0.07), c + Vector3(1.2, 6.82, 0.07), wood, LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.CYLINDER, Vector3(0.95, 0.8, 0.95), c + Vector3(0, 5.85, 0), look("", 0, 0, 0, Color(0.78, 0.58, 0.28)), 0.0, 8, "belltower", LevelBrush.BakeMode.VISUAL_ONLY)
	box("belltower", c + Vector3(-1.7, 7.0, -1.7), c + Vector3(1.7, 7.2, 1.7), cap)
	place(BrushShapes.Shape.PYRAMID, Vector3(3.5, 2.2, 3.5), c + Vector3(0, 7.2, 0), slate, 0.0, 4, "belltower")
	box("belltower", c + Vector3(1.42, 0.4, -0.5), c + Vector3(1.5, 2.3, 0.5), dark, LevelBrush.BakeMode.VISUAL_ONLY)
	for sy in [2.8, 4.1]:
		box("belltower", c + Vector3(1.42, sy, -0.12), c + Vector3(1.5, sy + 0.7, 0.12), dark, LevelBrush.BakeMode.VISUAL_ONLY)


## The mill's waterwheel standing in the river at `at` (its axle north-south, into the mill's
## wall), radius `r`, its foot on the river bed.
func _waterwheel(at: Vector2, r: float) -> void:
	var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.55, 0.42, 0.32))
	var paddle := look("wood/wood_planks_5", 0.0, 0.0, 0.0, Color(0.75, 0.6, 0.45))
	var c := pt(at.x, at.y, -1.0 + r + 0.05)
	var axle := Basis(Vector3(1, 0, 0), PI * 0.5)  # (a cylinder's axis turned onto z)
	for sz in [-0.32, 0.32]:
		place_xf(BrushShapes.Shape.CYLINDER, Vector3(r * 2.0, 0.08, r * 2.0), Transform3D(axle, c + Vector3(0, 0, sz)), wood, 10, "wheel")
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(0.6, 0.8, 0.6), Transform3D(axle, c), wood, 8, "wheel")
	box("wheel", c + Vector3(-0.09, -0.09, 0.0), c + Vector3(0.09, 0.09, 1.3), wood, LevelBrush.BakeMode.VISUAL_ONLY)
	for k in 10:
		var a := TAU * k / 10.0
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.55, 0.07, 0.72), Transform3D(Basis(Vector3(0, 0, 1), a), c + Vector3(cos(a), sin(a), 0) * (r - 0.1)), paddle, 1, "wheel")


## The potter's kiln: a brick dome in stepped rings, a chimney, its mouth (west) glowing.
func _kiln(c: Vector3, r: float) -> void:
	var brick := look("brick/brick_3", 0.15, 0.05, 0.0, Color(0.95, 0.72, 0.62))
	place(BrushShapes.Shape.CYLINDER, Vector3(r * 2.0, 1.0, r * 2.0), c, brick, 0.0, 10, "kiln", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	place(BrushShapes.Shape.CYLINDER, Vector3(r * 1.7, 0.5, r * 1.7), c + Vector3(0, 1.0, 0), brick, 0.0, 10, "kiln")
	place(BrushShapes.Shape.CYLINDER, Vector3(r * 1.2, 0.4, r * 1.2), c + Vector3(0, 1.5, 0), brick, 0.0, 8, "kiln")
	place(BrushShapes.Shape.CYLINDER, Vector3(r * 0.6, 0.3, r * 0.6), c + Vector3(0, 1.9, 0), brick, 0.0, 8, "kiln")
	box("kiln", c + Vector3(-0.25, 1.9, -0.25), c + Vector3(0.25, 3.3, 0.25), brick)
	box("kiln", c + Vector3(-r - 0.05, 0, -0.42), c + Vector3(-r + 0.3, 0.95, 0.42), look("", 0, 0, 0, Color(0.08, 0.05, 0.04)), LevelBrush.BakeMode.VISUAL_ONLY)
	box("kiln", c + Vector3(-r + 0.02, 0.05, -0.3), c + Vector3(-r + 0.32, 0.6, 0.3), look("", 0, 0, 0, Color(1.0, 0.5, 0.18)), LevelBrush.BakeMode.VISUAL_ONLY)
	# (stacked firewood beside it)
	var logs := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.7, 0.52, 0.38))
	box("kiln", c + Vector3(-0.6, 0, r + 0.15), c + Vector3(0.9, 0.7, r + 0.75), logs)


## A gateway where a road leaves for somewhere else (the forest, the mines, upstream, the hot
## springs): two posts and a lintel across the road (`dir`: the way out), a tie beam with a
## board; painted `color` in wood, or plain stone piers.
func _gateway(c: Vector3, dir: String, stone: bool, color: Color) -> void:
	var across := Vector3(1, 0, 0) if dir == "n" or dir == "s" else Vector3(0, 0, 1)
	var other := Vector3(0, 0, 1) if dir == "n" or dir == "s" else Vector3(1, 0, 0)
	var half := 1.9
	var paint := look("wood/wood_2", 0.0, 0.0, 0.0, color * 1.35)
	var pier := look("rock/stone_blocks_granite", 0.35, 0.05, 0.0, Color(1.0, 0.98, 0.95))
	var cap := look("rock/stone_blocks_granite", 0.1, 0.0, 0.0, Color(1.2, 1.17, 1.1))
	var base := look("rock/stone_wall_rubble", 0.4)
	var post_w := 0.36 if stone else 0.16
	var post_h := 2.8 if stone else 3.0
	for sd: float in [-1.0, 1.0]:
		var p := c + across * sd * half
		var e := Vector3(post_w, 0, post_w)
		box("gateway", p - e - Vector3(0.08, 0, 0.08), p + e + Vector3(0.08, 0.35, 0.08), base)
		box("gateway", p - e, p + e + Vector3(0, post_h, 0), pier if stone else paint)
	var ext := across * (half + (0.7 if stone else 0.55)) + other * (0.45 if stone else 0.2)
	ext = ext.abs()
	if stone:
		box("gateway", c - ext + Vector3(0, post_h, 0), c + ext + Vector3(0, post_h + 0.5, 0), cap)
	else:
		box("gateway", c - ext + Vector3(0, post_h - 0.15, 0), c + ext + Vector3(0, post_h + 0.15, 0), paint)
		var tie := (across * half + other * 0.12).abs()
		box("gateway", c - tie + Vector3(0, post_h - 0.75, 0), c + tie + Vector3(0, post_h - 0.6, 0), paint, LevelBrush.BakeMode.VISUAL_ONLY)
		var board := (across * 0.45 + other * 0.05).abs()
		box("gateway", c - board + Vector3(0, post_h - 0.6, 0), c + board + Vector3(0, post_h - 0.18, 0), look("wood/wood_planks_8", 0, 0, 0, Color(0.6, 0.45, 0.32)), LevelBrush.BakeMode.VISUAL_ONLY)


## Trees scattered thick over a plan rect (inside or past the map), clear of the roads out.
func _forest(r: Array, n: int, y: float) -> void:
	var rr := RandomNumberGenerator.new()
	rr.seed = hash(String(plan["name"]) + str(r))
	var sz := _size()
	var placed := 0
	var tries := 0
	while placed < n and tries < n * 12:
		tries += 1
		var p := Vector2(rr.randf_range(float(r[0]), float(r[2])), rr.randf_range(float(r[1]), float(r[3])))
		if absf(p.x) < sz.x * 0.5 + 0.5 and absf(p.y) < sz.y * 0.5 + 0.5:
			# (inside the map: only on open grass, nothing built there)
			if _occupied(p):
				continue
		var clear := true
		for e in plan.get("exits", []):
			var info := _exit_frame(e)
			var ec: Vector3 = info[0]
			var o: Vector3 = info[1]
			var rel := p - Vector2(ec.x, ec.z)
			var along := rel.dot(Vector2(o.x, o.z))
			var across := absf(rel.dot(Vector2(-o.z, o.x)))
			if along > -2.0 and across < 2.8:
				clear = false
		if not clear:
			continue
		var ts := PixelSurface.new()
		ts.tree = true
		var hgt := rr.randf_range(4.0, 6.2)
		place(BrushShapes.Shape.CYLINDER, Vector3(hgt * 0.7, hgt, hgt * 0.7), pt(p.x, p.y, y), ts, 0.0, 8, "pixel_tree")
		placed += 1


## Whether a plan point lies on something built (a house, a wall, a prop, a step) or a path.
func _occupied(p: Vector2) -> bool:
	for key in ["houses", "walls", "steps"]:
		for h in plan.get(key, []):
			if _in((h["rect"] as Array), p.x - 1.5, p.y - 1.5) or _in(h["rect"], p.x, p.y) or _in(h["rect"], p.x + 1.5, p.y + 1.5):
				return true
	for g in plan["ground"]:
		if String(g["look"]) != "grass" and _in(g["rect"], p.x, p.y) and not g.get("beyond", false):
			return true
	return false


## A wheel: a disc of `radius`, `thick`, centred at `c`, its face turned square to the axle
## (round `fwd`: the cart's long way).
func _disc(c: Vector3, radius: float, thick: float, fwd: Vector3, s: PixelSurface) -> void:
	var br := LevelBrush.new()
	br.shape = BrushShapes.Shape.CYLINDER
	br.size = Vector3(radius * 2.0, thick, radius * 2.0)
	br.segments = 8
	br.tag = &"cart"
	br.bake_mode = LevelBrush.BakeMode.VISUAL_ONLY
	br.ensure_geometry()
	var bb := AABB(br.vertices[0], Vector3.ZERO)
	for v in br.vertices:
		bb = bb.expand(v)
	br.transform = Transform3D(Basis(fwd.normalized(), PI * 0.5), c) * Transform3D(Basis.IDENTITY, -bb.get_center())
	br.pixel = s
	data.brushes.append(br)


## The lamps' light at night (the room's lamp lights).
func _lamp_lights() -> void:
	var lamps := PackedVector4Array()
	var cols := PackedColorArray()
	for p in plan.get("props", []):
		if String(p["kind"]) != "lamp":
			continue
		var c := pt(float(p["at"][0]), float(p["at"][1]), float(p.get("y", 0.0))) + Vector3(0, 2.35, 0)
		lamps.append(Vector4(-c.x, c.y, -c.z, 5.5))  # (turned with the level)
		cols.append(Color(1.0, 0.72, 0.38, 0.9))
	for f in plan.get("features", []):
		if String(f["kind"]) != "kiln":
			continue
		var c := pt(float(f["at"][0]) - float(f.get("r", 1.3)) - 0.4, float(f["at"][1]), float(f.get("y", 0.0)) + 0.5)
		lamps.append(Vector4(-c.x, c.y, -c.z, 4.0))
		cols.append(Color(1.0, 0.45, 0.15, 1.0))
	data.pixel_lamps = lamps
	data.pixel_lamp_colors = cols


# --- Exits -----------------------------------------------------------------------------------

## Each exit's lane (its ground is the terrain's): low walls along it where it runs to the next
## map on the same side of the town wall (its preview beyond); through the wall the gate is the
## wall's (_town_walls); a way out to somewhere else has its gateway (a plan feature).
func _exits_floor() -> void:
	var stone := look("rock/stone_wall_stacked", 0.35, 0.05)
	var coping := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.15, 1.12, 1.06))
	for e in plan.get("exits", []):
		var info := _exit_frame(e)
		var c: Vector3 = info[0]
		var out: Vector3 = info[1]
		var side := out.cross(Vector3.UP).normalized()
		var nb := _neighbour_for(e)
		if nb == "" or (me in TOWN) != (nb in TOWN):
			continue
		var h := 1.1
		for sd: float in [-1.0, 1.0]:
			var a := c + side * sd * (LANE_W * 0.5) + Vector3(0, -0.5, 0)
			var b := a + side * sd * 0.5 + out * GAP + Vector3(0, h + 0.5, 0)
			box("lane_wall", a.min(b), a.max(b), stone)
			box("lane_wall", a.min(b) - Vector3(0.05, 0, 0.05) + Vector3(0, h + 0.5 - 0.12, 0), a.max(b) + Vector3(0.05, 0.0, 0.05), coping)


## The map a plan exit leads into that lies right beyond it, across one lane (its preview shown),
## else "".
func _neighbour_for(e: Dictionary) -> String:
	var to := _exit_target(e)
	if to == "":
		return ""
	var info := _exit_frame(e)
	var c: Vector3 = info[0]
	var out: Vector3 = info[1]
	var p: Vector2 = Vector2(c.x + out.x * GAP, c.z + out.z * GAP) + LAYOUT[me] - LAYOUT[to]
	var s2 := Vector2(plans[to]["size"][0], plans[to]["size"][1]) * 0.5
	return to if absf(p.x) <= s2.x + 0.6 and absf(p.y) <= s2.y + 0.6 else ""


## Every lane through the town wall (layout space): [runs along z, its line (x, else z), from,
## to (along its run)] - town maps' lanes to the outside maps (and any way out from the town).
func _wall_lanes() -> Array:
	var keep_plan := plan
	var keep_me := me
	var lanes := []
	for m in MAPS:
		if not m in TOWN:
			continue
		plan = plans[m]
		me = m
		for e in plan.get("exits", []):
			var nb := _neighbour_for(e)
			if nb != "" and nb in TOWN:
				continue
			var info := _exit_frame(e)
			var c: Vector3 = info[0]
			var o: Vector3 = info[1]
			var lc: Vector2 = Vector2(c.x, c.z) + LAYOUT[m]
			var reach := GAP if nb != "" else 60.0
			if o.z != 0:
				lanes.append([true, lc.x, lc.y, lc.y + o.z * reach, c.y])
			else:
				lanes.append([false, lc.y, lc.x, lc.x + o.x * reach, c.y])
	plan = keep_plan
	me = keep_me
	return lanes


## The town (layout space - the green's frame): every town map with its lanes, a cobbled strip
## to the wall round it all.
func _town() -> Rect2:
	var r := Rect2()
	var first := true
	for m in TOWN:
		var sz := Vector2(plans[m]["size"][0], plans[m]["size"][1])
		var mr := Rect2(LAYOUT[m] - sz * 0.5, sz)
		r = mr if first else r.merge(mr)
		first = false
	return r.grow(1.5)


## The town wall: one crenellated ring round the whole town (_town), in this map's frame, the
## part near this map built; a gate where an exit goes out through it (the plaza's east gate,
## the ways round to the other maps), with towers either side.
func _town_walls() -> void:
	var stone := look("rock/stone_wall_stacked", 0.4, 0.05, 0.0, Color(0.95, 0.94, 0.92))
	var coping := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.12, 1.1, 1.04))
	var t := 0.9
	var tr := _town()
	tr.position -= LAYOUT[me]
	var sz := _size()
	var reach := Vector2(sz.x * 0.5 + MARGIN, sz.y * 0.5 + MARGIN)
	# gates: where a lane crosses the wall (any map's - _wall_lanes), in this map's frame:
	# [the edge's outward it crosses, along the edge, from, to]
	var gates := []
	var lm: Vector2 = LAYOUT[me]
	for l in _wall_lanes():
		if l[0]:
			var a := float(l[2]) - lm.y
			var b := float(l[3]) - lm.y
			gates.append([Vector2(0, signf(b - a)), float(l[1]) - lm.x, minf(a, b), maxf(a, b), float(l[4])])
		else:
			var a := float(l[2]) - lm.x
			var b := float(l[3]) - lm.x
			gates.append([Vector2(signf(b - a), 0), float(l[1]) - lm.y, minf(a, b), maxf(a, b), float(l[4])])
	# edges: [outward, a0, a1, fixed]
	var edges := [[Vector2(0, -1), tr.position.x - t, tr.end.x + t, tr.position.y], [Vector2(0, 1), tr.position.x - t, tr.end.x + t, tr.end.y],
		[Vector2(-1, 0), tr.position.y, tr.end.y, tr.position.x], [Vector2(1, 0), tr.position.y, tr.end.y, tr.end.x]]
	for ed in edges:
		var o: Vector2 = ed[0]
		var fx := float(ed[3])
		if (o.y != 0 and absf(fx) > reach.y + 2.0) or (o.x != 0 and absf(fx) > reach.x + 2.0):
			continue
		var a := float(ed[1])
		while a < float(ed[2]) - 0.01:
			var b := minf(a + 1.0, float(ed[2]))
			var mid := (a + b) * 0.5
			if absf(mid) > (reach.x if o.y != 0 else reach.y) + 2.0:
				a = b
				continue
			var gate := false
			var floor_y := Y0  # (the lane's floor through the gate: a raised lane, a higher arch)
			for g in gates:
				if (g[0] as Vector2).dot(o) > 0.9 and absf(mid - float(g[1])) < LANE_W * 0.5 + 0.4 and fx > float(g[2]) - 1.5 and fx < float(g[3]) + 1.5:
					gate = true
					floor_y = float(g[4])
			var lo: Vector3
			var hi: Vector3
			if o.y != 0:
				lo = pt(a, fx if o.y > 0 else fx - t, -0.5)
				hi = pt(b, fx + t if o.y > 0 else fx, TOWN_WALL_H)
			else:
				lo = pt(fx if o.x > 0 else fx - t, a, -0.5)
				hi = pt(fx + t if o.x > 0 else fx, b, TOWN_WALL_H)
			if gate:
				# (the gateway: open below, the wall carried over it)
				box("town_gate", Vector3(lo.x, floor_y + 2.6, lo.z), Vector3(hi.x, maxf(hi.y, floor_y + 3.1), hi.z), coping)
			else:
				box("town_wall", lo, Vector3(hi.x, hi.y - 0.15, hi.z), stone)
				box("town_wall", Vector3(lo.x - 0.05, hi.y - 0.15, lo.z - 0.05), hi + Vector3(0.05, 0.0, 0.05), coping)
				if int(floor(a)) % 2 == 0:
					var sh := Vector3(0.5, 0, 0) if o.y != 0 else Vector3(0, 0, 0.5)
					box("town_wall", Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y + 0.55, hi.z) - sh, coping)
			a = b
		# towers either side of each gate on this edge
		for g in gates:
			if (g[0] as Vector2).dot(o) < 0.9 or fx < float(g[2]) - 1.5 or fx > float(g[3]) + 1.5:
				continue
			for sd: float in [-1.0, 1.0]:
				var along := float(g[1]) + sd * (LANE_W * 0.5 + 0.9)
				var c := pt(along, fx + o.y * t * 0.5, 0.0) if o.y != 0 else pt(fx + o.x * t * 0.5, along, 0.0)
				box("town_gate", c - Vector3(0.9, 1.0, 0.9), c + Vector3(0.9, TOWN_WALL_H + 1.2, 0.9), stone)
				box("town_gate", c - Vector3(1.0, -TOWN_WALL_H - 1.2, 1.0), c + Vector3(1.0, TOWN_WALL_H + 1.4, 1.0), coping)


## Outside the wall: the grass runs on - big flat slabs round the terrain (about 40 m each way),
## a road out from each gate, a few trees.
func _outskirts() -> void:
	var grass := look("grass/grass_meadow", 0.0, 0.0, 0.0, Color(0.78, 0.92, 0.62))
	var road := look("ground/brown_earth_2", 0.1, 0.0, 0.0, Color(1.05, 0.98, 0.9))
	var sz := _size()
	var x0 := -sz.x * 0.5 - MARGIN
	var x1 := sz.x * 0.5 + MARGIN
	var z0 := -sz.y * 0.5 - MARGIN
	var z1 := sz.y * 0.5 + MARGIN
	var far := 40.0
	for r in [[x0 - far, z0 - far, x1 + far, z0], [x0 - far, z1, x1 + far, z1 + far], [x0 - far, z0, x0, z1], [x1, z0, x1 + far, z1]]:
		box("outskirts", Vector3(r[0], -2.5, r[1]), Vector3(r[2], Y0, r[3]), grass)
	var tr := _town()
	tr.position -= LAYOUT[me]
	for e in plan.get("exits", []):
		if _neighbour_for(e) != "":
			continue
		var info := _exit_frame(e)
		var o: Vector3 = info[1]
		var c: Vector3 = info[0]
		# (a dirt road from the gate on out, on the grass - a hair over it)
		var a := c - o.cross(Vector3.UP).normalized() * 1.3
		var b := c + o.cross(Vector3.UP).normalized() * 1.3 + o * (far + MARGIN)
		var lo := a.min(b)
		var hi := a.max(b)
		box("road", Vector3(lo.x, Y0 - 0.2, lo.z), Vector3(hi.x, Y0 + 0.02, hi.z), road, LevelBrush.BakeMode.VISUAL_ONLY)
	var spots := 0
	var rr := RandomNumberGenerator.new()
	rr.seed = hash(me + "trees")
	var tries := 0
	while spots < 7 and tries < 80:
		tries += 1
		var p := Vector2(rr.randf_range(x0 - 12.0, x1 + 12.0), rr.randf_range(z0 - 12.0, z1 + 12.0))
		if tr.grow(3.0).has_point(p) or _near_map_or_road(p):
			continue
		var ts := PixelSurface.new()
		ts.tree = true
		var hgt := rr.randf_range(3.6, 5.2)
		place(BrushShapes.Shape.CYLINDER, Vector3(hgt * 0.7, hgt, hgt * 0.7), Vector3(p.x, Y0, p.y), ts, 0.0, 8, "pixel_tree")
		spots += 1


## Whether an outskirts point (this map's frame) is on or by any map, or on a road / lane out
## of this one.
func _near_map_or_road(p: Vector2) -> bool:
	for m2 in MAPS:
		var o2: Vector2 = LAYOUT[m2] - LAYOUT[me]
		var s2 := Vector2(plans[m2]["size"][0], plans[m2]["size"][1]) * 0.5
		if Rect2(o2 - s2, s2 * 2.0).grow(2.5).has_point(p):
			return true
	for e in plan.get("exits", []):
		var info := _exit_frame(e)
		var ec: Vector3 = info[0]
		var o: Vector3 = info[1]
		var rel := p - Vector2(ec.x, ec.z)
		if rel.dot(Vector2(o.x, o.z)) > -1.0 and absf(rel.dot(Vector2(-o.z, o.x))) < 3.5:
			return true
	return false


## The maps next door, their near part (PREVIEW m past the lane) drawn as scenery: their houses,
## walls, stairs and props built from their plans where they lie in the town (LAYOUT), drawn
## only - the loading lane takes the player there before they'd reach it.
func _previews() -> void:
	var mine: Dictionary = plan
	var sz := _size()
	var next := []
	for e in plan.get("exits", []):
		var nb := _neighbour_for(e)
		if nb != "" and not nb in next:
			next.append(nb)
	for m2 in next:
		var o: Vector2 = LAYOUT[m2] - LAYOUT[me]
		var first := data.brushes.size()
		var keep_n := _house_n
		_house_n = 0  # (their houses dressed as in their own map)
		plan = plans[m2]
		_steps_all()
		_walls_all()
		_houses_all()
		_props_all()
		_features_all()
		plan = mine
		_house_n = keep_n
		var shift := Transform3D(Basis.IDENTITY, Vector3(o.x, 0, o.y))
		var keep: Array[LevelBrush] = []
		for k in range(first, data.brushes.size()):
			var br: LevelBrush = data.brushes[k]
			br.transform = shift * br.transform
			var c := br.transform.origin
			if br.vertices.size() > 0:
				var acc := Vector3.ZERO
				for v in br.vertices:
					acc += v
				c = br.transform * (acc / br.vertices.size())
			# (how far past our own edge, towards it)
			var past := maxf(absf(c.x) - sz.x * 0.5, absf(c.z) - sz.y * 0.5)
			if past > GAP + (PREVIEW if (me in TOWN) == (m2 in TOWN) else PREVIEW_WALL):
				continue
			if br.prop == null:
				br.bake_mode = LevelBrush.BakeMode.VISUAL_ONLY
			br.tag = StringName("preview_" + String(br.tag))
			keep.append(br)
		data.brushes.resize(first)
		data.brushes.append_array(keep)


## [the threshold's middle (level space, on the floor), outward direction] for a plan exit.
func _exit_frame(e: Dictionary) -> Array:
	var x := float(e["at"][0])
	var z := float(e["at"][1])
	var sz := _size()
	var out := Vector3.ZERO
	if absf(absf(x) - sz.x * 0.5) < 0.6:
		out = Vector3(signf(x), 0, 0)
	else:
		out = Vector3(0, 0, signf(z))
	var inside := Vector2(x, z) - Vector2(out.x, out.z) * 0.5
	return [pt(x, z, ground_y(inside.x, inside.y)), out]


## The map an exit leads to and the spawn there ("" if it goes nowhere yet: the gate).
func _exit_target(e: Dictionary) -> String:
	var to := String(e["to"]).to_lower()
	if to.contains("(outside)"):
		return ""
	for m in MAPS:
		if to.begins_with(NAMES[m]):
			return m
	return ""


# --- The zone --------------------------------------------------------------------------------

## The zone scene: the Tactics room's sky, sun and environment; this level; the close camera;
## the spawn; a Passage per exit (arrivals "from_<map>").
func _write_scene(m: String) -> void:
	var src := FileAccess.get_file_as_string("res://zones/tactics/tactics.tscn")
	var sp: Array = plan["spawn"]
	var spawn := pt(float(sp[0]), float(sp[1]), ground_y(float(sp[0]), float(sp[1])))
	spawn = Vector3(-spawn.x, spawn.y, -spawn.z)  # (turned with the level)
	var title := String(plan["title"]).replace(" (tactics)", "")
	var out := PackedStringArray()
	for l in src.split("\n"):
		if l.contains("tactics_level.res"):
			l = l.replace("res://zones/tactics/tactics_level.res", "%s/%s_level.res" % [DIR, m])
		elif l.begins_with("[node name=\"Tactics\""):
			l = l.replace("Tactics", "MarketTactics" + m.capitalize())
		elif l.begins_with("zone_id"):
			l = "zone_id = &\"market_tactics_%s\"" % m
		elif l.begins_with("display_name"):
			l = "display_name = \"%s\"" % title
		elif l.begins_with("pixel_view_height"):
			l = "pixel_view_height = %s" % VIEW
		out.append(l)
	var text := "\n".join(out)
	var re := RegEx.new()
	re.compile("(\\[node name=\"Spawn[^\\]]*\\]\\ntransform = Transform3D\\(1, 0, 0, 0, 1, 0, 0, 0, 1, )[^)]*\\)")
	text = re.sub(text, "${1}%f, %f, %f)" % [spawn.x, spawn.y, spawn.z])
	text = text.replace("[ext_resource type=\"Script\" path=\"res://game/world/spawn_point.gd\"",
		"[ext_resource type=\"Script\" path=\"res://game/world/passage.gd\" id=\"9_pass\"]\n[ext_resource type=\"Script\" path=\"res://game/world/spawn_point.gd\"")
	var nodes := ""
	for e in plan.get("exits", []):
		var to := _exit_target(e)
		if to == "":
			continue
		var info := _exit_frame(e)
		var c: Vector3 = info[0]
		var o: Vector3 = info[1]
		c = Vector3(-c.x, c.y, -c.z)
		o = -o
		# (local -Z out of the zone: measured - the scene's Transform3D lists the basis by rows,
		# so written this way the trigger lands out in the lane)
		var bz := o
		var bx := Vector3.UP.cross(bz).normalized()
		nodes += "\n[node name=\"To%s\" type=\"Node3D\" parent=\".\"]\ntransform = Transform3D(%f, %f, %f, %f, %f, %f, %f, %f, %f, %f, %f, %f)\nscript = ExtResource(\"9_pass\")\ntarget_zone = \"%s/%s.tscn\"\ntarget_spawn = &\"from_%s\"\nspawn_id = &\"from_%s\"\nwidth = %s\nheight = 3.0\ndepth = %f\nfade_enabled = false\ntrigger_start = 0.45\n" % [
			to.capitalize(), bx.x, bx.y, bx.z, 0.0, 1.0, 0.0, bz.x, bz.y, bz.z, c.x, c.y, c.z, DIR, to, m, to, LANE_W, CORRIDOR]
	text = text.rstrip("\n") + "\n" + nodes
	var f := FileAccess.open("%s/%s.tscn" % [DIR, m], FileAccess.WRITE)
	f.store_string(text)
	f.close()
