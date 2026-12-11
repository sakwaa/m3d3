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
## Saves the levels WITHOUT a bake: run it through tools/pixel_maps.sh (same MAP= / SET=), which
## also stores each changed level's build and warms the pixel-room cache - else zones load slowly.
## Built in the plan's coordinates (x east, z south, y the plan's heights, tile corners on whole
## metres); then the level turned 180 degrees so the plan's south faces the default camera.

## Outside the town wall (user, 2026-11-23): the districts round it from the town plan
## (maps/town1/00-overview) - Riverside west (the river, the bridge, the bell tower), the Hillside
## east (the amphitheatre home, the fountain, the shrine, the Old Forest gate), Mill Row north
## (the mill on the river), Kiln Street south (the inn, the potter's kiln) - each through a gate in
## the wall. Plan extras: ground rects marked "beyond" run on past the map's edge (the river, the
## hill, fields) - every map's, so the neighbours agree; "features" (set pieces: _features_all).
const MAPS := ["plaza", "green", "lanes", "riverside", "hillside", "mill", "kiln", "edge", "oasis", "mesas", "causeway", "yard", "shrine", "steps", "field", "headworks", "gorge", "hamlet", "gate", "vale", "fog_s", "fog_w", "fog_e", "fog_n"]
## The desert south of Kiln Street (references/zones/desert: desert_<map>.json; zones/desert_tactics):
## the Edge (the road in), the Oasis (camps, the waystation), the Mesas (ruins, the temple gate).
## Same world and layout as the town; their own ground, light and kit. SET=desert builds these,
## SET=all every map; by default the town's.
const DESERT := ["edge", "oasis", "mesas"]
## The Sunken Bay west of Riverside (references/zones/bay: bay_<map>.json; zones/bay_tactics): a
## shallow sea over a flat plain, the metal god's shipwrights building in stone above it - the
## Causeway (the way in), the Yard (the shipyard town), the Drowned Shrine (the ship graveyard).
## SET=bay builds these.
const BAY := ["causeway", "yard", "shrine"]
const BAY_DIR := "res://zones/bay_tactics"
## The snow ruins north-west of town (references/zones/snow: snow_<map>.json; zones/snow_tactics):
## terraced snowfields whose meltwater channels fed the bay - the Meltwater Steps (down to the
## Causeway), the Snowfield (the terraces), the Headworks (the frozen dam). The ground bends
## away to the horizon here (Zone.horizon_bend) under an aurora. SET=snow builds these.
const SNOW := ["steps", "field", "headworks"]
const SNOW_DIR := "res://zones/snow_tactics"
const SNOW_BEND := -1.0
## The old forest east of Hillside (references/zones/forest: forest_<map>.json; zones/forest_tactics):
## deep green over grey stone and rivers - the Gorge (the way in), Mossbridge (the woodcutters'
## hamlet), the Citadel Gate (the falls, the weir, the citadel's carved gate). SET=forest.
## Mossvale (vale): a side-on test village in the forest's look - the metroidvania camera (the
## plan's "camera": Zone pixel_yaw / pixel_pitch, turning held), a cave under it
## (the plan's underground layer, _underground) down the well. Off on its own, no exits.
const FOREST := ["gorge", "hamlet", "gate", "vale"]
const FOREST_DIR := "res://zones/forest_tactics"
## The fog gorges (user 2026-12-10, after The Gorge): one deep gorge ringing the town, a map on
## each side between it and the next region - its floor hidden under a sea of thick milky fog
## (FogSea) you need gear to breathe in; under the fog it clears and that's where the exploring
## is. A bridge over the fog on each; references/zones/fog: fog_<map>.json (tools/zone_plan/
## fog_plans.py). SET=fog builds these.
const FOG := ["fog_s", "fog_w", "fog_e", "fog_n"]
const FOG_DIR := "res://zones/fog_tactics"
## The maps inside the town wall.
const TOWN := ["plaza", "green", "lanes"]
## Exit names ("to" in a plan, lower case, its start) -> map.
const NAMES := {"plaza": "plaza", "green": "green", "lanes": "back lanes", "riverside": "riverside", "hillside": "hillside", "mill": "mill row", "kiln": "kiln street",
	"edge": "the edge", "oasis": "the oasis", "mesas": "the mesas", "causeway": "the causeway", "yard": "the yard", "shrine": "the drowned shrine",
	"steps": "the meltwater steps", "field": "the snowfield", "headworks": "the headworks",
	"gorge": "the gorge", "hamlet": "mossbridge", "gate": "the citadel gate", "vale": "mossvale",
	"fog_s": "the south crossing", "fog_w": "the west crossing", "fog_e": "the east crossing", "fog_n": "the north crossing"}
const DESERT_DIR := "res://zones/desert_tactics"
const DIR := "res://zones/market_tactics"
const PALETTE := "res://zones/tactics/tactics_palette.png"
## The desert's palette (built from its rooms by Pixel Tools' Build palette; none until then).
const DESERT_PALETTE := "res://zones/desert_tactics/desert_palette.png"
const BAY_PALETTE := "res://zones/bay_tactics/bay_palette.png"
const VIEW := 22.5
const STEP := 0.5
const STOREY := 2.2
const Y0 := 1.0  # (the plan's y 0 is tile height 2: room under it for the river, plan y -1)
const WATER_LEVEL := 2  # (steps: plan y < 0 floods - the surface at plan y -0.22)
const MARGIN := 14  # (tiles round the map: the town goes on past its edge - walls, the lanes out, the next map's near part)
## The loading lanes between maps (m: edge to edge) - the Passage's trigger at their middle.
const GAP := 4.0
## ...between two maps of the town set (spread x2: the lanes doubled with the places).
const TOWN_GAP := 8.0
const LANE_W := 3.0
## The town's layout: each map's centre (plan x east, z south) - the lanes west, the green in
## the middle, the plaza east (its west exit, z 1, meets the green's east one, z 0).
## Outside: Riverside west of the lanes, the Hillside east of the plaza, Mill Row north of the
## green and the plaza, Kiln Street south of the green - each a lane (GAP) from its town map, the
## wall across the lane's middle. Spread x2 (2026-12-04, tools/zone_plan/spread_town.py; x3 was
## too empty): the town set's places doubled - TOWN_GAP lanes between them; the outer sets moved as blocks
## (their lane to the town kept at GAP). The fog gorges (2026-12-10) between the town and each
## region: the regions moved out another 44 m (the gorge's 40 + a lane).
const LAYOUT := {"green": Vector2(0, 0), "plaza": Vector2(54, -2), "lanes": Vector2(-50, 0),
	"riverside": Vector2(-102, -4), "hillside": Vector2(114, -6), "mill": Vector2(28, -50), "kiln": Vector2(0, 50),
	"edge": Vector2(0, 133), "oasis": Vector2(0, 168), "mesas": Vector2(38, 168),
	"causeway": Vector2(-190, -10), "yard": Vector2(-226, 3), "shrine": Vector2(-229, 42),
	"steps": Vector2(-190, -47), "field": Vector2(-190, -83), "headworks": Vector2(-152, -83),
	"gorge": Vector2(207, -2), "hamlet": Vector2(207, -38), "gate": Vector2(245, -38),
	"vale": Vector2(400, -400),
	"fog_s": Vector2(0, 94), "fog_w": Vector2(-150, -4), "fog_e": Vector2(166, 0), "fog_n": Vector2(54, -94)}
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
## The wild's live bits, level space: puffball heads that burst when brushed (x, y, z, radius)
## and dust-bank puffs (x, y, z, radius) - written into the zone as a WildFx node.
var _wild_puffs := PackedVector4Array()
var _wild_dust := PackedVector4Array()
var data: LevelData
var tt: TileTerrain
var origin := Vector3.ZERO
var rng := RandomNumberGenerator.new()
var _house_n := 0
var _out_area := 0.0  # (the outskirts' area and area-weighted height sum: Zone.horizon_ground)
var _out_y := 0.0
var _out_lo := INF  # (the outskirts' lowest cell and a ground look: the backing under them)
var _out_look: PixelSurface


func _ready() -> void:
	# (CATALOG=<plan json>: that plan alone, as map "catalog", into LEVEL_OUT - tools/ldtk's icon
	# sheet: every prop, feature, house and wall laid out on open ground)
	var cat := OS.get_environment("CATALOG")
	if cat != "":
		_build("catalog", JSON.parse_string(FileAccess.get_file_as_string(cat)))
		get_tree().quit()
		return
	var only := OS.get_environment("MAP")
	var set := OS.get_environment("SET")
	for m in MAPS:
		if only != "" and only != m:
			continue
		if only == "" and set != "all" and _set_of(m) != (set if set in ["desert", "bay", "snow", "forest", "fog"] else "town"):
			continue
		_build(m)
	get_tree().quit()


## A map's place in the world (LAYOUT); off on its own far away for one that isn't there (the
## icon catalog).
static func _gap(a: String, b: String) -> float:
	return TOWN_GAP if a != "" and b != "" and _set_of(a) == "town" and _set_of(b) == "town" else GAP


static func _lay(m: String) -> Vector2:
	return LAYOUT.get(m, Vector2(4000, 4000))


static func _set_of(m: String) -> String:
	return "desert" if m in DESERT else ("bay" if m in BAY else ("snow" if m in SNOW else ("forest" if m in FOREST else ("fog" if m in FOG else "town"))))


## Where a map's zone lives, and its plan.
static func dir_of(m: String) -> String:
	return DESERT_DIR if m in DESERT else (BAY_DIR if m in BAY else (SNOW_DIR if m in SNOW else (FOREST_DIR if m in FOREST else (FOG_DIR if m in FOG else DIR))))


static func plan_path(m: String) -> String:
	if m in DESERT:
		return "res://references/zones/desert/desert_%s.json" % m
	if m in BAY:
		return "res://references/zones/bay/bay_%s.json" % m
	if m in SNOW:
		return "res://references/zones/snow/snow_%s.json" % m
	if m in FOREST:
		return "res://references/zones/forest/forest_%s.json" % m
	if m in FOG:
		return "res://references/zones/fog/%s.json" % m
	return "res://references/zones/market_tactics_%s.json" % m


func _build(m: String, given := {}) -> void:
	for k in MAPS:
		plans[k] = JSON.parse_string(FileAccess.get_file_as_string(plan_path(k)))
	if not given.is_empty():
		plans[m] = given
	for k in plans:
		if plans[k] is Dictionary:
			_expand_setpieces(plans[k], k)
		if plans[k] is Dictionary and plans[k].get("spread", 0):
			_auto_dress(plans[k], k)
	plan = plans[m]
	me = m
	data = LevelData.new()
	rng.seed = hash(m)
	_wild_puffs = PackedVector4Array()
	_wild_dust = PackedVector4Array()
	_house_n = 0
	_out_area = 0.0
	_out_y = 0.0
	_out_lo = INF
	_out_look = null
	_terrain()
	_steps_all()
	_walls_all()
	_houses_all()
	_props_all()
	_features_all()
	_fauna()
	_long_rain()
	_underground()
	_bounds()
	_exits_floor()
	_town_walls()
	_outskirts()
	_outskirts_backing()
	_previews()
	_clear_south()
	print("market tactics %s z-fighting cleaned: %s" % [me, ZClean.run(data)])
	var turn := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	for b in data.brushes:
		b.transform = turn * b.transform
	for sg in data.pixel_signs:
		sg.transform = turn * sg.transform
	AssetSync.refresh(data)  # (the shared assets' copies, at their turned markers)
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
	data.pixel_wear_image = "ground/brown_earth_2_px"
	data.pixel_backdrop = Color(0.04, 0.04, 0.06)
	if me in DESERT:
		# (the desert: the same room, a higher whiter sun, shade a little cooler (violet, so the
		# terracotta's shade doesn't go to mud), sand wear; its own palette once built)
		data.pixel_sun = Vector3(-0.5, 0.78, 0.38)
		data.pixel_cap_tint = Color(0.74, 0.72, 0.84)
		data.pixel_grade = Vector3(0.98, 1.0, 0.55)
		data.pixel_grass_density = 1.4
		data.pixel_wear_image = "ground/sand_2_px"
		data.pixel_backdrop = Color(0.07, 0.05, 0.05)
	if me in BAY:
		# (the bay: a soft high sun off the sea, shade pulled toward teal, more reflection on the
		# open water, sand-and-silt wear; its own palette once built)
		data.pixel_sun = Vector3(-0.55, 0.72, 0.42)
		data.pixel_cap_tint = Color(0.62, 0.8, 0.84)
		data.pixel_grade = Vector3(1.05, 1.0, 0.62)
		data.pixel_reflection = 0.6
		data.pixel_grass_density = 1.8
		data.pixel_wear_image = "ground/sand_2_px"
		data.pixel_backdrop = Color(0.05, 0.08, 0.09)
	if me in SNOW:
		# (the snow: a low cold sun, shade deep blue, a cool grade; no backdrop colour - the
		# aurora sky shows past the bent horizon)
		data.pixel_sun = Vector3(-0.66, 0.55, 0.5)
		data.pixel_cap_tint = Color(0.6, 0.72, 0.95)
		data.pixel_grade = Vector3(1.0, 0.96, 0.7)
		data.pixel_reflection = 0.5
		data.pixel_grass_density = 0.6
		data.pixel_wear_image = "rock/marble_1"
		data.pixel_backdrop = Color(0, 0, 0, 0)
	if me in FOREST:
		# (the forest: a high soft sun through the canopy, shade deep green-blue, a lush grade,
		# thick grass, moss wear)
		data.pixel_sun = Vector3(-0.5, 0.75, 0.42)
		data.pixel_cap_tint = Color(0.56, 0.74, 0.66)
		data.pixel_grade = Vector3(1.08, 1.02, 0.7)
		data.pixel_reflection = 0.5
		data.pixel_grass_density = 3.4
		data.pixel_wear_image = "grass/ground_cover_2"
		data.pixel_backdrop = Color(0.03, 0.06, 0.04)
	if me in FOG:
		# (the fog gorges: the town's light; the backdrop the fog's milk - under the fog, where
		# the cut takes the rims away, it's the fog's ceiling)
		var fc: Array = plan.get("fog", {}).get("color", [0.86, 0.87, 0.85])
		data.pixel_backdrop = Color(float(fc[0]), float(fc[1]), float(fc[2]))
	_mcquarrie_look()
	if plan.get("camera", {}).has("sun"):
		# (the plan's own sun, plan axes east / up / south - turned with the level)
		var sv: Array = plan["camera"]["sun"]
		data.pixel_sun = Vector3(-float(sv[0]), float(sv[1]), -float(sv[2])).normalized()
	_lamp_lights()
	_under_settings()
	var pal := DESERT_PALETTE if me in DESERT else (BAY_PALETTE if me in BAY else ("" if me in SNOW or me in FOREST or me in FOG else PALETTE))
	if pal != "" and ResourceLoader.exists(pal) and OS.get_environment("NO_PALETTE") == "":
		data.pixel_palette = load(pal)
	var dir := dir_of(m)
	DirAccess.make_dir_recursive_absolute(dir)
	var out := OS.get_environment("LEVEL_OUT")
	var path := (out.path_join("%s_level.res" % m)) if out != "" else "%s/%s_level.res" % [dir, m]
	# (what was changed in the editor since the last build stays: RegenKeep)
	print("market tactics %s kept from the editor: %s" % [m, RegenKeep.rebuild(data, "%s/%s_level.res" % [dir, m])])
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
	looks[DI] = look("ground/brown_earth_2_px", 0.1, 0.0, 0.0, Color(1.05, 0.98, 0.9))
	looks[SA] = look("ground/sand_beach_px")
	var water := PixelSurface.new()
	water.color = Color(0.2, 0.38, 0.78)
	looks[TileTerrain.Kind.WATER] = water
	var desert := me in DESERT
	if desert:
		_desert_looks(looks)
		water.color = Color(0.22, 0.46, 0.5)
		var sf := PackedInt32Array()
		sf.resize(TileTerrain.Kind.FLOW + 1)
		# (the deadly sand: touching it turns you to dust - a void-out to the last safe spot)
		sf[TileTerrain.Kind.DUNE] = Surface.VOID | Surface.Sound.SAND
		sf[TileTerrain.Kind.FLOW] = Surface.Sound.SAND  # (shifting sand: not deadly, it carries you - SandFlow)
		sf[DI] = Surface.Sound.DIRT
		sf[TileTerrain.Kind.CLAY] = Surface.Sound.DIRT
		sf[TileTerrain.Kind.ROCK] = Surface.Sound.STONE
		tt.surfaces = sf
	var bay := me in BAY
	if bay:
		_bay_looks(looks)
		water.color = Color(0.26, 0.62, 0.66)
		var sf := PackedInt32Array()
		sf.resize(TileTerrain.Kind.FLOW + 1)
		# (the sea bed and the reed beds lie under the water: wading)
		sf[SA] = Surface.Sound.WATER
		sf[TileTerrain.Kind.CLAY] = Surface.Sound.WATER
		sf[G] = Surface.Sound.GRASS
		sf[ST] = Surface.Sound.STONE
		sf[P] = Surface.Sound.STONE
		sf[DI] = Surface.Sound.DIRT
		tt.surfaces = sf
	var snow := me in SNOW
	if snow:
		_snow_looks(looks)
		water.color = Color(0.5, 0.86, 1.0)  # (meltwater: cold and bright)
		var sf2 := PackedInt32Array()
		sf2.resize(TileTerrain.Kind.FLOW + 1)
		sf2[G] = Surface.Sound.SNOW
		sf2[TileTerrain.Kind.ROCK] = Surface.Sound.STONE
		sf2[ST] = Surface.Sound.STONE
		sf2[P] = Surface.Sound.STONE
		sf2[TileTerrain.Kind.CLAY] = Surface.Sound.STONE  # (the frozen reservoir)
		sf2[TileTerrain.Kind.WATER] = Surface.Sound.WATER
		sf2[SA] = Surface.Sound.WATER
		sf2[DI] = Surface.Sound.DIRT
		tt.surfaces = sf2
	if me in FOREST:
		_forest_looks(looks)
		water.color = Color(0.2, 0.5, 0.46)  # (green river water)
		var sf3 := PackedInt32Array()
		sf3.resize(TileTerrain.Kind.FLOW + 1)
		sf3[G] = Surface.Sound.GRASS
		sf3[TileTerrain.Kind.ROCK] = Surface.Sound.STONE
		sf3[ST] = Surface.Sound.STONE
		sf3[P] = Surface.Sound.STONE
		sf3[DI] = Surface.Sound.DIRT
		sf3[SA] = Surface.Sound.WATER
		sf3[TileTerrain.Kind.WATER] = Surface.Sound.WATER
		tt.surfaces = sf3
	tt.looks = looks
	# (water: a sand bed under the terrain's water level - plan y -1)
	var kinds := {"cobble": P, "flagstone": ST, "grass": G, "dirt": DI, "stone": ST, "plank": ST, "sand": SA, "water": SA,
		"deadsand": TileTerrain.Kind.DUNE, "shiftsand": TileTerrain.Kind.FLOW, "hardpan": DI, "clay": TileTerrain.Kind.CLAY,
		"rock": TileTerrain.Kind.ROCK, "reeds": TileTerrain.Kind.CLAY if bay else G,
		"shallows": SA, "channel": SA, "pool": SA, "pavers": ST,
		"snow": G, "rockgrey": TileTerrain.Kind.ROCK, "melt": TileTerrain.Kind.WATER, "ice": TileTerrain.Kind.CLAY,
		"stream": TileTerrain.Kind.WATER}
	var hw := sz.x * 0.5
	var hd := sz.y * 0.5
	for j in tt.size.y:
		for i in tt.size.x:
			var x := -hw - MARGIN + i + 0.5
			var z := -hd - MARGIN + j + 0.5
			var h := 0.5 if desert else (-0.5 if bay else 0.0)
			var k: int = TileTerrain.Kind.DUNE if desert else (SA if bay else G)
			var src := plan
			var lx := x
			var lz := z
			if not (absf(x) < hw and absf(z) < hd):
				# (outside: the next map's ground where it lies, a loading lane, the town's cobbles up
				# to its wall, else any map's ground marked "beyond" (the river, the hill), else grass)
				src = {}
				if _town().grow(-0.2).has_point(Vector2(x, z) + _lay(me)):
					k = P
				else:
					for m2 in MAPS:
						var o2: Vector2 = _lay(m2) - _lay(me)
						for g in plans[m2]["ground"]:
							if g.get("beyond", false) and _in(g["rect"], x - o2.x, z - o2.y):
								h = float(g["y"])
								k = TileTerrain.HOLE if String(g["look"]) == "hole" else kinds.get(g["look"], G)
				for m2 in MAPS:
					if m2 == me:
						continue
					var o: Vector2 = _lay(m2) - _lay(me)
					var s2: Vector2 = Vector2(plans[m2]["size"][0], plans[m2]["size"][1]) * 0.5
					if absf(x - o.x) < s2.x and absf(z - o.y) < s2.y:
						src = plans[m2]
						lx = x - o.x
						lz = z - o.y
				var lane := _lane_at(x, z)
				if lane.size() > 0:
					h = lane[0]
					k = DI if desert or me in FOREST else (ST if bay or snow else P)
			if not src.is_empty():
				for g in src["ground"]:
					if _in(g["rect"], lx, lz):
						h = float(g["y"])
						k = kinds.get(g["look"], G)
				for s in src.get("steps", []):
					if _in(s["rect"], lx, lz):
						h = float(s["from_y"])
				# (the map editor's Hole tool: no ground - open to what's under)
				for g in src["ground"]:
					if String(g["look"]) == "hole" and _in(g["rect"], lx, lz):
						k = TileTerrain.HOLE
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
		if along > 0.0 and along < _gap(me, _exit_target(e)) + 0.5 and across < LANE_W * 0.5:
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
		if String(w.get("look", "stone")) in ["ruin", "kerb"]:
			_bay_wall(w)
			continue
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
	if String(h.get("look", "")) == "adobe":
		_adobe(lo, hi, side, door, storeys, roof == "dome")
		return
	if String(h.get("look", "")) == "ruin":
		_ruin_house(lo, Vector3(hi.x, lo.y + 2.4, hi.z), side, door)
		return
	if String(h.get("look", "")) in ["bay", "foundry"]:
		_bay_house(lo, hi, side, door, storeys, String(h["look"]) == "foundry")
		return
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
	# (a gable facing the camera: its slope a clean 2:1 pixel step on screen - one up for two
	# across at the camera's pitch, a 30-degree roof; steeper than ~45 degrees pixel_surface
	# would texture the slope as a wall. The others keep their pitch: their slope's edges face away.)
	var rise := clampf(span * 0.45, 1.0, 1.9)
	if roof == "gable_ns":
		rise = span * 0.5 * 0.5 / cos(deg_to_rad(float(ProjectSettings.get_setting("n64/pixel_art/pitch", 30.0))))
	_roof(lo, hi, roof == "gable_ns", rise, 0.3, tiles, wall)
	_armour(lo, hi, roof == "gable_ns", rise, 0.3, storeys)
	# a chimney on the bigger ones
	if storeys == 2 and _house_n % 2 == 0:
		var chim := look("brick/brick_3", 0.2, 0.0, 0.0, Color(0.9, 0.82, 0.78))
		var cx := lo.x + 0.6
		var cz := lo.z + 0.6
		box("chimney", Vector3(cx, hi.y, cz), Vector3(cx + 0.5, hi.y + 1.6, cz + 0.5), chim)


## Whether this map's houses are armoured against the Long Rain (references/story/the_long_rain.md):
## the town and the outer lands alike - generations of stones falling; not the gorge crossings.
func _armoured() -> bool:
	return not (me in FOG)


## The Long Rain on a gable house (the user's refs, 2026-12-10: post-apocalyptic, beaten up,
## weathered - ideas only, in our market look): the roof patched with corrugated sheets over the
## tiles; on some, ring-girder ribs arched over it or a catch frame of posts and bars above it; a
## wall patch or two; an antenna or a water tank on a stand. Picked per house, the builder's rng.
func _armour(lo: Vector3, hi: Vector3, ridge_z: bool, rise: float, over: float, storeys: int) -> void:
	if not _armoured():
		return
	var g := RandomNumberGenerator.new()
	g.seed = hash(Vector3i(lo * 10.0))
	var sheets := [look("metal/metal_2", 0.0, 0.0, 0.0, Color(0.8, 0.5, 0.36)), look("metal/metal_2", 0.0, 0.0, 0.0, Color(0.58, 0.66, 0.74)),
		look("metal/metal_2", 0.0, 0.0, 0.0, Color(0.72, 0.68, 0.6)), look("metal/rust_paint", 0.0, 0.0, 0.0, Color(0.66, 0.5, 0.42))]
	var alloy := look("metal/metal_1", 0.0, 0.0, 0.0, Color(1.1, 1.1, 1.15))
	var cx := (lo.x + hi.x) * 0.5
	var cz := (lo.z + hi.z) * 0.5
	var R := Vector3(0, 0, 1) if ridge_z else Vector3(1, 0, 0)    # (along the ridge)
	var A := Vector3(1, 0, 0) if ridge_z else Vector3(0, 0, 1)    # (across it, down a slope)
	var hw := ((hi.x - lo.x) if ridge_z else (hi.z - lo.z)) * 0.5
	var run := ((hi.z - lo.z) if ridge_z else (hi.x - lo.x)) + over * 2.0
	var ang := atan2(rise, hw)
	var top := Vector3(cx, hi.y + rise, cz)
	for sd: float in [-1.0, 1.0]:
		var D: Vector3 = (A * sd * cos(ang) - Vector3.UP * sin(ang)).normalized()  # (down the slope)
		var N: Vector3 = (A * sd * sin(ang) + Vector3.UP * cos(ang)).normalized()  # (out of it)
		var b := Basis(N.cross(D), N, D)
		var slope_len := (hw + over) / cos(ang)
		# corrugated sheets, two to four, overlapping, a little proud of the tiles and askew
		for k in g.randi_range(2, 4):
			var w := g.randf_range(1.0, 1.8)
			var l := g.randf_range(slope_len * 0.4, slope_len * 0.8)
			var along := g.randf_range(-run * 0.5 + w * 0.5, run * 0.5 - w * 0.5)
			var down := g.randf_range(l * 0.5, slope_len - l * 0.5)
			var p := top + R * along + D * down + N * (0.06 + k * 0.015)
			place_xf(BrushShapes.Shape.BLOCK, Vector3(w, 0.04, l), Transform3D(b * Basis(Vector3.UP, g.randf_range(-0.08, 0.08)), p), sheets[g.randi_range(0, sheets.size() - 1)], 1, "armour")
		# ring-girder ribs arched over the roof (a third of the houses): the Crossing's metal, reused
		if g.randf() < 0.34:
			for t: float in [-0.32, 0.0, 0.32]:
				var p := top + R * run * t + D * slope_len * 0.5 + N * 0.18
				place_xf(BrushShapes.Shape.BLOCK, Vector3(0.14, 0.16, slope_len + 0.2), Transform3D(b, p), alloy, 1, "armour")
	# a catch frame on some: posts at the eaves' corners, bars over the ridge
	if g.randf() < 0.22:
		var post := look("metal/metal_2", 0.0, 0.0, 0.0, Color(0.42, 0.42, 0.44))
		var h := rise + 0.7
		for ca: float in [-0.5, 0.5]:
			for cb: float in [-0.5, 0.5]:
				var p := Vector3(cx, hi.y, cz) + R * (run - over * 2.0) * ca + A * (hw * 2.0) * cb
				box("armour", p + Vector3(-0.05, 0, -0.05), p + Vector3(0.05, h, 0.05), post)
		for ca: float in [-0.5, 0.0, 0.5]:
			var p := Vector3(cx, hi.y + h, cz) + R * (run - over * 2.0) * ca
			place_xf(BrushShapes.Shape.BLOCK, Vector3(0.06, 0.06, hw * 2.0), Transform3D(Basis.looking_at(A, Vector3.UP), p), post, 1, "armour")
		for cb: float in [-0.5, 0.0, 0.5]:
			var p := Vector3(cx, hi.y + h, cz) + A * hw * 2.0 * cb
			place_xf(BrushShapes.Shape.BLOCK, Vector3(0.06, 0.06, run - over * 2.0), Transform3D(Basis.looking_at(R, Vector3.UP), p), post, 1, "armour")
	# a wall patch or two on the face toward the camera (plan +z), in the sheets' colours
	for k in g.randi_range(0, 2):
		var w := g.randf_range(0.6, 1.3)
		var h := g.randf_range(0.6, 1.2)
		var x := g.randf_range(lo.x + 0.3, hi.x - 0.3 - w)
		var y := g.randf_range(lo.y + 0.4, hi.y - h - 0.2)
		box("armour", Vector3(x, y, hi.z - 0.01), Vector3(x + w, y + h, hi.z + 0.04), sheets[g.randi_range(0, sheets.size() - 1)], LevelBrush.BakeMode.VISUAL_ONLY)
	# an antenna from the ridge, or a water tank on a stand at a corner
	var roll := g.randf()
	if roll < 0.3:
		var mast := look("metal/metal_2", 0.0, 0.0, 0.0, Color(0.5, 0.5, 0.52))
		var p := top + R * run * g.randf_range(-0.3, 0.3)
		box("armour", p + Vector3(-0.04, 0, -0.04), p + Vector3(0.04, 2.0, 0.04), mast)
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.9, 0.05, 0.05), Transform3D(Basis(Vector3.UP, g.randf_range(0.0, PI)), p + Vector3.UP * 1.7), mast, 1, "armour")
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.6, 0.05, 0.05), Transform3D(Basis(Vector3.UP, g.randf_range(0.0, PI)), p + Vector3.UP * 1.95), mast, 1, "armour")
	elif roll < 0.5 and storeys >= 1:
		var tank := look("metal/rust_paint", 0.0, 0.0, 0.0, Color(0.6, 0.55, 0.5))
		var leg := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.5, 0.4, 0.3))
		var c := Vector3(hi.x + 0.7, lo.y, hi.z - 0.8)
		for lx: float in [-0.35, 0.35]:
			for lz: float in [-0.35, 0.35]:
				box("armour", c + Vector3(lx - 0.05, 0, lz - 0.05), c + Vector3(lx + 0.05, 2.2, lz + 0.05), leg)
		place(BrushShapes.Shape.CYLINDER, Vector3(1.0, 1.1, 1.0), c + Vector3.UP * 2.2, tank, 0.0, 10, "armour")


## The Long Rain on a flat-roofed shed: corrugated sheets nailed over its boards, askew.
func _armour_flat(lo: Vector3, hi: Vector3) -> void:
	if not _armoured():
		return
	var g := RandomNumberGenerator.new()
	g.seed = hash(Vector3i(lo * 10.0) + Vector3i(3, 3, 3))
	var sheet := look("metal/metal_2", 0.0, 0.0, 0.0, [Color(0.8, 0.5, 0.36), Color(0.58, 0.66, 0.74), Color(0.72, 0.68, 0.6)][g.randi_range(0, 2)])
	for k in g.randi_range(1, 3):
		var w := g.randf_range(0.9, 1.6)
		var l := g.randf_range(0.9, 1.8)
		var p := Vector3(g.randf_range(lo.x + w * 0.5, maxf(hi.x - w * 0.5, lo.x + w * 0.5)), hi.y + 0.03 + k * 0.02, g.randf_range(lo.z + l * 0.5, maxf(hi.z - l * 0.5, lo.z + l * 0.5)))
		place_xf(BrushShapes.Shape.BLOCK, Vector3(w, 0.04, l), Transform3D(Basis(Vector3.UP, g.randf_range(-0.2, 0.2)), p), sheet, 1, "armour")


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
	if _in_town():
		# real customs (references/story/folklore.md): a straw harvest doll hung by the door - the
		# last sheaf, kept through winter and dug into the first bed in spring; a bowl of milk on the
		# step for the house's keeper (the brownie's bowl - never paid)
		var dh := absi(hash(Vector3i(roundi(dpos * 10.0), roundi(lo.y * 10.0), roundi(face * 10.0)))) % 100
		if dh < 45:
			var straw := look("", 0, 0, 0, Color(0.86, 0.72, 0.4))
			on_face.call("custom", dpos + 0.6, dpos + 0.7, lo.y + 1.5, lo.y + 1.72, -0.01, 0.06, straw)  # (body)
			on_face.call("custom", dpos + 0.57, dpos + 0.73, lo.y + 1.42, lo.y + 1.5, -0.01, 0.07, straw)  # (its skirt of ears)
			on_face.call("custom", dpos + 0.625, dpos + 0.675, lo.y + 1.72, lo.y + 1.79, -0.01, 0.055, straw)  # (the knot)
			on_face.call("custom", dpos + 0.64, dpos + 0.66, lo.y + 1.79, lo.y + 1.95, -0.01, 0.03, look("", 0, 0, 0, Color(0.7, 0.2, 0.15)))  # (its ribbon)
		if dh % 3 == 0:
			on_face.call("custom", dpos + 0.22, dpos + 0.36, lo.y + 0.12, lo.y + 0.17, -0.16, 0.28, look("", 0, 0, 0, Color(0.93, 0.93, 0.89)))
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
		# (the Long Rain: some windows plated over with a sheet of steel, bolted - against the stones)
		var ph := absi(hash(Vector3i(roundi(wx * 10.0), roundi(wy * 10.0), roundi(face * 10.0)) + Vector3i(7, 0, 0))) % 100
		if _armoured() and ph < 28:
			var plate := look("metal/metal_2", 0.0, 0.0, 0.0, [Color(0.78, 0.52, 0.38), Color(0.6, 0.66, 0.72), Color(0.7, 0.66, 0.6)][ph % 3])
			on_face.call("window", wx - 0.42, wx + 0.42, wy - 0.06, wy + 0.7, 0.0, 0.07, plate)
			var bolt := look("", 0.0, 0.0, 0.0, Color(0.2, 0.19, 0.2))
			for bx: float in [wx - 0.34, wx + 0.3]:
				on_face.call("window", bx, bx + 0.05, wy + 0.58, wy + 0.63, 0.0, 0.09, bolt)
			continue
		on_face.call("window", wx - 0.25, wx + 0.25, wy, wy + 0.6, 0.12, 0.01, _lit_pane(dark, Vector3(wx, wy, face)))
		on_face.call("window", wx - 0.55, wx - 0.27, wy - 0.02, wy + 0.62, 0.0, 0.05, shutter)
		on_face.call("window", wx + 0.27, wx + 0.55, wy - 0.02, wy + 0.62, 0.0, 0.05, shutter)
		on_face.call("window", wx - 0.32, wx + 0.32, wy - 0.08, wy, 0.0, 0.1, trim)  # (sill)
		# (a mended bowl on the sill, its gold seam shown - the potter's kintsugi; references/story/
		# folklore.md)
		if _in_town():
			var hh := absi(hash(Vector3i(roundi(wx * 10.0), roundi(wy * 10.0), roundi(face * 10.0)))) % 100
			if hh < 10:
				on_face.call("custom", wx - 0.11, wx + 0.11, wy, wy + 0.07, -0.01, 0.09, look("", 0, 0, 0, Color(0.74, 0.5, 0.36)))
				on_face.call("custom", wx - 0.015, wx + 0.015, wy, wy + 0.07, -0.012, 0.092, look("", 0, 0, 0, Color(1.0, 0.8, 0.3)))
		# (used-future wear: a grime streak run down from the sill's ends, uneven)
		var grime := look("", 0.0, 0.0, 0.0, Color(0.22, 0.2, 0.18))
		for gx in [wx - 0.22, wx + 0.18]:
			var gl := rng.randf_range(0.25, 0.55)
			on_face.call("window", gx, gx + 0.05, wy - 0.08 - gl, wy - 0.08, -0.002, 0.012, grime)


## A window's pane: most are lit at night (warm, a few dimmer behind curtains or deeper in the
## room), some stay dark - someone's out, or asleep. `dark`: the pane by day.
## (`at`: the window's place - its own fixed pick, without touching the builder's rng)
func _lit_pane(dark: PixelSurface, at: Vector3) -> PixelSurface:
	var h := absi(hash(Vector3i(at * 20.0)))
	if h % 100 < 35:
		return dark
	var p := dark.duplicate() as PixelSurface
	var warm: Color = [Color(1.0, 0.76, 0.42), Color(1.0, 0.68, 0.36), Color(0.95, 0.8, 0.55), Color(0.86, 0.56, 0.3)][(h / 100) % 4]
	warm.a = 0.75 + 0.25 * float((h / 400) % 8) / 7.0
	p.night_glow = warm
	return p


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
		if (1.0 - t1) <= 0.001:
			continue  # (the top row has no width: a degenerate box - it z-fought the roof's end)
		if ridge_z:
			var half := (hi.x - lo.x) * 0.5 * (1.0 - t1)
			for ze in [lo.z, hi.z - 0.3]:
				box("gable", Vector3(cx - half, y0 + rise * t0, ze), Vector3(cx + half, y0 + rise * t1, ze + 0.3), wall)
		else:
			var half := (hi.z - lo.z) * 0.5 * (1.0 - t1)
			for xe in [lo.x, hi.x - 0.3]:
				box("gable", Vector3(xe, y0 + rise * t0, cz - half), Vector3(xe + 0.3, y0 + rise * t1, cz + half), wall)
	# rain running off both eaves (a RainDrip curtain each: only shows while it rains)
	var ey := y - 0.02
	var fall := ey - lo.y
	if ridge_z:
		for sd in [-1.0, 1.0]:
			_drip(Vector3(cx + sd * across * 0.5, ey, cz), along, fall, sd * PI * 0.5)
	else:
		for sd in [-1.0, 1.0]:
			_drip(Vector3(cx, ey, cz + sd * across * 0.5), along, fall, 0.0 if sd > 0.0 else PI)
	var cap := look("wood/wood_weathered_grey", 0.0, 0.0, 0.0, Color(0.7, 0.62, 0.58))
	if ridge_z:
		box("roof", Vector3(cx - 0.12, y0 + rise - 0.02, lo.z - over), Vector3(cx + 0.12, y0 + rise + 0.14, hi.z + over), cap)
	else:
		box("roof", Vector3(lo.x - over, y0 + rise - 0.02, cz - 0.12), Vector3(hi.x + over, y0 + rise + 0.14, cz + 0.12), cap)


## A market stall as brushes (MarketStall's tent, the shape it drew as a mesh): four poles, a
## peaked cloth canopy, a striped valance front and back, a table, goods on it from `seed`.
## At `c` (ground), `size` x along / z across before `yaw`; customers on +Z.
func _stall(c: Vector3, size: Vector2, yaw: float, cloth_col: Color, seed: int) -> void:
	var g := RandomNumberGenerator.new()
	g.seed = seed
	var b := Basis(Vector3.UP, yaw)
	var at := func(x: float, y: float, z: float) -> Vector3:
		return c + b * Vector3(x, y, z)
	var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.75, 0.6, 0.45))
	var cloth := look("fabric/parchment_1", 0.0, 0.0, 0.0, cloth_col)
	var stripe := look("fabric/parchment_1", 0.0, 0.0, 0.0, Color(0.92, 0.88, 0.78))
	cloth.keep_colour = true  # (the canopies' dyes, not the room's palette - as the stalls were)
	stripe.keep_colour = true
	var hw := size.x * 0.5
	var hd := size.y * 0.5
	var height := 2.3
	var eave := height - 0.25
	var px := hw + 0.15
	var pz := hd + 0.2
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			place(BrushShapes.Shape.BLOCK, Vector3(0.08, eave, 0.08), at.call(sx * px, 0.0, sz * pz), wood, yaw, 1, "stall")
	# the canopy: two slopes up to a ridge along x, overhanging the poles
	var ox := px + 0.2
	var oz := pz + 0.3
	var rise := 0.75
	place(BrushShapes.Shape.RAMP, Vector3(ox * 2.0, rise, oz), at.call(0.0, eave - 0.15, oz * 0.5), cloth, yaw, 1, "stall", LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.RAMP, Vector3(ox * 2.0, rise, oz), at.call(0.0, eave - 0.15, -oz * 0.5), cloth, yaw + PI, 1, "stall", LevelBrush.BakeMode.VISUAL_ONLY)
	# the valance: flaps hanging from the eaves front and back, alternating colours
	var flaps := maxi(3, roundi(ox * 2.0 / 0.4))
	var fw := ox * 2.0 / flaps
	for sz in [1.0, -1.0]:
		for i in flaps:
			var x := -ox + fw * (i + 0.5)
			place(BrushShapes.Shape.BLOCK, Vector3(fw, 0.3, 0.03), at.call(x, eave - 0.45, sz * oz), cloth if i % 2 == 0 else stripe, yaw, 1, "stall", LevelBrush.BakeMode.VISUAL_ONLY)
	# the table: top (what you walk into) and legs
	var th := 0.8
	place(BrushShapes.Shape.BLOCK, Vector3(size.x, 0.06, size.y), at.call(0.0, th - 0.06, 0.0), wood, yaw, 1, "stall")
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			place(BrushShapes.Shape.BLOCK, Vector3(0.07, th - 0.06, 0.07), at.call(sx * (hw - 0.08), 0.0, sz * (hd - 0.08)), wood, yaw, 1, "stall", LevelBrush.BakeMode.VISUAL_ONLY)
	# goods in a loose grid on the table
	var produce := [Color(0.85, 0.2, 0.15), Color(0.95, 0.65, 0.15), Color(0.4, 0.65, 0.2), Color(0.9, 0.85, 0.4), Color(0.55, 0.25, 0.5), Color(0.95, 0.95, 0.85)]
	var crate := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.8, 0.68, 0.5))
	var weave := look("fabric/parchment_1", 0.0, 0.0, 0.0, Color(0.85, 0.72, 0.5))
	var sack := look("fabric/parchment_1", 0.0, 0.0, 0.0, Color(0.78, 0.68, 0.5))
	var clay := look("", 0.0, 0.0, 0.0, Color(0.62, 0.36, 0.24))
	var area_w := size.x - 0.16
	var area_d := size.y - 0.16
	var nx := maxi(1, floori(area_w / 0.45))
	var nz := maxi(1, floori(area_d / 0.45))
	for i in nx:
		for j in nz:
			if g.randf() > 0.7:
				continue
			var lx := -area_w * 0.5 + (i + 0.5) * area_w / nx + g.randf_range(-0.05, 0.05)
			var lz := -area_d * 0.5 + (j + 0.5) * area_d / nz + g.randf_range(-0.05, 0.05)
			var p: Vector3 = at.call(lx, th, lz)
			var fruit := look("", 0.0, 0.0, 0.0, produce[g.randi() % produce.size()])
			fruit.keep_colour = true  # (bright produce, as the stall's goods were)
			match g.randi_range(0, 3):
				0:
					var s := g.randf_range(0.3, 0.4)
					place(BrushShapes.Shape.BLOCK, Vector3(s, s * 0.8, s), p, crate, yaw, 1, "stall", LevelBrush.BakeMode.VISUAL_ONLY)
					place(BrushShapes.Shape.BLOCK, Vector3(s * 0.85, 0.04, s * 0.85), p + Vector3(0, s * 0.8, 0), fruit, yaw, 1, "stall", LevelBrush.BakeMode.VISUAL_ONLY)
				1:
					var r := g.randf_range(0.14, 0.19)
					place(BrushShapes.Shape.CYLINDER, Vector3(r * 2.0, 0.2, r * 2.0), p, weave, 0.0, 6, "stall", LevelBrush.BakeMode.VISUAL_ONLY)
					place(BrushShapes.Shape.CYLINDER, Vector3(r * 1.7, 0.06, r * 1.7), p + Vector3(0, 0.2, 0), fruit, 0.0, 6, "stall", LevelBrush.BakeMode.VISUAL_ONLY)
				2:
					var r2 := g.randf_range(0.14, 0.18)
					place(BrushShapes.Shape.CYLINDER, Vector3(r2 * 2.0, 0.34, r2 * 2.0), p, sack, 0.0, 6, "stall", LevelBrush.BakeMode.VISUAL_ONLY)
					place(BrushShapes.Shape.PYRAMID, Vector3(r2 * 1.8, 0.1, r2 * 1.8), p + Vector3(0, 0.34, 0), sack, 0.0, 6, "stall", LevelBrush.BakeMode.VISUAL_ONLY)
				_:
					var r3 := g.randf_range(0.1, 0.15)
					place(BrushShapes.Shape.CYLINDER, Vector3(r3 * 2.0, r3 * 2.0, r3 * 2.0), p, clay, 0.0, 6, "stall", LevelBrush.BakeMode.VISUAL_ONLY)
	# (rain off the canopy's two eaves)
	for sz in [1.0, -1.0]:
		_drip(at.call(0.0, eave - 0.15, sz * oz), ox * 2.0, eave - 0.15, yaw + (0.0 if sz > 0.0 else PI))


## Rain off an edge: a RainDrip curtain `width` long centred at `at` (the edge, its height),
## falling `fall` metres; `yaw` turns its outside (+Z) away from the building.
func _drip(at: Vector3, width: float, fall: float, yaw: float) -> void:
	if fall > 0.3:
		prop(PropSpec.Kind.RAIN_DRIP, at, {width = width, drop = fall}, yaw)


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
	_armour_flat(lo, Vector3(hi.x, hi.y + 0.2, hi.z))


# --- Props -----------------------------------------------------------------------------------

func _props_all() -> void:
	for p in plan.get("props", []):
		var kind := String(p["kind"])
		var y := float(p.get("y", 0.0)) + float(p.get("on", 0.0))  # (`on`: standing on something - a deck)
		var at := Vector2.ZERO
		var r: Array = []
		if p.has("rect"):
			r = p["rect"]
			at = Vector2((float(r[0]) + float(r[2])) * 0.5, (float(r[1]) + float(r[3])) * 0.5)
		else:
			at = Vector2(float(p["at"][0]), float(p["at"][1]))
		var c := pt(at.x, at.y, y)
		# (fixed-shape pieces are shared model assets - AssetSync: made once from their code here,
		# then edited as assets; every placement follows)
		var akey := _asset_key(kind, p, r)
		if akey != "":
			var path := _asset(akey, Callable(self, "_prop_one").bind(p, kind, Vector3.ZERO, [], 0.0, Vector2.ZERO))
			var yaw := rng.randf_range(-0.25, 0.25) if kind in ["crate", "barrel", "sack"] else deg_to_rad(float(p.get("yaw", 0.0)))
			var mk := prop(PropSpec.Kind.ASSET, c, {asset = path}, yaw)
			mk.tag = AssetSync.new_tag(data, akey)
			_asset_customs(kind, c)
			continue
		_prop_one(p, kind, c, r, y, at)


## The town's real customs (references/story/folklore.md) on shared-asset props, placed beside
## the asset (never inside it - the asset is shared with maps that don't keep these customs):
## the plaza well dressed with a petal board; the postkeeper's unsent letter in the postbox slot;
## bread in a wassailed orchard tree's branches. Town maps only.
func _asset_customs(kind: String, c: Vector3) -> void:
	if not _in_town():
		return
	var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.6, 0.46, 0.34))
	match kind:
		"well":
			# (a dressed well - Derbyshire's petal boards: thanks for clean water, made each spring;
			# set in the well's frame between its posts, over the rim - the one face of it the
			# market's stalls don't hide)
			# (a PixelSign: the picture placed once, one image pixel per game pixel - a surface
			# texture would run on the world's grid and cut it)
			var sg := PixelSign.new()
			sg.image = load("res://game/pixel/textures/customs/well_dressing.png")
			sg.texel_size = VIEW / 360.0
			sg.transform = Transform3D(Basis.IDENTITY, c + Vector3(0.0, 0.86, 0.09))
			data.pixel_signs.append(sg)
		"postbox":
			# (the postkeeper's letters that were never sent: one half in the slot)
			box("custom", c + Vector3(-0.07, 1.37, 0.15), c + Vector3(0.07, 1.47, 0.18), look("", 0, 0, 0, Color(0.92, 0.9, 0.82)), LevelBrush.BakeMode.VISUAL_ONLY)
		"fruit_tree":
			if absi(hash(Vector3i(c * 10.0))) % 3 == 0:
				# (wassailed: bread tucked in its branches for the robins, the orchard's guardians)
				var bread := look("", 0, 0, 0, Color(0.82, 0.6, 0.36))
				bread.keep_colour = true
				for k in 3:
					var a := PI * 0.5 + (k - 1) * 0.6
					var bp := c + Vector3(cos(a) * 1.05, 1.55 + k * 0.18, sin(a) * 1.05)
					box("custom", bp - Vector3(0.07, 0.04, 0.05), bp + Vector3(0.07, 0.04, 0.05), bread, LevelBrush.BakeMode.VISUAL_ONLY)


## One plan prop's brushes at `c` (`r` its rect, when it has one).
func _prop_one(p: Dictionary, kind: String, c: Vector3, r: Array, y: float, at: Vector2) -> void:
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
			var ssize := Vector2(maxf(w, d), minf(w, d) + 0.4)
			var sseed := rng.randi_range(1, 99)
			var scloth: Color = [Color(0.25, 0.32, 0.6), Color(0.62, 0.22, 0.18), Color(0.3, 0.5, 0.3), Color(0.7, 0.55, 0.2)][rng.randi_range(0, 3)]
			var syaw := 0.0 if long_x else PI * 0.5
			# (the stall itself as brushes - lit, shadowed, rained on as the room; the prop
			# keeps only the seller's spot)
			_stall(c, ssize, syaw, scloth, sseed)
			prop(PropSpec.Kind.STALL, c, {size = ssize, goods_seed = sseed, cloth_color = scloth, visual = false}, syaw)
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
			# a shared asset (AssetSync): the street lamp's brushes live in
			# res://assets/street_lamp/ - edit that (Blender too) and every lamp follows
			var lamp := _asset("street_lamp", _street_lamp)
			var mk := prop(PropSpec.Kind.ASSET, c, {asset = lamp})
			mk.tag = AssetSync.new_tag(data, "street_lamp")
		"cart":
			var w := absf(float(r[2]) - float(r[0]))
			var d := absf(float(r[3]) - float(r[1]))
			var long_x := w >= d
			var lx := maxf(w, d) - 0.3
			var lz := minf(w, d) - 0.3
			var yaw := 0.0 if long_x else PI * 0.5
			place(BrushShapes.Shape.BLOCK, Vector3(lx, 0.35, lz), c + Vector3(0, 0.45, 0), wood, yaw, 1, "cart")
			var fender := look("", 0.0, 0.0, 0.0, Color("e2d6b8"))
			var hub := look("", 0.0, 0.0, 0.0, Color("c8a050"))
			for sd: float in [-1.0, 1.0]:
				var off := Vector3(0, 0, sd * (lz * 0.5 + 0.05)).rotated(Vector3.UP, yaw)
				_disc(c + off + Vector3(0, 0.4, 0), 0.4, 0.1, Vector3(1, 0, 0).rotated(Vector3.UP, yaw), wood)
				# (retro-futurist: a rounded fender arched over each wheel, a brass hubcap)
				var wfwd := Vector3(1, 0, 0).rotated(Vector3.UP, yaw)
				for k in 5:
					var a := lerpf(0.25, PI - 0.25, k / 4.0)
					var fp := c + off * 1.08 + wfwd * cos(a) * 0.5 + Vector3(0, 0.4 + sin(a) * 0.5, 0)
					place(BrushShapes.Shape.BLOCK, Vector3(0.2, 0.05, 0.16), fp, fender, yaw, 1, "cart", LevelBrush.BakeMode.VISUAL_ONLY)
				_disc(c + off * 1.12 + Vector3(0, 0.4, 0), 0.12, 0.04, wfwd, hub)
			# shafts
			var fwd := Vector3(1, 0, 0).rotated(Vector3.UP, yaw)
			for sd in [-0.3, 0.3]:
				var o := Vector3(0, 0, sd).rotated(Vector3.UP, yaw)
				place(BrushShapes.Shape.BLOCK, Vector3(1.0, 0.06, 0.06), c + fwd * (lx * 0.5 + 0.45) + o + Vector3(0, 0.45, 0), wood, yaw, 1, "cart", LevelBrush.BakeMode.VISUAL_ONLY)
			if String(p.get("load", "")) == "sacks":
				for i in 3:
					var sp := c + Vector3((i - 1) * 0.45, 0.62, (i % 2) * 0.12).rotated(Vector3.UP, yaw)
					place(BrushShapes.Shape.CYLINDER, Vector3(0.44, 0.42, 0.38), sp, sack, rng.randf_range(0, TAU), 6, "cart", LevelBrush.BakeMode.VISUAL_ONLY)
			else:
				place(BrushShapes.Shape.BLOCK, Vector3(0.5, 0.4, 0.5), c + Vector3(0, 0.8, 0), crate, yaw + 0.2, 1, "cart")
		"bench":
			if r.is_empty():
				r = [at.x - 0.8, at.y - 0.25, at.x + 0.8, at.y + 0.25]  # (a bench placed as a point: 1.6 m along x)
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
		"speaker", "screen", "kiosk", "collector_sign", "clock", "console", "radio":
			# the collectors' broadcast (made_and_living.md), facing the street to the south
			# (not yet gated by the story: a world-state flag later - none at the festival)
			# (the body as brushes - lit, shadowed, rained on as the room; the prop draws the live
			# parts: the lens, the screen, the lamps, the clock's hands)
			var bstyle := "sign" if kind == "collector_sign" else kind
			var byaw := deg_to_rad(float(p.get("yaw", 180.0)))
			prop(PropSpec.Kind.BROADCAST, c, {style = bstyle, body_drawn = false}, byaw)
			_brush_broadcast(c, bstyle, byaw)
		"crop", "shed", "butt", "scarecrow", "woodpile", "coop", "block", "hen", "bollard", "basket", "fruit_tree", \
				"lean_ladder", "windfall", "deck", "millstone", "clay", "wheel", "shards", "scrap", "vials":
			_setpiece_prop(kind, p, c, r, y)
		"palm", "deadtree", "cactus", "agave", "boulder", "bones", "jar":
			if kind == "boulder" and String(plan["name"]).begins_with("snow"):
				_snow_prop(kind, c)
			elif kind == "boulder" and me in FOREST:
				_forest_prop(kind, c)
			else:
				_desert_prop(kind, c)
		"fallstone":
			_fallstone(c, float(p.get("size", rng.randf_range(0.9, 1.8))), "fallstone", rng)
		"girder":
			_girder(c, deg_to_rad(float(p.get("yaw", 0.0))), float(p.get("length", 9.0)), "girder", rng)
		"pine", "crystal", "stone":
			_snow_prop(kind, c)
		"fern", "log", "stump":
			_forest_prop(kind, c)
		"lantern", "willow", "stepstone", "lily", "chest", "anchor", "chain", "plates", "anvil":
			_bay_prop(kind, c)
		"rack" when r.is_empty():
			_bay_prop("fishrack", c)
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


## The set pieces' own small props (_expand_setpieces): `c` the spot (level space), `r` the
## rect when there is one, `y` its plan height.
func _setpiece_prop(kind: String, p: Dictionary, c: Vector3, r: Array, y: float) -> void:
	var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.7, 0.55, 0.4))
	var dark_wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.5, 0.38, 0.28))
	var planks := look("wood/wood_planks_8", 0.0, 0.0, 0.0, Color(0.8, 0.68, 0.56))
	var straw := look("fabric/parchment_1", 0.0, 0.0, 0.0, Color(0.95, 0.82, 0.45))
	var clay := look("", 0, 0, 0, Color(0.72, 0.42, 0.3))
	var lo := pt(float(r[0]), float(r[1]), y) if not r.is_empty() else c
	var hi := pt(float(r[2]), float(r[3]), y) if not r.is_empty() else c
	var vis := LevelBrush.BakeMode.VISUAL_ONLY
	match kind:
		"crop":
			match String(p.get("crop", "cabbage")):
				"cabbage":
					var leaf := look("", 0, 0, 0, Color(0.45, 0.68, 0.32) * rng.randf_range(0.9, 1.1))
					place(BrushShapes.Shape.CYLINDER, Vector3(0.42, 0.26, 0.42), c, leaf, rng.randf_range(0, TAU), 6, "crop", vis)
				"canes":
					var leaf := look("", 0, 0, 0, Color(0.36, 0.6, 0.3))
					box("crop", c + Vector3(-0.03, 0, -0.03), c + Vector3(0.03, 1.2, 0.03), wood, vis)
					box("crop", c + Vector3(-0.16, 0.3, -0.1), c + Vector3(0.16, 1.0, 0.1), leaf, vis)
				_:
					var leaf := look("", 0, 0, 0, Color(0.55, 0.75, 0.42))
					box("crop", c + Vector3(-0.08, 0, -0.08), c + Vector3(0.08, 0.5, 0.08), leaf, vis)
		"shed":
			# a tool shed: plank walls, a sloping plank roof falling to the south, a dark door
			var h := 2.0
			box("shed", lo, Vector3(hi.x, lo.y + h, hi.z), planks)
			place(BrushShapes.Shape.RAMP, Vector3(hi.x - lo.x + 0.3, 0.45, hi.z - lo.z + 0.3), Vector3((lo.x + hi.x) * 0.5, lo.y + h, (lo.z + hi.z) * 0.5),
				look("wood/wood_planks_5", 0.2, 0.0, 0.0, Color(0.62, 0.5, 0.4)), PI, 1, "shed")
			box("shed", Vector3((lo.x + hi.x) * 0.5 - 0.4, lo.y, hi.z), Vector3((lo.x + hi.x) * 0.5 + 0.4, lo.y + 1.6, hi.z + 0.04),
				look("", 0, 0, 0, Color(0.08, 0.06, 0.05)), vis)
			box("shed", Vector3(hi.x + 0.02, lo.y, lo.z + 0.3), Vector3(hi.x + 0.06, lo.y + 1.5, lo.z + 0.36), wood, vis)  # (a spade leaning)
		"butt":
			place(BrushShapes.Shape.CYLINDER, Vector3(0.7, 0.9, 0.7), c, look("wood/wood_planks_5", 0, 0, 0, Color(0.62, 0.48, 0.36)), 0.0, 8, "butt")
			place(BrushShapes.Shape.CYLINDER, Vector3(0.6, 0.04, 0.6), c + Vector3(0, 0.84, 0), look("", 0, 0, 0, Color(0.2, 0.32, 0.5)), 0.0, 8, "butt", vis)
		"scarecrow":
			var cloth := look("fabric/parchment_1", 0, 0, 0, Color(0.55, 0.42, 0.62))
			box("scarecrow", c + Vector3(-0.05, 0, -0.05), c + Vector3(0.05, 1.9, 0.05), dark_wood)
			box("scarecrow", c + Vector3(-0.7, 1.35, -0.04), c + Vector3(0.7, 1.43, 0.04), dark_wood, vis)
			box("scarecrow", c + Vector3(-0.28, 0.85, -0.12), c + Vector3(0.28, 1.5, 0.12), cloth, vis)
			box("scarecrow", c + Vector3(-0.62, 1.3, -0.08), c + Vector3(-0.28, 1.46, 0.08), cloth, vis)
			box("scarecrow", c + Vector3(0.28, 1.3, -0.08), c + Vector3(0.62, 1.46, 0.08), cloth, vis)
			place(BrushShapes.Shape.CYLINDER, Vector3(0.32, 0.3, 0.32), c + Vector3(0, 1.5, 0), straw, 0.0, 6, "scarecrow", vis)
			place(BrushShapes.Shape.CYLINDER, Vector3(0.6, 0.05, 0.6), c + Vector3(0, 1.78, 0), straw, 0.0, 8, "scarecrow", vis)
			place(BrushShapes.Shape.PYRAMID, Vector3(0.3, 0.2, 0.3), c + Vector3(0, 1.82, 0), straw, 0.0, 6, "scarecrow", vis)
		"woodpile":
			# split logs stacked along the rect, ends showing, under a plank lean-to
			var along_x := hi.x - lo.x >= hi.z - lo.z
			var length := (hi.x - lo.x) if along_x else (hi.z - lo.z)
			var depth := (hi.z - lo.z) if along_x else (hi.x - lo.x)
			var log_look := look("wood/wood_2", 0, 0, 0, Color(0.78, 0.6, 0.42))
			var rows := 3
			var n := maxi(int(length / 0.28), 2)
			for row in rows:
				for i in n - row % 2:
					var t := (i + 0.5 + (row % 2) * 0.5) / n
					var pos := Vector3(lerpf(lo.x, hi.x, t), lo.y + 0.13 + row * 0.24, (lo.z + hi.z) * 0.5) if along_x \
						else Vector3((lo.x + hi.x) * 0.5, lo.y + 0.13 + row * 0.24, lerpf(lo.z, hi.z, t))
					# (each log lies across the pile, its cut end to the front)
					var lie := Basis(Vector3(1, 0, 0), PI * 0.5) if along_x else Basis(Vector3(0, 0, 1), PI * 0.5)
					place_xf(BrushShapes.Shape.CYLINDER, Vector3(0.26, depth, 0.26), Transform3D(lie, pos),
						log_look, 6, "woodpile", LevelBrush.BakeMode.VISUAL_ONLY if row > 0 else LevelBrush.BakeMode.VISUAL_AND_COLLISION)
		"coop":
			# a hen coop: a raised plank box on legs, a sloping roof, a ramp down to the ground
			box("coop", lo, Vector3(hi.x, lo.y + 0.45, hi.z), dark_wood, vis)
			box("coop", Vector3(lo.x, lo.y + 0.45, lo.z), Vector3(hi.x, lo.y + 1.25, hi.z), planks)
			place(BrushShapes.Shape.RAMP, Vector3(hi.x - lo.x + 0.2, 0.35, hi.z - lo.z + 0.2), Vector3((lo.x + hi.x) * 0.5, lo.y + 1.25, (lo.z + hi.z) * 0.5),
				look("roof/red_shingles_1", 0.2, 0, 0, Color(0.9, 0.82, 0.78)), PI, 1, "coop")
			box("coop", Vector3((lo.x + hi.x) * 0.5 - 0.15, lo.y + 0.6, hi.z), Vector3((lo.x + hi.x) * 0.5 + 0.15, lo.y + 0.95, hi.z + 0.03),
				look("", 0, 0, 0, Color(0.06, 0.05, 0.04)), vis)
			place(BrushShapes.Shape.RAMP, Vector3(0.3, 0.45, 0.7), Vector3((lo.x + hi.x) * 0.5, lo.y, hi.z + 0.35), wood, 0.0, 1, "coop", vis)
		"hen":
			var feathers := look("", 0, 0, 0, [Color(0.92, 0.88, 0.8), Color(0.62, 0.36, 0.2)][rng.randi_range(0, 1)])
			var yaw := rng.randf_range(0, TAU)
			place(BrushShapes.Shape.BLOCK, Vector3(0.22, 0.2, 0.32), c, feathers, yaw, 1, "hen", vis)
			place(BrushShapes.Shape.BLOCK, Vector3(0.12, 0.14, 0.12), c + Vector3(0, 0.2, 0.12).rotated(Vector3.UP, yaw), feathers, yaw, 1, "hen", vis)
			box("hen", c + Vector3(0, 0.3, 0.12).rotated(Vector3.UP, yaw) - Vector3(0.02, 0, 0.02), c + Vector3(0, 0.36, 0.12).rotated(Vector3.UP, yaw) + Vector3(0.02, 0, 0.02),
				look("", 0, 0, 0, Color(0.85, 0.15, 0.12)), vis)
		"block":
			place(BrushShapes.Shape.CYLINDER, Vector3(0.55, 0.45, 0.55), c, look("wood/wood_2", 0, 0, 0, Color(0.72, 0.56, 0.4)), 0.0, 8, "block")
			box("block", c + Vector3(-0.03, 0.45, -0.25), c + Vector3(0.03, 0.75, 0.05), dark_wood, vis)  # (the axe, its haft up)
		"bollard":
			place(BrushShapes.Shape.CYLINDER, Vector3(0.3, 0.7, 0.3), c, dark_wood, 0.0, 8, "bollard")
			place(BrushShapes.Shape.CYLINDER, Vector3(0.36, 0.08, 0.36), c + Vector3(0, 0.45, 0), look("", 0, 0, 0, Color(0.85, 0.8, 0.68)), 0.0, 8, "bollard", vis)
		"basket":
			place(BrushShapes.Shape.CYLINDER, Vector3(0.55, 0.32, 0.55), c, straw, 0.0, 8, "basket")
			var fruit := String(p.get("fruit", "apples"))
			var col := Color(0.85, 0.2, 0.15) if fruit == "apples" else Color(0.7, 0.75, 0.8)
			for i in 4:
				var a := TAU * i / 4.0 + 0.4
				var fp := c + Vector3(cos(a) * 0.12, 0.3, sin(a) * 0.12)
				box("basket", fp - Vector3(0.07, 0, 0.07), fp + Vector3(0.07, 0.1, 0.07), look("", 0, 0, 0, col * rng.randf_range(0.9, 1.1)), vis)
		"fruit_tree":
			var ts := PixelSurface.new()
			ts.tree = true
			place(BrushShapes.Shape.CYLINDER, Vector3(2.4, 3.3, 2.4), c, ts, 0.0, 8, "pixel_tree")
		"windfall":
			box("windfall", c - Vector3(0.06, 0, 0.06), c + Vector3(0.06, 0.1, 0.06), look("", 0, 0, 0, Color(0.8, 0.22, 0.15)), vis)
		"lean_ladder":
			# a ladder leaning on a tree's crown from the south: two rails, rungs
			var tilt := Basis(Vector3(1, 0, 0), -0.32)
			var base := c
			for sx in [-0.22, 0.22]:
				place_xf(BrushShapes.Shape.BLOCK, Vector3(0.06, 2.6, 0.06), Transform3D(tilt, base + tilt * Vector3(sx, 1.3, 0)), wood, 1, "ladder")
			for i in 6:
				place_xf(BrushShapes.Shape.BLOCK, Vector3(0.44, 0.05, 0.05), Transform3D(tilt, base + tilt * Vector3(0, 0.3 + i * 0.4, 0)), wood, 1, "ladder")
		"deck":
			var h := float(p.get("h", 0.3))
			box("deck", lo, Vector3(hi.x, lo.y + h, hi.z), planks)
			for e: Vector3 in [lo, Vector3(hi.x - 0.15, 0, lo.z), Vector3(lo.x, 0, hi.z - 0.15), Vector3(hi.x - 0.15, 0, hi.z - 0.15)]:
				box("deck", Vector3(e.x, lo.y, e.z), Vector3(e.x + 0.15, lo.y + h + 0.02, e.z + 0.15), dark_wood, vis)
		"millstone":
			var grit := look("rock/stone_blocks_granite", 0.1, 0, 0, Color(0.9, 0.88, 0.84))
			if p.get("upright", false):
				_disc(c + Vector3(0, 0.62, 0), 0.62, 0.22, Vector3(1, 0, 0), grit)
				box("millstone", c + Vector3(-0.12, 0, -0.5), c + Vector3(0.12, 0.6, 0.5), grit)  # (its footing: collision)
			else:
				place(BrushShapes.Shape.CYLINDER, Vector3(1.24, 0.24, 1.24), c, grit, 0.0, 10, "millstone")
				place(BrushShapes.Shape.CYLINDER, Vector3(0.24, 0.02, 0.24), c + Vector3(0, 0.24, 0), look("", 0, 0, 0, Color(0.1, 0.09, 0.08)), 0.0, 6, "millstone", vis)
		"clay":
			# the clay pit: a wet clay floor, sunk a little, a spade in it
			box("clay", lo + Vector3(0, -0.02, 0), Vector3(hi.x, lo.y + 0.06, hi.z), look("ground/brown_earth_2_px", 0, 0, 0, Color(0.85, 0.55, 0.42)), vis)
			box("clay", Vector3(hi.x - 0.5, lo.y, lo.z + 0.4), Vector3(hi.x - 0.45, lo.y + 1.1, lo.z + 0.45), wood, vis)
		"wheel":
			box("wheel", c + Vector3(-0.3, 0, -0.3), c + Vector3(0.3, 0.55, 0.3), dark_wood)
			place(BrushShapes.Shape.CYLINDER, Vector3(0.8, 0.08, 0.8), c + Vector3(0, 0.55, 0), wood, 0.0, 10, "wheel", vis)
			place(BrushShapes.Shape.CYLINDER, Vector3(0.3, 0.26, 0.3), c + Vector3(0, 0.63, 0), clay, 0.0, 8, "wheel", vis)
			box("wheel", c + Vector3(-0.2, 0, 0.45), c + Vector3(0.2, 0.42, 0.75), dark_wood)  # (the potter's stool)
		"scrap":
			# a heap of dead-machine parts: verdigris plates, a cog, a cracked lens, the bright
			# bronze where something was cut out (harvested for grafts)
			var bronze := look("", 0.0, 0.0, 0.0, Color("8a6e40"))
			var green := look("", 0.0, 0.0, 0.0, Color("5e8a74"))
			var cut := look("", 0.0, 0.0, 0.0, Color("d8b070"))
			place(BrushShapes.Shape.PYRAMID, Vector3(0.9, 0.35, 0.8), c, green, rng.randf_range(0, TAU), 5, "scrap")
			for i in 3:
				var a := rng.randf_range(0, TAU)
				var pp := c + Vector3(cos(a) * 0.35, 0.05 + i * 0.08, sin(a) * 0.3)
				place(BrushShapes.Shape.RAMP, Vector3(0.36, 0.14, 0.26), pp, green if i != 1 else bronze, a, 1, "scrap", vis)
			box("scrap", c + Vector3(0.1, 0.2, -0.05), c + Vector3(0.24, 0.3, 0.07), cut, vis)
			_disc(c + Vector3(-0.3, 0.2, 0.25), 0.2, 0.05, Vector3(1, 0, 0.4), bronze)
			for k in 6:
				var ta := TAU * k / 6.0
				box("scrap", c + Vector3(-0.3, 0.2 + sin(ta) * 0.23, 0.25 + cos(ta) * 0.23) - Vector3(0.03, 0.03, 0.03),
					c + Vector3(-0.3, 0.2 + sin(ta) * 0.23, 0.25 + cos(ta) * 0.23) + Vector3(0.03, 0.03, 0.03), bronze, vis)
			place(BrushShapes.Shape.CYLINDER, Vector3(0.3, 0.05, 0.3), c + Vector3(0.28, 0.12, -0.2), look("", 0, 0, 0, Color("2a4a52")), 0.4, 8, "scrap", vis)
		"vials":
			# spent injection vials: pale glass, green dregs, one stood up, the rest dropped
			var glass := look("", 0.0, 0.0, 0.0, Color(0.78, 0.84, 0.8))
			var dregs := look("", 0.0, 0.0, 0.0, Color(0.4, 0.85, 0.55))
			place(BrushShapes.Shape.CYLINDER, Vector3(0.08, 0.2, 0.08), c, glass, 0.0, 6, "vials", vis)
			place(BrushShapes.Shape.CYLINDER, Vector3(0.07, 0.05, 0.07), c, dregs, 0.0, 6, "vials", vis)
			for i in 3:
				var a := rng.randf_range(0, TAU)
				var vp := c + Vector3(cos(a) * 0.25, 0.04, sin(a) * 0.25)
				place_xf(BrushShapes.Shape.CYLINDER, Vector3(0.08, 0.2, 0.08), Transform3D(Basis(Vector3(0, 1, 0), a) * Basis(Vector3(1, 0, 0), PI * 0.5), vp), glass, 6, "vials")
				place_xf(BrushShapes.Shape.CYLINDER, Vector3(0.07, 0.05, 0.07), Transform3D(Basis(Vector3(0, 1, 0), a) * Basis(Vector3(1, 0, 0), PI * 0.5), vp + Vector3(0, 0, 0.06).rotated(Vector3.UP, a)), dregs, 6, "vials")
		"shards":
			for i in 9:
				var a := rng.randf_range(0, TAU)
				var rr := rng.randf_range(0.0, 0.55)
				var sp := c + Vector3(cos(a) * rr, 0, sin(a) * rr)
				place(BrushShapes.Shape.BLOCK, Vector3(rng.randf_range(0.12, 0.24), 0.06, rng.randf_range(0.1, 0.2)), sp, clay, rng.randf_range(0, TAU), 1, "shards", vis)
			place(BrushShapes.Shape.PYRAMID, Vector3(0.9, 0.3, 0.8), c, clay, 0.3, 6, "shards", vis)


## Plan prop kinds made as shared assets (fixed shapes, placed by a point): the asset's name for
## this prop (variants by setting), or "" - rect-sized pieces and natural ones (each one varied)
## stay built in code.
const ASSET_KINDS := ["crate", "barrel", "sack", "well", "bed", "pot", "postbox",
	"crop", "butt", "scarecrow", "hen", "block", "bollard", "basket", "fruit_tree", "windfall",
	"lean_ladder", "millstone", "wheel", "shards", "scrap", "vials",
	"jar", "lantern", "chest", "anchor", "chain", "plates", "anvil", "rack"]


func _asset_key(kind: String, p: Dictionary, r: Array) -> String:
	if not kind in ASSET_KINDS or not r.is_empty():
		return ""
	match kind:
		"crop":
			return "crop_" + String(p.get("crop", "cabbage"))
		"basket":
			return "basket_" + String(p.get("fruit", "apples"))
		"millstone":
			return "millstone_upright" if p.get("upright", false) else "millstone"
		"rack":
			return "fish_rack"
	return kind


## The street lamp's brushes at the origin (the asset's first make: _asset).
func _street_lamp() -> void:
	var c := Vector3.ZERO
	var lamp_glass := look("", 0.0, 0.0, 0.0, Color(1.0, 0.82, 0.45))
	# retro-futurist (references/style/retro_futurism.md): a slim post on a round foot, a
	# brass collar, a ball finial; a swan neck out to a glass capsule hung under a brass
	# cap - the light (_lamp_lights) at the capsule
	var brass := look("", 0.0, 0.0, 0.0, Color("c8a050"))
	# (mid iron, not near-black: at night it's lit by its lamp exactly as a character beside it
	# is - pixel_surface's upright-face lamp term = n64_actor's - and a near-black post showed
	# none of it)
	var post := look("", 0.0, 0.0, 0.0, Color("5e5b62"))
	place(BrushShapes.Shape.CYLINDER, Vector3(0.34, 0.14, 0.34), c, post, 0.0, 8, "lamp")
	box("lamp", c + Vector3(-0.045, 0, -0.045), c + Vector3(0.045, 2.6, 0.045), post)
	place(BrushShapes.Shape.CYLINDER, Vector3(0.13, 0.08, 0.13), c + Vector3(0, 1.0, 0), brass, 0.0, 8, "lamp", LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.CYLINDER, Vector3(0.14, 0.12, 0.14), c + Vector3(0, 2.6, 0), brass, 0.0, 8, "lamp", LevelBrush.BakeMode.VISUAL_ONLY)
	for k in 4:
		var t := (k + 0.5) / 4.0
		var nx := t * LAMP_REACH
		var ny := 2.5 + sin(t * PI) * 0.1 - t * 0.06
		box("lamp", c + Vector3(nx - 0.07, ny - 0.03, -0.03), c + Vector3(nx + 0.07, ny + 0.03, 0.03), post, LevelBrush.BakeMode.VISUAL_ONLY)
	var head := c + Vector3(LAMP_REACH, 0, 0)
	place(BrushShapes.Shape.CYLINDER, Vector3(0.3, 0.06, 0.3), head + Vector3(0, 2.42, 0), brass, 0.0, 8, "lamp", LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.CYLINDER, Vector3(0.22, 0.28, 0.22), head + Vector3(0, 2.14, 0), lamp_glass, 0.0, 8, "lamp", LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.CYLINDER, Vector3(0.12, 0.05, 0.12), head + Vector3(0, 2.09, 0), brass, 0.0, 8, "lamp", LevelBrush.BakeMode.VISUAL_ONLY)
	# (its light: the capsule glows amber at night - AssetPlace draws an asset's "glows")
	data.set_meta(&"glows", [[head + Vector3(0, 2.28, 0.1), Vector3(0.26, 0.3, 0.1), Color(1.0, 0.78, 0.4)]])  # (in front of the glass on the camera's side: the stage paints an effect only where it covers a quarter of a pixel)


## A shared asset's .res (AssetSync): made by `make` (brushes at the origin, into a fresh level)
## the first time only - after that it's the asset's own, edited in its scene or in Blender.
const AssetSync := preload("res://addons/n64_level_tools/assets/asset_sync.gd")


func _asset(asset_name: String, make: Callable) -> String:
	var path := AssetSync.path_of(asset_name)
	if ResourceLoader.exists(path):
		return path
	var keep := data
	data = LevelData.new()
	data.pixel_mode = true
	make.call()
	var asset := data
	data = keep
	print("asset made: ", AssetSync.create(asset_name, asset))
	return path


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


## The Long Rain's traces (references/story/the_long_rain.md): the land's story, never told.
## A fall-stone: a dark, glassy chunk of the broken moon, half sunk, its faces sharp, with veins of
## the ring's pale metal sticking out of it. Used everywhere since (walls, doorsteps, milestones).
func _fallstone(c: Vector3, sz: float, tag: String, g: RandomNumberGenerator) -> void:
	var glass := look("rock/boulders", 0.0, 0.0, 0.0, Color(0.46, 0.47, 0.58))
	var glass_dark := look("rock/boulders", 0.0, 0.0, 0.0, Color(0.34, 0.35, 0.45))
	var alloy := look("metal/metal_1", 0.0, 0.0, 0.0, Color(1.2, 1.2, 1.24))
	# (two tilted angular chunks fused: a sharp pyramid and a slab)
	for k in 2:
		var b := Basis(Vector3.UP, g.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, g.randf_range(-0.35, 0.35)) * Basis(Vector3.FORWARD, g.randf_range(-0.3, 0.3))
		var off := Vector3(g.randf_range(-0.25, 0.25), -sz * 0.15, g.randf_range(-0.25, 0.25)) * sz
		if k == 0:
			place_xf(BrushShapes.Shape.PYRAMID, Vector3(sz * 1.1, sz * 0.95, sz), Transform3D(b, c + off + Vector3.UP * sz * 0.4), glass, 4, tag, LevelBrush.BakeMode.VISUAL_AND_COLLISION)
		else:
			place_xf(BrushShapes.Shape.BLOCK, Vector3(sz * 0.9, sz * 0.5, sz * 0.7), Transform3D(b, c + off + Vector3.UP * sz * 0.2), glass_dark, 1, tag, LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	# (the ring's metal: two or three pale veins jutting from it)
	for v in g.randi_range(2, 3):
		var dir := Vector3(g.randf_range(-1, 1), g.randf_range(0.3, 1.0), g.randf_range(-1, 1)).normalized()
		var length := sz * g.randf_range(0.6, 1.1)
		var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.09, 0.09, length), Transform3D(b, c + Vector3.UP * sz * 0.35 + dir * length * 0.45), alloy, 1, tag)


## A ring girder: a curved run of the Crossing's pale alloy, fallen and half buried - an I-beam bent
## round a great circle, broken at both ends. `a` its middle on the ground, `yaw` along it.
func _girder(a: Vector3, yaw: float, length: float, tag: String, g: RandomNumberGenerator) -> void:
	var alloy := look("metal/metal_1", 0.0, 0.0, 0.0, Color(1.15, 1.15, 1.2))
	var worn := look("metal/rust_paint", 0.0, 0.0, 0.0, Color(0.75, 0.72, 0.7))
	var n := maxi(int(length / 1.4), 3)
	var bend := 0.09  # (radians per segment: part of a ring far bigger than the land)
	var tilt := g.randf_range(-0.25, 0.25)
	for i in n:
		var t := (float(i) - (n - 1) * 0.5)
		var ang := yaw + t * bend
		var along := Vector3(sin(ang), 0.0, cos(ang))
		var p := a + Vector3(sin(yaw), 0.0, cos(yaw)) * t * 1.4 + Vector3(cos(yaw), 0.0, -sin(yaw)) * (t * t * 0.07)
		p.y += 0.35 - absf(t) * 0.05 + sin(t * 0.7) * 0.1  # (sunk deeper toward the ends)
		var b := Basis.looking_at(along, Vector3.UP) * Basis(Vector3.FORWARD, tilt)
		var s := worn if g.randf() < 0.3 else alloy
		# (the flanges and the web)
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.7, 0.08, 1.45), Transform3D(b, p + b.y * 0.32), s, 1, tag)
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.7, 0.08, 1.45), Transform3D(b, p - b.y * 0.32), s, 1, tag)
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.1, 0.6, 1.45), Transform3D(b, p), s, 1, tag)
		if i % 2 == 0:
			# (a round lightening hole's rim, the retro-futurist detail)
			place_xf(BrushShapes.Shape.CYLINDER, Vector3(0.36, 0.12, 0.36), Transform3D(b * Basis(Vector3.FORWARD, PI * 0.5), p), worn, 8, tag)


## A shelter door from the digging years: a rounded steel door in a rock face, a porthole, a
## wheel, and a stencilled arrow beside it pointing in. `c` the door's foot on the floor, `face`
## the way it looks out (level x / z).
func _shelter_door(c: Vector3, face: Vector2, tag: String) -> void:
	var steel := look("metal/metal_2", 0.0, 0.0, 0.0, Color(0.62, 0.66, 0.7))
	var dark := look("", 0.0, 0.0, 0.0, Color(0.16, 0.17, 0.19))
	var paint := look("", 0.0, 0.0, 0.0, Color(0.92, 0.72, 0.22))
	var glass := look("", 0.0, 0.0, 0.0, Color(0.3, 0.42, 0.44))
	var out := Vector3(face.x, 0.0, face.y).normalized()
	var b := Basis.looking_at(-out, Vector3.UP)
	var at := c + out * 0.12
	# (the frame, a rounded slab; the door inset; the porthole; the wheel)
	place_xf(BrushShapes.Shape.BLOCK, Vector3(1.7, 2.3, 0.22), Transform3D(b, at + Vector3.UP * 1.15), dark, 1, tag)
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(1.7, 0.22, 1.7), Transform3D(b * Basis(Vector3.RIGHT, PI * 0.5), at + Vector3.UP * 2.3), dark, 12, tag)
	place_xf(BrushShapes.Shape.BLOCK, Vector3(1.3, 2.0, 0.12), Transform3D(b, at + out * 0.1 + Vector3.UP * 1.05), steel, 1, tag)
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(0.4, 0.06, 0.4), Transform3D(b * Basis(Vector3.RIGHT, PI * 0.5), at + out * 0.18 + Vector3.UP * 1.55), glass, 10, tag)
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(0.5, 0.06, 0.5), Transform3D(b * Basis(Vector3.RIGHT, PI * 0.5), at + out * 0.2 + Vector3.UP * 0.95), dark, 8, tag)
	# (the stencilled arrow on the rock beside it: a chevron pointing at the door)
	var side := b.x
	for k in 3:
		var p := at + side * (1.6 + k * 0.35) + Vector3.UP * 1.3 + out * 0.04
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.12, 0.42, 0.03), Transform3D(b * Basis(Vector3.FORWARD, 0.6), p + Vector3.UP * 0.15), paint, 1, tag)
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.12, 0.42, 0.03), Transform3D(b * Basis(Vector3.FORWARD, -0.6), p - Vector3.UP * 0.15), paint, 1, tag)


## The Long Rain over every map (references/story/the_long_rain.md): moon shards and fall-stones
## scattered over the open ground (the shards glow a faint white-blue at night), a fallen girder
## piece in the outer lands, a digging-years shelter door in a south-facing cliff of each outer
## map, the desert's launch pads and glassed sand, fall-stone milestones by the town's exits and
## ring girders under its bridges. Seeded per map; nothing on roads, water or built things.
func _long_rain() -> void:
	var g := RandomNumberGenerator.new()
	g.seed = hash(me + "long_rain")
	var hx := float(plan["size"][0]) * 0.5
	var hz := float(plan["size"][1]) * 0.5
	# (built things so far, as level-space xz rects: nothing is scattered on or against them)
	var solid: Array[Rect2] = []
	for b in data.brushes:
		if b == null or b.vertices.is_empty() or (b.pixel and b.pixel.terrain):
			continue
		var bb := AABB(b.transform * b.vertices[0], Vector3.ZERO)
		for v in b.vertices:
			bb = bb.expand(b.transform * v)
		if bb.size.y < 0.25 or bb.size.x > 40.0 or bb.size.z > 40.0:
			continue
		solid.append(Rect2(bb.position.x - 0.8, bb.position.z - 0.8, bb.size.x + 1.6, bb.size.z + 1.6))
	var clear := func(p: Vector3, r: float) -> bool:
		for q in solid:
			if q.grow(r).has_point(Vector2(p.x, p.z)):
				return false
		return true
	# (the open ground: grass, dirt, sand, rock - not water, holes, roads or paving)
	var open_cells: Array[Vector3] = []
	var rough_cells: Array[Vector3] = []  # (open ground off the footpaths: dirt is a path)
	for gr in plan["ground"]:
		if gr.get("beyond", false):
			continue
		var lk := String(gr["look"])
		if lk in WATER_LOOKS or lk in ["hole", "shiftsand", "cobble", "flagstone", "plank", "road", "paving"]:
			continue
		var r: Array = gr["rect"]
		for x in range(int(floor(r[0])), int(ceil(r[2])), 2):
			for z in range(int(floor(r[1])), int(ceil(r[3])), 2):
				if absf(x + 1.0) < hx - 1.0 and absf(z + 1.0) < hz - 1.0:
					open_cells.append(pt(x + 1.0, z + 1.0, float(gr["y"])))
					if not (lk in ["dirt", "reeds", "mud"]):
						rough_cells.append(open_cells[-1])
	var area := float(open_cells.size()) * 4.0
	var rough_keys := {}
	for rc in rough_cells:
		rough_keys[Vector2i(roundi(rc.x), roundi(rc.z))] = true
	if not open_cells.is_empty():
		# moon shards: small clusters, glowing faintly at night
		var n_sh := clampi(int(area / 110.0), 4, 46)
		for i in n_sh:
			var c: Vector3 = open_cells[g.randi_range(0, open_cells.size() - 1)]
			c += Vector3(g.randf_range(-0.9, 0.9), 0.0, g.randf_range(-0.9, 0.9))
			if clear.call(c, 0.3):
				_moon_shards(c, g.randi_range(1, 3), g)
		# moon boulders: a few great chunks of the moon itself, splinters round them
		var n_mb := clampi(int(area / 900.0), 1, 4) if not rough_cells.is_empty() else 0
		for i in n_mb:
			for tries in 8:
				var c: Vector3 = rough_cells[g.randi_range(0, rough_cells.size() - 1)]
				# (the cells round it off the paths too: a 2-3 m chunk spills past its own cell)
				var off_path := true
				for d in [Vector3(2, 0, 0), Vector3(-2, 0, 0), Vector3(0, 0, 2), Vector3(0, 0, -2)]:
					if not rough_keys.has(Vector2i(roundi(c.x + d.x), roundi(c.z + d.z))):
						off_path = false
				if off_path and clear.call(c, 2.0):
					_moon_boulder(c, g.randf_range(1.4, 2.8), g)
					solid.append(Rect2(c.x - 2.5, c.z - 2.5, 5.0, 5.0))
					break
		# fall-stones: a few, big
		var n_fs := clampi(int(area / 650.0), 1, 6)
		for i in n_fs:
			var c: Vector3 = open_cells[g.randi_range(0, open_cells.size() - 1)]
			if clear.call(c, 1.2):
				_fallstone(c, g.randf_range(0.8, 1.7), "fallstone", g)
				solid.append(Rect2(c.x - 1.5, c.z - 1.5, 3.0, 3.0))
		# a piece of fallen girder in the outer lands
		if not (me in TOWN_MAPS()) and g.randf() < 0.85:
			for tries in 12:
				var c: Vector3 = open_cells[g.randi_range(0, open_cells.size() - 1)]
				var yaw := g.randf_range(0.0, TAU)
				if clear.call(c, 3.5):
					_girder(c, yaw, g.randf_range(4.0, 7.0), "girder", g)
					solid.append(Rect2(c.x - 4.0, c.z - 4.0, 8.0, 8.0))
					break
	# a digging-years shelter door in a south-facing cliff (outer maps; the gorges have their own)
	if not (me in TOWN_MAPS()) and not (me in FOG) and tt:
		_cliff_door(g, clear)
	if me in DESERT:
		_launch_pad(g, open_cells, clear, solid)
	if me in TOWN_MAPS():
		# fall-stone milestones by the exits, ring girders under the bridges
		for e in plan.get("exits", []):
			var a: Array = e["at"]
			var c := pt(float(a[0]), float(a[1]), 0.0)
			var side := Vector3(-signf(c.z) if absf(c.z) > absf(c.x) else 0.0, 0.0, 0.0)
			var off := Vector3(2.4, 0.0, 0.0) if absf(c.x) < absf(c.z) else Vector3(0.0, 0.0, 2.4)
			var m := c + off
			m.y = _ground_y(m.x, m.z)
			if clear.call(m, 0.2):
				_milestone(m, g)
		for f in plan.get("features", []):
			if String(f["kind"]) == "bridge":
				var r: Array = f["rect"]
				var a := pt(float(r[0]), float(r[1]), float(f.get("y", 0.0)))
				var b := pt(float(r[2]), float(r[3]), float(f.get("y", 0.0)))
				var mid := (a + b) * 0.5 - Vector3(0, 0.75, 0)
				var ew := String(f.get("dir", "ns")) == "ew"
				_girder(mid, PI * 0.5 if ew else 0.0, (b.x - a.x) if ew else (b.z - a.z), "bridge_girder", g)


## The town's maps (the central town: the market set and the gorge crossings aren't outer lands).
func TOWN_MAPS() -> Array:
	return MAPS.filter(func(k): return not (k in DESERT or k in BAY or k in SNOW or k in FOREST or k in FOG))


## The ground's height (level y) at a level x / z: the tile terrain's top there.
func _ground_y(x: float, z: float) -> float:
	var c := Vector2i(floori(x - origin.x), floori(z - origin.z))
	return tt.top_y(c) if tt and tt.inside(c) else Y0


## Moon shards: one to three thin glassy splinters of the broken moon, half sunk and leaning - pale
## blue-white, glowing faintly at night (night_glow: when the lamps are lit).
func _moon_shards(c: Vector3, n: int, g: RandomNumberGenerator) -> void:
	var s := look("", 0.0, 0.0, 0.0, Color(0.8, 0.86, 0.96))
	s.night_glow = Color(0.72, 0.86, 1.0, 0.5)  # (faint: the user asked for a slight glow)
	for k in n:
		var h := g.randf_range(0.25, 0.7) * (1.4 if k == 0 else 1.0)
		var b := Basis(Vector3.UP, g.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, g.randf_range(-0.6, 0.6)) * Basis(Vector3.FORWARD, g.randf_range(-0.5, 0.5))
		var p := c + Vector3(g.randf_range(-0.35, 0.35), h * 0.3, g.randf_range(-0.35, 0.35))
		place_xf(BrushShapes.Shape.PYRAMID, Vector3(h * 0.32, h, h * 0.26), Transform3D(b, p), s, 3, "moon_shard")


## A moon boulder: a great chunk of the moon itself, `sz` m, landed and half sunk - a broad
## glassy core with long splinters jutting from it (as the small shards, scaled up: pale
## blue-white, faint night glow), and a scatter of its own small shards thrown round it.
func _moon_boulder(c: Vector3, sz: float, g: RandomNumberGenerator) -> void:
	# (the core is stone - the boulders' grain, pale and cold, no glow: lit whole it read as a
	# flat white blob at night; the splinters keep the small shards' pale glass and a fainter glow)
	var core := look("rock/granite_3", 0.0, 0.0, 0.0, Color(0.92, 1.0, 1.3))
	var dark := look("rock/granite_3", 0.0, 0.0, 0.0, Color(0.66, 0.72, 0.95))
	var s := look("", 0.0, 0.0, 0.0, Color(0.84, 0.88, 0.95))
	s.night_glow = Color(0.72, 0.86, 1.0, 0.18)  # (fainter than the small shards: big flat lit faces lost their form)
	var yaw := g.randf_range(0.0, TAU)
	var lean := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, g.randf_range(-0.3, 0.3))
	# (the core: a squat faceted mound sunk in the ground, two broad fused peaks of pale stone on it)
	place_xf(BrushShapes.Shape.PYRAMID, Vector3(sz * 1.15, sz * 0.55, sz * 0.95), Transform3D(lean * Basis(Vector3.FORWARD, g.randf_range(-0.15, 0.15)), c + Vector3.UP * sz * 0.12), dark, 6, "moon_boulder", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	place_xf(BrushShapes.Shape.PYRAMID, Vector3(sz * 0.8, sz * 1.0, sz * 0.65), Transform3D(lean, c + Vector3.UP * sz * 0.4), core, 5, "moon_boulder", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	var b2 := Basis(Vector3.UP, yaw + 1.7) * Basis(Vector3.RIGHT, g.randf_range(0.2, 0.45))
	place_xf(BrushShapes.Shape.PYRAMID, Vector3(sz * 0.55, sz * 0.75, sz * 0.5), Transform3D(b2, c + Vector3(sin(yaw + 1.7), 0.0, cos(yaw + 1.7)) * sz * 0.3 + Vector3.UP * sz * 0.35), core, 4, "moon_boulder", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	# (the splinters: long, thin, leaning out of it)
	for k in g.randi_range(3, 5):
		var a := yaw + TAU * float(k) / 5.0 + g.randf_range(-0.4, 0.4)
		var out := Vector3(sin(a), 0.0, cos(a))
		var h := sz * g.randf_range(0.55, 1.1)
		var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, g.randf_range(0.25, 0.7))
		var p := c + out * sz * 0.3 + Vector3.UP * (sz * 0.25 + h * 0.3)
		place_xf(BrushShapes.Shape.PYRAMID, Vector3(h * 0.3, h, h * 0.24), Transform3D(b, p), s, 3, "moon_boulder")
	# (thrown splinters round it)
	for k in g.randi_range(3, 6):
		var a := g.randf_range(0.0, TAU)
		_moon_shards(c + Vector3(sin(a), 0.0, cos(a)) * sz * g.randf_range(0.9, 1.6), g.randi_range(1, 2), g)


## A fall-stone set upright as a milestone: a tall narrow chunk, a pale band of metal round it.
func _milestone(c: Vector3, g: RandomNumberGenerator) -> void:
	var glass := look("rock/boulders", 0.0, 0.0, 0.0, Color(0.42, 0.43, 0.54))
	var alloy := look("metal/metal_1", 0.0, 0.0, 0.0, Color(1.15, 1.15, 1.2))
	var b := Basis(Vector3.UP, g.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, g.randf_range(-0.08, 0.08))
	place_xf(BrushShapes.Shape.PYRAMID, Vector3(0.55, 1.5, 0.45), Transform3D(b, c + Vector3.UP * 0.7), glass, 4, "milestone", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(0.58, 0.1, 0.5), Transform3D(b, c + Vector3.UP * 0.45), alloy, 6, "milestone")


## A digging-years shelter door in a south-facing cliff of the tile terrain: the first stretch of
## cliff at least three tiles wide and 2.5 m high with clear ground in front.
func _cliff_door(g: RandomNumberGenerator, clear: Callable) -> void:
	var spots := []
	for j in tt.size.y - 1:
		for i in range(1, tt.size.x - 1):
			var hi := tt.height_at(Vector2i(i, j))
			var lo := tt.height_at(Vector2i(i, j + 1))
			if hi < 0 or lo < 0 or tt.is_hole(Vector2i(i, j + 1)) or (hi - lo) * STEP < 2.0:
				continue
			# (cliff on at least one side too: the door's frame needs rock round it)
			var ok := false
			for d: int in [-1, 1]:
				if tt.height_at(Vector2i(i + d, j)) - tt.height_at(Vector2i(i + d, j + 1)) >= hi - lo:
					ok = true
			if ok:
				spots.append(Vector2i(i, j))
	g.seed = hash(me + "door")
	for tries in 60:
		if spots.is_empty():
			return
		var t: Vector2i = spots[g.randi_range(0, spots.size() - 1)]
		var foot := origin + Vector3(t.x + 0.5, 0.0, t.y + 1.0)
		foot.y = tt.top_y(t + Vector2i(0, 1))
		var front := foot + Vector3(0, 0, 1.2)
		if absf(foot.x) < float(plan["size"][0]) * 0.5 - 2.0 and absf(foot.z) < float(plan["size"][1]) * 0.5 - 2.0 and clear.call(front, 0.2):
			_shelter_door(foot, Vector2(0, 1), "shelter_door")
			return


## The desert's launch field: a scorched round pad of the old concrete with its blast rings and
## streaks, two gantry stubs of ring girder standing at its edge, glassed sand round it - dark,
## glossy, a faint glint at night.
func _launch_pad(g: RandomNumberGenerator, cells: Array[Vector3], clear: Callable, solid: Array[Rect2]) -> void:
	var at := Vector3.INF
	for tries in 300:
		var c: Vector3 = cells[g.randi_range(0, cells.size() - 1)]
		if clear.call(c, 3.4):
			at = c
			break
	if at == Vector3.INF:
		return
	var pad := look("concrete/cement_1", 0.0, 0.0, 0.0, Color(0.62, 0.6, 0.56))
	var scorch := look("", 0.0, 0.0, 0.0, Color(0.16, 0.14, 0.13))
	var ring := look("", 0.0, 0.0, 0.0, Color(0.34, 0.31, 0.28))
	var glassed := look("", 0.0, 0.0, 0.0, Color(0.22, 0.32, 0.34))
	glassed.night_glow = Color(0.5, 0.7, 0.8, 0.3)
	var r := 4.2
	place(BrushShapes.Shape.CYLINDER, Vector3(r * 2.0, 0.18, r * 2.0), at + Vector3.UP * 0.02, pad, 0.0, 16, "launch_pad")
	place(BrushShapes.Shape.CYLINDER, Vector3(r * 1.1, 0.04, r * 1.1), at + Vector3.UP * 0.2, scorch, 0.0, 12, "launch_pad", LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.CYLINDER, Vector3(r * 1.55, 0.03, r * 1.55), at + Vector3.UP * 0.19, ring, 0.0, 14, "launch_pad", LevelBrush.BakeMode.VISUAL_ONLY)
	for k in 9:
		var a := TAU * k / 9.0 + g.randf_range(-0.2, 0.2)
		var l := g.randf_range(1.2, 2.4)
		var p := at + Vector3(cos(a), 0.0, sin(a)) * (r * 0.55 + l * 0.5) + Vector3.UP * 0.21
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.22, 0.02, l), Transform3D(Basis(Vector3.UP, -a + PI * 0.5), p), scorch, 1, "launch_pad")
	for side: float in [-1.0, 1.0]:
		var base := at + Vector3(side * (r + 0.6), 0.0, -0.8)
		var alloy := look("metal/rust_paint", 0.0, 0.0, 0.0, Color(0.78, 0.74, 0.7))
		var h := g.randf_range(2.6, 4.2)
		place(BrushShapes.Shape.BLOCK, Vector3(0.5, h, 0.5), base + Vector3.UP * h * 0.5, alloy, 0.0, 1, "gantry")
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.3, 0.3, 1.6), Transform3D(Basis(Vector3.RIGHT, 0.5), base + Vector3(0, h * 0.85, 0.5)), alloy, 1, "gantry")
	solid.append(Rect2(at.x - r - 1.5, at.z - r - 1.5, (r + 1.5) * 2.0, (r + 1.5) * 2.0))
	for k in 6:
		var a := g.randf_range(0.0, TAU)
		var d := r + g.randf_range(1.0, 4.5)
		var p := at + Vector3(cos(a), 0.0, sin(a)) * d
		p.y = _ground_y(p.x, p.z) + 0.01
		if clear.call(p, 0.3):
			place(BrushShapes.Shape.CYLINDER, Vector3(g.randf_range(1.0, 2.4), 0.03, g.randf_range(0.8, 1.8)), p, glassed, g.randf_range(0.0, TAU), 7, "glassed_sand", LevelBrush.BakeMode.VISUAL_ONLY)


func _features_all() -> void:
	for f in plan.get("features", []):
		var y := float(f.get("y", 0.0))
		var at := Vector2.ZERO
		if f.has("at"):
			at = Vector2(float(f["at"][0]), float(f["at"][1]))
		var c := pt(at.x, at.y, y)
		match String(f["kind"]):
			"setpiece":
				pass  # (_expand_setpieces made it plan entries)
			"amphitheatre":
				_amphitheatre(c, f["radii"])
			"fountain":
				_fountain(c)
				_rag_tree(c + Vector3(-2.4, 0.0, -1.0))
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
			"wild":
				_wild(f, y)
			"sign" when String(plan["name"]).begins_with("bay"):
				prop(PropSpec.Kind.SIGN, c, {text = "The Sunken Bay. Shipwrights' causeway - keep to the stones at high water.", board_size = Vector2(1.2, 0.6), frame_drawn = false}, PI)
				_brush_sign(c, Vector2(1.2, 0.6), PI)
			"tent", "campfire", "arch", "column", "spire", "skiff", "spring", "sign", "temple_gate", "no_climb", "ladder", "rock_arch", "sand_flow":
				_desert_feature(String(f["kind"]), f, c, y)
			"aqueduct", "arches", "sluice_ruin", "channel_head", "sluice", "capstan":
				_snow_feature(String(f["kind"]), f, c, y)
			"pillar", "hex_pillar", "lintel", "pavilion", "fall", "shrine", "statue_head", "slipway", "hull", "wreck", "gantry", "chimney", "crane", "barge":
				_bay_feature(String(f["kind"]), f, c, y)
			"arch_bridge", "weir", "rock_gate":
				_forest_feature(String(f["kind"]), f, c, y)
			"well_shaft":
				_well_head(f["rect"], y)
			"monument":
				_monument(c, f)
			"windmill":
				_windmill(c, float(f.get("r", 1.6)), float(f.get("h", 6.5)), float(f.get("sails", 4.0)))


## A beam between two points (a block along a to b, square section `thick`).
func _mon_seg(a: Vector3, b: Vector3, thick: float, lk: PixelSurface, collide := true) -> void:
	var dir := (b - a).normalized()
	var basis := Basis(Quaternion(Vector3.UP, dir)) if absf(dir.dot(Vector3.UP)) < 0.9999 else Basis.IDENTITY
	place_xf(BrushShapes.Shape.BLOCK, Vector3(thick, a.distance_to(b), thick), Transform3D(basis, (a + b) * 0.5), lk, 1, "monument",
		LevelBrush.BakeMode.VISUAL_AND_COLLISION if collide else LevelBrush.BakeMode.VISUAL_ONLY)


## The town's monument, "great_wheel": the drive wheel of a dead machine the town grew up
## beside - a colossal cogwheel standing on edge, a third sunk, leaning; teeth round its rim,
## six spokes, a hub with a dead lens and a pale band; the stub of its axle housing behind.
func _mon_wheel(c: Vector3, f: Dictionary) -> void:
	var r := float(f.get("r", 8.0))
	var tilt := deg_to_rad(float(f.get("tilt", 10.0)))
	var iron := look("", 0.5, 0.1, 0.03, Color(0.3, 0.27, 0.25))
	var bronze := look("", 0.7, 0.15, 0.04, Color(0.42, 0.44, 0.36))
	var dark := look("", 0.5, 0.1, 0.03, Color(0.2, 0.2, 0.2))
	var band := look("", 0.4, 0.2, 0.0, Color(0.8, 0.72, 0.56))
	var glass := look("", 0.0, 0.0, 0.0, Color(0.05, 0.06, 0.08))
	var hub := c + Vector3(0, r * 0.62, 0)
	var lean := Basis(Vector3(0, 0, 1), tilt) * Basis(Vector3(1, 0, 0), -0.12)
	var pt := func(ang: float, rad: float, z := 0.0) -> Vector3:
		return hub + lean * Vector3(cos(ang) * rad, sin(ang) * rad, z)
	var n := 20
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0: Vector3 = pt.call(a0, r)
		var p1: Vector3 = pt.call(a1, r)
		if p0.y < c.y - 1.0 and p1.y < c.y - 1.0:
			continue  # (under the ground)
		_mon_seg(p0, p1, 1.1, bronze)
		if i % 2 == 0:
			_mon_seg(pt.call((a0 + a1) * 0.5, r + 0.2), pt.call((a0 + a1) * 0.5, r + 1.2), 0.9, iron, false)
	for k in 6:
		var a := TAU * k / 6.0 + 0.3
		_mon_seg(pt.call(a, 1.2), pt.call(a, r - 0.5), 0.7, iron, false)
	var face := lean * Basis(Vector3(1, 0, 0), PI * 0.5)
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(3.0, 1.4, 3.0), Transform3D(face, hub), dark, 14, "monument", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(3.2, 0.3, 3.2), Transform3D(face, hub + lean * Vector3(0, 0, 0.2)), band, 14, "monument")
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(1.6, 0.4, 1.6), Transform3D(face, hub + lean * Vector3(0, 0, 0.75)), glass, 12, "monument")
	# the axle housing's stub behind, a block run back into the hill
	_mon_seg(hub + lean * Vector3(0, 0, -0.8), hub + lean * Vector3(0, -1.0, -6.0), 2.4, iron)


## The desert's monument, "sun_mast": a toppled sun-collector - a tall mast leaning far over
## from its sunk drum, a great shallow dish on top (stepped rings widening outwards) turned to
## the sky, struts from mast to rim, a dark dead lens at the dish's heart.
func _mon_mast(c: Vector3, f: Dictionary) -> void:
	var h := float(f.get("h", 14.0))
	var r := float(f.get("r", 5.0))
	var tilt := deg_to_rad(float(f.get("tilt", 32.0)))
	var stone := look("", 0.1, 0.12, 0.03, Color(0.62, 0.5, 0.4))
	var bronze := look("", 0.1, 0.15, 0.04, Color(0.5, 0.42, 0.3))
	var dark := look("", 0.1, 0.1, 0.03, Color(0.26, 0.22, 0.2))
	var band := look("", 0.4, 0.2, 0.0, Color(0.86, 0.76, 0.58))
	var glass := look("", 0.0, 0.0, 0.0, Color(0.06, 0.05, 0.05))
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(5.0, 2.4, 5.0), Transform3D(Basis.IDENTITY, c + Vector3(0, 0.6, 0)), stone, 12, "monument", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(5.2, 0.35, 5.2), Transform3D(Basis.IDENTITY, c + Vector3(0, 1.5, 0)), band, 12, "monument")
	var lean := Basis(Vector3(0, 0, 1), tilt) * Basis(Vector3(1, 0, 0), 0.15)
	var base := c + Vector3(0, 1.6, 0)
	var top := base + lean * Vector3(0, h, 0)
	_mon_seg(base, top, 1.2, bronze)
	for k in 4:
		var y := h * (0.25 + 0.2 * k)
		place_xf(BrushShapes.Shape.CYLINDER, Vector3(1.7, 0.3, 1.7), Transform3D(lean, base + lean * Vector3(0, y, 0)), dark, 10, "monument")
	# the dish: rings widening outward and upward from the mast's top (seen from the camera: a
	# shallow bowl tipped toward the sky)
	var tip := lean * Basis(Vector3(1, 0, 0), 0.5)
	for k in 5:
		var rr := r * (0.25 + 0.19 * k)
		place_xf(BrushShapes.Shape.CYLINDER, Vector3(rr * 2.0, 0.35, rr * 2.0), Transform3D(tip, top + tip * Vector3(0, 0.25 * k * k * 0.3, 0)), bronze if k % 2 == 0 else stone, 16, "monument")
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(1.4, 0.6, 1.4), Transform3D(tip, top + tip * Vector3(0, 0.3, 0)), glass, 12, "monument")
	for k in 3:
		var a := TAU * k / 3.0
		_mon_seg(base + lean * Vector3(0, h * 0.55, 0), top + tip * Vector3(cos(a) * r * 0.9, 1.6, sin(a) * r * 0.9), 0.35, dark, false)


## The bay's monument, "keel": the bones of a machine-leviathan the metal god never finished -
## a long spine falling from a drum-shaped head (one dark lens) to the tail, ribs arching from
## the ground up to it, smaller toward the tail, two fallen away.
func _mon_keel(c: Vector3, f: Dictionary) -> void:
	var length := float(f.get("len", 30.0))
	var hgt := float(f.get("h", 8.0))
	var iron := look("", 0.5, 0.1, 0.03, Color(0.3, 0.33, 0.34))
	var rust := look("", 0.6, 0.12, 0.03, Color(0.44, 0.3, 0.24))
	var dark := look("", 0.5, 0.1, 0.03, Color(0.18, 0.2, 0.22))
	var band := look("", 0.4, 0.2, 0.0, Color(0.78, 0.76, 0.66))
	var glass := look("", 0.0, 0.0, 0.0, Color(0.05, 0.06, 0.08))
	var head := c + Vector3(-length * 0.5, hgt * 0.55, 0)
	var spine := func(t: float) -> Vector3:
		return c + Vector3(-length * 0.5 + length * t, hgt * (0.95 - 0.75 * t * t) , 0)
	for k in 8:
		_mon_seg(spine.call(k / 8.0), spine.call((k + 1) / 8.0), 1.1 - 0.06 * k, iron)
	var face := Basis(Vector3(1, 0, 0), PI * 0.5)
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(7.0, 6.0, 7.0), Transform3D(Basis(Vector3(0, 0, 1), 0.25), head), dark, 14, "monument", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(7.2, 0.4, 7.2), Transform3D(Basis(Vector3(0, 0, 1), 0.25), head + Vector3(0.3, 1.2, 0)), band, 14, "monument")
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(2.2, 0.5, 2.2), Transform3D(face, head + Vector3(-0.6, 0.6, 3.5)), glass, 12, "monument")
	for k in range(1, 8):
		if k == 3 or k == 6:
			continue  # (fallen away)
		var t := k / 8.0
		var s: Vector3 = spine.call(t)
		var w := 4.5 * (1.0 - t * 0.6)
		for side in [-1.0, 1.0]:
			var mid := s + Vector3(0, -0.4, side * w * 0.8)
			var foot := Vector3(s.x + 0.6, c.y - 0.5, s.z + side * w)
			_mon_seg(s, mid, 0.8, rust if k % 2 == 0 else iron, false)
			_mon_seg(mid, foot, 0.75, rust if k % 2 == 0 else iron, false)


## The snow's monument, "strider": a three-legged walker that knelt in the snow and died - a
## squat drum body with a snow cap, a dark lens forward, two legs still bent at the knee, the
## third buckled under it.
func _mon_strider(c: Vector3, f: Dictionary) -> void:
	var h := float(f.get("h", 11.0))
	var bronze := look("", 0.15, 0.15, 0.04, Color(0.36, 0.42, 0.44))
	var dark := look("", 0.15, 0.1, 0.03, Color(0.18, 0.2, 0.24))
	var band := look("", 0.4, 0.2, 0.0, Color(0.8, 0.76, 0.66))
	var snow := look("", 0.0, 0.0, 0.0, Color(0.92, 0.94, 0.98))
	var glass := look("", 0.0, 0.0, 0.0, Color(0.05, 0.06, 0.09))
	var tilt := Basis(Vector3(0, 0, 1), -0.22) * Basis(Vector3(1, 0, 0), 0.12)
	var body := c + Vector3(0, h, 0)
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(9.0, 3.6, 9.0), Transform3D(tilt, body), bronze, 16, "monument", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(6.4, 1.4, 6.4), Transform3D(tilt, body + tilt * Vector3(0, 2.4, 0)), bronze, 14, "monument")
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(6.6, 0.5, 6.6), Transform3D(tilt, body + tilt * Vector3(0, 3.25, 0)), snow, 14, "monument")
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(9.2, 0.4, 9.2), Transform3D(tilt, body + tilt * Vector3(0, -0.6, 0)), band, 16, "monument")
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(2.0, 0.5, 2.0), Transform3D(tilt * Basis(Vector3(1, 0, 0), PI * 0.5), body + tilt * Vector3(0.6, 0.4, 4.4)), glass, 12, "monument")
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(9.0, 1.2, 9.0), Transform3D(tilt, body + tilt * Vector3(0, -2.3, 0)), dark, 16, "monument")
	for k in 3:
		var a := TAU * k / 3.0 + 0.5
		var out := Vector3(cos(a), 0, sin(a))
		var hip := body + tilt * (out * 4.0 + Vector3(0, -1.5, 0))
		var knee: Vector3
		var foot: Vector3
		if k == 2:
			knee = c + out * 5.0 + Vector3(0, 0.6, 0)  # (buckled: knee in the snow)
			foot = c + out * 2.5 + Vector3(0, -0.4, 0)
		else:
			knee = hip + out * 4.0 + Vector3(0, 3.0, 0)
			foot = c + out * 10.0 + Vector3(0, -0.4, 0)
		_mon_seg(hip, knee, 1.1, bronze)
		_mon_seg(knee, foot, 0.9, dark)
		place_xf(BrushShapes.Shape.CYLINDER, Vector3(1.8, 1.8, 1.8), Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), knee), dark, 10, "monument")
		place_xf(BrushShapes.Shape.CYLINDER, Vector3(1.6, 0.4, 1.6), Transform3D(Basis.IDENTITY, knee + Vector3(0, 0.95, 0)), snow, 10, "monument")


## Auto-dressing for a spread plan (spread_town.py; user 2026-12-03 "spread + auto-dress"): the
## room the spread opened up gets rule-based props, added to the plan's own list (so the map and
## its neighbours' previews of it agree - one seed per map):
##  - lamps along the roads' edges (cobble / flags / dirt beside something else), 9 m apart;
##  - a flower bed beside each house (east or west), pots by some doors, yard clutter (crates,
##    barrels, sacks) at a front corner of about half of them;
##  - benches in the open squares, 12 m apart;
##  - trees only in a band along the north and the side edges (front-on: nothing tall in front);
##  - flower beds scattered over open grass.
## Kept clear: houses (and their fronts), walls, stairs, props, features, the ways in from each
## exit, the spawn, water, terrace edges.
const ROADS := ["cobble", "flagstone", "dirt"]


# --- Animals ---------------------------------------------------------------------------------

## Each map's ambient animals (Fauna props; biomechanical - made_and_living.md), by region, each
## group round spots that suit it, read off the plan: the water's edge (frogs, dragonflies), rocks
## (lizards), sand (crabs, scarabs), flower beds and crops (butterflies), lamps (moths), open
## ground (birds landing, beetles, hares). User, 2026-12-04: "each zone its own animals that
## make sense in its ecosystem".
const WATER_LOOKS := ["water", "shallows", "melt", "stream", "channel", "pool", "reeds"]
const SAND_LOOKS := ["sand", "deadsand", "hardpan", "clay"]
const ROCK_LOOKS := ["rock", "rockgrey", "stone"]
## Region -> [species, groups, count, spot kind]
const FAUNA := {
	"town": [["butterfly", 2, 3, "beds"], ["moth", 1, 4, "lamps"], ["sparrow", 1, 4, "open"], ["beetle", 1, 3, "grass"]],
	"forest": [["frog", 2, 3, "shore"], ["dragonfly", 2, 2, "shore"], ["firefly", 2, 8, "grass"], ["butterfly", 1, 3, "grass"], ["sparrow", 1, 3, "open"]],
	"desert": [["lizard", 3, 2, "rocks"], ["scarab", 2, 2, "sand"], ["buzzard", 1, 2, "open"]],
	"bay": [["crab", 3, 3, "sand"], ["gull", 1, 4, "open"], ["dragonfly", 1, 2, "shore"]],
	"snow": [["hare", 2, 2, "open"], ["raven", 1, 3, "open"], ["moth", 1, 3, "lamps"]],
}
## The wild's own, wherever a map has a wild patch (spots inside it).
const WILD_FAUNA := [["grazer", 1, 2, "wild"], ["glass_wing", 2, 3, "wild"], ["spore_mite", 2, 6, "wild"], ["burrower", 1, 2, "wild"]]


func _fauna() -> void:
	var region := "desert" if me in DESERT else ("bay" if me in BAY else ("snow" if me in SNOW else ("forest" if me in FOREST else "town")))
	if me in FOG:
		return  # (no animals up on the gorge's rims yet)
	var g := RandomNumberGenerator.new()
	g.seed = hash(me + "fauna")
	var hx := float(plan["size"][0]) * 0.5
	var hz := float(plan["size"][1]) * 0.5
	var looks := {}
	var ys := {}
	for gr in plan["ground"]:
		if gr.get("beyond", false):
			continue
		var r: Array = gr["rect"]
		for x in range(int(floor(r[0])), int(ceil(r[2]))):
			for z in range(int(floor(r[1])), int(ceil(r[3]))):
				if absf(x + 0.5) < hx - 0.5 and absf(z + 0.5) < hz - 0.5:
					looks[Vector2i(x, z)] = String(gr["look"])
					ys[Vector2i(x, z)] = float(gr["y"])
	var pools := {"beds": [], "lamps": [], "open": [], "grass": [], "shore": [], "rocks": [], "sand": [], "wild": []}
	var cell_pt := func(c: Vector2i) -> Vector3:
		return pt(c.x + 0.5, c.y + 0.5, float(ys[c]))
	for c: Vector2i in looks:
		var lk: String = looks[c]
		if lk in WATER_LOOKS or lk in ["hole", "shiftsand"]:
			continue
		pools.open.append(cell_pt.call(c))
		if _in_wild(Vector2(c.x + 0.5, c.y + 0.5)):
			pools.wild.append(cell_pt.call(c))
		if lk == "grass" or lk == "snow":
			pools.grass.append(cell_pt.call(c))
		if lk in SAND_LOOKS:
			pools.sand.append(cell_pt.call(c))
		if lk in ROCK_LOOKS:
			pools.rocks.append(cell_pt.call(c))
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if looks.get(c + d, "") in WATER_LOOKS:
				pools.shore.append(cell_pt.call(c))
				break
	for pr in plan.get("props", []):
		var a: Array = pr["at"] if pr.has("at") else [(float(pr["rect"][0]) + float(pr["rect"][2])) * 0.5, (float(pr["rect"][1]) + float(pr["rect"][3])) * 0.5]
		var at := pt(float(a[0]), float(a[1]), float(pr.get("y", 0.0)))
		match String(pr["kind"]):
			"bed", "crop", "fruit_tree":
				pools.beds.append(at + Vector3.UP * 0.3)
			"lamp", "lantern":
				pools.lamps.append(at)
			"boulder", "stone", "crystal":
				pools.rocks.append(at + Vector3.UP * 0.6)
	var placed := {}
	for e: Array in FAUNA[region] + (WILD_FAUNA if not pools.wild.is_empty() else []):
		var pool: Array = pools[e[3]]
		if pool.is_empty():
			pool = pools.grass if e[3] == "beds" and not pools.grass.is_empty() else (pools.open if e[3] in ["rocks", "sand"] else [])
		if pool.is_empty():
			continue
		for k in int(e[1]):
			var anchor: Vector3 = pool[g.randi_range(0, pool.size() - 1)]
			var near: Array = []
			for p in pool:
				if Vector2((p as Vector3).x - anchor.x, (p as Vector3).z - anchor.z).length() < 7.0:
					near.append(p)
			var local := PackedVector3Array()
			for i in mini(near.size(), 24):
				local.append(near[g.randi_range(0, near.size() - 1)] - anchor)
			prop(PropSpec.Kind.FAUNA, anchor, {species = e[0], count = int(e[2]), spots = local})
			placed[e[0]] = placed.get(e[0], 0) + 1
			if OS.get_environment("FAUNA_AT") != "" and k == 0:
				print("FAUNA_AT %s %s %.1f,%.1f" % [me, e[0], -anchor.x, -anchor.z])  # (world: the level turned)
	print("market tactics %s fauna (%s): %s" % [me, region, placed])


# --- Set pieces (designed spots: plan features {kind: setpiece, design, rect, y}) ----------------

## Each set piece becomes ordinary plan entries before anything is built (and before the
## auto-dress, which then keeps clear of it): ground patches, fences and low walls, props and
## features the builder already draws, plus a few small props of their own (crops, a shed, a
## coop, a woodpile...). The loose props already standing in its rect (trees, beds, benches,
## lamps, crates...) are dropped - the set piece replaces them. Designs (user, 2026-12-04, one
## per town map): market (plaza), allotments (green), yards (lanes), landing (riverside),
## orchard (hillside), grain_yard (mill), pottery (kiln). Rects in plan metres; the camera
## looks from the south, so tall things go to the north side.
const LOOSE := ["tree", "bed", "bench", "lamp", "crate", "barrel", "sack", "pot"]


func _expand_setpieces(p: Dictionary, m: String) -> void:
	if p.get("_setpieces", false):
		return
	p["_setpieces"] = true
	var g := RandomNumberGenerator.new()
	g.seed = hash(m + "setpiece")
	for f in p.get("features", []).duplicate():
		if String(f.get("kind", "")) != "setpiece":
			continue
		var r: Array = f["rect"]
		var x0 := float(r[0])
		var z0 := float(r[1])
		var x1 := float(r[2])
		var z1 := float(r[3])
		var y := float(f.get("y", 0.0))
		p["props"] = p["props"].filter(func(pr):
			if not String(pr["kind"]) in LOOSE:
				return true
			var a: Array = pr["at"] if pr.has("at") else [(float(pr["rect"][0]) + float(pr["rect"][2])) * 0.5, (float(pr["rect"][1]) + float(pr["rect"][3])) * 0.5]
			return not (float(a[0]) >= x0 and float(a[0]) <= x1 and float(a[1]) >= z0 and float(a[1]) <= z1))
		var props: Array = p["props"]
		var feats: Array = p["features"]
		var walls: Array = p["walls"]
		var ground: Array = p["ground"]
		var at := func(kind: String, x: float, z: float, extra: Dictionary) -> void:
			var e := {"kind": kind, "at": [x, z], "y": y, "setpiece": true}
			e.merge(extra)
			props.append(e)
		var rect := func(kind: String, a: Array, extra: Dictionary) -> void:
			var e := {"kind": kind, "rect": a, "y": y, "setpiece": true}
			e.merge(extra)
			props.append(e)
		var fence := func(a: Array, h: float, wall_look: String) -> void:
			walls.append({"rect": a, "y0": y, "h": h, "look": wall_look})
		var cx := (x0 + x1) * 0.5
		var cz := (z0 + z1) * 0.5
		match String(f["design"]):
			"market":
				# stalls in a horseshoe open to the south round a fountain; carts, crates, sacks
				feats.append({"kind": "fountain", "at": [cx, cz + 0.8], "y": y, "r": 1.4})
				for sx: float in [-4.6, -1.5, 1.6]:
					rect.call("stall", [cx + sx, z0 + 0.4, cx + sx + 3.0, z0 + 1.8], {})
				rect.call("stall", [x0 + 0.2, cz - 0.6, x0 + 1.6, cz + 2.4], {})
				rect.call("stall", [x1 - 1.6, cz - 0.6, x1 - 0.2, cz + 2.4], {})
				rect.call("cart", [x0 + 0.3, z1 - 1.6, x0 + 2.5, z1 - 0.3], {})
				rect.call("cart", [x1 - 2.5, z1 - 1.6, x1 - 0.3, z1 - 0.3], {})
				for e: Array in [["crate", x0 + 1.0, z0 + 2.7], ["crate", x0 + 1.7, z0 + 2.4], ["barrel", x1 - 1.0, z0 + 2.6],
						["sack", cx - 2.6, z0 + 2.4], ["sack", cx + 2.9, z0 + 2.5], ["barrel", x0 + 0.9, z1 - 2.4], ["crate", x1 - 0.9, z1 - 2.3]]:
					at.call(e[0], e[1], e[2], {})
			"allotments":
				# fenced vegetable beds (dirt strips, crops in rows), a tool shed and water butt in
				# the north-east corner, a scarecrow on the middle path; gates south and east
				var gate := cx
				fence.call([x0, z0, x1, z0 + 0.1], 0.9, "fence")
				fence.call([x0, z0, x0 + 0.1, z1], 0.9, "fence")
				fence.call([x1 - 0.1, z0, x1, cz - 0.8], 0.9, "fence")
				fence.call([x1 - 0.1, cz + 0.8, x1, z1], 0.9, "fence")
				fence.call([x0, z1 - 0.1, gate - 0.9, z1], 0.9, "fence")
				fence.call([gate + 0.9, z1 - 0.1, x1, z1], 0.9, "fence")
				var crops := ["cabbage", "canes", "leeks"]
				var beds := []
				for bz in [z0 + 1.0, z0 + 4.0, z0 + 7.0]:
					beds.append([x0 + 1.0, bz, gate - 1.0, bz + 2.0])
					if bz > z0 + 1.5:
						beds.append([gate + 1.0, bz, x1 - 1.0, bz + 2.0])
				for i in beds.size():
					var b: Array = beds[i]
					ground.append({"rect": b, "y": y, "look": "dirt"})
					var crop: String = crops[(i + g.randi_range(0, 2)) % crops.size()]
					var n := int((float(b[2]) - float(b[0])) / 0.8)
					for row in 2:
						for k in n:
							at.call("crop", float(b[0]) + 0.4 + k * 0.8, float(b[1]) + 0.55 + row * 0.9, {"crop": crop})
				rect.call("shed", [x1 - 3.0, z0 + 0.6, x1 - 0.8, z0 + 2.4], {})
				at.call("butt", x1 - 3.6, z0 + 1.2, {})
				at.call("scarecrow", gate, z0 + 6.0, {})
			"yard":
				# a back yard: low stone walls north, west and east (a gap in the east one), a
				# washing line, a woodpile against the north wall, a hen coop, a chopping block
				fence.call([x0, z0, x1, z0 + 0.4], 1.1, "stone")
				fence.call([x0, z0, x0 + 0.4, z1], 1.1, "stone")
				fence.call([x1 - 0.4, z0, x1, cz - 0.6], 1.1, "stone")
				rect.call("line", [x0 + 1.0, cz + 0.6, x1 - 1.6, cz + 0.6], {})
				rect.call("woodpile", [x0 + 0.6, z0 + 0.5, x0 + 3.0, z0 + 1.3], {})
				rect.call("coop", [x1 - 2.4, z0 + 0.6, x1 - 0.6, z0 + 2.0], {})
				at.call("block", x0 + 3.6, z0 + 1.8, {})
				at.call("barrel", x0 + 0.9, z1 - 1.0, {})
				at.call("hen", x1 - 3.0, z0 + 2.6, {})
				at.call("hen", x1 - 2.2, z0 + 3.1, {})
				at.call("scrap", x0 + 1.0, cz + 0.2, {})
			"landing":
				# the river landing: a jetty out from the quay, two boats tied up, net racks drying,
				# fish crates and barrels on the stones, a mooring post at the jetty's root
				var root_x := float(f.get("bank", x1 - 6.0))
				var jz := cz
				feats.append({"kind": "jetty", "rect": [x0 + 1.0, jz - 0.8, root_x + 0.4, jz + 0.8], "y": y})
				feats.append({"kind": "boat", "at": [x0 + 3.2, jz - 2.0], "dir": "ew"})
				feats.append({"kind": "boat", "at": [x0 + 2.6, jz + 2.1], "dir": "ew"})
				at.call("rack", root_x + 2.0, z0 + 1.2, {})
				at.call("rack", root_x + 4.0, z0 + 1.2, {})
				at.call("crate", root_x + 1.4, z1 - 1.2, {})
				at.call("crate", root_x + 2.2, z1 - 0.9, {})
				at.call("barrel", root_x + 3.6, z1 - 1.1, {})
				at.call("bollard", root_x + 0.8, jz - 1.2, {})
				at.call("bollard", root_x + 0.8, jz + 1.2, {})
				at.call("basket", root_x + 1.6, jz + 2.0, {"fruit": "fish"})
			"orchard":
				# fruit trees in rows, ladders against two of them, baskets of apples at their feet,
				# windfalls in the grass, a bench at the terrace edge looking out over the town
				var cols := 3
				var rows := 2
				var k := 0
				for row in rows:
					for col in cols:
						var tx := x0 + (x1 - x0) * (col + 0.5) / cols + g.randf_range(-0.3, 0.3)
						var tz := z0 + 1.8 + row * 3.6 + g.randf_range(-0.3, 0.3)
						at.call("fruit_tree", tx, tz, {})
						if k in [1, 3]:
							at.call("lean_ladder", tx + 0.9, tz + 0.2, {})
						if k in [0, 1, 4]:
							at.call("basket", tx - 0.9, tz + 1.0, {"fruit": "apples"})
						for w in 2:
							at.call("windfall", tx + g.randf_range(-1.4, 1.4), tz + g.randf_range(0.4, 1.6), {})
						k += 1
				rect.call("bench", [cx - 1.0, z1 - 1.0, cx + 1.0, z1 - 0.5], {})
			"grain_yard":
				# beside the mill: a plank loading deck stacked with sacks, a cart of sacks, a spare
				# millstone leaning on the deck and one lying flat, barrels
				rect.call("deck", [x0 + 0.5, z0 + 0.5, x0 + 4.5, z0 + 2.5], {"h": 0.3})
				for i in 5:
					at.call("sack", x0 + 1.0 + i * 0.75, z0 + 1.2 + (i % 2) * 0.6, {"on": 0.3})
				at.call("sack", x0 + 1.4, z0 + 1.5, {"on": 0.75})
				at.call("sack", x0 + 2.6, z0 + 1.5, {"on": 0.75})
				rect.call("cart", [x1 - 3.0, z0 + 1.0, x1 - 0.6, z0 + 2.4], {"load": "sacks"})
				at.call("millstone", x0 + 5.2, z0 + 1.0, {"upright": true})
				at.call("millstone", x0 + 2.0, z1 - 1.6, {})
				at.call("barrel", x1 - 1.0, z1 - 1.2, {})
				at.call("barrel", x1 - 1.7, z1 - 0.8, {})
				at.call("sack", x1 - 2.6, z1 - 1.0, {})
			"pottery":
				# the potter's yard: drying racks of pots, a clay pit, a wheel, a stacked woodpile
				# for the kiln, pots in a row on the ground, a heap of broken shards
				rect.call("rack", [x0 + 0.8, z0 + 0.8, x0 + 4.6, z0 + 0.8], {})
				rect.call("rack", [x0 + 0.8, z0 + 2.8, x0 + 4.6, z0 + 2.8], {})
				ground.append({"rect": [x1 - 3.0, z0 + 0.0, x1 - 0.0, z0 + 2.0], "y": y, "look": "dirt"})
				rect.call("clay", [x1 - 2.8, z0 + 0.3, x1 - 0.4, z0 + 1.7], {})
				at.call("wheel", x1 - 1.6, z0 + 3.4, {})
				rect.call("woodpile", [x1 - 3.0, z1 - 1.2, x1 - 0.4, z1 - 0.4], {})
				for i in 5:
					at.call("pot", x0 + 1.0 + i * 0.7, z1 - 1.4, {})
				at.call("shards", x0 + 5.6, z1 - 1.2, {})


func _auto_dress(p: Dictionary, m: String) -> void:
	if p.get("_dressed", false):
		return
	p["_dressed"] = true
	var g := RandomNumberGenerator.new()
	g.seed = hash(m + "dress")
	var w := int(p["size"][0])
	var h := int(p["size"][1])
	var hx := w * 0.5
	var hz := h * 0.5
	var looks := {}
	var ys := {}
	for gr in p["ground"]:
		if gr.get("beyond", false):
			continue
		var r: Array = gr["rect"]
		for x in range(int(floor(r[0])), int(ceil(r[2]))):
			for z in range(int(floor(r[1])), int(ceil(r[3]))):
				looks[Vector2i(x, z)] = String(gr["look"])
				ys[Vector2i(x, z)] = float(gr["y"])
	var busy := {}
	var block := func(r: Rect2) -> void:
		for x in range(int(floor(r.position.x)), int(ceil(r.end.x))):
			for z in range(int(floor(r.position.y)), int(ceil(r.end.y))):
				busy[Vector2i(x, z)] = true
	var rect_of := func(a: Array) -> Rect2:
		return Rect2(float(a[0]), float(a[1]), float(a[2]) - float(a[0]), float(a[3]) - float(a[1]))
	for hs in p["houses"]:
		var r: Rect2 = rect_of.call(hs["rect"])
		block.call(r.grow(1.2))
		block.call(Rect2(r.position.x, r.end.y, r.size.x, 3.0))  # (its front)
	for wl in p["walls"]:
		block.call((rect_of.call(wl["rect"]) as Rect2).grow(0.8))
	for st in p["steps"]:
		block.call((rect_of.call(st["rect"]) as Rect2).grow(1.5))
	var lamps: Array[Vector2] = []
	for pr in p["props"]:
		var at := Vector2.ZERO
		if pr.has("rect"):
			var r: Rect2 = rect_of.call(pr["rect"])
			block.call(r.grow(1.0))
			at = r.get_center()
		else:
			at = Vector2(float(pr["at"][0]), float(pr["at"][1]))
			block.call(Rect2(at - Vector2(1.2, 1.2), Vector2(2.4, 2.4)))
		if String(pr["kind"]) == "lamp":
			lamps.append(at)
	for f in p["features"]:
		if f.has("rect"):
			block.call((rect_of.call(f["rect"]) as Rect2).grow(1.5))
		if f.has("at"):
			var rad := float(f.get("r", 3.0)) + 2.0
			if f.has("radii"):
				rad = float((f["radii"] as Array).max()) + 2.0
			var at := Vector2(float(f["at"][0]), float(f["at"][1]))
			block.call(Rect2(at - Vector2(rad, rad), Vector2(rad, rad) * 2.0))
	for e in p["exits"]:
		var at := Vector2(float(e["at"][0]), float(e["at"][1]))
		var inward := -Vector2(signf(at.x), 0.0) if absf(at.x) >= hx - 0.5 else -Vector2(0.0, signf(at.y))
		for k in 12:
			var c := at + inward * float(k)
			block.call(Rect2(c - Vector2(2.5, 2.5), Vector2(5, 5)))
	var sp := Vector2(float(p["spawn"][0]), float(p["spawn"][1]))
	block.call(Rect2(sp - Vector2(2, 2), Vector2(4, 4)))
	var ok := func(c: Vector2i, need: int) -> bool:
		# (free, on the map, its look known, not water, the same height all round - no terrace edge)
		if not looks.has(c) or looks[c] == "water" or absf(c.x + 0.5) > hx - 1.0 or absf(c.y + 0.5) > hz - 1.0:
			return false
		for dx in range(-need, need + 1):
			for dz in range(-need, need + 1):
				var q := c + Vector2i(dx, dz)
				if busy.has(q) or not ys.has(q) or ys[q] != ys[c] or looks[q] == "water":
					return false
		return true
	var add := func(kind: String, c: Vector2, extra: Dictionary) -> void:
		var pr := {"kind": kind, "y": ys.get(Vector2i(floori(c.x), floori(c.y)), 0.0), "auto": true}
		if extra.has("rect"):
			pr["rect"] = extra["rect"]
		else:
			pr["at"] = [snappedf(c.x, 0.1), snappedf(c.y, 0.1)]
		(p["props"] as Array).append(pr)
		block.call(Rect2(c - Vector2(1.0, 1.0), Vector2(2.0, 2.0)))
	var cells := looks.keys()
	cells.sort()
	var n := {lamp = 0, bench = 0, tree = 0, bed = 0, clutter = 0}
	# (caps by area - the triangle budget: a flower bed is ~190 triangles)
	var area := float(w * h)
	var cap_lamp := int(area / 360.0)
	var cap_bench := int(area / 700.0)
	var cap_tree := int(area / 260.0)
	var cap_bed := int(area / 500.0)
	# lamps: road cells at a road's edge, 9 m from any other lamp
	for c: Vector2i in cells:
		if not String(looks[c]) in ROADS or not ok.call(c, 0):
			continue
		var edge := false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if looks.has(c + d) and not String(looks[c + d]) in ROADS:
				edge = true
		var at := Vector2(c) + Vector2(0.5, 0.5)
		var far := true
		for l in lamps:
			if l.distance_to(at) < 9.0:
				far = false
				break
		# (an all-paved square has no edges: a lamp now and then out in the open)
		if far and n.lamp < cap_lamp and ((edge and g.randf() < 0.6) or (not edge and ok.call(c, 1) and g.randf() < 0.04)):
			add.call("lamp", at, {})
			lamps.append(at)
			n.lamp += 1
	# by each house: a flower bed at one side, pots by the door, yard clutter at a corner
	for hs in p["houses"]:
		var r: Rect2 = rect_of.call(hs["rect"])
		var side := 1.0 if g.randf() < 0.5 else -1.0
		var bed := Vector2(r.end.x + 1.4 if side > 0 else r.position.x - 1.4, r.end.y - 1.0)
		var bc := Vector2i(floori(bed.x), floori(bed.y))
		busy.erase(bc)
		if n.bed < cap_bed and looks.has(bc) and looks[bc] != "water" and ys.get(bc, -99.0) == float(hs.get("base_y", 0)):
			add.call("bed", bed, {})
			n.bed += 1
		if g.randf() < 0.5:
			var corner := Vector2(r.position.x - 1.3 if side > 0 else r.end.x + 1.3, r.end.y + 0.4)
			var cc := Vector2i(floori(corner.x), floori(corner.y))
			if looks.has(cc) and looks[cc] != "water" and ys.get(cc, -99.0) == float(hs.get("base_y", 0)):
				var kinds := ["crate", "barrel", "sack"]
				for k in g.randi_range(2, 3):
					# (now and then a heap of dead-machine scrap among them: the junk that creeps
					# back where nobody tends - references/story/made_and_living.md)
					var kind: String = "scrap" if k == 0 and g.randf() < 0.3 else kinds[g.randi() % 3]
					add.call(kind, corner + Vector2(g.randf_range(-0.6, 0.6), float(k) * 0.8 - 0.8), {})
				n.clutter += 1
		elif g.randf() < 0.3:
			# (spent injection vials dropped by a back corner: the collectors' grafts - their
			# dregs still green)
			var back := Vector2(r.position.x - 1.0 if side > 0 else r.end.x + 1.0, r.position.y + 0.6)
			var vc := Vector2i(floori(back.x), floori(back.y))
			if looks.has(vc) and looks[vc] != "water" and ys.get(vc, -99.0) == float(hs.get("base_y", 0)):
				add.call("vials", back, {})
	# benches in the open (3 m clear all round), 12 m apart; trees along the north / side edges;
	# flower beds over open grass
	var benches: Array[Vector2] = []
	var trees: Array[Vector2] = []
	var beds: Array[Vector2] = []
	for c: Vector2i in cells:
		var at := Vector2(c) + Vector2(0.5, 0.5)
		var lk := String(looks[c])
		var band := at.y < -hz + 6.0 or absf(at.x) > hx - 6.0
		if band and lk == "grass" and ok.call(c, 1):
			var clear := true
			for t in trees:
				if t.distance_to(at) < 6.0:
					clear = false
					break
			if clear and n.tree < cap_tree and g.randf() < 0.3:
				add.call("tree", at, {})
				trees.append(at)
				n.tree += 1
				continue
		if lk in ["cobble", "flagstone"] and ok.call(c, 3):
			var clear := true
			for b in benches:
				if b.distance_to(at) < 16.0:
					clear = false
					break
			if clear and n.bench < cap_bench and g.randf() < 0.3:
				add.call("bench", at, {rect = [at.x - 1.0, at.y - 0.3, at.x + 1.0, at.y + 0.3]})
				benches.append(at)
				n.bench += 1
				continue
		if lk == "grass" and not band and ok.call(c, 3):
			var clear := true
			for b in beds:
				if b.distance_to(at) < 14.0:
					clear = false
					break
			if clear and n.bed < cap_bed and g.randf() < 0.25:
				add.call("bed", at, {})
				beds.append(at)
				n.bed += 1
	if m == me or me == "":
		print("market tactics %s auto-dressed: %s" % [m, n])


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
	var hull := look("wood/planks_horizontal", 0.0, 0.0, 0.0, Color(0.75, 0.58, 0.42))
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
		box("gateway", c - board + Vector3(0, post_h - 0.6, 0), c + board + Vector3(0, post_h - 0.18, 0), look("wood/planks_horizontal", 0, 0, 0, Color(0.6, 0.45, 0.32)), LevelBrush.BakeMode.VISUAL_ONLY)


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
			# (inside the map: only on open grass, nothing built there, not in the wild)
			if _occupied(p) or _in_wild(p, 2.5):  # (trees kept back: they'd hide it)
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
		if not clear or _chasms().any(func(ch: Rect2) -> bool: return ch.grow(2.0).has_point(p)):
			continue  # (nor over a fog gorge's chasm)
		var ts := PixelSurface.new()
		ts.tree = true
		var hgt := rr.randf_range(4.0, 6.2)
		if me in FOREST:
			# (the old forest: taller, a deeper green)
			hgt = rr.randf_range(5.0, 7.6)
			ts.color = Color(0.7, 0.9, 0.7) * rr.randf_range(0.9, 1.05)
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


## The street lamp's swan neck: its glass capsule this far out from the post (+x).
const LAMP_REACH := 0.5


## The lamps' light at night (the room's lamp lights).
func _lamp_lights() -> void:
	var lamps := PackedVector4Array()
	var cols := PackedColorArray()
	for p in plan.get("props", []):
		if not String(p["kind"]) in ["lamp", "lantern"]:
			continue
		var c := pt(float(p["at"][0]), float(p["at"][1]), float(p.get("y", 0.0))) + (Vector3(LAMP_REACH, 2.28, 0) if String(p["kind"]) == "lamp" else Vector3(0, 2.35, 0))
		lamps.append(Vector4(-c.x, c.y, -c.z, 5.5))  # (turned with the level)
		cols.append(Color(1.0, 0.72, 0.38, 0.9))
	for f in plan.get("features", []):
		if String(f["kind"]) == "campfire":
			var cf := pt(float(f["at"][0]), float(f["at"][1]), float(f.get("y", 0.0)) + 0.5)
			lamps.append(Vector4(-cf.x, cf.y, -cf.z, 4.5))
			cols.append(Color(1.0, 0.55, 0.22, 1.0))
			continue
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
		if nb == "" or (me in TOWN) != (nb in TOWN) or me in DESERT or me in BAY or nb in BAY or me in SNOW or nb in SNOW or me in FOREST or nb in FOREST or me in FOG or nb in FOG:
			continue
		var h := 1.1
		for sd: float in [-1.0, 1.0]:
			var a := c + side * sd * (LANE_W * 0.5) + Vector3(0, -0.5, 0)
			var b := a + side * sd * 0.5 + out * _gap(me, nb) + Vector3(0, h + 0.5, 0)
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
	var g := _gap(me, to)
	var p: Vector2 = Vector2(c.x + out.x * g, c.z + out.z * g) + _lay(me) - _lay(to)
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
			var lc: Vector2 = Vector2(c.x, c.z) + _lay(m)
			var reach := _gap(m, nb) if nb != "" else 60.0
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
		var mr := Rect2(_lay(m) - sz * 0.5, sz)
		r = mr if first else r.merge(mr)
		first = false
	return r.grow(TOWN_GAP * 0.5 - 0.45)  # (across the lanes' middle)


## The town wall: one crenellated ring round the whole town (_town), in this map's frame, the
## part near this map built; a gate where an exit goes out through it (the plaza's east gate,
## the ways round to the other maps), with towers either side.
func _town_walls() -> void:
	var stone := look("rock/stone_wall_stacked", 0.4, 0.05, 0.0, Color(0.95, 0.94, 0.92))
	var coping := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.12, 1.1, 1.04))
	var t := 0.9
	var tr := _town()
	tr.position -= _lay(me)
	var sz := _size()
	var reach := Vector2(sz.x * 0.5 + MARGIN, sz.y * 0.5 + MARGIN)
	# gates: where a lane crosses the wall (any map's - _wall_lanes), in this map's frame:
	# [the edge's outward it crosses, along the edge, from, to]
	var gates := []
	var lm: Vector2 = _lay(me)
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
			# (on the camera's side - where _clear_south takes anything over 1.5 m - the wall is
			# built low: cleared, its body went and the coping and merlons floated 3 m up over
			# nothing - a see-through wall)
			var zl := minf(lo.z, hi.z)
			if not gate and zl > _size().y * 0.5 - 0.25 and zl < _size().y * 0.5 + SOUTH_CLEAR:
				hi.y = lo.y + 1.6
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
	if me in DESERT:
		_desert_outskirts()
		return
	if me in BAY:
		_bay_outskirts()
		return
	if me in SNOW:
		_snow_outskirts()
		return
	if me in FOREST:
		_forest_outskirts()
		return
	var grass := look("grass/grass_meadow_px", 0.0, 0.0, 0.0, Color(0.78, 0.92, 0.62))
	var road := look("ground/brown_earth_2_px", 0.1, 0.0, 0.0, Color(1.05, 0.98, 0.9))
	var sz := _size()
	var x0 := -sz.x * 0.5 - MARGIN
	var x1 := sz.x * 0.5 + MARGIN
	var z0 := -sz.y * 0.5 - MARGIN
	var z1 := sz.y * 0.5 + MARGIN
	var far := 40.0
	for pr in _ring_cells():
		_flat("outskirts", pr, Y0, grass)
	var tr := _town()
	tr.position -= _lay(me)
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
		if tr.grow(3.0).has_point(p) or _near_map_or_road(p) or _chasms().any(func(ch: Rect2) -> bool: return ch.grow(2.0).has_point(p)):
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
		var o2: Vector2 = _lay(m2) - _lay(me)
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
		var o: Vector2 = _lay(m2) - _lay(me)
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
			if past > _gap(me, m2) + (PREVIEW if (me in TOWN) == (m2 in TOWN) else PREVIEW_WALL):
				continue
			# (inside this map: a neighbour's piece reaching in over the play space)
			if past < 0.5:
				continue
			# (nor hanging over a fog gorge's chasm)
			if _chasms().any(func(ch: Rect2) -> bool: return ch.has_point(Vector2(c.x, c.z))):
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
	# (the title card: the map's own name - "Snow Ruins 2: The Snowfield (the terraces)" -> "The
	# Snowfield"; the plan's long title overflowed the card)
	var title := String(plan["title"]).replace(" (tactics)", "")
	if title.contains(": "):
		title = title.get_slice(": ", 1)
	if title.contains(" ("):
		title = title.get_slice(" (", 0)
	var out := PackedStringArray()
	for l in src.split("\n"):
		if l.contains("tactics_level.res"):
			l = l.replace("res://zones/tactics/tactics_level.res", "%s/%s_level.res" % [dir_of(m), m])
		elif l.begins_with("[node name=\"Tactics\""):
			l = l.replace("Tactics", "MarketTactics" + m.capitalize())
		elif l.begins_with("zone_id"):
			l = ("zone_id = &\"desert_%s\"" if m in DESERT else ("zone_id = &\"bay_%s\"" if m in BAY else ("zone_id = &\"snow_%s\"" if m in SNOW else ("zone_id = &\"forest_%s\"" if m in FOREST else ("zone_id = &\"%s\"" if m in FOG else "zone_id = &\"market_tactics_%s\""))))) % m
		elif l.begins_with("display_name"):
			l = "display_name = \"%s\"" % title
		elif l.begins_with("pixel_view_height"):
			l = "pixel_view_height = %s" % VIEW
			if _out_area > 0.0:
				l += "\nhorizon_ground = %s" % snappedf(_out_y / _out_area, 0.01)
			if m in SNOW:
				l += "\nhorizon_bend = %s" % SNOW_BEND
			if plan.has("camera"):
				# (the plan's own camera: a side-on map faces it square - Zone's pixel overrides)
				var cam: Dictionary = plan["camera"]
				l += "\npixel_yaw = %s\npixel_turns = %s\npixel_pitch = %s" % [float(cam.get("yaw", -1)), str(bool(cam.get("turns", true))).to_lower(),
					float(cam.get("pitch", 0))]
				l += "\npixel_look_up = %s" % float(cam.get("look_up", 0))
			var spores := 0.0
			for ft in plan.get("features", []):
				if ft.get("kind", "") == "wild":
					spores = maxf(spores, float(ft.get("spores", 0.6)))
			if spores > 0.0:
				l += "\nspores = %s" % spores  # (the wild's breath: SporeAir)
			for ft in plan.get("features", []):
				if ft.get("kind", "") == "monument":
					# (the McQuarrie study: arriving, the camera looks out at the monument first)
					l += "\nvista_time = 4.5"
					break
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
		# Local -Z out of the zone (Passage): basis.z points back in, from the edge towards the
		# map's middle. The scene's Transform3D lists the basis by rows. (It was written by
		# columns with the out direction flipped to make up for it: right for the east / west
		# passages, whose transposed basis is the opposite turn, but the north / south ones - a
		# transpose of 0 or 180 degrees changes nothing - faced into their maps, the trigger in
		# the road just inside the gate.)
		# (facing: the edge the exit is on - _exit_frame's out, turned with the level. It was
		# guessed from where the exit sits, |x| against |z|: on the wide spread maps an exit far
		# along its south edge - the mill's - came out facing east or west, its trigger beside the
		# road, and going back through it did nothing)
		var ob := o.normalized()
		var bz := -ob
		var bx := Vector3.UP.cross(bz).normalized()
		var by := Vector3.UP
		nodes += "\n[node name=\"To%s\" type=\"Node3D\" parent=\".\"]\ntransform = Transform3D(%f, %f, %f, %f, %f, %f, %f, %f, %f, %f, %f, %f)\nscript = ExtResource(\"9_pass\")\ntarget_zone = \"%s/%s.tscn\"\ntarget_spawn = &\"from_%s\"\nspawn_id = &\"from_%s\"\nwidth = %s\nheight = 3.0\ndepth = %f\nfade_enabled = false\ntrigger_start = 0.45\n" % [
			to.capitalize(), bx.x, by.x, bz.x, bx.y, by.y, bz.y, bx.z, by.z, bz.z, c.x, c.y, c.z, dir_of(to), to, m, to, LANE_W, _gap(m, to)]
	if m in SNOW:
		# (the aurora behind the bent horizon)
		text = text.replace("[ext_resource type=\"Script\" path=\"res://game/world/passage.gd\"",
			"[ext_resource type=\"Script\" path=\"res://game/sky/aurora_backdrop.gd\" id=\"9_aur\"]\n[ext_resource type=\"Script\" path=\"res://game/world/passage.gd\"")
		nodes += "\n[node name=\"Aurora\" type=\"Node3D\" parent=\".\"]\nscript = ExtResource(\"9_aur\")\n"
	if not _wild_puffs.is_empty() or not _wild_dust.is_empty():
		# (the wild's live bits: puffballs bursting into spores when brushed, dust banks)
		text = text.replace("[ext_resource type=\"Script\" path=\"res://game/world/passage.gd\"",
			"[ext_resource type=\"Script\" path=\"res://game/world/wild_fx.gd\" id=\"9_wfx\"]\n[ext_resource type=\"Script\" path=\"res://game/world/passage.gd\"")
		var turned := func(a: PackedVector4Array) -> String:
			var parts := PackedStringArray()
			for v in a:
				parts.append("%.3f, %.3f, %.3f, %.3f" % [-v.x, v.y, -v.z, v.w])  # (the level turned)
			return "PackedVector4Array(%s)" % ", ".join(parts)
		nodes += "\n[node name=\"WildFx\" type=\"Node3D\" parent=\".\"]\nscript = ExtResource(\"9_wfx\")\npuffs = %s\ndust = %s\n" % [turned.call(_wild_puffs), turned.call(_wild_dust)]
	var view := Rect2(-_size().x * 0.5 - MARGIN - 30.0, -_size().y * 0.5 - MARGIN - 30.0, _size().x + MARGIN * 2.0 + 60.0, _size().y + MARGIN * 2.0 + 60.0)
	var seen: Array[Rect2] = []
	var fog := {}
	for ch: Rect2 in _chasms():
		var cl := ch.intersection(view)
		if cl.has_area():
			seen.append(cl)
	for m2 in FOG:
		if plans.has(m2) and plans[m2] is Dictionary and plans[m2].has("fog"):
			fog = plans[m2]["fog"]
			break
	if not seen.is_empty():
		# (the fog sea over the gorges in view - this map's own or a neighbour's: rects turned
		# with the level, heights in level space)
		text = text.replace("[ext_resource type=\"Script\" path=\"res://game/world/passage.gd\"",
			"[ext_resource type=\"Script\" path=\"res://game/world/fog_sea.gd\" id=\"9_fog\"]\n[ext_resource type=\"Script\" path=\"res://game/world/passage.gd\"")
		var parts := PackedStringArray()
		for ch in seen:
			var a := pt(ch.position.x, ch.position.y, 0.0)
			var b := pt(ch.end.x, ch.end.y, 0.0)
			parts.append("%.3f, %.3f, %.3f, %.3f" % [-b.x, -b.z, -a.x, -a.z])
		var fc: Array = fog.get("color", [0.86, 0.87, 0.85])
		nodes += "\n[node name=\"FogSea\" type=\"Node3D\" parent=\".\"]\nscript = ExtResource(\"9_fog\")\nrects = PackedVector4Array(%s)\ntop = %s\nbase = %s\ncolor = Color(%s, %s, %s, 1)\n" % [
			", ".join(parts), float(fog["top"]) + Y0, float(fog["base"]) + Y0, fc[0], fc[1], fc[2]]
	text = text.rstrip("\n") + "\n" + nodes
	var f := FileAccess.open("%s/%s.tscn" % [dir_of(m), m], FileAccess.WRITE)
	f.store_string(text)
	f.close()


# --- The desert ------------------------------------------------------------------------------

## The desert's tile looks: hardpan (DIRT), cracked clay, sandstone (ROCK, its cliffs banded),
## the deadly sand (DUNE: pale ripples) and the flowing sand (FLOW: a warmer run), sandstone
## paving (STONE), reeds at the water (GRASS: the room's tufts), a sand bed (SAND).
func _desert_looks(looks: Array[PixelSurface]) -> void:
	looks.resize(TileTerrain.Kind.FLOW + 1)
	var hard := look("ground/dirt_ground_px", 0.0, 0.0, 0.0, Color(0.92, 0.8, 0.68))
	hard.grime = 0.3
	looks[DI] = hard
	var clay := look("ground/brown_earth_1_px", 0.0, 0.0, 0.0, Color(1.12, 0.86, 0.72))
	looks[TileTerrain.Kind.CLAY] = clay
	var rock := look("rock/sandstone_2", 0.0, 0.05, 0.0, Color(1.1, 0.84, 0.74))
	rock.grime = 0.45
	rock.wall_blend = 0.4
	looks[TileTerrain.Kind.ROCK] = rock
	looks[TileTerrain.Kind.DUNE] = look("ground/sand_ripples_px", 0.0, 0.0, 0.0, Color(1.38, 1.3, 1.12))
	looks[TileTerrain.Kind.FLOW] = look("ground/sand_ripples_px", 0.0, 0.0, 0.0, Color(1.3, 1.04, 0.8))
	var pave := look("ground/stone_blocks_sandstone", 0.0, 0.0, 0.0, Color(1.1, 1.0, 0.92))
	pave.grime = 0.5
	looks[ST] = pave
	var reeds := look("rock/sandstone_1", 0.0, 0.0, 0.0, Color(1.0, 0.9, 0.8))
	reeds.cap = true
	reeds.cap_depth = 0.3
	reeds.moss = 0.2
	looks[G] = reeds
	looks[SA] = look("ground/sand_2_px", 0.0, 0.0, 0.0, Color(0.9, 0.82, 0.7))


## An adobe house: rounded-off walls in limewashed mud, a flat roof behind a parapet with
## roof beams poking out, small deep windows, a door (`side`); `dome`: one storey under a dome;
## two storeys: the upper set back on the door side, stairs up the outside to its roof.
func _adobe(lo: Vector3, hi: Vector3, side: String, door: Array, storeys: int, dome: bool) -> void:
	var tint: Color = [Color(1.18, 1.0, 0.82), Color(1.12, 0.94, 0.8), Color(1.2, 1.04, 0.88)][_house_n % 3]
	var mud := look("rock/travertine", 0.0, 0.05, 0.0, tint)
	mud.grime = 0.6
	var trim := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.55, 0.4, 0.3))
	var cap := look("rock/travertine", 0.0, 0.0, 0.0, tint * 1.08)
	var storey := 2.4
	var top := lo.y + storey
	box("adobe", lo, Vector3(hi.x, top, hi.z), mud)
	# (parapet, beams out under it)
	_parapet(lo, Vector3(hi.x, top, hi.z), cap)
	var ns := side == "n" or side == "s"
	var n := int((hi.x - lo.x) / 1.2) if ns else int((hi.z - lo.z) / 1.2)
	for i in maxi(n, 1):
		var t := (i + 0.5) / maxi(n, 1)
		var by := top - 0.35
		if ns:
			var x := lerpf(lo.x, hi.x, t)
			var zf := hi.z if side == "s" else lo.z
			var o := 1.0 if side == "s" else -1.0
			box("adobe", Vector3(x - 0.06, by, zf), Vector3(x + 0.06, by + 0.12, zf + o * 0.35), trim, LevelBrush.BakeMode.VISUAL_ONLY)
		else:
			var z := lerpf(lo.z, hi.z, t)
			var xf := hi.x if side == "e" else lo.x
			var o := 1.0 if side == "e" else -1.0
			box("adobe", Vector3(xf, by, z - 0.06), Vector3(xf + o * 0.35, by + 0.12, z + 0.06), trim, LevelBrush.BakeMode.VISUAL_ONLY)
	if dome:
		var c := Vector3((lo.x + hi.x) * 0.5, top, (lo.z + hi.z) * 0.5)
		var r := minf(hi.x - lo.x, hi.z - lo.z) * 0.42
		var dm := look("rock/travertine", 0.0, 0.0, 0.0, tint * 1.05)
		for k in 4:
			var t0 := float(k) / 4.0
			var rr := r * cos(t0 * PI * 0.5)
			place(BrushShapes.Shape.CYLINDER, Vector3(rr * 2.0, r * 0.26, rr * 2.0), c + Vector3(0, r * sin(t0 * PI * 0.5) * 0.95, 0), dm, 0.0, 10, "dome")
	elif storeys >= 2:
		# (the upper storey set back from the door side, the roof below it a terrace; stairs up)
		var ulo := lo
		var uhi := Vector3(hi.x, top + storey * 0.85, hi.z)
		var d := (hi.z - lo.z) * 0.45 if ns else (hi.x - lo.x) * 0.45
		match side:
			"s": uhi.z -= d
			"n": ulo.z += d
			"e": uhi.x -= d
			"w": ulo.x += d
		ulo.y = top
		box("adobe", ulo, uhi, mud)
		_parapet(ulo, uhi, cap)
		var dark := look("", 0.0, 0.0, 0.0, Color(0.08, 0.06, 0.05))
		# (its door onto the terrace, a window)
		var mid := Vector3((ulo.x + uhi.x) * 0.5, top, (ulo.z + uhi.z) * 0.5)
		match side:
			"s": box("door", Vector3(mid.x - 0.4, top, uhi.z - 0.1), Vector3(mid.x + 0.4, top + 1.7, uhi.z + 0.01), dark, LevelBrush.BakeMode.VISUAL_ONLY)
			"n": box("door", Vector3(mid.x - 0.4, top, ulo.z - 0.01), Vector3(mid.x + 0.4, top + 1.7, ulo.z + 0.1), dark, LevelBrush.BakeMode.VISUAL_ONLY)
			"e": box("door", Vector3(uhi.x - 0.1, top, mid.z - 0.4), Vector3(uhi.x + 0.01, top + 1.7, mid.z + 0.4), dark, LevelBrush.BakeMode.VISUAL_ONLY)
			"w": box("door", Vector3(ulo.x - 0.01, top, mid.z - 0.4), Vector3(ulo.x + 0.1, top + 1.7, mid.z + 0.4), dark, LevelBrush.BakeMode.VISUAL_ONLY)
		# outside stairs up the side wall (its +X side, or +Z for an east / west door), climbing to the door side
		var steps := look("rock/travertine", 0.0, 0.0, 0.0, tint * 0.95)
		if ns:
			var x0 := hi.x
			var o := 1.0 if side == "s" else -1.0
			var zfoot := (hi.z if side == "s" else lo.z) - o * ((hi.z - lo.z) - 0.2)
			var c := Vector3(x0 + 0.5, lo.y, (zfoot + (hi.z if side == "s" else lo.z)) * 0.5)
			place(BrushShapes.Shape.STAIRS, Vector3(1.0, storey, (hi.z - lo.z) - 0.2), c, steps, 0.0 if side == "n" else PI, 5, "adobe_stairs")
		else:
			var o := 1.0 if side == "e" else -1.0
			var c := Vector3((lo.x + hi.x) * 0.5, lo.y, hi.z + 0.5)
			place(BrushShapes.Shape.STAIRS, Vector3(1.0, storey, (hi.x - lo.x) - 0.2), c, steps, PI * 0.5 * o, 5, "adobe_stairs")
	_adobe_facade(lo, Vector3(hi.x, top, hi.z), side, door, trim)


func _parapet(lo: Vector3, hi: Vector3, s: PixelSurface) -> void:
	var t := 0.18
	var h := 0.35
	box("adobe", Vector3(lo.x - 0.05, hi.y, lo.z - 0.05), Vector3(hi.x + 0.05, hi.y + h, lo.z + t), s)
	box("adobe", Vector3(lo.x - 0.05, hi.y, hi.z - t), Vector3(hi.x + 0.05, hi.y + h, hi.z + 0.05), s)
	box("adobe", Vector3(lo.x - 0.05, hi.y, lo.z + t), Vector3(lo.x + t, hi.y + h, hi.z - t), s)
	box("adobe", Vector3(hi.x - t, hi.y, lo.z + t), Vector3(hi.x + 0.05, hi.y + h, hi.z - t), s)


## The adobe door (a dark arch-topped opening, a plank leaf, a striped awning over it) and
## small deep windows either side.
func _adobe_facade(lo: Vector3, hi: Vector3, side: String, door: Array, trim: PixelSurface) -> void:
	var dark := look("", 0.0, 0.0, 0.0, Color(0.08, 0.06, 0.05))
	var leaf := look("wood/wood_planks_8", 0.0, 0.0, 0.0, Color(0.62, 0.44, 0.3))
	var blue := look("wood/boards_weathered_blue", 0.0, 0.0, 0.0, Color(0.9, 1.0, 1.08))
	var ns := side == "n" or side == "s"
	var face := lo.z if side == "n" else (hi.z if side == "s" else (lo.x if side == "w" else hi.x))
	var out := -1.0 if side == "n" or side == "w" else 1.0
	var a0 := lo.x if ns else lo.z
	var a1 := hi.x if ns else hi.z
	var dpos := clampf(float(door[0]) if ns else float(door[1]), a0 + 0.7, a1 - 0.7)
	var on_face := func(a: float, b: float, y0: float, y1: float, inset: float, proud: float, s: PixelSurface) -> void:
		var f0 := face - out * inset
		var f1 := face + out * proud
		if ns:
			box("door", Vector3(a, y0, f0), Vector3(b, y1, f1), s, LevelBrush.BakeMode.VISUAL_ONLY)
		else:
			box("door", Vector3(f0, y0, a), Vector3(f1, y1, b), s, LevelBrush.BakeMode.VISUAL_ONLY)
	on_face.call(dpos - 0.45, dpos + 0.45, lo.y, lo.y + 1.9, 0.2, 0.01, dark)
	on_face.call(dpos - 0.3, dpos + 0.3, lo.y + 1.9, lo.y + 2.05, 0.2, 0.01, dark)
	on_face.call(dpos - 0.4, dpos + 0.4, lo.y, lo.y + 1.8, 0.16, 0.02, leaf)
	# (a striped awning on two poles over the door)
	var cloth := [look("fabric/parchment_1", 0, 0, 0, Color(0.95, 0.9, 0.8)), look("fabric/parchment_1", 0, 0, 0, Color(0.72, 0.28, 0.24))]
	for i in 4:
		var a := dpos - 1.0 + i * 0.5
		if ns:
			box("awning", Vector3(a, lo.y + 2.1, face), Vector3(a + 0.5, lo.y + 2.18, face + out * 1.1), cloth[i % 2], LevelBrush.BakeMode.VISUAL_ONLY)
		else:
			box("awning", Vector3(face, lo.y + 2.1, a), Vector3(face + out * 1.1, lo.y + 2.18, a + 0.5), cloth[i % 2], LevelBrush.BakeMode.VISUAL_ONLY)
	# (rain off the awning's front edge)
	if ns:
		_drip(Vector3(dpos, lo.y + 2.1, face + out * 1.1), 2.0, 2.1, 0.0 if out > 0.0 else PI)
	else:
		_drip(Vector3(face + out * 1.1, lo.y + 2.1, dpos), 2.0, 2.1, PI * 0.5 if out > 0.0 else -PI * 0.5)
	for sd in [-1.0, 1.0]:
		var pa: float = dpos + sd * 0.95
		var pf := face + out * 1.05
		if ns:
			box("awning", Vector3(pa - 0.04, lo.y, pf - 0.04), Vector3(pa + 0.04, lo.y + 2.1, pf + 0.04), trim)
		else:
			box("awning", Vector3(pf - 0.04, lo.y, pa - 0.04), Vector3(pf + 0.04, lo.y + 2.1, pa + 0.04), trim)
	for wx in [a0 + 0.6, a1 - 0.6]:
		if absf(wx - dpos) > 1.3:
			on_face.call(wx - 0.18, wx + 0.18, lo.y + 1.1, lo.y + 1.6, 0.2, 0.01, _lit_pane(dark, Vector3(wx, lo.y, face)))
			on_face.call(wx - 0.24, wx + 0.24, lo.y + 1.04, lo.y + 1.1, 0.0, 0.06, blue)


## Plants, rocks and small things of the desert, built from brushes: a date palm (a leaning
## ringed trunk and a crown of drooping fronds), a dead tree, a saguaro-style cactus, an agave,
## a boulder, bones, a clay jar.
func _desert_prop(kind: String, c: Vector3) -> void:
	match kind:
		"palm":
			var bark := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.72, 0.56, 0.42))
			var frond := look("grass/ground_cover_2", 0.0, 0.0, 0.0, Color(0.62, 0.82, 0.42))
			var h := rng.randf_range(3.6, 4.6)
			var lean := Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
			var segs := 5
			for i in segs:
				var t := float(i) / segs
				var p := c + lean * (t * t) + Vector3(0, h * t, 0)
				place(BrushShapes.Shape.CYLINDER, Vector3(0.34 - t * 0.08, h / segs + 0.02, 0.34 - t * 0.08), p, bark, 0.0, 6, "palm", LevelBrush.BakeMode.VISUAL_ONLY if i > 0 else LevelBrush.BakeMode.VISUAL_AND_COLLISION)
			var top := c + lean + Vector3(0, h, 0)
			for k in 7:
				var a := TAU * k / 7.0 + rng.randf_range(-0.2, 0.2)
				var dir := Vector3(cos(a), 0, sin(a))
				var droop := rng.randf_range(0.55, 0.85)
				var xf := Transform3D(Basis.looking_at(dir).rotated(dir.cross(Vector3.UP).normalized(), -droop), top + dir * 0.75 + Vector3(0, -0.2, 0))
				place_xf(BrushShapes.Shape.BLOCK, Vector3(0.38, 0.06, 1.6), xf, frond, 1, "palm")
		"deadtree":
			var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.5, 0.4, 0.36))
			var h := rng.randf_range(1.8, 2.6)
			place(BrushShapes.Shape.CYLINDER, Vector3(0.22, h, 0.22), c, wood, 0.0, 5, "deadtree")
			for k in 4:
				var a := TAU * k / 4.0 + rng.randf_range(-0.4, 0.4)
				var dir := Vector3(cos(a), 0, sin(a))
				var up := rng.randf_range(0.6, 1.0)
				var xf := Transform3D(Basis.looking_at((dir + Vector3(0, up, 0)).normalized()), c + Vector3(0, h * rng.randf_range(0.55, 0.9), 0) + (dir + Vector3(0, up, 0)).normalized() * 0.45)
				place_xf(BrushShapes.Shape.BLOCK, Vector3(0.08, 0.08, 0.9), xf, wood, 1, "deadtree")
		"cactus":
			var green := look("grass/ground_cover_2", 0.0, 0.0, 0.0, Color(0.55, 0.74, 0.46))
			var h := rng.randf_range(1.6, 2.4)
			place(BrushShapes.Shape.CYLINDER, Vector3(0.36, h, 0.36), c, green, 0.0, 8, "cactus")
			for sd in [-1.0, 1.0]:
				if rng.randf() < 0.8:
					var ay := h * rng.randf_range(0.35, 0.55)
					var ax := Vector3(sd * 0.45, 0, 0).rotated(Vector3.UP, rng.randf_range(0, TAU))
					place(BrushShapes.Shape.BLOCK, Vector3(0.45, 0.22, 0.22).abs(), c + Vector3(ax.x * 0.5, ay, ax.z * 0.5), green, atan2(-ax.z, ax.x), 1, "cactus", LevelBrush.BakeMode.VISUAL_ONLY)
					place(BrushShapes.Shape.CYLINDER, Vector3(0.24, h * 0.35, 0.24), c + ax + Vector3(0, ay, 0), green, 0.0, 6, "cactus", LevelBrush.BakeMode.VISUAL_ONLY)
		"agave":
			var leaf := look("grass/ground_cover_2", 0.0, 0.0, 0.0, Color(0.64, 0.78, 0.62))
			for k in 6:
				var a := TAU * k / 6.0 + rng.randf_range(-0.2, 0.2)
				var dir := Vector3(cos(a), 0, sin(a))
				var xf := Transform3D(Basis.looking_at((dir + Vector3(0, 1.3, 0)).normalized()), c + Vector3(0, 0.3, 0) + dir * 0.18)
				place_xf(BrushShapes.Shape.PYRAMID, Vector3(0.18, 0.08, 0.75), xf, leaf, 3, "agave")
		"boulder":
			var rock := look("rock/sandstone_2", 0.0, 0.05, 0.08, Color(1.08, 0.8, 0.7))
			var s := rng.randf_range(0.9, 1.5)
			place(BrushShapes.Shape.CYLINDER, Vector3(s * 1.3, s * 0.8, s), c, rock, rng.randf_range(0, TAU), 6, "boulder")
			place(BrushShapes.Shape.PYRAMID, Vector3(s * 1.1, s * 0.35, s * 0.85), c + Vector3(0, s * 0.8, 0), rock, rng.randf_range(0, TAU), 6, "boulder", LevelBrush.BakeMode.VISUAL_ONLY)
		"bones":
			var bone := look("", 0.0, 0.0, 0.0, Color(0.92, 0.88, 0.8))
			box("bones", c + Vector3(-0.5, 0, -0.06), c + Vector3(0.5, 0.08, 0.06), bone, LevelBrush.BakeMode.VISUAL_ONLY)
			for i in 4:
				var x := -0.36 + i * 0.24
				box("bones", c + Vector3(x - 0.03, 0, -0.3), c + Vector3(x + 0.03, 0.14, 0.3), bone, LevelBrush.BakeMode.VISUAL_ONLY)
			box("bones", c + Vector3(0.55, 0, -0.12), c + Vector3(0.85, 0.16, 0.12), bone, LevelBrush.BakeMode.VISUAL_ONLY)
		"jar":
			_pot(c)


## Desert set pieces: tents, cookfires, fallen arches and broken columns, rock spires, sand
## skiffs, the spring out of its cave, the edge sign, the temple gate, No climb boxes, ladders,
## the natural rock arch.
func _desert_feature(kind: String, f: Dictionary, c: Vector3, y: float) -> void:
	var sandstone := look("rock/sandstone_3", 0.1, 0.05, 0.0, Color(1.12, 0.96, 0.84))
	sandstone.grime = 0.5
	var r: Array = f.get("rect", [])
	var rc := Vector3.ZERO
	var rs := Vector2.ZERO
	if not r.is_empty():
		rc = pt((float(r[0]) + float(r[2])) * 0.5, (float(r[1]) + float(r[3])) * 0.5, y)
		rs = Vector2(absf(float(r[2]) - float(r[0])), absf(float(r[3]) - float(r[1])))
	match kind:
		"tent":
			# (a ridge tent: two cloth slopes over a pole frame, the front open, a striped one now and then)
			var long_x := rs.x >= rs.y
			var lx := maxf(rs.x, rs.y) - 0.2
			var lz := minf(rs.x, rs.y) - 0.2
			var yaw := 0.0 if long_x else PI * 0.5
			var cols := [Color(0.96, 0.9, 0.78), Color(0.88, 0.8, 0.66), Color(0.78, 0.5, 0.36)]
			var cloth := look("fabric/parchment_1", 0.0, 0.0, 0.0, cols[rng.randi_range(0, 2)])
			var hgt := 1.7
			for sd in [1.0, -1.0]:
				place(BrushShapes.Shape.RAMP, Vector3(lx, hgt, lz * 0.5), rc + Vector3(0, 0, sd * lz * 0.25).rotated(Vector3.UP, yaw), cloth, yaw + (0.0 if sd > 0 else PI), 1, "tent")
			var pole := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.55, 0.42, 0.32))
			for e in [-1.0, 1.0]:
				var pp := rc + Vector3(e * (lx * 0.5 + 0.05), 0, 0).rotated(Vector3.UP, yaw)
				box("tent", pp - Vector3(0.05, 0, 0.05), pp + Vector3(0.05, hgt + 0.15, 0.05), pole)
			var rug := look("fabric/carpet_3", 0.0, 0.0, 0.0, Color(1.0, 0.9, 0.85))
			place(BrushShapes.Shape.BLOCK, Vector3(1.2, 0.04, 0.9), rc + Vector3(0, 0, lz * 0.5 + 0.6).rotated(Vector3.UP, yaw), rug, yaw, 1, "tent", LevelBrush.BakeMode.VISUAL_ONLY)
		"campfire":
			var stone := look("rock/stone_wall_rubble", 0.0, 0.0, 0.0, Color(0.9, 0.82, 0.78))
			for k in 7:
				var a := TAU * k / 7.0
				var p := c + Vector3(cos(a), 0, sin(a)) * 0.45
				box("campfire", p - Vector3(0.12, 0, 0.12), p + Vector3(0.12, 0.18, 0.12), stone)
			var logs := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.42, 0.3, 0.24))
			place(BrushShapes.Shape.BLOCK, Vector3(0.7, 0.1, 0.12), c + Vector3(0, 0.02, 0), logs, 0.5, 1, "campfire", LevelBrush.BakeMode.VISUAL_ONLY)
			place(BrushShapes.Shape.BLOCK, Vector3(0.7, 0.1, 0.12), c + Vector3(0, 0.1, 0), logs, -0.6, 1, "campfire", LevelBrush.BakeMode.VISUAL_ONLY)
			place(BrushShapes.Shape.PYRAMID, Vector3(0.3, 0.35, 0.3), c + Vector3(0, 0.16, 0), look("", 0, 0, 0, Color(1.0, 0.6, 0.2)), 0.0, 4, "campfire", LevelBrush.BakeMode.VISUAL_ONLY)
		"arch":
			# (a trilithon: two weathered posts and a lintel across, along the rect's long side)
			var long_x := rs.x >= rs.y
			var span := maxf(rs.x, rs.y)
			var yaw := 0.0 if long_x else PI * 0.5
			var hgt := rng.randf_range(2.6, 3.2)
			for e in [-1.0, 1.0]:
				var pp := rc + Vector3(e * (span * 0.5 - 0.3), 0, 0).rotated(Vector3.UP, yaw)
				place(BrushShapes.Shape.BLOCK, Vector3(0.55, hgt, 0.6), pp, sandstone, yaw + rng.randf_range(-0.06, 0.06), 1, "arch")
			if rng.randf() < 0.75:
				place(BrushShapes.Shape.BLOCK, Vector3(span + 0.3, 0.5, 0.7), rc + Vector3(0, hgt, 0), sandstone, yaw + rng.randf_range(-0.05, 0.05), 1, "arch")
			else:
				# (fallen: the lintel down beside it)
				place(BrushShapes.Shape.BLOCK, Vector3(span + 0.3, 0.5, 0.7), rc + Vector3(0, 0, 0.9).rotated(Vector3.UP, yaw), sandstone, yaw + 0.25, 1, "arch")
		"column":
			var hgt := rng.randf_range(1.2, 2.6)
			place(BrushShapes.Shape.CYLINDER, Vector3(0.95, 0.3, 0.95), c, sandstone, 0.0, 8, "column")
			place(BrushShapes.Shape.CYLINDER, Vector3(0.7, hgt, 0.7), c + Vector3(0, 0.3, 0), sandstone, 0.0, 8, "column")
			place(BrushShapes.Shape.CYLINDER, Vector3(0.7, 0.4, 0.7), c + Vector3(0.9, 0.0, 0.3), sandstone, 0.0, 8, "column", LevelBrush.BakeMode.VISUAL_ONLY)
		"spire":
			var rock := look("rock/sandstone_2", 0.0, 0.05, 0.0, Color(1.08, 0.76, 0.66))
			rock.grime = 0.4
			var hgt := rng.randf_range(7.0, 11.0)
			var w := rng.randf_range(2.2, 3.0)
			var layers := 4
			for k in layers:
				var t := float(k) / layers
				var ww := w * (1.0 - t * 0.55)
				place(BrushShapes.Shape.CYLINDER, Vector3(ww, hgt / layers + 0.05, ww * 0.85), c + Vector3(rng.randf_range(-0.2, 0.2), hgt * t, rng.randf_range(-0.2, 0.2)), rock, rng.randf_range(0, TAU), 6, "spire")
			place(BrushShapes.Shape.PYRAMID, Vector3(w * 0.45, 1.2, w * 0.4), c + Vector3(0, hgt, 0), rock, 0.0, 5, "spire", LevelBrush.BakeMode.VISUAL_ONLY)
		"skiff":
			# (a sand-skiff: a narrow hull on two runners, a mast and a furled sail)
			var hull := look("wood/planks_horizontal", 0.0, 0.0, 0.0, Color(0.78, 0.6, 0.44))
			var yaw := rng.randf_range(-0.5, 0.5)
			place(BrushShapes.Shape.BLOCK, Vector3(0.9, 0.35, 2.6), c + Vector3(0, 0.2, 0), hull, yaw, 1, "skiff", LevelBrush.BakeMode.VISUAL_ONLY)
			for sd in [-0.55, 0.55]:
				place(BrushShapes.Shape.BLOCK, Vector3(0.08, 0.12, 3.0), c + Vector3(sd, 0, 0).rotated(Vector3.UP, yaw), hull, yaw, 1, "skiff", LevelBrush.BakeMode.VISUAL_ONLY)
			box("skiff", c + Vector3(-0.05, 0.5, -0.05), c + Vector3(0.05, 3.2, 0.05), hull, LevelBrush.BakeMode.VISUAL_ONLY)
			place(BrushShapes.Shape.BLOCK, Vector3(0.18, 0.18, 1.6), c + Vector3(0, 1.0, 0.4).rotated(Vector3.UP, yaw), look("fabric/parchment_1", 0, 0, 0, Color(0.95, 0.9, 0.82)), yaw, 1, "skiff", LevelBrush.BakeMode.VISUAL_ONLY)
		"spring":
			# (the cave mouth in the knot's face, the water falling from it to the channel below)
			var dark := look("", 0.0, 0.0, 0.0, Color(0.06, 0.05, 0.05))
			box("spring", c + Vector3(-0.9, 0, 0.0), c + Vector3(0.9, 1.6, 0.2), dark, LevelBrush.BakeMode.VISUAL_ONLY)
			prop(PropSpec.Kind.WATERFALL, c + Vector3(0, 0.2, 0.3) - Vector3(0, y + 0.3, 0), {height = y + 0.5, width = 1.2}, PI)
		"sign":
			prop(PropSpec.Kind.SIGN, c, {text = String(f.get("text", "Turn back. The sand beyond the road takes the living: whoever sets foot on it is dust before they fall.")), board_size = Vector2(1.2, 0.6), frame_drawn = false}, PI)
			_brush_sign(c, Vector2(1.2, 0.6), PI)
		"temple_gate":
			# (two battered pylons, a heavy lintel, a dark doorway; drifted sand piled against it)
			var pl := look("rock/sandstone_1", 0.15, 0.1, 0.0, Color(1.15, 1.0, 0.86))
			pl.grime = 0.7
			# (the gate's face along the rect's long side, facing the way it opens: `dir`, default west)
			var dirs := {"w": Vector3(-1, 0, 0), "e": Vector3(1, 0, 0), "n": Vector3(0, 0, -1), "s": Vector3(0, 0, 1)}
			var face: Vector3 = dirs.get(String(f.get("dir", "w")), Vector3(-1, 0, 0))
			# (plan to level: x and z negated with the level turn - pt() does it for points)
			var yaw := atan2(face.x, face.z)
			var w := maxf(rs.x, rs.y)
			var d := minf(rs.x, rs.y)
			var b := Basis(Vector3.UP, yaw)
			var blk := func(a: Vector3, c2: Vector3, s2: PixelSurface, mode := LevelBrush.BakeMode.VISUAL_AND_COLLISION) -> void:
				place_xf(BrushShapes.Shape.BLOCK, (c2 - a).abs(), Transform3D(b, rc + b * ((a + c2) * 0.5)), s2, 1, "temple", mode)
			blk.call(Vector3(-w * 0.5, 0, -d * 0.5), Vector3(-w * 0.18, 4.2, d * 0.5), pl)
			blk.call(Vector3(w * 0.18, 0, -d * 0.5), Vector3(w * 0.5, 4.2, d * 0.5), pl)
			blk.call(Vector3(-w * 0.55, 4.2, -d * 0.55), Vector3(w * 0.55, 5.1, d * 0.55), pl)
			blk.call(Vector3(-w * 0.18, 0, d * 0.3), Vector3(w * 0.18, 3.6, d * 0.52), look("", 0, 0, 0, Color(0.05, 0.04, 0.04)), LevelBrush.BakeMode.VISUAL_ONLY)
			place(BrushShapes.Shape.RAMP, Vector3(w * 1.1, 1.1, 1.6), rc + b * Vector3(0, 0, d * 0.5 + 0.8), look("ground/sand_ripples_px", 0, 0, 0, Color(1.22, 1.12, 0.94)), yaw + PI, 1, "temple")
		"no_climb":
			var h := 4.0
			prop(PropSpec.Kind.NO_CLIMB, rc + Vector3(0, h * 0.5, 0), {size = Vector3(rs.x, h, rs.y)}, 0.0)
		"ladder":
			# (`dir`: the side it's climbed from - the low side; the wall it leans on the other way -
			# `height` up the face; LDtk's importer sets both from the painted heights)
			var yaws := {"s": 0.0, "n": PI, "e": PI * 0.5, "w": -PI * 0.5}
			# (a map with an underground: its own node - hidden over the cut while down there)
			# (drawn by the room - _brush_ladder; the prop climbs and collides)
			var ls := {height = float(f.get("height", 1.6)), drawn = false}
			if plan.has("underground"):
				ls["no_batch"] = true
			var lyaw: float = yaws.get(String(f.get("dir", "n")), PI)
			prop(PropSpec.Kind.LADDER, c, ls, lyaw)
			_brush_ladder(c, float(ls["height"]), lyaw)
		"sand_flow":
			# (shifting sand along the rect, flowing `dir` - the yaw turns -Z to it; plan to level the
			# same way as everything else, the turn comes after)
			var dirs := {"n": Vector3(0, 0, -1), "s": Vector3(0, 0, 1), "e": Vector3(1, 0, 0), "w": Vector3(-1, 0, 0)}
			var dv: Vector3 = dirs.get(String(f.get("dir", "s")), Vector3(0, 0, 1))
			var along_z := absf(dv.z) > 0.5
			prop(PropSpec.Kind.SAND_FLOW, rc + Vector3(0, 0.02, 0), {size = Vector2(rs.x if along_z else rs.y, rs.y if along_z else rs.x),
				speed = float(f.get("speed", 2.6))}, atan2(-dv.x, -dv.z))
		"rock_arch":
			# (a natural arch over the flowing sand: a walkable slab on two legs, open under it)
			var rock := look("rock/sandstone_2", 0.0, 0.05, 0.0, Color(1.1, 0.78, 0.68))
			var long_x := rs.x >= rs.y
			var a := pt(float(r[0]), float(r[1]), y)
			var b := pt(float(r[2]), float(r[3]), y)
			# (thin: whatever the sand carries along under it passes - 1.35 m clear over the channel)
			box("rock_arch", Vector3(a.x, b.y - 0.15, a.z), Vector3(b.x, b.y, b.z), rock)
			for e in [0.0, 1.0]:
				if long_x:
					var x := lerpf(a.x, b.x, e)
					box("rock_arch", Vector3(x - 0.4, Y0 - 0.5, a.z), Vector3(x + 0.4, b.y - 0.15, b.z), rock)


## Past the desert map: the deadly sand runs on (big flat slabs at its height, void-out), with
## spires standing in it and the far peaks round the edge.
func _desert_outskirts() -> void:
	var dune := look("ground/sand_ripples_px", 0.0, 0.0, 0.0, Color(1.2, 1.06, 0.82))
	var sz := _size()
	var x0 := -sz.x * 0.5 - MARGIN
	var x1 := sz.x * 0.5 + MARGIN
	var z0 := -sz.y * 0.5 - MARGIN
	var z1 := sz.y * 0.5 + MARGIN
	for pr in _ring_cells():
		_flat("outskirts", pr, Y0 + 0.5, dune)
	var g := RandomNumberGenerator.new()
	g.seed = hash(me + "spires")
	var placed := 0
	var tries := 0
	while placed < 6 and tries < 60:
		tries += 1
		var p := Vector2(g.randf_range(x0 - 10.0, x1 + 10.0), g.randf_range(z0 - 10.0, z1 + 10.0))
		if _near_map_or_road(p) or Rect2(Vector2(-sz.x * 0.5, -sz.y * 0.5), Vector2(sz)).grow(4.0).has_point(p):
			continue
		_desert_feature("spire", {}, Vector3(p.x, Y0 + 0.5, p.y), 0.5)
		placed += 1


# --- The Sunken Bay --------------------------------------------------------------------------

## The water's surface (level space y): the terrain's water level.
const BAY_WATER_Y := WATER_LEVEL * STEP - 0.22

## The bay's tile looks: pale stone pavers (STONE, PATH), a silty sea bed (SAND - under the
## shallows), reed beds under the water (CLAY: grass tufts poking through), the islands' grass.
func _bay_looks(looks: Array[PixelSurface]) -> void:
	looks.resize(TileTerrain.Kind.FLOW + 1)
	var pave := look("rock/stone_blocks_granite", 0.35, 0.0, 0.0, Color(1.1, 1.12, 1.1))
	pave.grime = 0.6
	pave.wall_blend = 0.5
	looks[ST] = pave
	looks[P] = pave
	looks[SA] = look("ground/sand_2_px", 0.0, 0.0, 0.0, Color(0.74, 0.84, 0.78))
	looks[TileTerrain.Kind.CLAY] = look("grass/grass_meadow_px", 0.0, 0.0, 0.0, Color(0.86, 0.9, 0.56))


func _iron() -> PixelSurface:
	var s := look("metal/metal_5", 0.0, 0.0, 0.0, Color(0.95, 0.95, 1.0))
	s.grime = 0.5
	return s


func _rust() -> PixelSurface:
	return look("metal/rust_paint", 0.0, 0.0, 0.0, Color(0.62, 0.5, 0.48))


func _verdigris() -> PixelSurface:
	return look("rock/travertine", 0.0, 0.0, 0.0, Color(0.6, 1.35, 1.45))


## Pale bay plaster (travertine is a dark warm brown by itself: lifted to ivory), `k` a little
## different each house.
func _plaster(k := 0, moss := 0.15) -> PixelSurface:
	var tint: Color = [Color(1.9, 2.25, 2.2), Color(1.85, 2.2, 2.25), Color(1.95, 2.25, 2.15)][k % 3]
	var s := look("rock/travertine", moss, 0.0, 0.0, tint)
	s.grime = 0.5
	return s


## A bay house: pale plaster over a wet rubble footing, a verdigris band at each storey, a
## stepped flat roof (a cornice, then one or two set-back steps); the door and windows on the
## door's side (the town's facade). The foundry: soot-dark brick, an iron roof, a wide door.
func _bay_house(lo: Vector3, hi: Vector3, side: String, door: Array, storeys: int, foundry: bool) -> void:
	var wall := look("brick/brick_3", 0.1, 0.05, 0.0, Color(0.52, 0.45, 0.44)) if foundry else _plaster(_house_n)
	wall.grime = 0.8 if foundry else 0.5
	var band := _iron() if foundry else _verdigris()
	var footing := look("rock/stone_wall_rubble", 0.55, 0.0, 0.0, Color(0.82, 0.86, 0.86))
	box("house", lo - Vector3(0.08, 0, 0.08), Vector3(hi.x + 0.08, lo.y + 0.35, hi.z + 0.08), footing)
	box("house", lo, hi, wall)
	for k in storeys:
		var by := lo.y + STOREY * (k + 1) - 0.2
		box("house", Vector3(lo.x - 0.05, by, lo.z - 0.05), Vector3(hi.x + 0.05, by + 0.18, hi.z + 0.05), band, LevelBrush.BakeMode.VISUAL_ONLY)
	_facade(lo, hi, side, door, storeys, band)
	if foundry:
		# (an iron roof slab, a row of vents; the wide yard door's dark recess)
		box("roof", Vector3(lo.x - 0.2, hi.y, lo.z - 0.2), Vector3(hi.x + 0.2, hi.y + 0.25, hi.z + 0.2), _iron())
		for i in 3:
			var t := (i + 0.5) / 3.0
			var vc := Vector3(lerpf(lo.x, hi.x, t), hi.y + 0.25, (lo.z + hi.z) * 0.5)
			box("roof", vc - Vector3(0.3, 0, 0.3), vc + Vector3(0.3, 0.45, 0.3), _rust(), LevelBrush.BakeMode.VISUAL_ONLY)
		return
	# (the stepped roof: a cornice proud of the walls, then steps set back - the refs' blocky crowns)
	var cap := _plaster(_house_n + 1, 0.1)
	box("roof", Vector3(lo.x - 0.15, hi.y, lo.z - 0.15), Vector3(hi.x + 0.15, hi.y + 0.22, hi.z + 0.15), cap)
	var inset := 0.55
	var y := hi.y + 0.22
	for k in 2:
		var a := Vector3(lo.x + inset * (k + 1), y, lo.z + inset * (k + 1))
		var b := Vector3(hi.x - inset * (k + 1), y + (0.45 if k == 0 else 0.3), hi.z - inset * (k + 1))
		if b.x - a.x < 0.8 or b.z - a.z < 0.8:
			break
		box("roof", a, b, cap if k == 1 else wall)
		box("roof", Vector3(a.x - 0.04, b.y - 0.1, a.z - 0.04), Vector3(b.x + 0.04, b.y, b.z + 0.04), band, LevelBrush.BakeMode.VISUAL_ONLY)
		y = b.y


## A broken ruin wall standing in the shallows (each metre its own height), or a low kerb of
## terracotta tiles.
func _bay_wall(w: Dictionary) -> void:
	var r: Array = w["rect"]
	var y0 := float(w["y0"])
	var h := float(w["h"])
	if String(w["look"]) == "kerb":
		var tile := look("brick/brick_3", 0.0, 0.0, 0.0, Color(1.12, 0.74, 0.62))
		box("wall", pt(float(r[0]), float(r[1]), y0), pt(float(r[2]), float(r[3]), y0 + h - 0.08), tile)
		box("wall", pt(float(r[0]), float(r[1]), y0 + h - 0.08) - Vector3(0.04, 0, 0.04), pt(float(r[2]), float(r[3]), y0 + h) + Vector3(0.04, 0, 0.04), _plaster(2, 0.0))
		return
	var stone := look("rock/stone_wall_stacked", 0.6, 0.12, 0.0, Color(0.92, 0.96, 0.94))
	stone.grime = 0.7
	var along_x := float(r[2]) - float(r[0]) >= float(r[3]) - float(r[1])
	var a0 := float(r[0]) if along_x else float(r[1])
	var a1 := float(r[2]) if along_x else float(r[3])
	var a := a0
	while a < a1 - 0.01:
		var b := minf(a + 1.0, a1)
		var hh := h * rng.randf_range(0.35, 1.0)
		if along_x:
			box("ruin", pt(a, float(r[1]), y0), pt(b, float(r[3]), y0 + hh), stone)
		else:
			box("ruin", pt(float(r[0]), a, y0), pt(float(r[2]), b, y0 + hh), stone)
		a = b


## The bay's small things: lantern posts, willows (violet trunks, weeping), stepping stones,
## lilies on the water, chests, the yard's anchors, chain, plate stacks and anvils, fish racks.
func _bay_prop(kind: String, c: Vector3) -> void:
	var stone := look("rock/stone_blocks_granite", 0.3, 0.0, 0.0, Color(1.1, 1.12, 1.1))
	match kind:
		"lantern":
			# (a stone post, an iron arm, the lantern hung off it; lit at night - _lamp_lights)
			box("lantern", c + Vector3(-0.14, 0, -0.14), c + Vector3(0.14, 2.0, 0.14), stone)
			box("lantern", c + Vector3(-0.18, 2.0, -0.18), c + Vector3(0.18, 2.1, 0.18), _verdigris(), LevelBrush.BakeMode.VISUAL_ONLY)
			box("lantern", c + Vector3(-0.16, 2.1, -0.16), c + Vector3(0.16, 2.5, 0.16), look("", 0, 0, 0, Color(1.0, 0.84, 0.5)), LevelBrush.BakeMode.VISUAL_ONLY)
			place(BrushShapes.Shape.PYRAMID, Vector3(0.44, 0.24, 0.44), c + Vector3(0, 2.5, 0), _verdigris(), 0.0, 4, "lantern", LevelBrush.BakeMode.VISUAL_ONLY)
		"willow":
			var ts := PixelSurface.new()
			ts.tree = true
			ts.color = Color(0.74, 0.96, 0.72)
			ts.bark = Color(1.15, 0.95, 1.75)  # (violet trunks)
			var hgt := rng.randf_range(3.8, 4.8)
			place(BrushShapes.Shape.CYLINDER, Vector3(hgt * 0.9, hgt, hgt * 0.9), c, ts, 0.0, 8, "pixel_tree")
		"stepstone":
			# (a slab on the sea bed, its top a hand over the water)
			place(BrushShapes.Shape.BLOCK, Vector3(0.9, BAY_WATER_Y - c.y + 0.12, 0.9), c, stone, rng.randf_range(-0.2, 0.2), 1, "stepstone")
		"lily":
			var pad := look("", 0, 0, 0, Color(0.5, 0.68, 0.3))
			for i in 4:
				var o := Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
				place(BrushShapes.Shape.CYLINDER, Vector3(0.42, 0.02, 0.42), Vector3(c.x, BAY_WATER_Y + 0.01, c.z) + o, pad, 0.0, 6, "lily", LevelBrush.BakeMode.VISUAL_ONLY)
			box("lily", Vector3(c.x - 0.06, BAY_WATER_Y + 0.02, c.z - 0.06), Vector3(c.x + 0.06, BAY_WATER_Y + 0.14, c.z + 0.06), look("", 0, 0, 0, Color(0.95, 0.85, 0.35)), LevelBrush.BakeMode.VISUAL_ONLY)
		"chest":
			var wood := look("wood/wood_planks_8", 0.0, 0.0, 0.0, Color(0.8, 0.58, 0.4))
			box("chest", c + Vector3(-0.45, 0, -0.3), c + Vector3(0.45, 0.5, 0.3), wood)
			box("chest", c + Vector3(-0.47, 0.5, -0.32), c + Vector3(0.47, 0.66, 0.32), wood)
			for sx in [-0.3, 0.26]:
				box("chest", c + Vector3(sx, 0, -0.32), c + Vector3(sx + 0.05, 0.67, 0.32), _iron(), LevelBrush.BakeMode.VISUAL_ONLY)
		"anchor":
			var iron := _rust()
			box("anchor", c + Vector3(-0.07, 0.15, -0.07), c + Vector3(0.07, 1.4, 0.07), iron)
			box("anchor", c + Vector3(-0.4, 1.2, -0.05), c + Vector3(0.4, 1.3, 0.05), iron, LevelBrush.BakeMode.VISUAL_ONLY)
			for sd in [-1.0, 1.0]:
				place_xf(BrushShapes.Shape.BLOCK, Vector3(0.6, 0.12, 0.12), Transform3D(Basis(Vector3(0, 0, 1), sd * 0.6), c + Vector3(sd * 0.25, 0.28, 0)), iron, 1, "anchor")
		"chain":
			for i in 3:
				place(BrushShapes.Shape.CYLINDER, Vector3(0.8 - i * 0.18, 0.14, 0.8 - i * 0.18), c + Vector3(0, i * 0.14, 0), look("metal/metal_2", 0, 0, 0, Color(0.5, 0.48, 0.48)), rng.randf_range(0, TAU), 8, "chain")
		"plates":
			for i in rng.randi_range(3, 5):
				place(BrushShapes.Shape.BLOCK, Vector3(1.5, 0.07, 0.9), c + Vector3(0, i * 0.07, 0), _iron() if i % 2 == 0 else _rust(), rng.randf_range(-0.12, 0.12), 1, "plates")
		"anvil":
			place(BrushShapes.Shape.CYLINDER, Vector3(0.55, 0.5, 0.55), c, look("wood/wood_2", 0, 0, 0, Color(0.6, 0.45, 0.34)), 0.0, 6, "anvil")
			box("anvil", c + Vector3(-0.32, 0.5, -0.14), c + Vector3(0.22, 0.78, 0.14), _iron())
			place_xf(BrushShapes.Shape.PYRAMID, Vector3(0.24, 0.3, 0.24), Transform3D(Basis(Vector3(0, 0, 1), -PI * 0.5), c + Vector3(0.36, 0.7, 0)), _iron(), 4, "anvil")
		"fishrack":
			var wood := look("wood/wood_weathered_grey", 0.0, 0.0, 0.0, Color(1.1, 1.05, 1.0))
			for sx in [-0.8, 0.8]:
				box("rack", c + Vector3(sx - 0.05, 0, -0.05), c + Vector3(sx + 0.05, 1.7, 0.05), wood)
			box("rack", c + Vector3(-0.9, 1.6, -0.04), c + Vector3(0.9, 1.68, 0.04), wood, LevelBrush.BakeMode.VISUAL_ONLY)
			var fish := look("", 0, 0, 0, Color(0.72, 0.76, 0.78))
			for i in 6:
				var x := -0.65 + i * 0.26
				box("rack", c + Vector3(x - 0.04, 1.05 + rng.randf_range(0, 0.15), -0.02), c + Vector3(x + 0.04, 1.6, 0.02), fish, LevelBrush.BakeMode.VISUAL_ONLY)


## Where the slipway under plan point (x, z) has its surface (plan y), else NAN.
func _slip_y(x: float, z: float) -> float:
	for f in plan.get("features", []):
		if String(f["kind"]) != "slipway" or not _in(f["rect"], x, z):
			continue
		var r: Array = f["rect"]
		var hi := float(f["from_y"])
		var lo := float(f["y"])
		var t := 0.0
		match String(f.get("dir", "s")):
			"s": t = (z - float(r[1])) / (float(r[3]) - float(r[1]))
			"n": t = (float(r[3]) - z) / (float(r[3]) - float(r[1]))
			"e": t = (x - float(r[0])) / (float(r[2]) - float(r[0]))
			"w": t = (float(r[2]) - x) / (float(r[2]) - float(r[0]))
		return lerpf(hi, lo, t)
	return NAN


## The bay's set pieces: drowned columns, a fallen lintel, the bell hall (the eight-sided
## pavilion), the foundry's fall, the shrine, the fallen stone head; the yard - slipways, hulls
## (bare ribs or plated), the gantry, the foundry chimney, the harbour crane; iron barges and
## wrecks.
func _bay_feature(kind: String, f: Dictionary, c: Vector3, y: float) -> void:
	var stone := look("rock/stone_blocks_granite", 0.5, 0.08, 0.0, Color(1.06, 1.1, 1.08))
	stone.grime = 0.6
	var r: Array = f.get("rect", [])
	var rc := Vector3.ZERO
	var rs := Vector2.ZERO
	if not r.is_empty():
		rc = pt((float(r[0]) + float(r[2])) * 0.5, (float(r[1]) + float(r[3])) * 0.5, y)
		rs = Vector2(absf(float(r[2]) - float(r[0])), absf(float(r[3]) - float(r[1])))
	var dirs := {"n": Vector3(0, 0, -1), "s": Vector3(0, 0, 1), "e": Vector3(1, 0, 0), "w": Vector3(-1, 0, 0)}
	match kind:
		"pillar":
			# (broken off at different heights; no capitals - a box over the shaft baked it black)
			var hgt := rng.randf_range(1.8, 3.4)
			place(BrushShapes.Shape.CYLINDER, Vector3(1.05, 0.45, 1.05), c, stone, 0.0, 8, "pillar")
			place(BrushShapes.Shape.CYLINDER, Vector3(0.78, hgt, 0.78), c + Vector3(0, 0.45, 0), stone, 0.0, 8, "pillar")
		"hex_pillar":
			# (a basalt column, hexagonal, `h` m tall and `w` across: its sides climbable
			# (Surface.CLIMBABLE, LocoClimb up to a pull-up on top); two short columns at its foot)
			var hgt := float(f.get("h", 24.0))
			var w := float(f.get("w", 3.0))
			var basalt := look("rock/stone_3", 0.35, 0.08, 0.0, Color(0.62, 0.66, 0.7))
			basalt.grime = 0.5
			var col := place(BrushShapes.Shape.CYLINDER, Vector3(w, hgt, w), c, basalt, 0.0, 6, "hex_pillar")
			var surf := PackedInt32Array()
			surf.resize(col.get_face_count())
			surf.fill(Surface.Sound.STONE | Surface.CLIMBABLE)
			col.face_surfaces = surf
			for k in 2:
				var a := PI / 6.0 + PI * 0.7 * k
				place(BrushShapes.Shape.CYLINDER, Vector3(w * 0.6, 0.9 + 0.8 * k, w * 0.6), c + Vector3(cos(a), 0, sin(a)) * (w * 0.82), basalt, 0.0, 6, "hex_pillar")
		"lintel":
			var long_x := rs.x >= rs.y
			place(BrushShapes.Shape.BLOCK, Vector3(maxf(rs.x, rs.y), 0.6, minf(rs.x, rs.y)) if long_x else Vector3(minf(rs.x, rs.y), 0.6, maxf(rs.x, rs.y)), rc - Vector3(0, 0.3, 0), stone, rng.randf_range(-0.1, 0.1), 1, "lintel")
		"pavilion":
			# (the bell hall: eight columns round a raised floor, a ring beam, a verdigris roof, the
			# launch bell hanging in the middle - muffled, wrapped in sacking)
			var rr := float(f.get("r", 3.0))
			var floor_s := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.14, 1.12, 1.06))
			place(BrushShapes.Shape.CYLINDER, Vector3(rr * 2.0, 0.25, rr * 2.0), c, floor_s, PI / 8.0, 8, "pavilion")
			var top := 2.7
			for k in 8:
				var a := TAU * k / 8.0
				place(BrushShapes.Shape.CYLINDER, Vector3(0.36, top, 0.36), c + Vector3(cos(a), 0, sin(a)) * (rr - 0.35) + Vector3(0, 0.25, 0), _plaster(), 0.0, 6, "pavilion")
			place(BrushShapes.Shape.CYLINDER, Vector3(rr * 2.0 + 0.2, 0.3, rr * 2.0 + 0.2), c + Vector3(0, top + 0.25, 0), _plaster(), PI / 8.0, 8, "pavilion", LevelBrush.BakeMode.VISUAL_ONLY)
			place(BrushShapes.Shape.PYRAMID, Vector3(rr * 2.0 + 0.9, 1.7, rr * 2.0 + 0.9), c + Vector3(0, top + 0.55, 0), _verdigris(), PI / 8.0, 8, "pavilion", LevelBrush.BakeMode.VISUAL_ONLY)
			place(BrushShapes.Shape.CYLINDER, Vector3(0.9, 0.8, 0.9), c + Vector3(0, top - 0.9, 0), look("", 0, 0, 0, Color(0.62, 0.48, 0.26)), 0.0, 8, "pavilion", LevelBrush.BakeMode.VISUAL_ONLY)
			place(BrushShapes.Shape.CYLINDER, Vector3(1.0, 0.5, 1.0), c + Vector3(0, top - 0.75, 0), look("fabric/parchment_1", 0, 0, 0, Color(0.7, 0.6, 0.48)), 0.0, 8, "pavilion", LevelBrush.BakeMode.VISUAL_ONLY)
		"fall":
			# (the foundry's cooling water out of an iron spout, down into the pool)
			var dv: Vector3 = dirs.get(String(f.get("dir", "s")), Vector3(0, 0, 1))
			var yaw := atan2(dv.x, dv.z)
			box("spout", c + Vector3(-0.2, -0.3, -0.2), c + Vector3(0.2, -0.1, 0.2) + dv * 0.5, _rust(), LevelBrush.BakeMode.VISUAL_ONLY)
			prop(PropSpec.Kind.WATERFALL, c + dv * 0.6 - Vector3(0, y + 0.3 + 0.2, 0), {height = y + 0.3, width = 0.9}, yaw)
		"shrine":
			# (a stepped plinth, a stone diamond turning slowly over it, a sealed iron hatch: the way
			# down into the metal god's temple, closed for now)
			var pale := _plaster()
			box("shrine", c + Vector3(-1.5, 0, -1.5), c + Vector3(1.5, 0.3, 1.5), pale)
			box("shrine", c + Vector3(-1.0, 0.3, -1.0), c + Vector3(1.0, 0.6, 1.0), pale)
			box("shrine", c + Vector3(-0.6, 0.6, -0.6), c + Vector3(0.6, 0.66, 0.6), _rust(), LevelBrush.BakeMode.VISUAL_ONLY)
			place_xf(BrushShapes.Shape.BLOCK, Vector3(0.7, 0.7, 0.7), Transform3D(Basis(Vector3.UP, PI * 0.25) * Basis(Vector3(1, 0, 0), PI * 0.25) * Basis(Vector3(0, 0, 1), PI * 0.25), c + Vector3(0, 1.7, 0)), look("", 0, 0, 0, Color(0.32, 0.46, 0.72)), 1, "shrine")
		"statue_head":
			# (a great stone head fallen on its side, half sunk, moss on its crown)
			var rr := float(f.get("r", 2.0))
			var moss := look("rock/stone_blocks_granite", 0.8, 0.1, 0.05, Color(0.9, 1.0, 0.94))
			moss.grime = 0.8
			var b := Basis(Vector3(0, 0, 1), PI * 0.42) * Basis(Vector3.UP, 0.4)
			place_xf(BrushShapes.Shape.CYLINDER, Vector3(rr * 1.8, rr * 2.0, rr * 1.7), Transform3D(b, c + Vector3(0, rr * 0.45, 0)), moss, 8, "statue", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
			place_xf(BrushShapes.Shape.BLOCK, Vector3(rr * 0.5, rr * 1.4, rr * 0.4), Transform3D(b, c + Vector3(-rr * 0.2, rr * 0.55, rr * 0.85)), moss, 1, "statue")
			place_xf(BrushShapes.Shape.PYRAMID, Vector3(rr * 0.45, rr * 0.5, rr * 0.4), Transform3D(b * Basis(Vector3(1, 0, 0), PI * 0.5), c + Vector3(0.1, rr * 0.7, rr * 0.95)), moss, 4, "statue")
		"slipway":
			# (a stone ramp down into the water, two greased timber ways along it)
			var dv: Vector3 = dirs.get(String(f.get("dir", "s")), Vector3(0, 0, 1))
			var yaw := atan2(dv.x, dv.z)
			var rise := float(f["from_y"]) - y
			var along_z := absf(dv.z) > 0.5
			var w := rs.x if along_z else rs.y
			var d := rs.y if along_z else rs.x
			place(BrushShapes.Shape.RAMP, Vector3(w, rise, d), rc, look("rock/stone_blocks_granite", 0.4, 0.05, 0.0, Color(0.96, 0.98, 0.96)), yaw, 1, "slipway")
			var ways := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.5, 0.4, 0.32))
			for sd in [-0.6, 0.6]:
				place(BrushShapes.Shape.RAMP, Vector3(0.2, rise + 0.08, d), rc + Vector3(sd, 0.02, 0).rotated(Vector3.UP, yaw) if along_z else rc + Vector3(0, 0.02, sd), ways, yaw, 1, "slipway", LevelBrush.BakeMode.VISUAL_ONLY)
		"hull", "wreck":
			_bay_hull(kind, f, rc, rs, y)
		"gantry":
			# (two A-frame legs either end of the rect, the beam across, a trolley with its hook)
			var long_x := rs.x >= rs.y
			var span := maxf(rs.x, rs.y)
			var hgt := 5.2
			var iron := _rust()
			var ax := Vector3(1, 0, 0) if long_x else Vector3(0, 0, 1)
			var side := Vector3(0, 0, 1) if long_x else Vector3(1, 0, 0)
			var base := Vector3(rc.x, BAY_WATER_Y - 0.3, rc.z)
			for e: float in [-0.5, 0.5]:
				var leg := base + ax * span * e
				for sd: float in [-1.0, 1.0]:
					var foot := leg + side * sd * 1.1
					var topp := leg + Vector3(0, hgt, 0)
					var mid := (foot + topp) * 0.5
					var bb := Basis.looking_at((topp - foot).normalized(), ax).rotated((topp - foot).normalized(), 0.0)
					place_xf(BrushShapes.Shape.BLOCK, Vector3(0.22, 0.22, foot.distance_to(topp)), Transform3D(bb, mid), iron, 1, "gantry", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
			box("gantry", base - ax * span * 0.5 - side * 0.18 + Vector3(0, hgt, 0), base + ax * span * 0.5 + side * 0.18 + Vector3(0, hgt + 0.35, 0), iron, LevelBrush.BakeMode.VISUAL_ONLY)
			var tro := base + ax * span * 0.15 + Vector3(0, hgt - 0.3, 0)
			box("gantry", tro - Vector3(0.3, 0, 0.3), tro + Vector3(0.3, 0.3, 0.3), _iron(), LevelBrush.BakeMode.VISUAL_ONLY)
			box("gantry", tro - Vector3(0.03, 2.2, 0.03), tro + Vector3(0.03, 0.0, 0.03), _iron(), LevelBrush.BakeMode.VISUAL_ONLY)
			place(BrushShapes.Shape.PYRAMID, Vector3(0.3, 0.3, 0.1), tro - Vector3(0, 2.5, 0), _iron(), 0.0, 4, "gantry", LevelBrush.BakeMode.VISUAL_ONLY)
		"chimney":
			var brick := look("brick/brick_3", 0.0, 0.05, 0.0, Color(0.55, 0.48, 0.46))
			brick.grime = 0.9
			box("chimney", c + Vector3(-0.55, 0, -0.55), c + Vector3(0.55, 7.2, 0.55), brick)
			box("chimney", c + Vector3(-0.68, 7.2, -0.68), c + Vector3(0.68, 7.45, 0.68), _iron(), LevelBrush.BakeMode.VISUAL_ONLY)
		"crane":
			# (the harbour crane: an iron post, the cab, a jib reaching out over the water to the
			# north - the jetty's side - the hook hanging)
			var iron := _rust()
			box("crane", c + Vector3(-0.3, 0, -0.3), c + Vector3(0.3, 4.6, 0.3), iron)
			box("crane", c + Vector3(-0.7, 4.0, -0.6), c + Vector3(0.7, 5.0, 0.8), look("wood/wood_weathered_grey", 0, 0, 0, Color(0.9, 1.0, 1.05)))
			var a := c + Vector3(0, 4.7, 0)
			var tip := c + Vector3(0, 6.4, -4.2)
			place_xf(BrushShapes.Shape.BLOCK, Vector3(0.24, 0.24, a.distance_to(tip)), Transform3D(Basis.looking_at((tip - a).normalized()), (a + tip) * 0.5), iron, 1, "crane")
			box("crane", tip - Vector3(0.03, 3.6, 0.03), tip + Vector3(0.03, 0, 0.03), _iron(), LevelBrush.BakeMode.VISUAL_ONLY)
			box("crane", tip - Vector3(0.18, 3.9, 0.18), tip - Vector3(-0.18, 3.6, -0.18), _iron(), LevelBrush.BakeMode.VISUAL_ONLY)
		"barge":
			# (a shallow-draft iron barge on the water: a flat hull, a raked bow, a low deckhouse)
			var ns := String(f.get("dir", "ns")) == "ns"
			var yaw := 0.0 if ns else PI * 0.5
			var at := Vector3(c.x, BAY_WATER_Y - 0.2, c.z)
			place(BrushShapes.Shape.BLOCK, Vector3(1.6, 0.6, 3.0), at, _iron(), yaw, 1, "barge", LevelBrush.BakeMode.VISUAL_ONLY)
			place(BrushShapes.Shape.RAMP, Vector3(1.6, 0.6, 0.7), at + Vector3(0, 0, -1.85).rotated(Vector3.UP, yaw), _iron(), yaw + PI, 1, "barge", LevelBrush.BakeMode.VISUAL_ONLY)
			box("barge", at + Vector3(-0.85, 0.5, -1.55).rotated(Vector3.UP, yaw).min(at + Vector3(0.85, 0.6, 1.55).rotated(Vector3.UP, yaw)), at + Vector3(-0.85, 0.5, -1.55).rotated(Vector3.UP, yaw).max(at + Vector3(0.85, 0.66, 1.55).rotated(Vector3.UP, yaw)), _rust(), LevelBrush.BakeMode.VISUAL_ONLY)
			place(BrushShapes.Shape.BLOCK, Vector3(1.0, 0.7, 0.9), at + Vector3(0, 0.6, 0.9).rotated(Vector3.UP, yaw), look("wood/wood_weathered_grey", 0, 0, 0, Color(1.0, 1.05, 1.1)), yaw, 1, "barge", LevelBrush.BakeMode.VISUAL_ONLY)


## A hull along the plan rect's long side: in the yard on its slipway (tilted to the slope, on
## a cradle) - bare ribs on a keel (note "ribs") or plated and never launched; a wreck rusting in
## the water - on its side, or (note "deck") sitting upright with its deck a platform at plan
## y 0.5.
func _bay_hull(kind: String, f: Dictionary, rc: Vector3, rs: Vector2, y: float) -> void:
	var long_x := rs.x >= rs.y
	var length := maxf(rs.x, rs.y)
	var width := minf(rs.x, rs.y)
	var note := String(f.get("note", ""))
	var ax := Vector3(1, 0, 0) if long_x else Vector3(0, 0, 1)
	var yaw := PI * 0.5 if long_x else 0.0
	var iron := _iron()
	var rust := _rust()
	var hgt := 1.4
	if kind == "wreck":
		if note.contains("deck"):
			# (upright, settled a little by the stern, the deck at plan 0.5 to climb onto)
			var b := Basis(Vector3.UP, yaw) * Basis(Vector3(1, 0, 0), 0.05)
			var top := pt(0, 0, 0.5).y
			var bot := Y0 - 1.0
			place_xf(BrushShapes.Shape.BLOCK, Vector3(width, top - bot, length - 1.0), Transform3D(b, Vector3(rc.x, (top + bot) * 0.5, rc.z)), rust, 1, "wreck", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
			place_xf(BrushShapes.Shape.PYRAMID, Vector3(width, length * 0.18, top - bot), Transform3D(b * Basis(Vector3(1, 0, 0), PI * 0.5), Vector3(rc.x, (top + bot) * 0.5, rc.z) + ax * (length * 0.5 - 0.4)), rust, 4, "wreck")
			box("wreck", Vector3(rc.x, top, rc.z) - ax * length * 0.2 - Vector3(0.6, 0, 0.6), Vector3(rc.x, top + 1.3, rc.z) - ax * length * 0.2 + Vector3(0.6, 0, 0.6), iron)
			box("wreck", Vector3(rc.x, top, rc.z) + ax * length * 0.15 - Vector3(0.06, 0, 0.06), Vector3(rc.x, top + 3.2, rc.z) + ax * length * 0.15 + Vector3(0.06, 0, 0.06), rust, LevelBrush.BakeMode.VISUAL_ONLY)
			return
		# (on its side, half under the water)
		var b2 := Basis(Vector3.UP, yaw) * Basis(Vector3(0, 0, 1), 1.25 * (1.0 if rng.randf() < 0.5 else -1.0))
		place_xf(BrushShapes.Shape.BLOCK, Vector3(width * 0.9, hgt, length - 0.8), Transform3D(b2, Vector3(rc.x, BAY_WATER_Y + 0.15, rc.z)), rust, 1, "wreck", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
		place_xf(BrushShapes.Shape.PYRAMID, Vector3(width * 0.9, length * 0.15, hgt), Transform3D(b2 * Basis(Vector3(1, 0, 0), PI * 0.5), Vector3(rc.x, BAY_WATER_Y + 0.15, rc.z) + ax * (length * 0.5 - 0.3)), rust, 4, "wreck")
		return
	# (in the yard: on the slipway's slope, a cradle under it)
	var lo_end := Vector2(rc.x, rc.z) - Vector2(ax.x, ax.z) * length * 0.5
	var hi_end := Vector2(rc.x, rc.z) + Vector2(ax.x, ax.z) * length * 0.5
	var y0 := _slip_y(lo_end.x, lo_end.y)
	var y1 := _slip_y(hi_end.x, hi_end.y)
	if is_nan(y0) or is_nan(y1):
		y0 = y
		y1 = y
	var a := pt(lo_end.x, lo_end.y, y0) + Vector3(0, 0.4, 0)
	var b := pt(hi_end.x, hi_end.y, y1) + Vector3(0, 0.4, 0)
	var fwd := (b - a).normalized()
	var basis := Basis.looking_at(-fwd)  # (local +Z along the hull, bow at b)
	var mid := (a + b) * 0.5
	var cradle := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.55, 0.42, 0.32))
	for t in [0.2, 0.5, 0.8]:
		var p := a.lerp(b, t)
		box("cradle", p - Vector3(width * 0.5, 0.45, 0.15), p + Vector3(width * 0.5, 0.05, 0.15), cradle, LevelBrush.BakeMode.VISUAL_ONLY)
	var up := basis.y
	if note.contains("ribs"):
		# (bare ribs on the keel, a few plates riveted on low down)
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.2, 0.25, length), Transform3D(basis, mid), rust, 1, "hull")
		var n := int(length / 0.75)
		for i in n:
			var p := a.lerp(b, (i + 0.5) / n)
			for sd in [-1.0, 1.0]:
				place_xf(BrushShapes.Shape.BLOCK, Vector3(0.12, hgt, 0.12), Transform3D(basis, p + basis.x * sd * width * 0.45 + up * hgt * 0.5), rust, 1, "hull", LevelBrush.BakeMode.VISUAL_ONLY)
			place_xf(BrushShapes.Shape.BLOCK, Vector3(width, 0.12, 0.12), Transform3D(basis, p), rust, 1, "hull", LevelBrush.BakeMode.VISUAL_ONLY)
		for sd in [-1.0, 1.0]:
			place_xf(BrushShapes.Shape.BLOCK, Vector3(0.06, 0.5, length * 0.45), Transform3D(basis, a.lerp(b, 0.3) + basis.x * sd * width * 0.47 + up * 0.3), iron, 1, "hull", LevelBrush.BakeMode.VISUAL_ONLY)
		return
	# (plated: the hull's box, a raked bow, the deck's rail, the launch never come)
	place_xf(BrushShapes.Shape.BLOCK, Vector3(width, hgt, length - 1.0), Transform3D(basis, mid - fwd * 0.5 + up * hgt * 0.5), iron, 1, "hull", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	place_xf(BrushShapes.Shape.PYRAMID, Vector3(width, 1.0, hgt), Transform3D(basis * Basis(Vector3(1, 0, 0), PI * 0.5), b - fwd * 1.0 + up * hgt * 0.5), iron, 4, "hull")
	place_xf(BrushShapes.Shape.BLOCK, Vector3(width + 0.06, 0.12, length - 1.0), Transform3D(basis, mid - fwd * 0.5 + up * hgt), rust, 1, "hull", LevelBrush.BakeMode.VISUAL_ONLY)


## Past the bay map: the sea goes on (water slabs at the surface - the terrain's water) west of
## the coast, the grass bank east of it (towards Riverside); drowned columns stand out in it.
func _bay_outskirts() -> void:
	var sea := PixelSurface.new()
	sea.water = true
	sea.color = Color(0.26, 0.62, 0.66)
	var grass := look("grass/grass_meadow_px", 0.0, 0.0, 0.0, Color(0.78, 0.92, 0.62))
	var sz := _size()
	var x0 := -sz.x * 0.5 - MARGIN
	var x1 := sz.x * 0.5 + MARGIN
	var z0 := -sz.y * 0.5 - MARGIN
	var z1 := sz.y * 0.5 + MARGIN
	# (the coast: world x -68.5 - the sea west of it)
	var coast: float = -68.5 - _lay(me).x
	for pr in _ring_cells():
		if pr.get_center().x < coast:
			_flat("outskirts", pr, BAY_WATER_Y, sea)
		else:
			_flat("outskirts", pr, Y0 + 0.5, grass)
	var g := RandomNumberGenerator.new()
	g.seed = hash(me + "columns")
	var placed := 0
	var tries := 0
	while placed < 8 and tries < 80:
		tries += 1
		var p := Vector2(g.randf_range(x0 - 14.0, x1 + 14.0), g.randf_range(z0 - 14.0, z1 + 14.0))
		if p.x > coast - 3.0 or _near_map_or_road(p) or Rect2(Vector2(x0, z0), Vector2(x1 - x0, z1 - z0)).grow(1.0).has_point(p):
			continue
		_bay_feature("pillar", {}, Vector3(p.x, BAY_WATER_Y - 0.8, p.y), -0.5)
		placed += 1


## The parts of `r` outside `hole` (up to four rects).
func _outside_parts(r: Rect2, hole: Rect2) -> Array:
	var i := r.intersection(hole)
	if i.size.x <= 0.0 or i.size.y <= 0.0:
		return [r]
	var out := []
	if i.position.y > r.position.y:
		out.append(Rect2(r.position.x, r.position.y, r.size.x, i.position.y - r.position.y))
	if i.end.y < r.end.y:
		out.append(Rect2(r.position.x, i.end.y, r.size.x, r.end.y - i.end.y))
	if i.position.x > r.position.x:
		out.append(Rect2(r.position.x, i.position.y, i.position.x - r.position.x, i.size.y))
	if i.end.x < r.end.x:
		out.append(Rect2(i.end.x, i.position.y, r.end.x - i.end.x, i.size.y))
	return out


# --- The snow ruins --------------------------------------------------------------------------

## The snow's tile looks: snow (GRASS - marble lifted to blue-white), bare grey rock (ROCK), the
## old works' stone (STONE, PATH), the frozen reservoir (CLAY: ice), the sea bed by the shore.
func _snow_looks(looks: Array[PixelSurface]) -> void:
	looks.resize(TileTerrain.Kind.FLOW + 1)
	var sn := look("rock/marble_1", 0.0, 0.0, 0.0, Color(1.75, 1.85, 2.15))
	sn.contrast = 0.5
	looks[G] = sn
	var rock := look("rock/stone_3", 0.0, 0.06, 0.0, Color(1.2, 1.3, 1.6))
	rock.grime = 0.4
	rock.wall_blend = 0.4
	looks[TileTerrain.Kind.ROCK] = rock
	var pave := look("rock/stone_blocks_granite", 0.1, 0.0, 0.0, Color(1.05, 1.1, 1.2))
	pave.grime = 0.6
	looks[ST] = pave
	looks[P] = pave
	looks[TileTerrain.Kind.CLAY] = look("rock/marble_3", 0.0, 0.0, 0.0, Color(1.6, 2.0, 2.6))
	looks[SA] = look("ground/sand_3_px", 0.0, 0.0, 0.0, Color(0.8, 0.9, 0.95))


func _snow_white() -> PixelSurface:
	return look("rock/marble_1", 0.0, 0.0, 0.0, Color(1.8, 1.9, 2.2))


func _ice() -> PixelSurface:
	return look("", 0.0, 0.0, 0.0, Color(0.66, 0.86, 1.0))


func _old_stone() -> PixelSurface:
	var s := look("rock/stone_wall_stacked", 0.15, 0.1, 0.0, Color(0.95, 1.0, 1.1))
	s.grime = 0.7
	return s


## A roofless ruin: walls broken off at different heights, snow on their tops, a gap for the
## door on `side`.
func _ruin_house(lo: Vector3, hi: Vector3, side: String, door: Array) -> void:
	var stone := _old_stone()
	var t := 0.35
	var dpos := float(door[0]) if side in ["n", "s"] else float(door[1])
	# (pt() is plan + Y0 only: door in plan coordinates = level x / z here)
	for wall in [["n", lo.x, hi.x, lo.z, true], ["s", lo.x, hi.x, hi.z - t, true], ["w", lo.z, hi.z, lo.x, false], ["e", lo.z, hi.z, hi.x - t, false]]:
		var a := float(wall[1])
		while a < float(wall[2]) - 0.01:
			var b := minf(a + 1.0, float(wall[2]))
			var mid := (a + b) * 0.5
			if wall[0] == side and absf(mid - dpos) < 0.7:
				a = b
				continue
			var hh := (hi.y - lo.y) * rng.randf_range(0.35, 1.0)
			var p0 := Vector3(a, lo.y, float(wall[3])) if wall[4] else Vector3(float(wall[3]), lo.y, a)
			var p1 := Vector3(b, lo.y + hh, float(wall[3]) + t) if wall[4] else Vector3(float(wall[3]) + t, lo.y + hh, b)
			box("ruin", p0, p1, stone)
			box("ruin", Vector3(p0.x - 0.03, p1.y, p0.z - 0.03), Vector3(p1.x + 0.03, p1.y + 0.1, p1.z + 0.03), _snow_white(), LevelBrush.BakeMode.VISUAL_ONLY)
			a = b


## Snow-laden pines, ice crystal clusters (pale prisms, leaning out of a common root), standing
## stones with a snow cap, grey boulders.
func _snow_prop(kind: String, c: Vector3) -> void:
	match kind:
		"pine":
			var ts := PixelSurface.new()
			ts.tree = true
			ts.tree_style = 4  # (Pine)
			ts.color = Color(0.62, 0.8, 0.78)
			ts.bark = Color(1.2, 1.1, 1.2)
			var hgt := rng.randf_range(4.0, 5.6)
			place(BrushShapes.Shape.CYLINDER, Vector3(hgt * 0.5, hgt, hgt * 0.5), c, ts, 0.0, 8, "pixel_tree")
		"crystal":
			var n := rng.randi_range(4, 7)
			for i in n:
				var a := TAU * i / n + rng.randf_range(-0.3, 0.3)
				var lean := rng.randf_range(0.1, 0.5) if i > 0 else 0.0
				var dir := Vector3(cos(a), 0, sin(a))
				var hgt := rng.randf_range(0.9, 2.2) * (1.4 if i == 0 else 1.0)
				var w := rng.randf_range(0.28, 0.45)
				var b := Basis(dir.cross(Vector3.UP).normalized(), -lean) if lean > 0.0 else Basis.IDENTITY
				b = b * Basis(Vector3.UP, rng.randf_range(0, TAU))
				var root := c + dir * (0.25 if i > 0 else 0.0)
				var tint := _ice()
				tint.color = Color(0.62, 0.84, 1.0) * rng.randf_range(0.9, 1.12)
				place_xf(BrushShapes.Shape.CYLINDER, Vector3(w, hgt * 0.75, w), Transform3D(b, root + b.y * hgt * 0.375), tint, 4, "crystal", LevelBrush.BakeMode.VISUAL_AND_COLLISION if i == 0 else LevelBrush.BakeMode.VISUAL_ONLY)
				place_xf(BrushShapes.Shape.PYRAMID, Vector3(w, hgt * 0.3, w), Transform3D(b, root + b.y * (hgt * 0.75 + hgt * 0.15) - b.y * 0.0), tint, 4, "crystal")
		"stone":
			var hgt := rng.randf_range(1.6, 2.6)
			var yaw := rng.randf_range(0, TAU)
			place(BrushShapes.Shape.BLOCK, Vector3(0.7, hgt, 0.45), c, _old_stone(), yaw, 1, "stone")
			place(BrushShapes.Shape.BLOCK, Vector3(0.74, 0.12, 0.49), c + Vector3(0, hgt, 0), _snow_white(), yaw, 1, "stone", LevelBrush.BakeMode.VISUAL_ONLY)
		"boulder":
			var rock := look("rock/stone_3", 0.0, 0.05, 0.08, Color(1.2, 1.3, 1.6))
			var sz := rng.randf_range(0.9, 1.5)
			place(BrushShapes.Shape.CYLINDER, Vector3(sz * 1.3, sz * 0.8, sz), c, rock, rng.randf_range(0, TAU), 6, "boulder")
			place(BrushShapes.Shape.PYRAMID, Vector3(sz * 1.1, sz * 0.35, sz * 0.85), c + Vector3(0, sz * 0.8, 0), _snow_white(), rng.randf_range(0, TAU), 6, "boulder", LevelBrush.BakeMode.VISUAL_ONLY)


## The old waterworks: the aqueduct out over the shallows (a channel on arches, the water on
## top, pouring off its end into the bay), broken arch rows, the roofless sluice house's rusted
## gate wheel, the channel head (a stone basin the water wells up in), the dam's sluice
## housings (gates rusted shut) and a seized capstan.
func _snow_feature(kind: String, f: Dictionary, c: Vector3, y: float) -> void:
	var stone := _old_stone()
	var r: Array = f.get("rect", [])
	var rc := Vector3.ZERO
	var rs := Vector2.ZERO
	if not r.is_empty():
		rc = pt((float(r[0]) + float(r[2])) * 0.5, (float(r[1]) + float(r[3])) * 0.5, y)
		rs = Vector2(absf(float(r[2]) - float(r[0])), absf(float(r[3]) - float(r[1])))
	var dirs := {"n": Vector3(0, 0, -1), "s": Vector3(0, 0, 1), "e": Vector3(1, 0, 0), "w": Vector3(-1, 0, 0)}
	var melt := PixelSurface.new()
	melt.water = true
	melt.color = Color(0.5, 0.86, 1.0)
	match kind:
		"aqueduct":
			# (the channel's floor at the rect's y, walls either side, the water in it; arches down
			# to the sea bed under it; the fall off its far end)
			var dv: Vector3 = dirs.get(String(f.get("dir", "w")), Vector3(-1, 0, 0))
			var along_x := absf(dv.x) > 0.5
			var length := rs.x if along_x else rs.y
			var width := rs.y if along_x else rs.x
			var top := rc.y
			var side := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
			var ax := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
			var half_l := ax * length * 0.5
			var half_w := side * width * 0.5
			box("aqueduct", rc - half_l - half_w - Vector3(0, 0.35, 0), rc + half_l + half_w, stone)
			for sd: float in [-1.0, 1.0]:
				var w0 := rc + side * sd * (width * 0.5 - 0.18)
				box("aqueduct", w0 - half_l - side * 0.18, w0 + half_l + side * 0.18 + Vector3(0, 0.55, 0), stone)
			var inner := (half_w - side * 0.36).abs() + ax * 0.0
			var wa := rc - half_l - inner
			var wb := rc + half_l + inner + Vector3(0, 0.38, 0)
			box("aqueduct_water", wa.min(wb), wa.max(wb), melt, LevelBrush.BakeMode.VISUAL_ONLY)
			var n := int(length / 2.0)
			for i in n + 1:
				var p := rc - half_l + ax * (length * float(i) / maxf(n, 1))
				box("aqueduct", p - ax * 0.3 - half_w + Vector3(0, -top + Y0 - 1.2, 0), p + ax * 0.3 + half_w + Vector3(0, -0.35, 0), stone)
			var end := rc + dv * length * 0.5
			prop(PropSpec.Kind.WATERFALL, Vector3(end.x, BAY_WATER_Y - 0.1, end.z) + dv * 0.3, {height = top - BAY_WATER_Y + 0.45, width = width - 0.6}, atan2(dv.x, dv.z))
		"arches":
			var long_x := rs.x >= rs.y
			var span := maxf(rs.x, rs.y)
			var ax := Vector3(1, 0, 0) if long_x else Vector3(0, 0, 1)
			var th := Vector3(0, 0, minf(rs.x, rs.y) * 0.5) if long_x else Vector3(minf(rs.x, rs.y) * 0.5, 0, 0)
			var n := maxi(int(span / 2.4), 1)
			var hgt := 2.8
			for i in n + 1:
				var p := rc - ax * span * 0.5 + ax * span * float(i) / n
				var ph := hgt * (1.0 if rng.randf() < 0.6 else rng.randf_range(0.3, 0.7))
				box("arches", p - ax * 0.35 - th, p + ax * 0.35 + th + Vector3(0, ph, 0), stone)
				box("arches", p - ax * 0.38 - th + Vector3(0, ph, 0) - Vector3(0.02, 0, 0.02), p + ax * 0.38 + th + Vector3(0, ph + 0.1, 0) + Vector3(0.02, 0, 0.02), _snow_white(), LevelBrush.BakeMode.VISUAL_ONLY)
				if i < n and ph >= hgt * 0.99 and rng.randf() < 0.65:
					var q := p + ax * span / n
					box("arches", p - th + Vector3(0, hgt - 0.5, 0), q - ax * 0.0 + th + Vector3(0, hgt, 0), stone)
					box("arches", p - th + Vector3(0, hgt, 0) - Vector3(0.02, 0, 0.02), q + th + Vector3(0, hgt + 0.1, 0) + Vector3(0.02, 0, 0.02), _snow_white(), LevelBrush.BakeMode.VISUAL_ONLY)
		"sluice_ruin":
			# (the gate wheel inside, rusted: a ring and spokes on a post)
			box("sluice", c + Vector3(-0.1, 0, -0.1), c + Vector3(0.1, 1.2, 0.1), _iron())
			place_xf(BrushShapes.Shape.CYLINDER, Vector3(1.1, 0.08, 1.1), Transform3D(Basis(Vector3(1, 0, 0), PI * 0.5), c + Vector3(0, 1.3, 0)), _rust(), 10, "sluice")
		"channel_head":
			# (a round stone basin the meltwater wells up in, spilling into the channels)
			place(BrushShapes.Shape.CYLINDER, Vector3(3.0, 0.7, 3.0), c, stone, 0.0, 10, "channel_head")
			place(BrushShapes.Shape.CYLINDER, Vector3(2.4, 0.04, 2.4), c + Vector3(0, 0.6, 0), melt, 0.0, 10, "channel_head", LevelBrush.BakeMode.VISUAL_ONLY)
			for k in 4:
				var a := TAU * k / 4.0 + PI * 0.25
				box("channel_head", c + Vector3(cos(a) * 1.4 - 0.25, 0, sin(a) * 1.4 - 0.25), c + Vector3(cos(a) * 1.4 + 0.25, 1.5 + rng.randf_range(0, 0.8), sin(a) * 1.4 + 0.25), stone)
		"sluice":
			# (a stone housing on the dam's crest, the iron gate below it rusted shut)
			box("sluice", c + Vector3(-1.1, 0, -0.9), c + Vector3(1.1, 1.8, 0.6), stone)
			box("sluice", c + Vector3(-1.2, 1.8, -1.0), c + Vector3(1.2, 1.95, 0.7), _snow_white(), LevelBrush.BakeMode.VISUAL_ONLY)
			box("sluice", c + Vector3(-0.8, -2.0, 0.6), c + Vector3(0.8, 0.1, 0.75), _rust())
			place_xf(BrushShapes.Shape.CYLINDER, Vector3(0.9, 0.07, 0.9), Transform3D(Basis(Vector3(1, 0, 0), PI * 0.5), c + Vector3(0, 1.1, 0.65)), _iron(), 10, "sluice")
		"capstan":
			place(BrushShapes.Shape.CYLINDER, Vector3(0.8, 0.9, 0.8), c, _iron(), 0.0, 8, "capstan")
			for k in 4:
				var a := TAU * k / 4.0
				place_xf(BrushShapes.Shape.BLOCK, Vector3(1.4, 0.1, 0.1), Transform3D(Basis(Vector3.UP, a), c + Vector3(0, 0.75, 0) + Vector3(cos(a), 0, -sin(a)) * 0.7), look("wood/wood_2", 0, 0, 0, Color(0.55, 0.45, 0.4)), 1, "capstan")


## Past the snow map: the ground runs on as the plans' "beyond" say (snow at its height, the
## sea by the shore), in 8 m cells; pines and crystals out in it.
func _snow_outskirts() -> void:
	var sea := PixelSurface.new()
	sea.water = true
	sea.color = Color(0.26, 0.62, 0.66)
	var sn := _snow_white()
	var sz := _size()
	var x0 := -sz.x * 0.5 - MARGIN
	var x1 := sz.x * 0.5 + MARGIN
	var z0 := -sz.y * 0.5 - MARGIN
	var z1 := sz.y * 0.5 + MARGIN
	for pr in _ring_cells():
		var at := _beyond_at(pr.get_center())
		if String(at[1]) in ["shallows", "channel", "water"]:
			_flat("outskirts", pr, BAY_WATER_Y, sea)
		else:
			_flat("outskirts", pr, Y0 + float(at[0]), sn)
	var g := RandomNumberGenerator.new()
	g.seed = hash(me + "pines")
	var placed := 0
	var tries := 0
	while placed < 10 and tries < 100:
		tries += 1
		var p := Vector2(g.randf_range(x0 - 14.0, x1 + 14.0), g.randf_range(z0 - 14.0, z1 + 14.0))
		if _near_map_or_road(p) or Rect2(Vector2(x0, z0), Vector2(x1 - x0, z1 - z0)).grow(1.0).has_point(p):
			continue
		var at := _beyond_at(p)
		if String(at[1]) in ["shallows", "channel", "water"]:
			continue
		_snow_prop("pine" if placed % 3 != 2 else "crystal", Vector3(p.x, Y0 + float(at[0]) + 0.0, p.y))
		placed += 1


## [height, look] of the ground past the maps at a point (this map's frame): any map's
## "beyond" ground holding it (later maps over earlier), else snow at plan y 3.
func _beyond_at(p: Vector2) -> Array:
	var res := [3.0, "snow"]
	for m2 in MAPS:
		var o2: Vector2 = _lay(m2) - _lay(me)
		for gr in plans[m2]["ground"]:
			if gr.get("beyond", false) and _in(gr["rect"], p.x - o2.x, p.y - o2.y):
				res = [float(gr["y"]), String(gr["look"])]
	return res



## One block under the whole outskirts ring, a little below its lowest cell: the ring's cells
## are flat quads at stepped heights, so where a higher one stands behind a lower one the step
## between them had no face - the view saw through it to the empty background. Now ground.
func _outskirts_backing() -> void:
	if _out_look == null or _out_lo == INF:
		return
	# (a ring of four blocks round the map: nothing under the map itself - its underground)
	var sz := _size()
	var hx := sz.x * 0.5 + MARGIN
	var hz := sz.y * 0.5 + MARGIN
	var f := 30.0
	var y0 := _out_lo - 1.4
	var y1 := _out_lo - 0.9
	for r in [Rect2(-hx - f, -hz - f, (hx + f) * 2.0, f), Rect2(-hx - f, hz, (hx + f) * 2.0, f),
			Rect2(-hx - f, -hz, f, hz * 2.0), Rect2(hx, -hz, f, hz * 2.0)]:
		box("outskirts_backing", Vector3(r.position.x, y0, r.position.y), Vector3(r.end.x, y1, r.end.y), _out_look, LevelBrush.BakeMode.VISUAL_ONLY)


## The ground past the terrain (every map): 4 m cells (one quad each) in a ring out to 20 m -
## the horizon bend (Zone.horizon_bend) moves vertices, and a big slab's far corners would swing
## it through the scene; past 20 m the ground has curved out of sight. This map's frame.
func _ring_cells() -> Array:
	var sz := _size()
	var hole := Rect2(-sz.x * 0.5 - MARGIN, -sz.y * 0.5 - MARGIN, sz.x + MARGIN * 2.0, sz.y + MARGIN * 2.0)
	var far := 30.0  # (was 20: at pitch 15 the view reaches ~30 m in front of the player)
	var cell := 4.0
	var out := []
	var x := hole.position.x - far
	while x < hole.end.x + far - 0.01:
		var xe := minf(x + cell, hole.end.x + far)
		var z := hole.position.y - far
		while z < hole.end.y + far - 0.01:
			var ze := minf(z + cell, hole.end.y + far)
			out.append_array(_outside_parts(Rect2(x, z, xe - x, ze - z), hole))
			z = ze
		x = xe
	# (not over a fog gorge's chasm: the fog's lid lies there - FogSea - the cells round it its rim)
	for ch: Rect2 in _chasms():
		var kept := []
		for pr: Rect2 in out:
			if pr.intersects(ch):
				kept.append_array(_outside_parts(pr, ch))
			else:
				kept.append(pr)
		out = kept
	return out


## Every fog gorge's chasm (its plan's fog rects, past its ends too) in this map's frame.
func _chasms() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for m2 in FOG:
		if not plans.has(m2) or not plans[m2] is Dictionary or not plans[m2].has("fog"):
			continue
		var o: Vector2 = _lay(m2) - _lay(me)
		for r in plans[m2]["fog"]["rects"]:
			out.append(Rect2(float(r[0]) + o.x, float(r[1]) + o.y, float(r[2]) - float(r[0]), float(r[3]) - float(r[1])))
	return out


## A flat quad over plan rect `r` (level space x / z) at height `y`, drawn only.
func _flat(tag: String, r: Rect2, y: float, s: PixelSurface) -> LevelBrush:
	var c := Vector3(r.get_center().x, y, r.get_center().y)
	if tag == "outskirts":
		_out_area += r.get_area()
		_out_y += r.get_area() * y
		if not s.water:
			_out_lo = minf(_out_lo, y)
			if _out_look == null:
				_out_look = s
			# (land: a block down past the terrain's base, not a quad - at pitch 15 the view saw
			# through the step between a lower cell and a higher one behind it, to the black)
			return box(tag, Vector3(r.position.x, minf(y - 1.0, -3.5), r.position.y), Vector3(r.end.x, y, r.end.y), s, LevelBrush.BakeMode.VISUAL_ONLY)
	return place(BrushShapes.Shape.GRID, Vector3(r.size.x, 0.0, r.size.y), c, s, 0.0, 1, tag, LevelBrush.BakeMode.VISUAL_ONLY)


# --- The old forest --------------------------------------------------------------------------

## The forest's tile looks: moss-deep grass over grey stone (GRASS's cap), grey rock (ROCK: the
## gorge walls, the outcrops), dark earth paths, grey cobbles and flags, a stony river bed.
func _forest_looks(looks: Array[PixelSurface]) -> void:
	looks.resize(TileTerrain.Kind.FLOW + 1)
	var grass := PixelSurface.new()
	grass.image = "rock/stone_blocks_granite"
	grass.color = Color(0.86, 0.9, 0.92)
	grass.cap = true
	grass.cap_depth = 0.55
	grass.moss = 0.6
	grass.cap_wear = 0.3
	grass.grime = 0.75
	grass.wall_blend = 0.6
	looks[G] = grass
	var rock := look("rock/stone_3", 0.35, 0.06, 0.0, Color(0.95, 1.0, 1.02))
	rock.grime = 0.6
	rock.wall_blend = 0.4
	looks[TileTerrain.Kind.ROCK] = rock
	looks[DI] = look("ground/brown_earth_2_px", 0.25, 0.0, 0.0, Color(0.88, 0.8, 0.68))
	var cob := look("rock/cobblestone_square", 0.35, 0.0, 0.0, Color(0.95, 0.97, 1.0))
	cob.grime = 0.6
	looks[P] = cob
	var flag := look("rock/stone_blocks_granite", 0.35, 0.0, 0.0, Color(1.0, 1.0, 1.02))
	flag.grime = 0.6
	looks[ST] = flag
	looks[SA] = look("rock/stone_3", 0.3, 0.0, 0.0, Color(0.7, 0.76, 0.72))


func _forest_stone() -> PixelSurface:
	var s := look("rock/stone_blocks_granite", 0.45, 0.08, 0.0, Color(0.96, 0.98, 1.0))
	s.grime = 0.75
	return s


func _moss() -> PixelSurface:
	return look("grass/ground_cover_2", 0.0, 0.0, 0.0, Color(0.48, 0.78, 0.42))


## Ferns (a few green fronds), fallen logs, stumps, mossy grey boulders.
func _forest_prop(kind: String, c: Vector3) -> void:
	var bark := look("wood/wood_2", 0.3, 0.0, 0.0, Color(0.55, 0.44, 0.34))
	match kind:
		"fern":
			var fern := look("grass/ground_cover_2", 0.0, 0.0, 0.0, Color(0.52, 0.95, 0.46))
			for k in 4:
				var a := rng.randf_range(0, TAU)
				var d := rng.randf_range(0.0, 0.6)
				var hh := rng.randf_range(0.5, 0.95)
				place(BrushShapes.Shape.PYRAMID, Vector3(hh * 1.2, hh, hh * 1.2), c + Vector3(cos(a) * d, 0, sin(a) * d), fern, rng.randf_range(0, TAU), 5, "fern", LevelBrush.BakeMode.VISUAL_ONLY)
		"log":
			var yaw := rng.randf_range(0, TAU)
			var ln := rng.randf_range(2.4, 3.6)
			var b := Basis(Vector3.UP, yaw) * Basis(Vector3(0, 0, 1), PI * 0.5)
			place_xf(BrushShapes.Shape.CYLINDER, Vector3(0.6, ln, 0.6), Transform3D(b, c + Vector3(0, 0.3, 0)), bark, 7, "log", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
			place_xf(BrushShapes.Shape.BLOCK, Vector3(ln * 0.6, 0.08, 0.4), Transform3D(Basis(Vector3.UP, yaw), c + Vector3(0, 0.6, 0)), _moss(), 1, "log")
		"stump":
			place(BrushShapes.Shape.CYLINDER, Vector3(0.75, 0.55, 0.75), c, bark, rng.randf_range(0, TAU), 7, "stump")
			place(BrushShapes.Shape.CYLINDER, Vector3(0.62, 0.04, 0.62), c + Vector3(0, 0.55, 0), look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.95, 0.78, 0.55)), 0.0, 7, "stump", LevelBrush.BakeMode.VISUAL_ONLY)
		"boulder":
			var rock := look("rock/stone_3", 0.4, 0.06, 0.08, Color(0.92, 0.96, 1.0))
			var sz := rng.randf_range(0.9, 1.6)
			place(BrushShapes.Shape.CYLINDER, Vector3(sz * 1.3, sz * 0.8, sz), c, rock, rng.randf_range(0, TAU), 6, "boulder")
			place(BrushShapes.Shape.PYRAMID, Vector3(sz * 1.1, sz * 0.3, sz * 0.85), c + Vector3(0, sz * 0.8, 0), _moss(), rng.randf_range(0, TAU), 6, "boulder", LevelBrush.BakeMode.VISUAL_ONLY)


## The forest's set pieces: stone arch bridges (a deck on a vault springing from piers on the
## river bed; `broken`: its first half only), the weir (the stream's forked gate - a sill, piers,
## the slab gate down, the capstan beside it) and the Citadel Gate (pale limestone spires round a
## carved arch, a tunnel in, roots hanging over the mouth).
func _forest_feature(kind: String, f: Dictionary, c: Vector3, y: float) -> void:
	var stone := _forest_stone()
	var r: Array = f.get("rect", [])
	match kind:
		"arch_bridge":
			var ew := String(f.get("dir", "ew")) == "ew"
			var lo := pt(float(r[0]), float(r[1]), y)
			var hi := pt(float(r[2]), float(r[3]), y)
			var ax := Vector3(1, 0, 0) if ew else Vector3(0, 0, 1)
			var length := (hi - lo).dot(ax)
			var broken := bool(f.get("broken", false))
			var n := maxi(int(length / 0.5), 4)
			var bed := pt(0, 0, -1.2).y
			var deck_lo := lo.y - 0.45
			var rise := deck_lo - bed - 0.5
			var cap := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.08, 1.08, 1.08))
			for i in n:
				if broken and i > n / 2:
					break
				var t0 := float(i) / n
				var t1 := float(i + 1) / n
				var tm := (t0 + t1) * 0.5
				var a := lo + ax * length * t0
				var b := hi - ax * length * (1.0 - t1)
				a = Vector3(a.x if ew else lo.x, lo.y, a.z if not ew else lo.z)
				b = Vector3(b.x if ew else hi.x, hi.y, b.z if not ew else hi.z)
				var k := 2.0 * tm - 1.0
				var soffit := bed + rise * sqrt(maxf(1.0 - k * k * k * k, 0.0)) if absf(k) < 0.92 else bed - 0.5
				box("arch_bridge", Vector3(a.x, soffit, a.z), Vector3(b.x, deck_lo, b.z), stone)
				box("arch_bridge", Vector3(a.x, deck_lo, a.z), Vector3(b.x, lo.y, b.z), look("rock/cobblestone_square", 0.3))
				for sd in [0, 1]:
					var s0: Vector3
					var s1: Vector3
					if ew:
						var zs := lo.z if sd == 0 else hi.z - 0.28
						s0 = Vector3(a.x, lo.y, zs)
						s1 = Vector3(b.x, lo.y + 0.6, zs + 0.28)
					else:
						var xs := lo.x if sd == 0 else hi.x - 0.28
						s0 = Vector3(xs, lo.y, a.z)
						s1 = Vector3(xs + 0.28, lo.y + 0.6, b.z)
					box("arch_bridge", s0, s1, stone)
					box("arch_bridge", Vector3(s0.x - 0.03, s1.y, s0.z - 0.03), Vector3(s1.x + 0.03, s1.y + 0.08, s1.z + 0.03), cap, LevelBrush.BakeMode.VISUAL_ONLY)
		"weir":
			var lo := pt(float(r[0]), float(r[1]), y - 0.6)
			var hi := pt(float(r[2]), float(r[3]), y + 0.3)
			box("weir", lo, hi, stone)
			var along_x := (hi.x - lo.x) < (hi.z - lo.z)  # (the sill runs across the stream)
			var mid := (lo + hi) * 0.5
			for sd: float in [-1.0, 1.0]:
				var pc := mid + (Vector3(0, 0, (hi.z - lo.z) * 0.5 * sd) if along_x else Vector3((hi.x - lo.x) * 0.5 * sd, 0, 0))
				box("weir", Vector3(pc.x - 0.35, lo.y, pc.z - 0.35), Vector3(pc.x + 0.35, hi.y + 1.9, pc.z + 0.35), stone)
			var gate_w := Vector3(0.12, 0, (hi.z - lo.z) * 0.5 - 0.35) if along_x else Vector3((hi.x - lo.x) * 0.5 - 0.35, 0, 0.12)
			box("weir", mid - gate_w + Vector3(0, hi.y - mid.y - 0.2, 0), mid + gate_w + Vector3(0, hi.y - mid.y + 0.9, 0), _rust())
			var beam := Vector3(0.18, 0, (hi.z - lo.z) * 0.5 + 0.35) if along_x else Vector3((hi.x - lo.x) * 0.5 + 0.35, 0, 0.18)
			box("weir", mid - beam + Vector3(0, hi.y - mid.y + 1.9, 0), mid + beam + Vector3(0, hi.y - mid.y + 2.15, 0), stone)
			# (the capstan screw beside it: a spoked stone drum)
			var cp := Vector3(hi.x + 1.3, hi.y - 0.3, mid.z)
			place(BrushShapes.Shape.CYLINDER, Vector3(1.0, 0.9, 1.0), cp, stone, 0.0, 8, "weir")
			for k in 4:
				var a := TAU * k / 4.0
				place_xf(BrushShapes.Shape.BLOCK, Vector3(1.6, 0.12, 0.12), Transform3D(Basis(Vector3.UP, a), cp + Vector3(0, 0.75, 0) + Vector3(cos(a), 0, -sin(a)) * 0.8), look("wood/wood_2", 0, 0, 0, Color(0.55, 0.45, 0.4)), 1, "weir")
		"rock_gate":
			# (facing the map, +Z; the tunnel runs back north past the edge along the exit's lane)
			var pale := look("rock/stone_3", 0.3, 0.1, 0.08, Color(1.42, 1.36, 1.22))
			pale.grime = 0.55
			var half := LANE_W * 0.5 + 0.15
			var spire_h := [8.5, 10.5]
			for sd in [0, 1]:
				var sx := -1.0 if sd == 0 else 1.0
				var base := c + Vector3(sx * (half + 1.3), 0, -0.4)
				var hgt: float = spire_h[sd]
				var w := 2.6
				var steps := 4
				for k in steps:
					var t := float(k) / steps
					var ww := w * (1.0 - t * 0.5)
					place(BrushShapes.Shape.CYLINDER, Vector3(ww, hgt / steps + 0.05, ww * 0.9), base + Vector3(sx * t * 0.3, hgt * t, rng.randf_range(-0.1, 0.1)), pale, rng.randf_range(0, TAU), 6, "rock_gate", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
				place(BrushShapes.Shape.PYRAMID, Vector3(w * 0.45, 1.6, w * 0.42), base + Vector3(sx * 0.3, hgt, 0), pale, 0.0, 5, "rock_gate", LevelBrush.BakeMode.VISUAL_ONLY)
				# (the tunnel's walls back along the lane)
				box("rock_gate", c + Vector3(sx * half - 0.4, 0, -6.0) if sx < 0 else c + Vector3(half, 0, -6.0), c + Vector3(-half, 4.2, 0.2) if sx < 0 else c + Vector3(half + 0.4, 4.2, 0.2), pale)
			# (the arch: a lintel mass over the mouth, stepped in at its corners; the roof back)
			box("rock_gate", c + Vector3(-half - 0.6, 3.6, -0.6), c + Vector3(half + 0.6, 6.4, 0.5), pale)
			box("rock_gate", c + Vector3(-half, 3.1, -0.4), c + Vector3(-half + 0.55, 3.6, 0.45), pale)
			box("rock_gate", c + Vector3(half - 0.55, 3.1, -0.4), c + Vector3(half, 3.6, 0.45), pale)
			box("rock_gate", c + Vector3(-half - 0.4, 4.2, -6.0), c + Vector3(half + 0.4, 5.0, -0.6), pale)
			box("rock_gate", c + Vector3(-half, 0.02, -6.0), c + Vector3(half, 4.2, -5.8), look("", 0, 0, 0, Color(0.03, 0.025, 0.02)), LevelBrush.BakeMode.VISUAL_ONLY)
			# (carved pilasters either side of the mouth, a broken balcony over it)
			for sx: float in [-1.0, 1.0]:
				box("rock_gate", c + Vector3(sx * half - 0.22, 0, 0.3), c + Vector3(sx * half + 0.22, 3.1, 0.62), pale)
			box("rock_gate", c + Vector3(-1.2, 6.4, 0.3), c + Vector3(0.8, 6.55, 1.2), look("wood/wood_2", 0, 0, 0, Color(0.6, 0.5, 0.4)))
			# (roots and moss hanging over the mouth)
			var root := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.46, 0.4, 0.3))
			var x := -half
			while x < half:
				var ln := rng.randf_range(0.4, 1.4)
				box("rock_gate", c + Vector3(x, 3.6 - ln, 0.42), c + Vector3(x + 0.1, 3.6, 0.5), root, LevelBrush.BakeMode.VISUAL_ONLY)
				x += rng.randf_range(0.25, 0.55)
			box("rock_gate", c + Vector3(-half - 0.7, 6.4, -0.7), c + Vector3(half + 0.7, 6.6, 0.6), _moss(), LevelBrush.BakeMode.VISUAL_ONLY)
			# (a small tree rooted on the right spire's shoulder)
			var ts := PixelSurface.new()
			ts.tree = true
			ts.color = Color(0.72, 0.88, 0.68)
			place(BrushShapes.Shape.CYLINDER, Vector3(2.2, 3.2, 2.2), c + Vector3(half + 1.6, 6.6, -0.6), ts, 0.0, 8, "pixel_tree")


# --- The wild (references/style/nausicaa_study.md): plan features {kind: wild, rect, y[, wreck]} ----

## A patch of the cleaning wild: soft, pale, swollen living things over dark spore-flecked
## ground - tall cap-stalks hung with threads (their gills glow at night), puffheads, furred
## cushion mounds, curled stalks, spiny fans, a stair of lace-holed pads to climb, and (wreck)
## the ribs of an old made thing with growth through them. Plan metres; the trees of a "forest"
## rect keep out of it (_in_wild).
func _wild(f: Dictionary, y: float) -> void:
	var r: Array = f["rect"]
	var g := RandomNumberGenerator.new()
	g.seed = hash(String(plan["name"]) + "wild" + str(r))
	var W := _wild_looks()
	var x0 := float(r[0])
	var z0 := float(r[1])
	var x1 := float(r[2])
	var z1 := float(r[3])
	var taken := {}  # (cells used by the big pieces)
	var free := func(x: float, z: float) -> bool:
		if _wild_blocked(Vector2(x, z)) or taken.has(Vector2i(floori(x), floori(z))):
			return false
		for e in plan.get("exits", []):
			var info := _exit_frame(e)
			var ec: Vector3 = info[0]
			var o: Vector3 = info[1]
			var rel := Vector2(x, z) - Vector2(ec.x, ec.z)
			if rel.dot(Vector2(o.x, o.z)) > -2.0 and absf(rel.dot(Vector2(-o.z, o.x))) < 2.8:
				return false
		return true
	var take := func(x: float, z: float, rad: float) -> void:
		for cx in range(floori(x - rad), ceili(x + rad)):
			for cz in range(floori(z - rad), ceili(z + rad)):
				if Vector2(cx + 0.5, cz + 0.5).distance_to(Vector2(x, z)) <= rad:
					taken[Vector2i(cx, cz)] = true
	# dark spore-flecked ground under it all (flat discs just over the grass)
	var area := (x1 - x0) * (z1 - z0)
	for k in int(area / 5.0):
		var x := g.randf_range(x0 + 1.0, x1 - 1.0)
		var z := g.randf_range(z0 + 1.0, z1 - 1.0)
		if _wild_blocked(Vector2(x, z)):
			continue
		var d := g.randf_range(2.2, 3.6)
		place(BrushShapes.Shape.CYLINDER, Vector3(d, 0.03, d * g.randf_range(0.7, 1.0)), pt(x, z, y) + Vector3.UP * 0.015, W.floor, g.randf_range(0, TAU), 9, "wild", LevelBrush.BakeMode.VISUAL_ONLY)
	# the dump it's eating: rusted made junk, half sunk, tilted, growth over it
	if f.get("dump", false):
		for k in int(area / 6.0):
			var x := g.randf_range(x0 + 0.8, x1 - 0.8)
			var z := g.randf_range(z0 + 0.8, z1 - 0.8)
			if not free.call(x, z):
				continue
			var c := pt(x, z, y)
			var tilt := Basis(Vector3.UP, g.randf_range(0, TAU)) * Basis(Vector3(1, 0, 0), g.randf_range(-0.5, 0.5))
			if g.randf() < 0.5:
				var sz := Vector3(g.randf_range(0.5, 1.4), g.randf_range(0.3, 0.8), g.randf_range(0.4, 1.0))
				place_xf(BrushShapes.Shape.BLOCK, sz, Transform3D(tilt, c + Vector3.UP * sz.y * 0.25), W.shell, 1, "wild", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
			else:
				var b := tilt * Basis(Vector3(0, 0, 1), PI * 0.5 if g.randf() < 0.5 else 0.0)
				place_xf(BrushShapes.Shape.CYLINDER, Vector3(0.6, 0.9, 0.6), Transform3D(b, c + Vector3.UP * 0.25), W.shell, 8, "wild", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
			if g.randf() < 0.7:
				_wild_cushion(c + Vector3(g.randf_range(-0.4, 0.4), 0.0, g.randf_range(-0.4, 0.4)), g.randf_range(0.5, 1.0), W, g)
	# dust banks where the wild meets open sand: soft billows along its edges (WildFx draws them)
	if f.get("dust", false):
		# (not the south edge - toward the camera: a bank there hid the wild behind it)
		var edges := [[Vector2(x0, z0), Vector2(x1, z0)], [Vector2(x1, z0), Vector2(x1, z1)], [Vector2(x0, z0), Vector2(x0, z1)]]
		for e in edges:
			var a: Vector2 = e[0]
			var b: Vector2 = e[1]
			var t := g.randf_range(0.0, 1.0)
			while t < a.distance_to(b):
				var p := a + (b - a).normalized() * t
				t += g.randf_range(2.2, 3.6)
				if g.randf() < 0.35:
					continue
				for k in g.randi_range(1, 2):
					var q := p + Vector2(g.randf_range(-0.8, 0.8), g.randf_range(-0.8, 0.8))
					if _wild_blocked(q):
						continue
					var rad := g.randf_range(0.5, 1.1)
					var c := pt(q.x, q.y, y)
					_wild_dust.append(Vector4(c.x, c.y + rad * g.randf_range(0.15, 0.55), c.z, rad))
	# the wreck: an old made thing's ribs, half sunk, growth through them
	if f.get("wreck", false):
		var wx := x0 + (x1 - x0) * 0.3
		var wz := z0 + 2.5
		for k in 4:
			take.call(wx + 0.8 + k * 1.5, wz, 1.4)  # (along its length)
		_wild_wreck(pt(wx, wz, y), W, g)
	# the tall cap-stalks, spread out, the pad stair beside the first
	var bigs: Array[Vector2] = []
	for k in 60:
		if bigs.size() >= maxi(3, int(area / 36.0)):  # (one of each giant at least)
			break
		var p := Vector2(g.randf_range(x0 + 2.0, x1 - 2.0), g.randf_range(z0 + 2.0, z1 - 2.0))
		if not free.call(p.x, p.y) or bigs.any(func(q: Vector2) -> bool: return q.distance_to(p) < 3.6):
			continue
		bigs.append(p)
		take.call(p.x, p.y, 1.6)
		var gk := (bigs.size() - 1) % 3  # (dome, cone, puffball in turn)
		_wild_giant(pt(p.x, p.y, y), g.randf_range(3.6, 6.2) * [1.0, 1.1, 0.8][gk], g.randf_range(2.4, 3.4) * [1.0, 0.7, 0.75][gk], gk, W, g)
	if not bigs.is_empty():
		var b := bigs[0]
		var dir := Vector2(1, 0) if b.x < (x0 + x1) * 0.5 else Vector2(-1, 0)
		for k in 3:
			var p := b + dir * (2.4 + k * 2.0) + Vector2(0, (k - 1) * 0.9)
			if p.x < x0 + 1.0 or p.x > x1 - 1.0 or not free.call(p.x, p.y):
				continue
			take.call(p.x, p.y, 1.0)
			_wild_pad(pt(p.x, p.y, y), 0.5 + k * 0.5, g.randf_range(2.2, 2.7), W, g)
	# the spore producers: a cluster of each kind, more in a big patch, each with room round it
	var kinds := [0, 1, 2]
	for k in int(area / 40.0):
		kinds.append(g.randi_range(0, 2))
	var placed_clusters := 0
	for kind in kinds:
		for tries in 40:
			var p := Vector2(g.randf_range(x0 + 1.5, x1 - 1.5), g.randf_range(z0 + 1.5, z1 - 1.5))
			var ok := true
			for dx in [-1.2, 0.0, 1.2]:
				for dz in [-1.0, 0.0, 1.0]:
					if not free.call(p.x + dx, p.y + dz):
						ok = false
			if ok:
				take.call(p.x, p.y, 1.8)
				_wild_spores(pt(p.x, p.y, y), kind, W, g)
				placed_clusters += 1
				break
	print("market tactics %s wild: %d spore clusters" % [me, placed_clusters])
	# the undergrowth, a cell at a time
	for cx in range(ceili(x0), floori(x1)):
		for cz in range(ceili(z0), floori(z1)):
			var x := cx + g.randf_range(0.15, 0.85)
			var z := cz + g.randf_range(0.15, 0.85)
			if not free.call(x, z):
				continue
			var c := pt(x, z, y)
			var v := g.randf()
			if v < 0.16:
				var sk := g.randi_range(0, 2)
				_wild_giant(c, g.randf_range(0.7, 1.7), g.randf_range(0.45, 0.85) * [1.0, 0.7, 0.75][sk], sk, W, g, false)
			elif v < 0.22:
				for k in g.randi_range(1, 3):
					_wild_puff(c + Vector3(g.randf_range(-0.35, 0.35), 0, g.randf_range(-0.35, 0.35)), g.randf_range(0.7, 2.0), W, g)
			elif v < 0.42:
				_wild_cushion(c, g.randf_range(0.6, 1.9), W, g)
			elif v < 0.6:
				_wild_curl(c, g.randf_range(0.8, 1.6), W, g)
			elif v < 0.67:
				_wild_fan(c, g.randf_range(0.5, 0.9), W.coral if g.randf() < 0.6 else W.violet, g)


## The wild's looks (stalks, caps, spores, cushions...): its night glows, the light through its
## flesh, its own colours kept in the desert.
func _wild_looks() -> Dictionary:
	var W := {
		stalk = look("wild/stalk"), gills = look("wild/gills"), spore = look("wild/spore"),
		cushion = look("wild/cushion"), floor = look("wild/floor"), pad = look("wild/pad"), coral = look("wild/coral"),
		violet = look("wild/violet"), shell = look("wild/shell", 0.0, 0.1, 0.0),
	}
	(W.gills as PixelSurface).night_glow = Color(0.62, 0.74, 1.0, 1.0)
	(W.spore as PixelSurface).night_glow = Color(0.62, 0.72, 0.98, 0.6)
	# (at night: cap tops a faint cold glow, stalk feet lit like the refs' glowing trunks)
	W.puff = look("wild/spore")  # (a giant puffball's head: no glow - at that size a glow is a flat disc; pale by self_light)
	W.foot = look("wild/stalk")
	(W.foot as PixelSurface).night_glow = Color(0.4, 0.55, 0.9, 0.5)
	# (the spore producers - references/style/nausicaa/spore_ref_*)
	W.gills_warm = look("wild/gills_warm")
	(W.gills_warm as PixelSurface).night_glow = Color(1.0, 0.62, 0.3, 0.75)
	W.cap_brown = look("wild/cap_brown")
	W.cone = look("wild/cone")
	W.rim = look("wild/stalk", 0.0, 0.0, 0.0, Color(1.08, 1.02, 0.9))
	W.copper = look("wild/stalk", 0.0, 0.0, 0.0, Color(0.95, 0.6, 0.4))
	W.tan = look("wild/stalk", 0.0, 0.0, 0.0, Color(0.9, 0.74, 0.55))
	W.root = look("wild/root")
	W.bark = look("wild/bark_dark")
	W.moss = look("grass/ground_cover_2", 0.0, 0.0, 0.0, Color(0.78, 0.8, 0.55))
	# (fungus flesh: light comes through it - stalks under their caps, gills, spore heads stay pale)
	for k in ["stalk", "foot", "copper", "tan", "rim", "gills", "gills_warm", "spore", "puff"]:
		(W[k] as PixelSurface).self_light = 0.62
	if me in DESERT:
		# (the desert room's palette has no teal: the wild keeps its own colours against the sand)
		for k in W:
			(W[k] as PixelSurface).keep_colour = true
	return W


## A giant spore producer, `h` tall with a head `cw` across - the clusters' mushrooms at tree size
## (references/style/nausicaa/spore_ref_*): 0 dome, 1 bell, 2 puffball. Solid when big.
func _wild_giant(c: Vector3, h: float, cw: float, kind: int, W: Dictionary, g: RandomNumberGenerator, big := true) -> void:
	var a := g.randf_range(0, TAU)
	var lean: Vector3 = Vector3(cos(a), 0, sin(a)) * h * float([0.06, 0.16, 0.08][kind])
	var sw: float = cw * float([0.16, 0.09, 0.12][kind])
	_shroom(c, h, cw, kind, W, g, lean, sw, big)


## One mushroom in its real shape (lathed and swept meshes, not stacked discs): a stalk that
## tapers, bends toward `lean` (sideways metres at the top) and swells at the foot, `sw` thick;
## its head `cw` across at the top -
##   0 a dome: rounded, rolled under at the rim, the warm gill band showing below the rim (ref 1)
##   1 a bell: a cone flaring to its rim, cream at the rim and brown above (ref 2)
##   2 a puffball: a sphere a little wider than tall (ref 3)
func _shroom(base: Vector3, h: float, cw: float, kind: int, W: Dictionary, g: RandomNumberGenerator, lean: Vector3, sw: float, solid := false) -> void:
	var mode := LevelBrush.BakeMode.VISUAL_AND_COLLISION if solid else LevelBrush.BakeMode.VISUAL_ONLY
	var big := cw > 1.2
	var segs := 12 if big else (8 if cw > 0.45 else 6)
	var stalk: PixelSurface = [W.stalk, W.copper, W.tan][kind]
	var r := cw * 0.5
	# the stalk: a curve up to just under the head, a swollen foot, a little wave
	var top_y: float = h - float([r * 0.05, r * 0.1, r * 0.55][kind])
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var wave := g.randf_range(0, TAU)
	var n := 5 if big else 4
	for k in n + 1:
		var t := float(k) / n
		var side := Vector3(cos(wave), 0, sin(wave)) * sin(t * PI) * sw * 0.35
		path.append(Vector3.UP * top_y * t + lean * t * t + side)
		radii.append(sw * 0.5 * (1.0 + 0.7 * pow(1.0 - t, 4.0)) * (1.0 - 0.18 * t))
	var tube := _tube(path, radii, segs if big else maxi(segs - 2, 5))
	_mesh_brush(tube, Transform3D(Basis.IDENTITY, base), stalk, mode)
	var tip := base + path[n]
	var spin := Basis(Vector3.UP, g.randf_range(0, TAU))
	var ring := 6 if big else 4
	match kind:
		0:
			# (the dome: rim rolled under, then a quarter-ellipse up to a flattish crown)
			var hh := cw * 0.36
			var prof := PackedVector2Array([Vector2(r * 0.92, -hh * 0.12)])
			for k in ring + 1:
				var p := float(k) / ring * PI * 0.5 * 0.96
				prof.append(Vector2(r * cos(p) * (1.0 + 0.04 * sin(p * 2.0)), hh * sin(p)))
			_mesh_brush(_lathe(prof, segs), Transform3D(spin, tip), W.cap_brown, mode)
			# (the gill band: an upright ring just inside the rim, facing out - the warm colour
			# showing below the cap's edge; faces turned down never draw in a pixel room)
			var gill := PackedVector2Array([Vector2(r * 0.86, -hh * 0.34), Vector2(r * 0.88, -hh * 0.08)])
			_mesh_brush(_lathe(gill, segs, false, false), Transform3D(spin, tip), W.gills_warm, LevelBrush.BakeMode.VISUAL_ONLY)
		1:
			# (the bell: flared rim, sides curving in to a rounded point)
			var bh := cw * 0.82
			var prof := PackedVector2Array()
			for k in ring + 2:
				var t := float(k) / (ring + 1)
				var w := 1.0 - pow(t, 1.35) * 0.94
				prof.append(Vector2(r * w * (1.0 + 0.08 * (1.0 - t) * (1.0 - t)), bh * t - cw * 0.05))
			var cut := 2
			_mesh_brush(_lathe(prof.slice(0, cut + 1), segs, true, false), Transform3D(spin, tip), W.rim, mode)
			_mesh_brush(_lathe(prof.slice(cut), segs, false, true), Transform3D(spin, tip), W.cone, LevelBrush.BakeMode.VISUAL_ONLY)
		_:
			# (the puffball: a sphere, a little squat, its base round the stalk's top)
			var prof := PackedVector2Array()
			var rings := ring + 2
			for k in rings + 1:
				var p := lerpf(-PI * 0.42, PI * 0.47, float(k) / rings)
				prof.append(Vector2(r * cos(p), r * 0.9 * (sin(p) + sin(PI * 0.42))))
			_mesh_brush(_lathe(prof, segs), Transform3D(spin, tip - Vector3.UP * r * 0.1), W.puff if solid else W.spore, mode)
			_wild_puffs.append(Vector4(tip.x, tip.y + r * 0.7, tip.z, r))


## A surface of revolution: `prof` (radius, height) from the bottom ring up, `segs` round; caps
## closing the bottom / top ring; `down`: the faces turned to look down (an underside).
## [vertices, face indices, face counts] for _mesh_brush.
func _lathe(prof: PackedVector2Array, segs: int, cap_bottom := true, cap_top := true, down := false) -> Array:
	var vs := PackedVector3Array()
	var idx := PackedInt32Array()
	var cnt := PackedInt32Array()
	for p in prof:
		for j in segs:
			var t := TAU * j / segs
			vs.append(Vector3(cos(t) * maxf(p.x, 0.01), p.y, sin(t) * maxf(p.x, 0.01)))
	for i in prof.size() - 1:
		for j in segs:
			var a := i * segs + j
			var b := (i + 1) * segs + j
			var c := (i + 1) * segs + (j + 1) % segs
			var d := i * segs + (j + 1) % segs
			idx.append_array(PackedInt32Array([a, d, c, b] if down else [a, b, c, d]))
			cnt.append(4)
	if cap_bottom:
		for j in segs:
			idx.append(j)
		cnt.append(segs)
	if cap_top:
		var o := (prof.size() - 1) * segs
		for j in segs:
			idx.append(o + segs - 1 - j)
		cnt.append(segs)
	return [vs, idx, cnt]


## A swept tube along `path` (brush-local points), `radii` at each, `segs` round, both ends closed.
func _tube(path: PackedVector3Array, radii: PackedFloat32Array, segs: int) -> Array:
	var vs := PackedVector3Array()
	var idx := PackedInt32Array()
	var cnt := PackedInt32Array()
	for k in path.size():
		var t := (path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]).normalized()
		var nx := t.cross(Vector3(0, 0, 1)).normalized()
		var bz := nx.cross(t)
		for j in segs:
			var a := TAU * j / segs
			vs.append(path[k] + (nx * cos(a) + bz * sin(a)) * radii[k])
	for i in path.size() - 1:
		for j in segs:
			idx.append_array(PackedInt32Array([i * segs + j, (i + 1) * segs + j, (i + 1) * segs + (j + 1) % segs, i * segs + (j + 1) % segs]))
			cnt.append(4)
	for j in segs:
		idx.append(j)
	cnt.append(segs)
	var o := (path.size() - 1) * segs
	for j in segs:
		idx.append(o + segs - 1 - j)
	cnt.append(segs)
	return [vs, idx, cnt]


## A brush of its own mesh (_lathe / _tube), placed by `xf`.
func _mesh_brush(m: Array, xf: Transform3D, s: PixelSurface, mode: LevelBrush.BakeMode) -> LevelBrush:
	var br := LevelBrush.new()
	br.tag = &"wild"
	br.bake_mode = mode
	br.hand_edited = true
	br.vertices = m[0]
	br.face_indices = m[1]
	br.face_counts = m[2]
	br.transform = xf
	br.pixel = s
	data.brushes.append(br)
	return br


## A cluster of spore producers on what they grow from (references/style/nausicaa/spore_ref_*):
##   0 domed caps on tall cream stalks - a warm gill band glowing under each rim - out of a
##     mycelium-bound root chunk
##   1 brown conical caps on thin curving copper stalks, leaning, out of a dark log crusted with
##     white cup fungi
##   2 fluffy white puffballs on slender tan stalks out of a mossy log
## Stalks bend a little, each its own height; the tallest at the back (north: away from the camera).
func _wild_spores(c: Vector3, kind: int, W: Dictionary, g: RandomNumberGenerator) -> void:
	var yaw := g.randf_range(0, TAU)
	var turn := Basis(Vector3.UP, yaw)
	var top := 0.0
	var spread := Vector2(0.55, 0.4)
	match kind:
		0:
			# (the root chunk: a low dark lump, pale threads across its sides, moss on top)
			place(BrushShapes.Shape.CYLINDER, Vector3(1.6, 0.42, 1.25), c, W.root, yaw, 9, "wild", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
			place(BrushShapes.Shape.CYLINDER, Vector3(1.25, 0.12, 1.0), c + Vector3.UP * 0.42, W.cushion, yaw, 8, "wild", LevelBrush.BakeMode.VISUAL_ONLY)
			top = 0.5
		_:
			# (a log lying along the turn, half sunk)
			var ln := g.randf_range(2.0, 2.6)
			var dia := g.randf_range(0.6, 0.8)
			var b := turn * Basis(Vector3(0, 0, 1), PI * 0.5)
			place_xf(BrushShapes.Shape.CYLINDER, Vector3(dia, ln, dia), Transform3D(b, c + Vector3.UP * dia * 0.38), W.bark, 8, "wild", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
			top = dia * 0.86
			spread = Vector2(ln * 0.32, 0.18)
			if kind == 1:
				for k in 16:
					# (white cup fungi crusting its top and near side)
					var along := g.randf_range(-ln * 0.4, ln * 0.4)
					var a := g.randf_range(-0.9, 1.4)
					var p := c + turn * Vector3(along, dia * 0.38 + sin(a + PI * 0.5) * dia * 0.5, cos(a + PI * 0.5) * dia * 0.5)
					var d := g.randf_range(0.1, 0.17)
					place(BrushShapes.Shape.CYLINDER, Vector3(d, 0.05, d), p, W.spore, 0.0, 6, "wild", LevelBrush.BakeMode.VISUAL_ONLY)
			else:
				for k in 4:
					var along := g.randf_range(-ln * 0.4, ln * 0.4)
					var w := g.randf_range(0.4, 0.8)
					place(BrushShapes.Shape.CYLINDER, Vector3(w, 0.1, minf(w, dia * 0.8)), c + turn * Vector3(along, top - 0.06, 0.0), W.moss, yaw, 7, "wild", LevelBrush.BakeMode.VISUAL_ONLY)
	var n := g.randi_range(7, 13) if kind != 0 else g.randi_range(8, 14)
	for k in n:
		var off := Vector2(g.randf_range(-1, 1) * spread.x, g.randf_range(-1, 1) * spread.y)
		var base := c + turn * Vector3(off.x, 0.0, off.y) + Vector3.UP * (top - 0.04)
		var back := clampf(-(base - c).z * 0.8 + 0.5, 0.2, 1.0)  # (taller toward the back)
		var h: float
		var lean := Vector3(g.randf_range(-0.25, 0.25), 0.0, g.randf_range(-0.2, 0.2))
		match kind:
			0:
				h = g.randf_range(0.7, 2.1) * (0.7 + 0.5 * back)
				_shroom(base, h, g.randf_range(0.36, 0.62) * (0.7 + h * 0.2), 0, W, g, lean * h * 0.4, g.randf_range(0.1, 0.14))
			1:
				h = g.randf_range(1.0, 2.2) * (0.75 + 0.4 * back)
				lean += (base - c).normalized() * 0.5 + Vector3(0.35, 0, 0) * (1.0 if yaw > PI else -1.0)
				_shroom(base, h, g.randf_range(0.3, 0.44), 1, W, g, lean * h * 0.45, 0.07)
			_:
				h = g.randf_range(0.6, 1.5) * (0.75 + 0.4 * back)
				_shroom(base, h, g.randf_range(0.34, 0.48), 2, W, g, lean * h * 0.3, 0.09)


## A spore head on a thin stalk: a small puffball.
func _wild_puff(c: Vector3, h: float, W: Dictionary, g: RandomNumberGenerator) -> void:
	_shroom(c, h, g.randf_range(0.4, 0.6), 2, W, g, Vector3(g.randf_range(-0.2, 0.2), 0, g.randf_range(-0.2, 0.2)) * h, 0.08)


## A furred mound: a lumpy cluster of low rounded humps (lathed domes, squashed and turned),
## the biggest in the middle; the big ones solid.
func _wild_cushion(c: Vector3, d: float, W: Dictionary, g: RandomNumberGenerator) -> void:
	var mode := LevelBrush.BakeMode.VISUAL_AND_COLLISION if d > 1.3 else LevelBrush.BakeMode.VISUAL_ONLY
	var n := 1 + int(d * 2.0)
	var top := 0.0
	for k in n:
		var w := d * (0.7 if k == 0 else g.randf_range(0.3, 0.5))
		var a := g.randf_range(0, TAU)
		var off := Vector3.ZERO if k == 0 else Vector3(cos(a), 0, sin(a)) * d * g.randf_range(0.25, 0.42)
		var hh := w * g.randf_range(0.36, 0.48)
		var prof := PackedVector2Array([Vector2(w * 0.5, -0.04)])
		for j in 4:
			var p := float(j + 1) / 4.0 * PI * 0.5 * 0.94
			prof.append(Vector2(w * 0.5 * cos(p), hh * sin(p)))
		var xf := Transform3D(Basis(Vector3.UP, g.randf_range(0, TAU)).scaled(Vector3(1.0, 1.0, g.randf_range(0.75, 1.0))), c + off)
		_mesh_brush(_lathe(prof, 9 if w > 0.8 else 7), xf, W.cushion, mode if k == 0 else LevelBrush.BakeMode.VISUAL_ONLY)
		top = maxf(top, hh)
	if g.randf() < 0.35:
		_shroom(c + Vector3.UP * (top - 0.05), 0.25, 0.22, 2, W, g, Vector3.ZERO, 0.05)


## A stalk curled over at the top (segments along an arc), a pale tip.
func _wild_curl(c: Vector3, h: float, W: Dictionary, g: RandomNumberGenerator) -> void:
	var yaw := g.randf_range(0, TAU)
	var turn := Basis(Vector3.UP, yaw)
	var seg := h / 6.0
	var p := c
	var ang := 0.0
	for k in 9:
		var dir := turn * Vector3(sin(ang), cos(ang), 0)
		var b := Basis(turn * Vector3(cos(ang), -sin(ang), 0), dir, turn * Vector3(0, 0, 1))
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.08, seg * 1.15, 0.08), Transform3D(b, p + dir * seg * 0.5), W.stalk, 1, "wild")
		p += dir * seg
		if k >= 4:
			ang += 0.62
	place(BrushShapes.Shape.BLOCK, Vector3(0.12, 0.12, 0.12), p - Vector3.UP * 0.06, W.spore, 0.0, 1, "wild", LevelBrush.BakeMode.VISUAL_ONLY)


## A spiny fan: spikes out and up from a short stem.
func _wild_fan(c: Vector3, s: float, look_: PixelSurface, g: RandomNumberGenerator) -> void:
	place(BrushShapes.Shape.CYLINDER, Vector3(0.12, 0.3 * s, 0.12), c, look_, 0.0, 5, "wild", LevelBrush.BakeMode.VISUAL_ONLY)
	var top := c + Vector3.UP * 0.3 * s
	for k in 11:
		var a := g.randf_range(0, TAU)
		var up := g.randf_range(0.25, 1.0)
		var dir := Vector3(cos(a) * (1.0 - up * 0.6), up, sin(a) * (1.0 - up * 0.6)).normalized()
		var ln := g.randf_range(0.35, 0.75) * s
		var side := dir.cross(Vector3(0.3, 0.1, 1.0)).normalized()
		var b := Basis(side, dir, side.cross(dir)).orthonormalized()
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.045, ln, 0.045), Transform3D(b, top + dir * ln * 0.5), look_, 1, "wild")


## A lace-holed pad on a stalk at `h` (a step of the pad stair), solid.
func _wild_pad(c: Vector3, h: float, d: float, W: Dictionary, g: RandomNumberGenerator) -> void:
	place(BrushShapes.Shape.CYLINDER, Vector3(0.32, h, 0.32), c, W.stalk, 0.0, 7, "wild")
	place(BrushShapes.Shape.CYLINDER, Vector3(d, 0.16, d * g.randf_range(0.8, 0.95)), c + Vector3.UP * (h - 0.16), W.pad, g.randf_range(0, TAU), 12, "wild")
	place(BrushShapes.Shape.CYLINDER, Vector3(d * 0.85, 0.03, d * 0.75), c + Vector3.UP * (h - 0.19), W.gills, 0.0, 10, "wild", LevelBrush.BakeMode.VISUAL_ONLY)


## An old made thing's ribs (a hull or a machine's frame) along +X, half sunk, leaning: the
## only straight lines in the wild, with cushions and caps growing on and through them.
func _wild_wreck(c: Vector3, W: Dictionary, g: RandomNumberGenerator) -> void:
	var ln := 6.0
	place_xf(BrushShapes.Shape.BLOCK, Vector3(ln, 0.35, 0.5), Transform3D(Basis(Vector3(0, 0, 1), 0.06), c + Vector3(ln * 0.5, 0.05, 0)), W.shell, 1, "wild", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	for k in 6:
		if k == 4:
			continue  # (one rib gone)
		var x := 0.4 + k * 1.05
		var hh := 2.6 - k * 0.22 + g.randf_range(-0.2, 0.2)
		var lean := Basis(Vector3(1, 0, 0), g.randf_range(-0.08, 0.08))
		for sd: float in [-1.0, 1.0]:
			if k == 5 and sd > 0.0:
				continue  # (broken off)
			var tilt := Basis(Vector3(1, 0, 0), sd * 0.32)
			var b := lean * tilt
			place_xf(BrushShapes.Shape.BLOCK, Vector3(0.22, hh, 0.26), Transform3D(b, c + Vector3(x, 0, 0) + b * Vector3(0, hh * 0.5 - 0.3, sd * 0.2) + Vector3(0, 0, sd * 0.9)), W.shell, 1, "wild", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
		if k < 3:
			place_xf(BrushShapes.Shape.BLOCK, Vector3(0.24, 0.24, 2.4), Transform3D(lean, c + Vector3(x, hh * 0.92 - 0.3, 0)), W.shell, 1, "wild")
	for k in 4:
		_wild_cushion(c + Vector3(g.randf_range(0.5, ln - 0.5), 0, g.randf_range(-1.2, 1.2)), g.randf_range(0.6, 1.2), W, g)
	_wild_giant(c + Vector3(1.6, 0.0, 0.3), 3.0, 1.5, 0, W, g, false)
	_wild_puff(c + Vector3(3.4, 0.0, -0.4), 2.4, W, g)


## What the wild can't grow on: anything built, water, open holes, shifting sand.
func _wild_blocked(p: Vector2) -> bool:
	for key in ["houses", "walls", "steps"]:
		for h in plan.get(key, []):
			if _in(h["rect"], p.x, p.y):
				return true
	for g in plan["ground"]:
		var lk := String(g["look"])
		if (lk in WATER_LOOKS or lk in ["hole", "shiftsand", "rock", "rockgrey"]) and _in(g["rect"], p.x, p.y) and not g.get("beyond", false):
			return true
	for f in plan.get("features", []):
		if String(f.get("kind", "")) == "sand_flow" and _in(f["rect"], p.x, p.y):
			return true
		if f.has("at") and not f.has("rect") and p.distance_to(Vector2(float(f["at"][0]), float(f["at"][1]))) < 2.5:
			return true  # (clear of spires, columns, set pieces standing in it)
	return false


## Whether a plan point is inside one of the plan's wild patches (or within `margin` of one).
func _in_wild(p: Vector2, margin := 0.0) -> bool:
	for f in plan.get("features", []):
		if String(f.get("kind", "")) != "wild":
			continue
		var r: Array = f["rect"]
		if p.x > float(r[0]) - margin and p.x < float(r[2]) + margin and p.y > float(r[1]) - margin and p.y < float(r[3]) + margin:
			return true
	return false


## Past the forest maps: the ground runs on as the plans' "beyond" say (grass at its height, the
## river at the water's), in the ring's cells; the plans' own "forest" rects put trees out there.
func _forest_outskirts() -> void:
	var river := PixelSurface.new()
	river.water = true
	river.color = Color(0.2, 0.5, 0.46)
	var grass := look("grass/grass_meadow_px", 0.0, 0.0, 0.0, Color(0.6, 0.8, 0.52))
	for pr in _ring_cells():
		var at := _beyond_at(pr.get_center())
		if String(at[1]) == "water":
			_flat("outskirts", pr, BAY_WATER_Y, river)
		else:
			_flat("outskirts", pr, Y0 + float(at[0]), grass)


# --- Underground (the plan's "layers" of kind underground + its "underground") -------------------

var _ug_boxes: Array[AABB] = []  # (level space, before the turn: where the player is underground)
var _ug_lamps := PackedVector4Array()
var _ug_cols := PackedColorArray()


## The underground layers' floors (the map editor's grid) as {rect, y, look, pool, bottom,
## surface}: a "pool" tile is water 0.15 under its tile's height over a bed 0.8 under it.
func _under_floors() -> Array:
	var out := []
	for L in plan.get("layers", []):
		if String(L.get("kind", "underground")) != "underground":
			continue
		for g in L["ground"]:
			var r: Array = [float(g["rect"][0]), float(g["rect"][1]), float(g["rect"][2]), float(g["rect"][3])]
			var y := float(g["y"])
			var pool := String(g["look"]) == "pool"
			out.append({rect = r, y = y, look = String(g["look"]), pool = pool, bottom = y - 0.8, surface = y - 0.15})
	return out


## The underground floor's height (plan) under a plan point (the highest floor rect holding it).
func _under_y(x: float, z: float) -> float:
	var best := -INF
	for f in _under_floors():
		var r: Array = f["rect"]
		if x >= r[0] and x <= r[2] and z >= r[1] and z <= r[3]:
			best = maxf(best, float(f["bottom"]) if f["pool"] else float(f["y"]))
	return best if best > -INF else float(plan["underground"].get("bottom", -10.0)) + 1.0


## A box between plan corners (x, z; y plan heights).
func _ubox(tag: String, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, s: PixelSurface, mode := LevelBrush.BakeMode.VISUAL_AND_COLLISION) -> LevelBrush:
	return box(tag, pt(x0, z0, y0), pt(x1, z1, y1), s, mode)


## The underground under the map (as zones/tiers' underworks, from the plan): each floor rect a
## solid block from the bottom up to its height - a higher floor's block is the cliff down to its
## lower neighbour - pools sunk in; the outer walls full height except on the `open` sides (the
## camera's: a lip a little over each floor there, looked into as a cut-away); the shafts'
## chimneys and ladders up through the ground (its hole tiles) to the surface; ladders inside;
## lamps; the dressing. Brushes tagged "under...": the surface dissolves away over them while
## the player is down there (LevelData.pixel_underground, _under_settings).
func _underground() -> void:
	_ug_boxes.clear()
	_ug_lamps = PackedVector4Array()
	_ug_cols = PackedColorArray()
	if not plan.has("underground"):
		return
	var ug: Dictionary = plan["underground"]
	var bottom := float(ug["bottom"])
	var top := float(ug["wall_top"])
	var ed: Dictionary = ug["edges"]
	var n := float(ed["north"])
	var w := float(ed["west"])
	var so := float(ed["south"])
	var e := float(ed["east"])
	var open: Array = ug.get("open", ["s"])
	var t := 0.6
	var wall := look("rock/stone_3", 0.45, 0.15, 0.015, Color(0.78, 0.84, 0.86))
	wall.grime = 0.9
	var cave := look("rock/stone_3", 0.35, 0.1, 0.05, Color(0.7, 0.76, 0.78))
	cave.grime = 0.8
	var cap := look("rock/stone_blocks_granite", 0.3, 0.0, 0.0, Color(1.0, 1.02, 1.0))
	var styles := {
		"cobble": look("rock/cobblestone_square", 0.35, 0.0, 0.0, Color(0.82, 0.86, 0.88)),
		"rock": cave,
		"grass": look("grass/ground_cover_2", 0.0, 0.0, 0.02, Color(0.5, 0.9, 0.48)),
		"stone": look("rock/stone_blocks_granite", 0.3, 0.05, 0.0, Color(0.86, 0.88, 0.86)),
		"dirt": look("ground/brown_earth_2_px", 0.25, 0.0, 0.03, Color(0.74, 0.7, 0.62)),
		# (the clean layer under the wild - references/story/cleaning_wild.md: fine white sand,
		# pale stone)
		"sand": look("wild/white_sand", 0.0, 0.0, 0.0, Color(1.12, 1.12, 1.1)),
		"pale": look("rock/stone_3", 0.1, 0.05, 0.02, Color(1.38, 1.38, 1.32)),
	}
	(styles["sand"] as PixelSurface).self_light = 0.45  # (white sand stays pale in the dim cave)
	if me in FOG:
		# (under the fog: no cave - the day comes down through the milk, soft and even from above)
		for st: PixelSurface in [wall, cave, cap] + styles.values():
			st.self_light = 0.92  # (no sun shapes down here: the light's the fog's, even)
			st.color = st.color.lerp(Color(0.8, 0.86, 0.9), 0.35)
	var water := PixelSurface.new()
	water.water = true
	var wc: Array = ug.get("water", [0.14, 0.34, 0.38])
	water.color = Color(float(wc[0]), float(wc[1]), float(wc[2]))
	var floors: Array = []  # ([rect, y]: the lips along the open sides follow them)
	for f in _under_floors():
		var r: Array = f["rect"]
		if f["pool"]:
			_ubox("under_floor", r[0], bottom, r[1], r[2], f["bottom"], r[3], cave)
			_ubox("under_pool", r[0], float(f["surface"]) - 0.25, r[1], r[2], f["surface"], r[3], water, LevelBrush.BakeMode.VISUAL_ONLY)
			floors.append([r, float(f["surface"]) + 0.3])
		else:
			_ubox("under_floor", r[0], bottom, r[1], r[2], f["y"], r[3], styles.get(f["look"], cave))
			floors.append([r, float(f["y"])])
		# (underground while inside it, from under its floor up to the walls' top)
		var fy: float = float(f["bottom"]) - 0.5 if f["pool"] else float(f["y"]) - 1.0
		_ug_boxes.append(AABB(pt(r[0], r[1], fy), Vector3(float(r[2]) - float(r[0]), top - fy, float(r[3]) - float(r[1]))))
	# the closed sides full height
	if not "n" in open:
		_ubox("under_wall", w - t, bottom, n - t, e + t, top, n, wall)
	if not "s" in open:
		_ubox("under_wall", w - t, bottom, so, e + t, top, so + t, wall)
	if not "w" in open:
		_ubox("under_wall", w - t, bottom, n, w, top, so, wall)
	if not "e" in open:
		_ubox("under_wall", e, bottom, n, e + t, top, so, wall)
	# the open sides: a lip a little over each floor along them
	for fl in floors:
		var r: Array = fl[0]
		var y: float = fl[1]
		if "s" in open and is_equal_approx(r[3], so):
			_ubox("under_wall", r[0], bottom, so, r[2], y + 0.4, so + t, wall)
			_ubox("under_wall", float(r[0]) - 0.05, y + 0.4, so - 0.05, float(r[2]) + 0.05, y + 0.52, so + t + 0.05, cap)
		if "e" in open and is_equal_approx(r[2], e):
			_ubox("under_wall", e, bottom, r[1], e + t, y + 0.4, r[3], wall)
			_ubox("under_wall", e - 0.05, y + 0.4, float(r[1]) - 0.05, e + t + 0.05, y + 0.52, float(r[3]) + 0.05, cap)
	# the shafts: chimney walls (inside the hole's own sides) from the walls' top up to the deck,
	# the ladder on the north one (climbed from the south, the deck behind its top)
	var ct := 0.3
	for sh in ug.get("shafts", []):
		var hole: Array = sh["rect"]
		var deck := float(sh["deck"])
		var foot := float(sh["foot"])
		var sides: Array = sh.get("walls", ["n", "w", "e"])
		if "n" in sides:
			_ubox("under_chimney", hole[0], top, hole[1], hole[2], deck, float(hole[1]) + ct, wall)
		if "w" in sides:
			_ubox("under_chimney", hole[0], top, float(hole[1]) + ct, float(hole[0]) + ct, deck, hole[3], wall)
		if "e" in sides:
			_ubox("under_chimney", float(hole[2]) - ct, top, float(hole[1]) + ct, hole[2], deck, hole[3], wall)
		var at := pt((float(hole[0]) + float(hole[2])) * 0.5, float(hole[1]) + ct + 0.06, foot)
		var lh := deck - foot
		# (climbed and collided with; drawn by the room - _under_ladder - held in the snapshots
		# with the chimney, as the tiers' shafts)
		prop(PropSpec.Kind.LADDER, at, {height = lh, no_batch = true, drawn = false})
		_under_ladder(at, lh)
		# (underground in the shaft from its foot to a metre over its deck - on the ladder's top)
		_ug_boxes.append(AABB(pt(hole[0], hole[1], foot - 0.5), Vector3(float(hole[2]) - float(hole[0]), deck + 1.0 - foot + 0.5, float(hole[3]) - float(hole[1]))))
	# ladders inside (onto shelves): drawn as props
	var yaws := {"s": 0.0, "n": PI, "e": PI * 0.5, "w": -PI * 0.5}
	for l in ug.get("ladders", []):
		var la: Array = l["at"]
		var lp := pt(la[0], la[1], float(l["y0"]))
		var lh2 := float(l["y1"]) - float(l["y0"])
		var ly: float = yaws.get(String(l.get("dir", "s")), 0.0)
		prop(PropSpec.Kind.LADDER, lp, {height = lh2, drawn = false}, ly)
		_brush_ladder(lp, lh2, ly)
	for l in ug.get("lamps", []):
		var la: Array = l["at"]
		var p := pt(la[0], la[2], float(la[1]))
		_ug_lamps.append(Vector4(p.x, p.y, p.z, float(l["radius"])))
		_ug_cols.append(Color(l["color"][0], l["color"][1], l["color"][2], float(l["strength"])))
	_under_dress(ug)


## The underground's settings on the level (after the turn: x and z negated) - the cut, where,
## its lamps first (the room takes MAX_LAMPS).
func _under_settings() -> void:
	if not plan.has("underground"):
		return
	var ug: Dictionary = plan["underground"]
	data.pixel_underground = Vector2(float(ug["cut_y"]) + Y0, Y0 - 0.5)
	var boxes: Array[AABB] = []
	for bx: AABB in _ug_boxes:
		boxes.append(AABB(Vector3(-bx.end.x, bx.position.y, -bx.end.z), bx.size))
	data.pixel_underground_boxes = boxes
	var lamps := PackedVector4Array()
	var cols := PackedColorArray()
	for i in _ug_lamps.size():
		var v := _ug_lamps[i]
		lamps.append(Vector4(-v.x, v.y, -v.z, v.w))
		cols.append(_ug_cols[i])
	lamps.append_array(data.pixel_lamps)
	cols.append_array(data.pixel_lamp_colors)
	data.pixel_lamps = lamps
	data.pixel_lamp_colors = cols


## A shaft ladder's rails and rungs as underground room brushes (as a Ladder of `height` at `at`,
## facing +Z, has them: 0.5 m wide, 0.06 m rails, rungs every 0.3 m from 0.3 m).
## A ladder drawn by the room (the Ladder prop beside it with drawn = false climbs and
## collides): its rails and rungs as Ladder lays them out (0.5 m wide, 0.06 m rails, rungs every
## 0.3 m from 0.3 m), at `at` turned `yaw` (climbed from its +Z) - lit, shadowed, rained on
## as the room is.
func _brush_ladder(at: Vector3, height: float, yaw: float) -> void:
	var rail := look("wood/wood_2", 0.0, 0.0, 0.0, Color(1.1, 0.86, 0.62))
	var rung := look("wood/wood_2", 0.0, 0.0, 0.0, Color(1.25, 1.0, 0.72))
	var b := Basis(Vector3.UP, yaw)
	var hw := 0.25
	var rs := 0.06
	var cnt := maxi(int(floorf((height - 0.3) / 0.3 + 0.001)) + 1, 1)
	var top := 0.3 + (cnt - 1) * 0.3 + rs * 0.5
	for sx in [-1.0, 1.0]:
		place(BrushShapes.Shape.BLOCK, Vector3(rs, top, rs), at + b * Vector3(sx * (hw + rs * 0.5), 0.0, 0.0), rail, yaw, 1, "ladder", LevelBrush.BakeMode.VISUAL_ONLY)
	for i in cnt:
		place(BrushShapes.Shape.BLOCK, Vector3(hw * 2.0, 0.05, 0.05), at + b * Vector3(0.0, 0.3 + i * 0.3 - 0.025, 0.0), rung, yaw, 1, "ladder", LevelBrush.BakeMode.VISUAL_ONLY)


## A signpost's post and frame as brushes (Signpost with frame_drawn = false draws the faces -
## the writing - and reads): as Signpost lays them out (post 0.12, frame 0.05, board 0.08 deep,
## the board's centre 1.15 m up), at `at` turned `yaw`.
func _brush_sign(at: Vector3, board: Vector2, yaw: float) -> void:
	var frame := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.5, 0.36, 0.24))
	var b := Basis(Vector3.UP, yaw)
	var cy := 1.15
	var top := cy + board.y * 0.5 - 0.05
	place(BrushShapes.Shape.BLOCK, Vector3(0.12, top, 0.12), at + b * Vector3(0.0, 0.0, -0.04 - 0.06), frame, yaw, 1, "sign")
	var fy := board.y + 0.1
	place(BrushShapes.Shape.BLOCK, Vector3(board.x + 0.1, fy, 0.08 - 0.012), at + b * Vector3(0.0, cy - fy * 0.5, 0.0), frame, yaw, 1, "sign", LevelBrush.BakeMode.VISUAL_ONLY)


## A town map (not the desert, bay, snow or forest): where the town's own customs show.
func _in_town() -> bool:
	return not (me in DESERT or me in BAY or me in SNOW or me in FOREST or me in FOG)


## A rag tree by a spring (Scotland's clootie wells: a strip of the sick one's clothes dipped and
## tied to the tree; as the cloth rots, the sickness fades - references/story/folklore.md): a small
## tree hung low all round with strips, new ones bright, old ones grey. Town maps only.
func _rag_tree(at: Vector3) -> void:
	if not _in_town():
		return
	var ts := PixelSurface.new()
	ts.tree = true
	place(BrushShapes.Shape.CYLINDER, Vector3(1.9, 2.8, 1.9), at, ts, 0.0, 8, "pixel_tree")
	var g := RandomNumberGenerator.new()
	g.seed = hash(at)
	var cols := [Color(0.85, 0.24, 0.2), Color(0.92, 0.9, 0.84), Color(0.3, 0.45, 0.75), Color(0.85, 0.72, 0.3), Color(0.55, 0.55, 0.52), Color(0.6, 0.58, 0.55)]
	for k in 18:
		var a := g.randf_range(0.0, TAU)
		var r := g.randf_range(0.55, 0.95)
		var top := g.randf_range(1.15, 1.5)
		var ln := g.randf_range(0.25, 0.5)
		var p := at + Vector3(cos(a) * r, top, sin(a) * r)
		var strip := look("", 0, 0, 0, cols[g.randi_range(0, cols.size() - 1)])
		strip.self_light = 0.7  # (cloth in the crown's shade still shows its colour)
		strip.keep_colour = true
		box("custom", p - Vector3(0.03, ln, 0.015), p + Vector3(0.03, 0.0, 0.015), strip, LevelBrush.BakeMode.VISUAL_ONLY)


## A broadcast piece's body (Broadcast.static_boxes) as brushes at `at` turned `yaw`: each box
## a block in its colour (a look per colour).
func _brush_broadcast(at: Vector3, style: String, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var looks := {}
	for bx in preload("res://game/world/props/broadcast.gd").static_boxes(style):
		var cc: Vector3 = bx[0]
		var hh: Vector3 = bx[1]
		var col: Color = bx[2]
		if not looks.has(col):
			var lk := look("", 0.0, 0.0, 0.0, col)
			lk.keep_colour = true  # (ivory, brass, charcoal: the newer layer's colours, not the room's palette)
			looks[col] = lk
		place(BrushShapes.Shape.BLOCK, hh * 2.0, at + b * (cc - Vector3(0.0, hh.y, 0.0)), looks[col], yaw, 1, "broadcast", LevelBrush.BakeMode.VISUAL_ONLY)


func _under_ladder(at: Vector3, height: float) -> void:
	var rail := look("wood/wood_2", 0.0, 0.0, 0.0, Color(1.5, 1.15, 0.8))
	var rung := look("wood/wood_2", 0.0, 0.0, 0.0, Color(1.7, 1.3, 0.9))
	var hw := 0.25
	var rs := 0.06
	var cnt := maxi(int(floorf((height - 0.3) / 0.3 + 0.001)) + 1, 1)
	var top := 0.3 + (cnt - 1) * 0.3 + rs * 0.5
	for sx in [-1.0, 1.0]:
		var x: float = at.x + sx * (hw + rs * 0.5)
		box("under_ladder", Vector3(x - rs * 0.5, at.y, at.z - rs * 0.5), Vector3(x + rs * 0.5, at.y + top, at.z + rs * 0.5), rail)
	for i in cnt:
		var y := at.y + 0.3 + i * 0.3
		box("under_ladder", Vector3(at.x - hw, y - 0.025, at.z - 0.025), Vector3(at.x + hw, y + 0.025, at.z + 0.025), rung)


## The underground's dressing (plan underground.features): torches, crystals, glowing mushrooms,
## a chest, roots down the back wall, barrels, crates, stalagmites, boulders, ferns.
func _under_dress(ug: Dictionary) -> void:
	var rr := RandomNumberGenerator.new()
	rr.seed = 11
	var rock := look("rock/stone_3", 0.4, 0.1, 0.05, Color(0.8, 0.84, 0.86))
	var crystal := look("", 0.0, 0.0, 0.0, Color(0.55, 1.9, 1.7))
	var crystal_dim := look("", 0.0, 0.0, 0.0, Color(0.3, 1.1, 1.05))
	var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.78, 0.58, 0.4))
	var planks := look("wood/wood_planks_5", 0.0, 0.0, 0.0, Color(0.7, 0.54, 0.4))
	var barrel := look("wood/wood_planks_5", 0.0, 0.0, 0.0, Color(0.8, 0.62, 0.45))
	var iron := look("", 0.0, 0.0, 0.0, Color(0.16, 0.15, 0.17))
	var flame := look("", 0.0, 0.0, 0.0, Color(2.2, 1.2, 0.45))
	var gold := look("", 0.0, 0.0, 0.0, Color(0.86, 0.66, 0.24))
	var fern := look("grass/ground_cover_2", 0.0, 0.0, 0.0, Color(0.5, 1.05, 0.45))
	var root := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.5, 0.4, 0.3))
	var shroom := look("", 0.0, 0.0, 0.0, Color(0.5, 1.8, 1.3))
	var stem := look("", 0.0, 0.0, 0.0, Color(0.85, 0.82, 0.72))
	for f in ug.get("features", []):
		var at: Array = f.get("at", [0, 0])
		var x := float(at[0])
		var z := float(at[1])
		var y := _under_y(x, z)
		var c := pt(x, z, y)
		var r: Array = f.get("rect", [])
		match String(f["kind"]):
			"root_column":
				# (the clean layer: a dead tree's root turned to pale stone, floor to roof - a
				# swept column flaring at both ends, its roots splayed over the floor)
				var top_y := float(ug["wall_top"])
				var pale := look("rock/stone_3", 0.05, 0.02, 0.0, Color(1.42, 1.42, 1.36))
				pale.self_light = 0.5
				var hh := pt(x, z, top_y).y - c.y
				var path := PackedVector3Array()
				var radii := PackedFloat32Array()
				var wob := rr.randf_range(0.0, TAU)
				for k in 7:
					var t := float(k) / 6.0
					path.append(Vector3(sin(t * 3.0 + wob) * 0.18, hh * t, cos(t * 2.0 + wob) * 0.14))
					radii.append(0.34 + 0.55 * pow(1.0 - t, 5.0) + 0.45 * pow(t, 5.0))
				var col := _mesh_brush(_tube(path, radii, 9), Transform3D(Basis.IDENTITY, c), pale, LevelBrush.BakeMode.VISUAL_AND_COLLISION)
				col.tag = &"under_root"
				for k in 4:
					var a := TAU * k / 4.0 + rr.randf_range(-0.4, 0.4)
					var rp := PackedVector3Array([Vector3.ZERO, Vector3(cos(a) * 0.7, 0.12, sin(a) * 0.7), Vector3(cos(a) * 1.4, 0.0, sin(a) * 1.4)])
					var rad := PackedFloat32Array([0.2, 0.14, 0.06])
					var rt := _mesh_brush(_tube(rp, rad, 6), Transform3D(Basis.IDENTITY, c + Vector3.UP * 0.12), pale, LevelBrush.BakeMode.VISUAL_ONLY)
					rt.tag = &"under_root"
			"light_shaft":
				# (daylight falling through the shaft's opening onto the sand)
				var top := pt(x, z, float(f.get("from", 2.0)))
				prop(PropSpec.Kind.LIGHT_SHAFT, top, {length = top.y - c.y + 0.5, radius_top = float(f.get("r", 0.9)), radius_bottom = float(f.get("r", 0.9)) * 2.2, tilt = 8.0, color = Color(1.0, 0.98, 0.9), intensity = 0.55})
			"puffs":
				var W := _wild_looks()
				for k in int(f.get("n", 3)):
					_wild_puff(c + Vector3(rr.randf_range(-0.6, 0.6), 0.0, rr.randf_range(-0.6, 0.6)), rr.randf_range(0.6, 1.4), W, rr)
			"torch":
				place(BrushShapes.Shape.CYLINDER, Vector3(0.22, 1.6, 0.22), c, iron, 0.0, 6, "under_torch")
				place(BrushShapes.Shape.CYLINDER, Vector3(0.4, 0.15, 0.4), c + Vector3(0, 1.6, 0), iron, 0.0, 6, "under_torch")
				place(BrushShapes.Shape.PYRAMID, Vector3(0.3, 0.55, 0.3), c + Vector3(0, 1.75, 0), flame, 0.4, 5, "under_torch", LevelBrush.BakeMode.VISUAL_ONLY)
			"crystals":
				for i in int(f.get("n", 4)):
					var a := rr.randf_range(0.0, TAU)
					var d := 0.0 if i == 0 else rr.randf_range(0.4, 1.0)
					var hh := (2.2 if i == 0 else rr.randf_range(0.9, 1.6))
					var wd := hh * 0.28
					var p := pt(x + cos(a) * d, z + sin(a) * d, _under_y(x + cos(a) * d, z + sin(a) * d) - 0.3)
					var s := crystal if i % 2 == 0 else crystal_dim
					place(BrushShapes.Shape.CYLINDER, Vector3(wd, hh, wd), p, s, rr.randf_range(0, TAU), 6, "under_crystal")
					place(BrushShapes.Shape.PYRAMID, Vector3(wd, wd * 1.4, wd), p + Vector3(0, hh, 0), s, 0.0, 6, "under_crystal")
			"chest":
				box("under_chest", c + Vector3(-0.4, 0, -0.28), c + Vector3(0.4, 0.42, 0.28), wood)
				box("under_chest", c + Vector3(-0.42, 0.42, -0.3), c + Vector3(0.42, 0.58, 0.3), gold)
			"mushrooms":
				for k in 5:
					var a := rr.randf_range(0, TAU)
					var d := 0.0 if k == 0 else rr.randf_range(0.3, 0.8)
					var hh := (0.7 if k == 0 else rr.randf_range(0.25, 0.5))
					var p := pt(x + cos(a) * d, z + sin(a) * d, _under_y(x + cos(a) * d, z + sin(a) * d))
					place(BrushShapes.Shape.CYLINDER, Vector3(hh * 0.22, hh, hh * 0.22), p, stem, 0.0, 5, "under_shroom", LevelBrush.BakeMode.VISUAL_ONLY)
					place(BrushShapes.Shape.CYLINDER, Vector3(hh * 0.9, hh * 0.22, hh * 0.9), p + Vector3(0, hh, 0), shroom, 0.0, 7, "under_shroom", LevelBrush.BakeMode.VISUAL_ONLY)
			"roots":
				# (roots hanging down the back wall from the roof, uneven lengths)
				var top := float(ug["wall_top"])
				var k := 0.0
				var run := float(r[2]) - float(r[0])
				while k < run:
					var wd := rr.randf_range(0.08, 0.18)
					var ylo := top - rr.randf_range(1.0, 3.2)
					_ubox("under_root", float(r[0]) + k, ylo, r[1], float(r[0]) + k + wd, top, r[3], root, LevelBrush.BakeMode.VISUAL_ONLY)
					k += rr.randf_range(0.5, 1.4)
			"barrels":
				for o in [Vector2(-0.35, 0.0), Vector2(0.35, 0.1), Vector2(0.0, 0.6)]:
					place(BrushShapes.Shape.CYLINDER, Vector3(0.6, 0.8, 0.6), c + Vector3(o.x, 0, o.y), barrel, 0.0, 8, "under_barrel")
			"crates":
				box("under_crate", c + Vector3(-0.5, 0, -0.4), c + Vector3(0.3, 0.8, 0.4), planks)
				box("under_crate", c + Vector3(0.35, 0, -0.3), c + Vector3(0.95, 0.6, 0.3), planks)
				box("under_crate", c + Vector3(-0.35, 0.8, -0.3), c + Vector3(0.2, 1.3, 0.25), planks)
			"stalagmites":
				for k in 3:
					var a := rr.randf_range(0, TAU)
					var d := 0.0 if k == 0 else rr.randf_range(0.5, 0.9)
					var hh := (1.6 if k == 0 else rr.randf_range(0.6, 1.1))
					place(BrushShapes.Shape.PYRAMID, Vector3(hh * 0.35, hh, hh * 0.35), c + Vector3(cos(a) * d, -0.05, sin(a) * d), rock, rr.randf_range(0, TAU), 6, "under_rock")
			"boulder":
				var sz := rr.randf_range(1.0, 1.4)
				place(BrushShapes.Shape.PYRAMID, Vector3(sz, sz * 0.7, sz), c - Vector3(0, 0.05, 0), rock, rr.randf_range(0, TAU), 6, "under_rock")
			"fallstone":
				_fallstone(c, float(f.get("size", rr.randf_range(1.0, 2.0))), "under_fallstone", rr)
			"girder":
				_girder(c, deg_to_rad(float(f.get("yaw", 0.0))), float(f.get("length", 10.0)), "under_girder", rr)
			"shelter_door":
				var fc: Array = f.get("face", [0, 1])
				var fv := Vector2(float(fc[0]), float(fc[1])).normalized()
				if f.get("outcrop", false):
					# (its own rock behind it: a squat outcrop the door is cut into)
					var back := c - Vector3(fv.x, 0.0, fv.y) * 1.3
					place_xf(BrushShapes.Shape.BLOCK, Vector3(3.6, 3.4, 2.6), Transform3D(Basis.looking_at(-Vector3(fv.x, 0.0, fv.y), Vector3.UP), back + Vector3.UP * 1.6), rock, 1, "under_rock", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
					place_xf(BrushShapes.Shape.PYRAMID, Vector3(4.0, 1.4, 3.0), Transform3D(Basis.looking_at(-Vector3(fv.x, 0.0, fv.y), Vector3.UP), back + Vector3.UP * 3.9), rock, 4, "under_rock")
				_shelter_door(c, fv, "under_door")
			"ferns":
				for k in 4:
					var a := rr.randf_range(0, TAU)
					var d := rr.randf_range(0.0, 0.7)
					var hh := rr.randf_range(0.5, 0.9)
					place(BrushShapes.Shape.PYRAMID, Vector3(hh * 1.1, hh, hh * 1.1), c + Vector3(cos(a) * d, 0, sin(a) * d), fern, rr.randf_range(0, TAU), 5, "under_fern", LevelBrush.BakeMode.VISUAL_ONLY)


## A well head over a shaft's hole (`r`, plan; deck `y`): a stone kerb on the east, west and south
## sides (the north open - the ladder's top, got onto from behind it), posts and a windlass with
## its rope and bucket, a little shingle roof.
func _well_head(r: Array, y: float) -> void:
	var stone := look("rock/stone_wall_stacked", 0.4, 0.05)
	var cap := look("rock/stone_blocks_granite", 0.15, 0.0, 0.0, Color(1.12, 1.1, 1.04))
	var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.6, 0.46, 0.34))
	var shingle := look("roof/red_shingles_1", 0.2, 0.0, 0.0, Color(0.9, 0.95, 0.85))
	var x0 := float(r[0])
	var z0 := float(r[1])
	var x1 := float(r[2])
	var z1 := float(r[3])
	var t := 0.3
	var hgt := 0.6
	_ubox("well", x0 - t, y, z0, x0, y + hgt, z1 + t, stone)
	_ubox("well", x1, y, z0, x1 + t, y + hgt, z1 + t, stone)
	_ubox("well", x0, y, z1, x1, y + hgt, z1 + t, stone)
	_ubox("well", x0 - t - 0.04, y + hgt, z0 - 0.04, x0 + 0.04, y + hgt + 0.1, z1 + t + 0.04, cap)
	_ubox("well", x1 - 0.04, y + hgt, z0 - 0.04, x1 + t + 0.04, y + hgt + 0.1, z1 + t + 0.04, cap)
	_ubox("well", x0, y + hgt, z1 - 0.04, x1, y + hgt + 0.1, z1 + t + 0.04, cap)
	# posts on the side kerbs, the windlass across, a rope and bucket over the shaft's south half
	var zm := (z0 + z1) * 0.5 + 0.3
	for px in [x0 - t * 0.5, x1 + t * 0.5]:
		_ubox("well", px - 0.07, y + hgt + 0.1, zm - 0.07, px + 0.07, y + 2.2, zm + 0.07, wood)
	_ubox("well", x0 - t * 0.5, y + 1.75, zm - 0.06, x1 + t * 0.5, y + 1.87, zm + 0.06, wood, LevelBrush.BakeMode.VISUAL_ONLY)
	var xm := (x0 + x1) * 0.5 + 0.35
	_ubox("well", xm - 0.02, y + 1.0, zm - 0.02, xm + 0.02, y + 1.75, zm + 0.02, look("", 0, 0, 0, Color(0.8, 0.74, 0.6)), LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.CYLINDER, Vector3(0.36, 0.34, 0.36), pt(xm, zm, y + 0.66), look("wood/wood_planks_5", 0.0, 0.0, 0.0, Color(0.8, 0.62, 0.45)), 0.0, 8, "well", LevelBrush.BakeMode.VISUAL_ONLY)
	var w := x1 - x0 + t * 2.0 + 0.3
	place(BrushShapes.Shape.RAMP, Vector3(w, 0.45, 0.8), pt((x0 + x1) * 0.5, zm + 0.4, y + 2.2), shingle, 0.0, 1, "well", LevelBrush.BakeMode.VISUAL_ONLY)
	place(BrushShapes.Shape.RAMP, Vector3(w, 0.45, 0.8), pt((x0 + x1) * 0.5, zm - 0.4, y + 2.2), shingle, PI, 1, "well", LevelBrush.BakeMode.VISUAL_ONLY)


## A windmill standing at `c` (level space, its foot's middle): a limewashed tower of `h` in three
## tapering drums on a stone plinth, a door to the south, a shingled cap; four lattice sails of
## `sails` metres on a hub facing south (the camera), turning (a Rotor prop: each sail part is
## built tilted so the room draws it as its own mesh, and the rotor turns them).
func _windmill(c: Vector3, r: float, h: float, sails: float) -> void:
	# (pale masonry, as the stone houses: the plaster's travertine reads brown in the forest at any tint)
	var wash := look("rock/stone_blocks_granite", 0.3, 0.05, 0.0, Color(1.12, 1.1, 1.06))
	wash.grime = 0.6
	var stone := _forest_stone()
	var trim := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.5, 0.36, 0.26))
	var shingle := look("roof/red_shingles_1", 0.2, 0.0, 0.0, Color(0.95, 0.9, 0.85))
	shingle.contrast = 1.0
	var dark := look("", 0.0, 0.0, 0.0, Color(0.07, 0.05, 0.05))
	var leaf := look("wood/wood_planks_8", 0.0, 0.0, 0.0, Color(0.6, 0.4, 0.28))
	place(BrushShapes.Shape.CYLINDER, Vector3(r * 2.0 + 0.5, 0.4, r * 2.0 + 0.5), c, stone, 0.0, 10, "windmill")
	var y := 0.4
	var drum := (h - 0.4) / 3.0
	for k in 3:
		# (an octagonal smock tower: two square drums, one turned an eighth - flat faces the room
		# lights as walls; round drums came out dark all over)
		var wk := r * 2.0 * (1.0 - 0.1 * k) * 0.92
		for turn in [0.0, PI * 0.25]:
			place(BrushShapes.Shape.BLOCK, Vector3(wk, drum, wk), c + Vector3(0, y, 0), wash, turn, 1, "windmill")
			if k < 2:
				place(BrushShapes.Shape.BLOCK, Vector3(wk + 0.12, 0.14, wk + 0.12), c + Vector3(0, y + drum - 0.07, 0), trim, turn, 1, "windmill", LevelBrush.BakeMode.VISUAL_ONLY)
		y += drum
	var rt := r * (1.0 - 0.2)  # (the top drum's radius)
	# the cap: a shingled cone, a little wider than the top
	place(BrushShapes.Shape.PYRAMID, Vector3(rt * 2.0 + 0.6, 1.8, rt * 2.0 + 0.6), c + Vector3(0, h, 0), shingle, 0.0, 10, "windmill_cap")
	# the door and a window on the south face
	box("windmill", c + Vector3(-0.45, 0.4, r - 0.2), c + Vector3(0.45, 2.2, r + 0.03), dark, LevelBrush.BakeMode.VISUAL_ONLY)
	box("windmill", c + Vector3(-0.4, 0.4, r - 0.18), c + Vector3(0.4, 2.1, r + 0.05), leaf, LevelBrush.BakeMode.VISUAL_ONLY)
	box("windmill", c + Vector3(-0.55, 2.2, r - 0.1), c + Vector3(0.55, 2.34, r + 0.12), trim, LevelBrush.BakeMode.VISUAL_ONLY)
	var rw := r * 0.9
	box("windmill", c + Vector3(-0.25, 0.4 + drum * 1.45, rw - 0.2), c + Vector3(0.25, 0.4 + drum * 1.45 + 0.6, rw + 0.03), _lit_pane(dark, c), LevelBrush.BakeMode.VISUAL_ONLY)
	# the axle out of the cap's front and the hub
	var hub := c + Vector3(0, h - 0.35, rt + 0.55)
	box("windmill", c + Vector3(-0.12, h - 0.47, rt - 0.3), c + Vector3(0.12, h - 0.23, rt + 0.45), trim, LevelBrush.BakeMode.VISUAL_ONLY)
	var along_z := Basis(Vector3(1, 0, 0), PI * 0.5)
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(0.55, 0.4, 0.55), Transform3D(along_z, hub), trim, 8, "windmill_sail")
	# four sails: a spar out from the hub, a cloth lattice on its trailing side, two cross slats
	var cloth := look("", 0.0, 0.0, 0.0, Color(0.93, 0.88, 0.76))
	var spar := look("", 0.0, 0.0, 0.0, Color(0.46, 0.34, 0.25))
	for k in 4:
		var a := PI * 0.25 + PI * 0.5 * k
		var b := Basis(Vector3(0, 0, 1), a)
		var d := b.x
		var side := b.y
		place_xf(BrushShapes.Shape.BLOCK, Vector3(sails, 0.13, 0.12), Transform3D(b, hub + d * (sails * 0.5 + 0.15) + Vector3(0, 0, 0.12)), spar, 1, "windmill_sail")
		place_xf(BrushShapes.Shape.BLOCK, Vector3(sails * 0.74, 0.95, 0.04), Transform3D(b, hub + d * (sails * 0.6 + 0.15) + side * 0.56 + Vector3(0, 0, 0.08)), cloth, 1, "windmill_sail")
		for f in [0.42, 0.78]:
			place_xf(BrushShapes.Shape.BLOCK, Vector3(0.07, 1.1, 0.08), Transform3D(b, hub + d * (sails * f + 0.15) + side * 0.52 + Vector3(0, 0, 0.13)), spar, 1, "windmill_sail")
	prop(PropSpec.Kind.ROTOR, hub, {radius = sails + 0.6, rpm = 5.0, steps = 12.0})


## A side-on map's depth held (the plan camera's "bounds": [back z, front z]): unseen walls across
## the whole map and its margin, from under the underground up high - the player keeps to the
## lane between the back row and the foreground, off the forest behind and the ground in front.
func _bounds() -> void:
	var cam: Dictionary = plan.get("camera", {})
	if not cam.has("bounds"):
		return
	var bz: Array = cam["bounds"]
	# (in metre bands, 8 m long, from just under the lane up: one sheet through the ground lost its
	# big faces to the bake's buried-face cull - nothing collided)
	var hw := _size().x * 0.5
	for z in bz:
		var x := -hw
		while x < hw - 0.01:
			for k in 16:
				_ubox("bounds", x, -0.5 + k, float(z) - 0.1, minf(x + 8.0, hw), 0.5 + k, float(z) + 0.1, look(""), LevelBrush.BakeMode.COLLISION_ONLY)
			x += 8.0


## The front-on camera (since 2026-12-03) looks north from the map's south side: anything tall
## just past the south edge - the outskirts' trees, a neighbour's preview - stands between it and
## the map, hiding the play space (a 6 m tree hides ~10 m behind it at pitch 30). Within
## SOUTH_CLEAR metres of the edge, whatever stands taller than 1.5 m goes (the ground, low walls
## and props stay).
const SOUTH_CLEAR := 16.0


func _clear_south() -> void:
	var hd := _size().y * 0.5
	var keep: Array[LevelBrush] = []
	var dropped := 0
	for br in data.brushes:
		if br.prop != null or br.vertices.is_empty() or (br.pixel and br.pixel.terrain):
			keep.append(br)
			continue
		var bb := AABB(br.transform * br.vertices[0], Vector3.ZERO)
		for v in br.vertices:
			bb = bb.expand(br.transform * v)
		if bb.position.z > hd - 0.25 and bb.position.z < hd + SOUTH_CLEAR and bb.size.y > 1.5:
			dropped += 1
			continue
		keep.append(br)
	data.brushes = keep
	if dropped > 0:
		print("market tactics %s: %d tall brushes cleared south of the map" % [me, dropped])



# --- The McQuarrie study (references/style/mcquarrie_study.md) -------------------------------

## Atmospheric depth and palette discipline per region: past the map's far (north) edge the
## world fades lighter, cooler and flatter toward the region's air; the room's colours drawn
## toward one temperature family (shadows one tint, lights another), a little less saturated.
## Light (lamps, lenses, glow) stays the accent.
const REGION_LOOK := {
	# [haze colour, shadow tint, light tint, harmony strength, saturation kept]
	"town": [Color(0.8, 0.8, 0.86), Color(0.86, 0.84, 0.96), Color(1.06, 1.0, 0.9), 0.45, 0.88],
	"desert": [Color(0.94, 0.83, 0.72), Color(0.9, 0.78, 0.9), Color(1.08, 0.99, 0.84), 0.45, 0.85],
	"bay": [Color(0.72, 0.86, 0.9), Color(0.76, 0.88, 0.96), Color(1.02, 1.02, 0.95), 0.45, 0.88],
	"snow": [Color(0.86, 0.9, 0.98), Color(0.8, 0.86, 1.0), Color(1.03, 1.02, 1.0), 0.4, 0.9],
	"forest": [Color(0.62, 0.76, 0.74), Color(0.74, 0.88, 0.94), Color(1.05, 1.03, 0.9), 0.5, 0.85],
	"fog": [Color(0.86, 0.87, 0.86), Color(0.82, 0.84, 0.9), Color(1.04, 1.02, 0.96), 0.5, 0.8],
}


func _mcquarrie_look() -> void:
	var lk: Array = REGION_LOOK.get(_set_of(me), REGION_LOOK["town"])
	# (the level is turned 180 after this: the plan's north edge, -z here, ends at world +z)
	data.pixel_haze = Vector4(6.0, 30.0, 0.75, _size().y * 0.5)
	data.pixel_haze_dir = Vector3(0, 0, 1)
	data.pixel_haze_color = lk[0]
	data.pixel_harmony = Vector2(float(lk[3]), float(lk[4]))
	data.pixel_harmony_shadow = lk[1]
	data.pixel_harmony_light = lk[2]


## A monument: something far bigger than the player past the north edge, so the front-on
## camera frames them small against it. "dead_machine": a colossal sentinel half sunk in the
## ground and tipped over - a stepped bronze dome, a dark dead lens the size of a house front,
## a striped band, one great arm arching out of the earth - mossed over.
func _monument(c: Vector3, f: Dictionary) -> void:
	match String(f.get("design", "dead_machine")):
		"great_wheel":
			_mon_wheel(c, f)
			return
		"sun_mast":
			_mon_mast(c, f)
			return
		"keel":
			_mon_keel(c, f)
			return
		"strider":
			_mon_strider(c, f)
			return
	var r := float(f.get("r", 6.0))
	var tilt := deg_to_rad(float(f.get("tilt", 14.0)))
	var bronze := look("", 0.75, 0.15, 0.04, Color(0.34, 0.47, 0.42))
	var dark := look("", 0.55, 0.1, 0.03, Color(0.19, 0.25, 0.23))
	var band := look("", 0.4, 0.2, 0.0, Color(0.78, 0.7, 0.52))
	var glass := look("", 0.0, 0.0, 0.0, Color(0.05, 0.06, 0.08))
	var iron := look("", 0.5, 0.1, 0.03, Color(0.25, 0.23, 0.21))
	# (tipped toward the camera's left, sunk a third of its height)
	var pivot := Transform3D(Basis(Vector3(0, 0, 1), tilt) * Basis(Vector3(1, 0, 0), -tilt * 0.4), c + Vector3(0, -r * 0.35, 0))
	var at := func(p: Vector3, b := Basis.IDENTITY) -> Transform3D:
		return pivot * Transform3D(b, p)
	# the stepped dome: drums narrowing upward
	var steps := [[1.0, 0.0], [0.94, 1.1], [0.82, 2.2], [0.64, 3.2], [0.38, 4.0], [0.16, 4.5]]
	for st in steps:
		var rr: float = r * float(st[0])
		place_xf(BrushShapes.Shape.CYLINDER, Vector3(rr * 2.0, 1.15, rr * 2.0), at.call(Vector3(0, float(st[1]) + 0.57, 0)), bronze if st[1] > 1.0 else dark, 14, "monument", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
	# the band round its foot: a pale stripe
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(r * 2.08, 0.35, r * 2.08), at.call(Vector3(0, 1.0, 0)), band, 14, "monument")
	# the lens: a great dark disc in a dark rim on the dome's face (+z here: the plan's south,
	# the camera), its middle where the dome steps in; a smaller side lens
	var face := Basis(Vector3(1, 0, 0), PI * 0.5)
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(r * 0.66, 0.5, r * 0.66), at.call(Vector3(-r * 0.12, 4.3, r * 0.6), face), dark, 12, "monument")
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(r * 0.52, 0.6, r * 0.52), at.call(Vector3(-r * 0.12, 4.3, r * 0.64), face), glass, 12, "monument")
	place_xf(BrushShapes.Shape.CYLINDER, Vector3(r * 0.2, 0.4, r * 0.2), at.call(Vector3(r * 0.45, 3.4, r * 0.72), Basis(Vector3.UP, 0.6) * face), glass, 10, "monument")
	# antenna stubs on the crown
	for sx in [-0.5, 0.7]:
		place_xf(BrushShapes.Shape.BLOCK, Vector3(0.3, 2.2, 0.3), at.call(Vector3(sx, 5.6, 0.2)), iron, 1, "monument")
	# one great arm out of the dome's side, arching over and down into the earth: segments
	# joint to joint, a ball at each joint
	var joints := [Vector3(r * 0.85, 3.2, r * 0.25), Vector3(r * 1.3, 6.0, r * 0.45), Vector3(r * 1.75, 2.6, r * 0.65), Vector3(r * 1.9, -0.6, r * 0.7)]
	var thick := [1.3, 1.0, 0.75]
	for k in 3:
		var a: Vector3 = c + joints[k]
		var b: Vector3 = c + joints[k + 1]
		var dir := (b - a).normalized()
		var basis := Basis(Quaternion(Vector3.UP, dir))
		place_xf(BrushShapes.Shape.BLOCK, Vector3(thick[k], a.distance_to(b), thick[k]), Transform3D(basis, (a + b) * 0.5), iron if k == 2 else bronze, 1, "monument", LevelBrush.BakeMode.VISUAL_AND_COLLISION)
		place_xf(BrushShapes.Shape.CYLINDER, Vector3(thick[k] * 1.5, thick[k] * 1.5, thick[k] * 1.5), Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), a), dark, 10, "monument")
