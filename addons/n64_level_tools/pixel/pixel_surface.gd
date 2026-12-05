@tool
class_name PixelSurface
extends Resource
## How a brush draws in a pixel-art room (LevelData.pixel_mode; PixelRoom): a converted
## pixel image from the library (game/pixel/textures/<folder>/<name>.png, made by
## tools/pixel from the N64 textures) or a procedural pattern, tinted, with moss, a grass
## cap and rough (displaced) faces. Brushes without one draw plain stone.

enum Pattern { NONE, BRICK, PLANKS, SHINGLES, COBBLES, SPECKLE, STONE }

const LIBRARY := "res://game/pixel/textures"

## A pixel image made at build time (a converted level's texture with no library image) -
## used in place of `image`; not saved.
var converted: Texture2D

## Library image, "folder/name" (e.g. "brick/brick_2"); empty: the pattern on `color`.
@export var image := "":
	set(v):
		image = v
		emit_changed()
## Multiplies the image (or is the pattern's colour).
@export var color := Color.WHITE:
	set(v):
		color = v
		emit_changed()
@export var pattern := Pattern.NONE:
	set(v):
		pattern = v
		emit_changed()
## Moss amount (0 none .. 1 heavy): near the ground and on upward faces, dithered edges.
@export_range(0.0, 1.0, 0.05) var moss := 0.0:
	set(v):
		moss = v
		emit_changed()
## Grass cap: every upward face takes the room's cap image, and a ragged lip spills down the
## sides from the brush's top.
@export var cap := false:
	set(v):
		cap = v
		emit_changed()
## Rough faces (metres): subdivided and pushed by noise - broken rock, crumbling ledges. The
## brush's base stays put.
@export_range(0.0, 0.3, 0.01, "suffix:m") var rough := 0.0:
	set(v):
		rough = v
		emit_changed()
## Broken top edges (metres): the rim of the top chipped down by noise - crumbling ledges,
## worn wall tops, uneven grass edges. Needs `rough` > 0 (the subdivision it chips).
## No top: its upward faces left out (a base under sculpted ground - where the ground dips
## below it, the base's top would cover the dip).
@export var no_top := false:
	set(v):
		no_top = v
		emit_changed()
## Tree: the brush's box becomes a tree - a bark trunk up to about half its height and a
## canopy of lumpy leaf blobs filling the rest (leaf clusters, stepped light, a ragged leafy
## silhouette); `color` tints the leaves. The canopy shadows the room like any geometry.
## The grass cap's lip: how far it spills down the sides (metres).
@export_range(0.05, 1.5, 0.01, "suffix:m") var cap_depth := 0.3:
	set(v):
		cap_depth = v
		emit_changed()
## Worn patches on the grass top (0 none .. 1 most): irregular blobs where the room's wear
## image (LevelData.pixel_wear_image - bare earth) shows through.
@export_range(0.0, 1.0, 0.05) var cap_wear := 0.0:
	set(v):
		cap_wear = v
		emit_changed()
## This look's texture contrast (as LevelData.pixel_texture_contrast; negative: the room's) -
## roof shingles keeping their dark gaps while masonry softens.
@export_range(-1.0, 1.5, 0.05) var contrast := -1.0:
	set(v):
		contrast = v
		emit_changed()
## Grime on upright faces (0 none .. 1 heavy): dark streaks running down from the top, a
## darker foot - weathered cliffs and walls.
@export_range(0.0, 1.0, 0.05) var grime := 0.0:
	set(v):
		grime = v
		emit_changed()
## Earth blend on upright faces (0 none .. 1 most): broad patches where the face gives way
## to the room's wear image (LevelData.pixel_wear_image - bare earth), dithered at their edges,
## and a drifting tone over the rest - breaks up a masonry or rock image's repeat on cliffs.
@export_range(0.0, 1.0, 0.05) var wall_blend := 0.0:
	set(v):
		wall_blend = v
		emit_changed()
## How the image's repeat is broken up (PixelRoom): Auto - Full for natural images (grass,
## earth, rock, bark...), Aligned for regular patterns (brick, planks, shingles, tiles, cut
## blocks, square cobbles - pixel_room.REGULAR); Off - the plain repeat; Aligned - whole tiles
## mirrored at random on the tile grid (seamless: courses and joints stay lined up) and a soft
## tone drift; Full - each tile-sized cell at its own offset, ragged borders, mirrored, and the
## tone drift.
@export_enum("Auto", "Off", "Aligned", "Full") var tiling := 0:
	set(v):
		tiling = v
		emit_changed()
## Tile terrain: the brush is a tactics-map ground on a grid (TileTerrain: heights and kinds
## per tile, a look per kind, water below a level); its polygons are made from it.
@export var terrain: TileTerrain:
	set(v):
		if terrain and terrain.changed.is_connected(emit_changed):
			terrain.changed.disconnect(emit_changed)
		terrain = v
		if terrain:
			terrain.changed.connect(emit_changed)
		emit_changed()
@export var tree := false:
	set(v):
		tree = v
		emit_changed()
## A tree's shape (PixelRoom._tree_parts): Blobs - the leafy canopy (many noisy blobs, a ragged
## leaf edge); the low-poly ones are solid faceted shapes in `color`, clean edges, a tone per
## facet: Faceted - one big chunky crown and two small; Cluster - four or five chunks, a
## broadleaf; Spire - one tall narrow cone; Pine - three stacked cones; Poplar - a tall slim
## faceted column.
@export_enum("Blobs", "Faceted", "Cluster", "Spire", "Pine", "Poplar") var tree_style := 0:
	set(v):
		tree_style = v
		emit_changed()
## A tree's bark tint (over the bark texture - a dark purple-grey by itself).
@export var bark := Color(1.6, 1.35, 1.05):
	set(v):
		bark = v
		emit_changed()
## Water: the top face is a water surface (reflections, glints, foam, rain ripples); `color`
## its tint. The brush's sides draw as usual (its banks).
@export var water := false:
	set(v):
		water = v
		emit_changed()
@export_range(0.0, 0.5, 0.01, "suffix:m") var chip := 0.0:
	set(v):
		chip = v
		emit_changed()
## Keeps its own colours: lit, shadowed and rained on as a room surface, but drawn as a static
## object (coverage code 126): the room's palette leaves it alone and it takes an object's outline
## - for brushes standing in for props (a stall's cloth, a broadcast piece's ivory and brass).
@export var keep_colour := false:
	set(v):
		keep_colour = v
		emit_changed()
## Lit at night: once the street lamps come on, the faces glow this colour (a lit window, a
## shop sign) - drawn as light, as the lamps' glass. Alpha 0: never.
@export var night_glow := Color(1.0, 0.75, 0.4, 0.0):
	set(v):
		night_glow = v
		emit_changed()
## Light through it (fungus flesh, thin cloth, leaves against the sun): shade never takes it
## below this share of its own lit colour - stalks under a cap stay pale. 0: lit as any surface.
@export_range(0.0, 1.0, 0.05) var self_light := 0.0:
	set(v):
		self_light = v
		emit_changed()


static func image_path(id: String) -> String:
	return LIBRARY.path_join(id + ".png") if id != "" else ""


static func load_image(id: String) -> Texture2D:
	var p := image_path(id)
	return load(p) as Texture2D if p != "" and ResourceLoader.exists(p) else null
