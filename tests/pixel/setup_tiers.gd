extends Node
## A tiered test island (zones/tiers) from its plan, references/zones/tiers_test.json (plan PNG
## beside it, tools/zone_plan/plan_tiers.py): Tunic-like layout on our pixel-art look - shore,
## meadow, ruin terrace and lookout two metres apart under sheer cliffs; stairs cut into the
## meadow's cliff, a sunken ramp channel up to the terrace, a walled courtyard with a shaft
## (hole tiles) and a 14 m ladder down through the island to the undercroft under it (brushes
## tagged "under": the island dissolves away over it as the player climbs down -
## LevelData.pixel_underground) - and the underworks spreading from it under the whole island
## (_underworks: chambers on three depths, stairs, vine walls, a well's ladder back up to the
## meadow), a ladder up to the lookout and a drop off its back, a hidden
## ledge behind spires.
##   godot --headless --path . tests/pixel/setup_tiers.tscn   (LEVEL_OUT=/abs/copy.res: only
##   the level, saved there)
## Built in the plan's coordinates (x east, z south, y the plan's heights) on 1 m tiles, 0.5 m
## steps; then the whole level turned 180 degrees so the plan's south faces the default camera
## (n64/pixel_art/start_yaw 225 looks south-east).

const PLAN := "res://references/zones/tiers_test.json"
const LEVEL := "res://zones/tiers/tiers_level.res"
const SCENE := "res://zones/tiers/tiers.tscn"
const PALETTE := "res://zones/tactics/tactics_palette.png"
const VIEW := 15.625
const STEP := 0.5
const X0 := -21
const Z0 := -17
const W := 42
const D := 36
const Y0 := 0.5  # (the plan's y 0 - the shore - is tile height 1: one step over the sea's floor)

const G := TileTerrain.Kind.GRASS
const P := TileTerrain.Kind.PATH
const DI := TileTerrain.Kind.DIRT
const SA := TileTerrain.Kind.SAND
const ST := TileTerrain.Kind.STONE
const WA := TileTerrain.Kind.WATER

var data: LevelData
var plan: Dictionary
var tt: TileTerrain


func _ready() -> void:
	plan = JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	data = LevelData.new()
	_terrain()
	_undercroft()
	_underworks()
	_walls()
	_connectors()
	_props()
	# (the plan's south to the camera: every brush turned about the island's middle)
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
	var ug: Dictionary = plan["underground"]
	data.pixel_underground = Vector2(float(ug["cut_y"]) + Y0, float(ug["switch_y"]) + Y0)
	# (where: every chamber floor's rect from under it up to the walls' top, and every ladder
	# shaft's column from its foot up to the switch height - below the switch anywhere else, a
	# shore or the meadow, is above ground)
	var plan_boxes: Array[AABB] = []
	var wt: float = float(ug["wall_top"]) + Y0
	for ch in ug["chambers"]:
		for f in ch["floors"]:
			var fy := float(f[4]) + Y0
			plan_boxes.append(AABB(Vector3(f[0], fy - 1.0, f[1]), Vector3(float(f[2]) - float(f[0]), wt - fy + 1.0, float(f[3]) - float(f[1]))))
		for pl in ch.get("pools", []):
			var pr: Array = pl["rect"]
			var by := float(pl["bottom"]) + Y0
			plan_boxes.append(AABB(Vector3(pr[0], by - 0.5, pr[1]), Vector3(float(pr[2]) - float(pr[0]), wt - by + 0.5, float(pr[3]) - float(pr[1]))))
	for c in plan["connectors"]:
		if c["kind"] == "ladder_shaft":
			var hr: Array = c["rect"]
			var foot := float(c["y1"]) + Y0
			plan_boxes.append(AABB(Vector3(hr[0], foot - 0.5, hr[1]), Vector3(float(hr[2]) - float(hr[0]), float(ug["switch_y"]) + Y0 - foot + 0.5, float(hr[3]) - float(hr[1]))))
	var boxes: Array[AABB] = []
	for bx: AABB in plan_boxes:
		# (turned with the level: x and z negated)
		boxes.append(AABB(Vector3(-bx.end.x, bx.position.y, -bx.end.z), bx.size))
	data.pixel_underground_boxes = boxes
	var lamps := PackedVector4Array()
	var lcols := PackedColorArray()
	for l in ug["lamps"]:
		lamps.append(Vector4(l["at"][0], float(l["at"][1]) + Y0, l["at"][2], l["radius"]))
		lcols.append(Color(l["color"][0], l["color"][1], l["color"][2], l["strength"]))
	# (the level turned 180 below: the lamps with it)
	for i in lamps.size():
		lamps[i] = Vector4(-lamps[i].x, lamps[i].y, -lamps[i].z, lamps[i].w)
	data.pixel_lamps = lamps
	data.pixel_lamp_colors = lcols
	if ResourceLoader.exists(PALETTE) and OS.get_environment("NO_PALETTE") == "":
		data.pixel_palette = load(PALETTE)
	var out := OS.get_environment("LEVEL_OUT")
	DirAccess.make_dir_recursive_absolute("res://zones/tiers")
	# (what was changed in the editor since the last build stays: RegenKeep)
	print("tiers kept from the editor: ", RegenKeep.rebuild(data, LEVEL))
	print("tiers level: ", error_string(ResourceSaver.save(data, out if out != "" else LEVEL, ResourceSaver.FLAG_COMPRESS)), " brushes ", data.brushes.size())
	if out == "":
		_write_scene()
	get_tree().quit()


# --- Plan helpers ------------------------------------------------------------------------------

func _pts(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in a:
		out.append(Vector2(p[0], p[1]))
	return out


func _in_rect(r: Array, x: float, z: float) -> bool:
	return x >= r[0] and x <= r[2] and z >= r[1] and z <= r[3]


func _thing(list: String, id: String) -> Dictionary:
	for t in plan[list]:
		if t.get("id", "") == id:
			return t
	return {}


## A plan height (metres) as terrain steps.
func _steps(y: float) -> int:
	return roundi((y + Y0) / STEP)


func look(image: String, moss := 0.0, chip := 0.0, rough := 0.0, color := Color.WHITE) -> PixelSurface:
	var s := PixelSurface.new()
	s.image = image
	s.moss = moss
	s.chip = chip
	s.rough = rough
	s.color = color
	return s


## A box between two corners (plan coordinates, y the plan's heights), vertices in place.
func box(tag: String, a: Vector3, b: Vector3, s: PixelSurface, mode := LevelBrush.BakeMode.VISUAL_AND_COLLISION) -> LevelBrush:
	a.y += Y0
	b.y += Y0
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


## A box split into boxes at most `cell` m across (x, z): the horizon bend moves vertices only, so
## a big face needs them to curve with the ground round it (the outskirts' 4 m cells' reason).
## Only smooth looks (no rough, no chip): PixelRoom already splits rough and chipped brushes
## finely (_roughen, ~3000 triangles a brush) - cut up, each piece took that budget again.
func cells(tag: String, a: Vector3, b: Vector3, s: PixelSurface, mode := LevelBrush.BakeMode.VISUAL_AND_COLLISION, cell := 2.0) -> void:
	if s.rough > 0.0 or s.chip > 0.0:
		box(tag, a, b, s, mode)
		return
	var lo := a.min(b)
	var hi := a.max(b)
	var nx := maxi(int(ceil((hi.x - lo.x) / cell - 0.001)), 1)
	var nz := maxi(int(ceil((hi.z - lo.z) / cell - 0.001)), 1)
	for i in nx:
		for j in nz:
			var c0 := Vector3(lerpf(lo.x, hi.x, float(i) / nx), lo.y, lerpf(lo.z, hi.z, float(j) / nz))
			var c1 := Vector3(lerpf(lo.x, hi.x, float(i + 1) / nx), hi.y, lerpf(lo.z, hi.z, float(j + 1) / nz))
			box(tag, c0, c1, s, mode)


## A shaped brush with its foot-middle at `p` (plan coordinates), turned by `yaw`.
func place(shape: BrushShapes.Shape, size: Vector3, p: Vector3, s: PixelSurface, yaw := 0.0, segments := 1, tag := "kit") -> LevelBrush:
	p.y += Y0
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


## A prop brush (PropSpec kind, settings) standing at `p` (plan), facing +Z turned by `yaw`.
func prop(kind: PropSpec.Kind, p: Vector3, settings: Dictionary, yaw := 0.0) -> LevelBrush:
	p.y += Y0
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

## The tiles: each takes the highest tier whose outline holds its middle; the pond, the hidden
## ledge, the stairs' notch, the ramp's channel and the shaft's hole tiles cut in after.
func _terrain() -> void:
	tt = TileTerrain.new()
	tt.size = Vector2i(W, D)
	tt.tile = 1.0
	tt.step = STEP
	tt.base = -3.0
	tt.water_level = 1
	tt.water_drop = 0.22
	var looks: Array[PixelSurface] = []
	looks.resize(WA + 1)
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
	var flag := look("rock/cobblestone_square", 0.25)
	flag.grime = 0.5
	looks[P] = flag
	var lookout := look("rock/stone_blocks_granite", 0.4)
	lookout.grime = 0.6
	looks[ST] = lookout
	looks[SA] = look("ground/sand_beach", 0.0, 0.0, 0.0, Color(1.0, 0.96, 0.9))
	var water := PixelSurface.new()
	water.color = Color(0.2, 0.38, 0.78)
	looks[WA] = water
	tt.looks = looks
	var kinds := {"sand": SA, "grass": G, "flagstone": P, "stone": ST}
	var tiers: Array = plan["tiers"]
	var w1: Dictionary = _thing("water", "W1")
	var s1: Dictionary = _thing("connectors", "S1")
	var r1: Dictionary = _thing("connectors", "R1")
	var holes: Array = []
	for c in plan["connectors"]:
		if c["kind"] == "ladder_shaft":
			holes.append(c["rect"])
	for j in D:
		for i in W:
			var x := X0 + i + 0.5
			var z := Z0 + j + 0.5
			var h := 0
			var k := SA
			for t in tiers:
				if Geometry2D.is_point_in_polygon(Vector2(x, z), _pts(t["poly"])):
					h = _steps(float(t["y"]))
					k = kinds.get(t["look"], G)
			for hd in plan["hidden"]:
				var inside := Geometry2D.is_point_in_polygon(Vector2(x, z), _pts(hd["poly"])) if hd.has("poly") else _in_rect(hd["rect"], x, z)
				if inside:
					h = _steps(float(hd["y"]))
					k = DI
			if _in_rect(w1["rect"], x, z):
				h = _steps(float(w1["y"])) - 1  # (a Water tile's surface is a step over its floor)
				k = WA
			if _in_rect(s1["rect"], x, z):
				h = _steps(0.0)  # (the notch the stairs climb in, at the shore's level)
				k = SA
			if _in_rect(r1["rect"], x, z):
				h = _steps(2.0)  # (the channel: the meadow's level, the ramp brush in it)
				k = G
			if holes.any(func(hr): return _in_rect(hr, x, z)):
				h = 0
				k = TileTerrain.HOLE  # (the shaft: no column - straight down to the undercroft)
			tt.set_tile(Vector2i(i, j), h, k)
	var b := LevelBrush.new()
	b.tag = &"tile_terrain"
	var s := PixelSurface.new()
	s.terrain = tt
	b.pixel = s
	b.transform = Transform3D(Basis.IDENTITY, Vector3(X0, 0.0, Z0))
	tt.build_into(b)
	data.brushes.append(b)


## The undercroft under the island (all its brushes tagged "under": no base fade, kept apart):
## a stone floor, full walls on the far (north, west) sides and low lips on the camera's -
## looked into from above like a cut-away room - pillars, a dais with a chest, rubble, a puddle.
func _undercroft() -> void:
	var ug: Dictionary = plan["underground"]
	var r: Array = ug["rect"]
	var fy: float = ug["floor_y"]
	var top: float = ug["wall_top"]
	var wall := look("rock/stone_blocks_granite", 0.45, 0.2, 0.015, Color(0.86, 0.88, 0.94))
	wall.grime = 0.9
	var cap := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.1, 1.08, 1.04))
	for pc in ug["pillars"]:
		box("under_pillar", Vector3(pc[0] - 0.5, fy, pc[1] - 0.5), Vector3(pc[0] + 0.5, top - 0.5, pc[1] + 0.5), wall)
		box("under_pillar", Vector3(pc[0] - 0.65, fy, pc[1] - 0.65), Vector3(pc[0] + 0.65, fy + 0.4, pc[1] + 0.65), cap)
	var dr: Array = ug["dais"]
	box("under_dais", Vector3(dr[0], fy, dr[1]), Vector3(dr[2], fy + 0.5, dr[3]), cap)
	var ch: Array = ug["chest"]
	var gold := look("", 0.0, 0.0, 0.0, Color(0.86, 0.66, 0.24))
	var lid := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.7, 0.5, 0.34))
	box("under_chest", Vector3(ch[0] - 0.4, fy + 0.5, ch[1] - 0.28), Vector3(ch[0] + 0.4, fy + 0.92, ch[1] + 0.28), lid)
	box("under_chest", Vector3(ch[0] - 0.42, fy + 0.92, ch[1] - 0.3), Vector3(ch[0] + 0.42, fy + 1.08, ch[1] + 0.3), gold)
	var pd: Array = ug["puddle"]
	var water := PixelSurface.new()
	water.water = true
	water.color = Color(0.16, 0.28, 0.5)
	box("under_puddle", Vector3(pd[0], fy, pd[1]), Vector3(pd[2], fy + 0.03, pd[3]), water, LevelBrush.BakeMode.VISUAL_ONLY)
	# braziers: an iron bowl on a stone foot, a flame in it
	var iron := look("", 0.0, 0.0, 0.0, Color(0.16, 0.15, 0.17))
	var flame := look("", 0.0, 0.0, 0.0, Color(2.2, 1.2, 0.45))
	for bz in ug["braziers"]:
		place(BrushShapes.Shape.CYLINDER, Vector3(0.5, 0.7, 0.5), Vector3(bz[0], fy, bz[1]), cap, 0.0, 8, "under_brazier")
		place(BrushShapes.Shape.CYLINDER, Vector3(0.8, 0.25, 0.8), Vector3(bz[0], fy + 0.7, bz[1]), iron, 0.0, 8, "under_brazier")
		place(BrushShapes.Shape.PYRAMID, Vector3(0.45, 0.6, 0.45), Vector3(bz[0], fy + 0.95, bz[1]), flame, 0.4, 6, "under_brazier")
	# (daylight down the shaft: lamps - one up the chimney on the ladder and its walls, one pooled
	# under it - no beam prop: drawn in front of the ladder it hid it, its edge lines showing)
	var rock := look("rock/granite_3", 0.4, 0.1, 0.05)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for rb in ug["rubble"]:
		var sz := rng.randf_range(0.6, 1.0)
		place(BrushShapes.Shape.PYRAMID, Vector3(sz, sz * 0.7, sz), Vector3(rb[0], fy - 0.05, rb[1]), rock, rng.randf_range(0, TAU), 6, "under_rock")


## The underworks (plan underground.chambers, links, features; all brushes "under..."): the
## chambers' floors as solid rock from the bottom up to each floor - a higher chamber's floor
## block is the cliff down to its lower neighbour - pools sunk into them; the outer walls full
## height on the far (north, west) sides and low lips on the camera's; stairs, climbable vine
## walls, the shafts' chimneys; then each chamber's dressing (u1 - u9).
func _underworks() -> void:
	var ug: Dictionary = plan["underground"]
	var bottom: float = ug["bottom"]
	var top: float = ug["wall_top"]
	var ed: Dictionary = ug["edges"]
	var n: float = ed["north"]
	var w: float = ed["west"]
	var so: float = ed["south"]
	var e: float = ed["east"]
	var t := 0.6
	var wall := look("rock/stone_blocks_granite", 0.45, 0.2, 0.015, Color(0.86, 0.88, 0.94))
	wall.grime = 0.9
	var cave := look("rock/granite_3", 0.35, 0.1, 0.05, Color(0.74, 0.76, 0.84))
	cave.grime = 0.8
	var cap := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.1, 1.08, 1.04))
	var styles := {
		"cobble": look("rock/cobblestone_square", 0.35, 0.0, 0.0, Color(0.82, 0.84, 0.9)),
		"rock": cave,
		"moss": look("grass/ground_cover_2", 0.0, 0.0, 0.02, Color(0.55, 0.92, 0.5)),
		"temple": look("rock/stone_blocks_granite", 0.15, 0.05, 0.0, Color(0.92, 0.86, 0.74)),
		"dirt": look("ground/brown_earth_2", 0.2, 0.0, 0.03, Color(0.8, 0.72, 0.66)),
	}
	(styles["cobble"] as PixelSurface).grime = 0.8
	(styles["temple"] as PixelSurface).grime = 0.6
	var water := PixelSurface.new()
	water.water = true
	water.color = Color(0.14, 0.3, 0.46)
	var floors: Array = []  # ([rect, y]: the lips along the camera's edges follow them)
	for ch in ug["chambers"]:
		var s: PixelSurface = styles.get(ch.get("style", "rock"), cave)
		for f in ch["floors"]:
			cells("under_floor", Vector3(f[0], bottom, f[1]), Vector3(f[2], f[4], f[3]), s)
			floors.append([[float(f[0]), float(f[1]), float(f[2]), float(f[3])], float(f[4])])
		for pl in ch.get("pools", []):
			var r: Array = pl["rect"]
			cells("under_floor", Vector3(r[0], bottom, r[1]), Vector3(r[2], pl["bottom"], r[3]), cave)
			cells("under_pool", Vector3(r[0], float(pl["surface"]) - 0.25, r[1]), Vector3(r[2], pl["surface"], r[3]), water, LevelBrush.BakeMode.VISUAL_ONLY)
			floors.append([[float(r[0]), float(r[1]), float(r[2]), float(r[3])], float(pl["surface"]) + 0.3])
	# the far sides: full height; the camera's: a lip a little over each floor along it
	cells("under_wall", Vector3(w - t, bottom, n - t), Vector3(e + t, top, n), wall)
	cells("under_wall", Vector3(w - t, bottom, n), Vector3(w, top, so + t), wall)
	for fl in floors:
		var r: Array = fl[0]
		var y: float = fl[1]
		if is_equal_approx(r[3], so):
			cells("under_wall", Vector3(r[0], bottom, so), Vector3(r[2] + (t if is_equal_approx(r[2], e) else 0.0), y + 0.6, so + t), wall)
			cells("under_wall", Vector3(r[0] - 0.05, y + 0.6, so - 0.05), Vector3(r[2] + (t if is_equal_approx(r[2], e) else 0.0) + 0.05, y + 0.72, so + t + 0.05), cap)
		if is_equal_approx(r[2], e):
			cells("under_wall", Vector3(e, bottom, r[1]), Vector3(e + t, y + 0.6, r[3]), wall)
			cells("under_wall", Vector3(e - 0.05, y + 0.6, r[1] - 0.05), Vector3(e + t + 0.05, y + 0.72, r[3] + 0.05), cap)
	# links: stairs (rising n / w), climbable vine walls
	var stone := look("rock/cobblestone_square", 0.25, 0.0, 0.0, Color(0.86, 0.86, 0.9))
	var ivy := look("grass/ground_cover_2", 0.0, 0.0, 0.02, Color(0.42, 0.95, 0.38))
	for l in ug["links"]:
		var r: Array = l["rect"]
		var c := Vector3((float(r[0]) + float(r[2])) * 0.5, l.get("y0", 0.0), (float(r[1]) + float(r[3])) * 0.5)
		match String(l["kind"]):
			"stairs":
				var rise: float = l["rise"]
				var steps := maxi(int(round(rise / 0.5)), 2)
				if l["dir"] == "n":
					place(BrushShapes.Shape.STAIRS, Vector3(float(r[2]) - float(r[0]), rise, float(r[3]) - float(r[1])), c, stone, 0.0, steps, "under_stairs")
				else:
					place(BrushShapes.Shape.STAIRS, Vector3(float(r[3]) - float(r[1]), rise, float(r[2]) - float(r[0])), c, stone, PI * 0.5, steps, "under_stairs")
			"vines":
				var vb := box("under_vines", Vector3(r[0], l["y0"], r[1]), Vector3(r[2], float(l["y1"]) - 0.02, r[3]), ivy)
				var surf := PackedInt32Array()
				surf.resize(vb.get_face_count())
				surf.fill(Surface.Sound.GRASS | Surface.CLIMBABLE)
				vb.face_surfaces = surf
	# the shafts' chimneys: their far walls (north, west - behind and beside the ladder) from the
	# walls' top up to the floor they open from, just inside the hole's own sides
	var ct: float = ug["chimney"]["thickness"]
	for c in plan["connectors"]:
		if c["kind"] != "ladder_shaft":
			continue
		var hole: Array = c["rect"]
		var deck: float = c["y0"]
		cells("under_chimney", Vector3(hole[0], top, hole[1]), Vector3(hole[2], deck, hole[1] + ct), wall)
		cells("under_chimney", Vector3(hole[0], top, hole[1] + ct), Vector3(hole[0] + ct, deck, hole[3]), wall)
	_under_features(ug)


## The height (plan) of the underworks' floor under a plan point (the highest floor rect holding it).
func _under_y(x: float, z: float) -> float:
	var best := -INF
	for ch in plan["underground"]["chambers"]:
		for f in ch["floors"]:
			if x >= float(f[0]) and x <= float(f[2]) and z >= float(f[1]) and z <= float(f[3]):
				best = maxf(best, float(f[4]))
		for pl in ch.get("pools", []):
			var r: Array = pl["rect"]
			if x >= float(r[0]) and x <= float(r[2]) and z >= float(r[1]) and z <= float(r[3]):
				best = maxf(best, float(pl["bottom"]))
	return best if best > -INF else float(plan["underground"]["floor_y"])


## Each chamber's dressing (plan underground.features).
func _under_features(ug: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var rock := look("rock/granite_3", 0.4, 0.1, 0.05, Color(0.8, 0.8, 0.86))
	var crystal := look("", 0.0, 0.0, 0.0, Color(0.55, 1.9, 1.7))
	var crystal_dim := look("", 0.0, 0.0, 0.0, Color(0.3, 1.1, 1.05))
	var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.78, 0.58, 0.4))
	var planks := look("wood/wood_planks_5", 0.0, 0.0, 0.0, Color(0.7, 0.54, 0.4))
	var barrel := look("wood/wood_planks_5", 0.0, 0.0, 0.0, Color(0.8, 0.62, 0.45))
	var iron := look("", 0.0, 0.0, 0.0, Color(0.16, 0.15, 0.17))
	var flame := look("", 0.0, 0.0, 0.0, Color(2.2, 1.2, 0.45))
	var cap := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.1, 1.08, 1.04))
	var temple := look("rock/stone_blocks_granite", 0.25, 0.1, 0.01, Color(0.84, 0.78, 0.66))
	temple.grime = 0.7
	var teal := look("rock/marble_1", 0.0, 0.0, 0.0, Color(0.42, 0.85, 0.82))
	var gold := look("", 0.0, 0.0, 0.0, Color(0.86, 0.66, 0.24))
	var glow := look("", 0.0, 0.0, 0.0, Color(0.5, 1.8, 2.0))
	var fern := look("grass/ground_cover_2", 0.0, 0.0, 0.0, Color(0.5, 1.05, 0.45))
	var root := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.5, 0.4, 0.3))
	for f in ug["features"]:
		var at: Array = f.get("at", [0, 0])
		var x := float(at[0])
		var z := float(at[1])
		var y := _under_y(x, z)
		var r: Array = f.get("rect", [])
		match String(f["kind"]):
			"waterfall":
				# (from the roof's height down to the pool, its face to the camera)
				var foot := y + 0.3
				prop(PropSpec.Kind.WATERFALL, Vector3(x, foot - 0.2, z), {height = float(f["top"]) - foot, width = float(f["width"])}, PI)
			"crystals":
				for i in int(f["n"]):
					var a := rng.randf_range(0.0, TAU)
					var d := 0.0 if i == 0 else rng.randf_range(0.5, 1.2)
					var hh := (2.6 if i == 0 else rng.randf_range(1.0, 1.9))
					var wd := hh * 0.28
					var p := Vector3(x + cos(a) * d, _under_y(x + cos(a) * d, z + sin(a) * d) - 0.4, z + sin(a) * d)
					var s := crystal if i % 2 == 0 else crystal_dim
					place(BrushShapes.Shape.CYLINDER, Vector3(wd, hh, wd), p, s, rng.randf_range(0, TAU), 6, "under_crystal")
					place(BrushShapes.Shape.PYRAMID, Vector3(wd, wd * 1.4, wd), p + Vector3(0, hh, 0), s, 0.0, 6, "under_crystal")
			"lean_to":
				# (timber posts, a plank roof sloping down off the north wall)
				var y0 := _under_y(float(r[0]) + 0.5, float(r[1]) + 0.5)
				for px in [float(r[0]) + 0.2, float(r[2]) - 0.2]:
					box("under_post", Vector3(px - 0.12, y0, float(r[3]) - 0.3), Vector3(px + 0.12, y0 + 2.4, float(r[3]) - 0.06), wood)
				box("under_beam", Vector3(r[0], y0 + 2.4, float(r[3]) - 0.32), Vector3(r[2], y0 + 2.6, float(r[3]) - 0.04), wood)
				place(BrushShapes.Shape.RAMP, Vector3(float(r[2]) - float(r[0]) + 0.4, 0.9, float(r[3]) - float(r[1])), Vector3((float(r[0]) + float(r[2])) * 0.5, y0 + 2.6, (float(r[1]) + float(r[3])) * 0.5), planks, 0.0, 1, "under_roof")
				box("under_shelf", Vector3(float(r[0]) + 0.5, y0 + 1.3, r[1]), Vector3(float(r[2]) - 0.5, y0 + 1.4, float(r[1]) + 0.45), planks)
			"bench":
				var yb := _under_y(float(r[0]), float(r[1]))
				box("under_bench", Vector3(r[0], yb + 0.75, r[1]), Vector3(r[2], yb + 0.88, r[3]), planks)
				for cx in [float(r[0]) + 0.1, float(r[2]) - 0.25]:
					box("under_bench", Vector3(cx, yb, float(r[1]) + 0.1), Vector3(cx + 0.15, yb + 0.75, float(r[3]) - 0.1), wood)
			"round_table":
				place(BrushShapes.Shape.CYLINDER, Vector3(0.3, 0.7, 0.3), Vector3(x, y, z), wood, 0.0, 6, "under_table")
				place(BrushShapes.Shape.CYLINDER, Vector3(1.8, 0.12, 1.8), Vector3(x, y + 0.7, z), planks, 0.0, 10, "under_table")
				for k in 3:
					var a := TAU * k / 3.0 + 0.4
					box("under_stool", Vector3(x + cos(a) * 1.3 - 0.22, y, z + sin(a) * 1.3 - 0.22), Vector3(x + cos(a) * 1.3 + 0.22, y + 0.45, z + sin(a) * 1.3 + 0.22), wood)
			"rug":
				var cc: Array = f["color"]
				var yr := _under_y(float(r[0]) + 0.1, float(r[1]) + 0.1)
				box("under_rug", Vector3(r[0], yr, r[1]), Vector3(r[2], yr + 0.03, r[3]), look("", 0.0, 0.0, 0.0, Color(cc[0], cc[1], cc[2])), LevelBrush.BakeMode.VISUAL_ONLY)
				box("under_rug", Vector3(float(r[0]) + 0.3, yr + 0.03, float(r[1]) + 0.3), Vector3(float(r[2]) - 0.3, yr + 0.04, float(r[3]) - 0.3), look("", 0.0, 0.0, 0.0, Color(cc[0] * 1.5, cc[1] * 1.3, cc[2] * 1.1)), LevelBrush.BakeMode.VISUAL_ONLY)
			"hearth":
				place(BrushShapes.Shape.CYLINDER, Vector3(1.4, 0.35, 1.4), Vector3(x, y, z), cap, 0.0, 8, "under_hearth")
				place(BrushShapes.Shape.CYLINDER, Vector3(1.0, 0.1, 1.0), Vector3(x, y + 0.35, z), iron, 0.0, 8, "under_hearth")
				place(BrushShapes.Shape.PYRAMID, Vector3(0.6, 0.8, 0.6), Vector3(x, y + 0.45, z), flame, 0.4, 6, "under_hearth")
			"barrels":
				for o in [Vector2(-0.35, 0.0), Vector2(0.35, 0.1), Vector2(0.0, 0.6)]:
					place(BrushShapes.Shape.CYLINDER, Vector3(0.6, 0.8, 0.6), Vector3(x + o.x, y, z + o.y), barrel, 0.0, 8, "under_barrel")
			"crates":
				box("under_crate", Vector3(x - 0.5, y, z - 0.4), Vector3(x + 0.3, y + 0.8, z + 0.4), planks)
				box("under_crate", Vector3(x + 0.35, y, z - 0.3), Vector3(x + 0.95, y + 0.6, z + 0.3), planks)
				box("under_crate", Vector3(x - 0.35, y + 0.8, z - 0.3), Vector3(x + 0.2, y + 1.3, z + 0.25), planks)
			"anvil":
				box("under_anvil", Vector3(x - 0.25, y, z - 0.2), Vector3(x + 0.25, y + 0.55, z + 0.2), wood)
				box("under_anvil", Vector3(x - 0.45, y + 0.55, z - 0.16), Vector3(x + 0.45, y + 0.75, z + 0.16), iron)
			"moss_tree":
				var ts := PixelSurface.new()
				ts.tree = true
				var th := float(f["h"])
				place(BrushShapes.Shape.CYLINDER, Vector3(th * 0.7, th, th * 0.7), Vector3(x, y, z), ts, 0.0, 8, "under_tree")
			"ferns":
				for k in 4:
					var a := rng.randf_range(0, TAU)
					var d := rng.randf_range(0.0, 0.7)
					var hh := rng.randf_range(0.5, 0.9)
					place(BrushShapes.Shape.PYRAMID, Vector3(hh * 1.1, hh, hh * 1.1), Vector3(x + cos(a) * d, y, z + sin(a) * d), fern, rng.randf_range(0, TAU), 5, "under_fern")
			"stalagmites":
				for k in 3:
					var a := rng.randf_range(0, TAU)
					var d := 0.0 if k == 0 else rng.randf_range(0.5, 0.9)
					var hh := (1.8 if k == 0 else rng.randf_range(0.6, 1.2))
					place(BrushShapes.Shape.PYRAMID, Vector3(hh * 0.35, hh, hh * 0.35), Vector3(x + cos(a) * d, y - 0.05, z + sin(a) * d), rock, rng.randf_range(0, TAU), 6, "under_rock")
			"boulder":
				var sz := rng.randf_range(1.1, 1.6)
				place(BrushShapes.Shape.PYRAMID, Vector3(sz, sz * 0.7, sz), Vector3(x, y - 0.05, z), rock, rng.randf_range(0, TAU), 6, "under_rock")
			"temple_front":
				# (cut into the falls' cliff, its face to the court: a stepped base, a wall up past
				# the falls' floor, pilasters, a lintel and a sealed door glowing in its frame)
				var x0 := float(r[0])
				var x1 := float(r[2])
				var zf := float(r[3])
				var yb := _under_y((x0 + x1) * 0.5, zf + 0.5)
				var ytop := float(f["top"])
				cells("under_temple", Vector3(x0, yb, r[1]), Vector3(x1, ytop, zf), temple)
				box("under_temple", Vector3(x0 - 0.3, yb, zf - 0.2), Vector3(x1 + 0.3, yb + 0.35, zf + 0.6), cap)
				box("under_temple", Vector3(x0 - 0.2, ytop, float(r[1]) - 0.1), Vector3(x1 + 0.2, ytop + 0.4, zf + 0.25), cap)
				for px in [x0 + 0.5, x1 - 0.5, (x0 + x1) * 0.5 - 1.6, (x0 + x1) * 0.5 + 1.6]:
					box("under_temple", Vector3(px - 0.3, yb + 0.35, zf), Vector3(px + 0.3, ytop, zf + 0.3), cap)
				var dr: Array = f["door"]
				var dx := float(dr[0])
				box("under_temple", Vector3(dx - 0.95, yb + 0.35, zf), Vector3(dx + 0.95, yb + 3.0, zf + 0.12), iron)
				box("under_door", Vector3(dx - 0.7, yb + 0.35, zf + 0.12), Vector3(dx + 0.7, yb + 2.75, zf + 0.16), glow, LevelBrush.BakeMode.VISUAL_ONLY)
				box("under_temple", Vector3(dx - 1.1, yb + 3.0, zf), Vector3(dx + 1.1, yb + 3.4, zf + 0.35), cap)
			"mosaic":
				# (teal and gold set in the court's floor: a border, a diamond, a square in it)
				var yo := _under_y(float(r[0]) + 0.5, float(r[1]) + 0.5) + 0.01
				var b := 0.35
				var mode := LevelBrush.BakeMode.VISUAL_ONLY
				cells("under_mosaic", Vector3(r[0], yo, r[1]), Vector3(r[2], yo + 0.02, float(r[1]) + b), teal, mode)
				cells("under_mosaic", Vector3(r[0], yo, float(r[3]) - b), Vector3(r[2], yo + 0.02, r[3]), teal, mode)
				cells("under_mosaic", Vector3(r[0], yo, float(r[1]) + b), Vector3(float(r[0]) + b, yo + 0.02, float(r[3]) - b), teal, mode)
				cells("under_mosaic", Vector3(float(r[2]) - b, yo, float(r[1]) + b), Vector3(r[2], yo + 0.02, float(r[3]) - b), teal, mode)
				var mc := Vector3((float(r[0]) + float(r[2])) * 0.5, yo, (float(r[1]) + float(r[3])) * 0.5)
				var ms := minf(float(r[2]) - float(r[0]), float(r[3]) - float(r[1])) * 0.62
				place(BrushShapes.Shape.BLOCK, Vector3(ms, 0.025, ms), mc, gold, PI * 0.25, 1, "under_mosaic").bake_mode = mode
				place(BrushShapes.Shape.BLOCK, Vector3(ms * 0.62, 0.03, ms * 0.62), mc, teal, PI * 0.25, 1, "under_mosaic").bake_mode = mode
				place(BrushShapes.Shape.BLOCK, Vector3(ms * 0.32, 0.035, ms * 0.32), mc, gold, 0.0, 1, "under_mosaic").bake_mode = mode
			"guardian":
				# (a crouched horned guardian on a plinth, facing the court)
				var g := Vector3(x, y, z)
				box("under_statue", g + Vector3(-0.9, 0, -0.9), g + Vector3(0.9, 0.6, 0.9), cap)
				box("under_statue", g + Vector3(-0.6, 0.6, -0.55), g + Vector3(0.6, 2.2, 0.5), temple)
				box("under_statue", g + Vector3(-0.75, 1.7, -0.45), g + Vector3(0.75, 2.4, 0.45), temple)
				box("under_statue", g + Vector3(-0.32, 2.4, -0.2), g + Vector3(0.32, 2.95, 0.42), temple)
				for sx in [-1.0, 1.0]:
					place(BrushShapes.Shape.PYRAMID, Vector3(0.22, 0.75, 0.22), g + Vector3(sx * 0.42, 2.75, 0.0), temple, 0.0, 4, "under_statue")
					box("under_statue", g + Vector3(sx * 0.17 - 0.06, 2.7, 0.42), g + Vector3(sx * 0.17 + 0.06, 2.78, 0.44), glow, LevelBrush.BakeMode.VISUAL_ONLY)
			"torch":
				place(BrushShapes.Shape.CYLINDER, Vector3(0.22, 1.6, 0.22), Vector3(x, y, z), iron, 0.0, 6, "under_torch")
				place(BrushShapes.Shape.CYLINDER, Vector3(0.4, 0.15, 0.4), Vector3(x, y + 1.6, z), iron, 0.0, 6, "under_torch")
				place(BrushShapes.Shape.PYRAMID, Vector3(0.3, 0.55, 0.3), Vector3(x, y + 1.75, z), flame, 0.4, 5, "under_torch")
			"roots":
				# (roots hanging down the far wall from the roof, uneven lengths)
				var x0 := float(r[0])
				var x1 := float(r[2])
				var z0 := float(r[1])
				var z1 := float(r[3])
				var along_x := (x1 - x0) > (z1 - z0)
				var len_ := (x1 - x0) if along_x else (z1 - z0)
				var k := 0.0
				while k < len_:
					var wd := rng.randf_range(0.08, 0.18)
					var ylo := float(ug["wall_top"]) - rng.randf_range(3.0, 8.5)
					var a := Vector3(x0 + k, ylo, z0) if along_x else Vector3(x0, ylo, z0 + k)
					var b := a + (Vector3(wd, 0, z1 - z0) if along_x else Vector3(x1 - x0, 0, wd))
					b.y = float(ug["wall_top"])
					box("under_root", a, b, root, LevelBrush.BakeMode.VISUAL_ONLY)
					k += rng.randf_range(0.35, 0.8)
			"mushrooms":
				# (a cluster of pale stems under glowing caps - u2's light in the dark)
				var shroom := look("", 0.0, 0.0, 0.0, Color(0.5, 1.8, 1.3))
				var stem := look("", 0.0, 0.0, 0.0, Color(0.85, 0.82, 0.72))
				for k in 5:
					var a := rng.randf_range(0, TAU)
					var d := 0.0 if k == 0 else rng.randf_range(0.3, 0.8)
					var hh := (0.7 if k == 0 else rng.randf_range(0.25, 0.5))
					var p := Vector3(x + cos(a) * d, _under_y(x + cos(a) * d, z + sin(a) * d), z + sin(a) * d)
					place(BrushShapes.Shape.CYLINDER, Vector3(hh * 0.22, hh, hh * 0.22), p, stem, 0.0, 5, "under_shroom")
					place(BrushShapes.Shape.CYLINDER, Vector3(hh * 0.9, hh * 0.22, hh * 0.9), p + Vector3(0, hh, 0), shroom, 0.0, 7, "under_shroom")
			"lantern_post":
				var lamp_glow := look("", 0.0, 0.0, 0.0, Color(2.0, 1.4, 0.7))
				box("under_post", Vector3(x - 0.08, y, z - 0.08), Vector3(x + 0.08, y + 1.9, z + 0.08), wood)
				box("under_post", Vector3(x - 0.08, y + 1.8, z - 0.08), Vector3(x + 0.45, y + 1.9, z + 0.08), wood)
				box("under_lantern", Vector3(x + 0.22, y + 1.35, z - 0.12), Vector3(x + 0.46, y + 1.7, z + 0.12), lamp_glow, LevelBrush.BakeMode.VISUAL_ONLY)
			"brazier":
				place(BrushShapes.Shape.CYLINDER, Vector3(0.5, 0.7, 0.5), Vector3(x, y, z), cap, 0.0, 8, "under_brazier")
				place(BrushShapes.Shape.CYLINDER, Vector3(0.8, 0.25, 0.8), Vector3(x, y + 0.7, z), iron, 0.0, 8, "under_brazier")
				place(BrushShapes.Shape.PYRAMID, Vector3(0.45, 0.6, 0.45), Vector3(x, y + 0.95, z), flame, 0.4, 6, "under_brazier")
			"chest":
				box("under_chest", Vector3(x - 0.4, y, z - 0.28), Vector3(x + 0.4, y + 0.42, z + 0.28), wood)
				box("under_chest", Vector3(x - 0.42, y + 0.42, z - 0.3), Vector3(x + 0.42, y + 0.58, z + 0.3), gold)


## The courtyard's walls: masonry three metres up off the terrace, coping on top; the east
## wall broken for the ramp's arrival.
func _walls() -> void:
	var s := look("rock/stone_blocks_granite", 0.5, 0.25, 0.015)
	s.grime = 0.8
	var cap := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.2, 1.18, 1.12))
	var wl: Dictionary = plan["walls"]
	var hgt: float = wl["height"]
	var t: float = wl["thickness"] * 0.5
	for k in wl:
		if not (wl[k] is Array):
			continue
		var a: Array = wl[k][0]
		var b: Array = wl[k][1]
		var lo := Vector3(minf(a[0], b[0]) - t, 4.0, minf(a[1], b[1]) - t)
		var hi := Vector3(maxf(a[0], b[0]) + t, 4.0 + hgt, maxf(a[1], b[1]) + t)
		box("wall", lo, hi, s)
		box("wall", Vector3(lo.x - 0.06, hi.y, lo.z - 0.06), Vector3(hi.x + 0.06, hi.y + 0.12, hi.z + 0.06), cap)


# --- The ways between tiers ----------------------------------------------------------------------

func _connectors() -> void:
	var stone := look("rock/cobblestone_square", 0.2)
	for c in plan["connectors"]:
		match String(c["kind"]):
			"stairs":
				# (rising to -Z: the stairs' own way at yaw 0)
				var r: Array = c["rect"]
				place(BrushShapes.Shape.STAIRS, Vector3(r[2] - r[0], float(c["y1"]) - float(c["y0"]), r[3] - r[1]),
					Vector3((r[0] + r[2]) * 0.5, float(c["y0"]), (r[1] + r[3]) * 0.5), stone, 0.0, 8, "stairs")
			"ramp_channel":
				# (a RAMP is high at its -Z: turned a quarter so it rises to -X)
				var r: Array = c["rect"]
				place(BrushShapes.Shape.RAMP, Vector3(r[3] - r[1], float(c["y1"]) - float(c["y0"]), r[2] - r[0]),
					Vector3((r[0] + r[2]) * 0.5, float(c["y0"]), (r[1] + r[3]) * 0.5), stone, PI * 0.5, 1, "ramp")
			"ladder":
				# (standing on the lower tier against the face, climbed from +Z, the floor behind
				# its top at -Z)
				var at: Array = c["at"]
				prop(PropSpec.Kind.LADDER, Vector3(at[0], float(c["y0"]), at[1] + 0.06), {height = float(c["y1"]) - float(c["y0"]), no_batch = true})  # (own node: hidden over the underground's cut)
			"ladder_shaft":
				# (on the shaft's north wall, from the undercroft's floor up to the courtyard's)
				var r: Array = c["rect"]
				var ct: float = plan["underground"]["chimney"]["thickness"]
				var at := Vector3((r[0] + r[2]) * 0.5, float(c["y1"]), r[1] + ct + 0.06)
				var lh: float = float(c["y0"]) - float(c["y1"])
				# (climbed and collided with; drawn by the room - _room_ladder - held in the snapshots
				# with the chimney: drawn as an object its rails and rungs shimmered)
				prop(PropSpec.Kind.LADDER, at, {height = lh, no_batch = true, drawn = false})
				_room_ladder(at, lh)
			"step":
				# (the shore up onto the hidden ledge: rising east, +X)
				var r: Array = c["rect"]
				place(BrushShapes.Shape.STAIRS, Vector3(r[3] - r[1], 1.0, r[2] - r[0]), Vector3((r[0] + r[2]) * 0.5, 0.0, (r[1] + r[3]) * 0.5), stone, -PI * 0.5, 4, "stairs")


## A ladder's rails and rungs as underground room brushes, where a Ladder of `height` standing
## at `at` (facing +Z) has them (its defaults: 0.5 m wide, 0.06 m rails, rungs every 0.3 m from
## 0.3 m, 0.022 m round - square here).
func _room_ladder(at: Vector3, height: float) -> void:
	# (pale wood catching the shaft's light: read against the chimney by its value - edgeless,
	# no outline to carry it; a dark one sat between the lit and shaded wall's values)
	var rail := look("wood/wood_2", 0.0, 0.0, 0.0, Color(1.5, 1.15, 0.8))
	var rung := look("wood/wood_2", 0.0, 0.0, 0.0, Color(1.7, 1.3, 0.9))
	var hw := 0.25
	var rs := 0.06
	var n := maxi(int(floorf((height - 0.3) / 0.3 + 0.001)) + 1, 1)
	var top := 0.3 + (n - 1) * 0.3 + rs * 0.5
	for sx in [-1.0, 1.0]:
		var x: float = at.x + sx * (hw + rs * 0.5)
		box("under_ladder", Vector3(x - rs * 0.5, at.y, at.z - rs * 0.5), Vector3(x + rs * 0.5, at.y + top, at.z + rs * 0.5), rail)
	for i in n:
		var y := at.y + 0.3 + i * 0.3
		box("under_ladder", Vector3(at.x - hw, y - 0.025, at.z - 0.025), Vector3(at.x + hw, y + 0.025, at.z + 0.025), rung)


# --- Props -------------------------------------------------------------------------------------

## The height (plan metres) of the tile under a plan point.
func _ground(x: float, z: float) -> float:
	var c := Vector2i(floori(x - X0), floori(z - Z0))
	return tt.top_y(c) - Y0


func _props() -> void:
	var rock := look("rock/granite_3", 0.4, 0.1, 0.05)
	var spire := look("", 0.0, 0.0, 0.0, Color(0.24, 0.36, 0.28))
	var gold := look("", 0.0, 0.0, 0.0, Color(0.86, 0.66, 0.24))
	var lid := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.7, 0.5, 0.34))
	var barrel := look("wood/wood_planks_5", 0.0, 0.0, 0.0, Color(0.8, 0.62, 0.45))
	var block := look("rock/stone_blocks_granite", 0.3, 0.0, 0.0, Color(1.05, 1.03, 1.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for p in plan["props"]:
		var x: float = p["at"][0]
		var z: float = p["at"][1]
		var y := _ground(x, z)
		match String(p["kind"]):
			"spires":
				# (a cluster of tall narrow cones, the tallest in the middle)
				var offs := [Vector2(0, 0), Vector2(-0.8, 0.5), Vector2(0.8, 0.4), Vector2(-0.3, -0.7), Vector2(0.5, -0.6)]
				for i in offs.size():
					var o: Vector2 = offs[i]
					var hh := (2.8 if i == 0 else rng.randf_range(1.4, 2.2))
					place(BrushShapes.Shape.PYRAMID, Vector3(0.75, hh, 0.75), Vector3(x + o.x, _ground(x + o.x, z + o.y), z + o.y), spire, rng.randf_range(0, TAU), 6, "spire")
			"boulder":
				var sz := rng.randf_range(1.0, 1.5)
				place(BrushShapes.Shape.PYRAMID, Vector3(sz, sz * 0.7, sz), Vector3(x, y - 0.05, z), rock, rng.randf_range(0, TAU), 6, "rock")
			"chest":
				box("chest", Vector3(x - 0.4, y, z - 0.28), Vector3(x + 0.4, y + 0.42, z + 0.28), lid)
				box("chest", Vector3(x - 0.42, y + 0.42, z - 0.3), Vector3(x + 0.42, y + 0.58, z + 0.3), gold)
			"push_block":
				prop(PropSpec.Kind.PUSH_BLOCK, Vector3(x, y, z), {size = Vector3(1.5, 1.5, 1.5)})  # (the 2.4 m default: wider than the tunnel)
			"stepping_block":
				box("stepping", Vector3(x - 0.45, 0.6, z - 0.45), Vector3(x + 0.45, 1.85, z + 0.45), block)
			"barrels":
				for ox in [-0.4, 0.4]:
					place(BrushShapes.Shape.CYLINDER, Vector3(0.6, 0.8, 0.6), Vector3(x + ox, y, z), barrel, 0.0, 8, "barrel")
	# two of our trees on the meadow
	for t in [[Vector2(-6.0, 7.0), 4.0], [Vector2(12.0, 2.5), 3.4]]:
		var sp: Vector2 = t[0]
		var ts := PixelSurface.new()
		ts.tree = true
		place(BrushShapes.Shape.CYLINDER, Vector3(float(t[1]) * 0.7, float(t[1]), float(t[1]) * 0.7), Vector3(sp.x, _ground(sp.x, sp.y), sp.y), ts, 0.0, 8, "pixel_tree")


## The zone: the tactics zone's scene (sky, sun, environment, camera) with this level and a
## spawn on the shore.
func _write_scene() -> void:
	var src := FileAccess.get_file_as_string("res://zones/tactics/tactics.tscn")
	var sp: Array = plan["props"][0]["at"]
	var spawn := Vector3(-float(sp[0]), Y0, -float(sp[1]))  # (turned with the level)
	var out := PackedStringArray()
	for l in src.split("\n"):
		if l.contains("tactics_level.res"):
			l = l.replace("tactics/tactics_level.res", "tiers/tiers_level.res")
		elif l.begins_with("[node name=\"Tactics\""):
			l = l.replace("Tactics", "Tiers")
		elif l.begins_with("zone_id"):
			l = "zone_id = &\"tiers\""
		elif l.begins_with("display_name"):
			l = "display_name = \"Tiers\""
		out.append(l)
	var text := "\n".join(out)
	var re := RegEx.new()
	re.compile("(\\[node name=\"Spawn[^\\]]*\\]\\ntransform = Transform3D\\(1, 0, 0, 0, 1, 0, 0, 0, 1, )[^)]*\\)")
	text = re.sub(text, "${1}%f, %f, %f)" % [spawn.x, spawn.y, spawn.z])
	var f := FileAccess.open(SCENE, FileAccess.WRITE)
	f.store_string(text)
	f.close()
