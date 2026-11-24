@tool
class_name TacticsKit
extends RefCounted
## The tactics market's building kit as pieces (a KitPiece prop brush says which and how; the
## level makes its brushes from it in the editor - LevelRoot.sync_kit): a house (plaster and
## timber under red shingles, or stone under slate; storeys of 2.2 m, a door and shuttered
## windows on one face, a gable roof, a chimney), a plank shed, a low stone wall or a fence, a
## town wall (crenellated, a gate with towers either side), a tower, and stairs (0.5 m steps).
## Pieces are built in their own space: the footprint centred on the origin, the ground at y 0,
## +Z the front; long pieces (walls, stairs' width) run along X. Same looks and sizes as the
## market builder (tests/pixel/setup_market_tactics.gd).

enum Piece { HOUSE, SHED, WALL, FENCE, TOWN_WALL, TOWER, STAIRS }
enum Look { PLASTER, STONE }
## Which face the door is on: front (+Z), back, left (-X), right (+X).
enum Side { FRONT, BACK, LEFT, RIGHT }

const STOREY := 2.2
const STEP := 0.5

var brushes: Array[LevelBrush] = []
var _tag := &"kit"


## The brushes for a piece from its settings (KitPiece's properties), in its own space.
static func build(s: Dictionary) -> Array[LevelBrush]:
	var k := TacticsKit.new()
	k._tag = StringName(String(s.get("tag", "kit")))
	var piece: int = s.get("piece", Piece.HOUSE)
	var w: float = s.get("width", 5.0)
	var d: float = s.get("depth", 4.0)
	var h: float = s.get("height", 1.0)
	match piece:
		Piece.HOUSE:
			k.house(w, d, s.get("storeys", 2), s.get("look", Look.PLASTER), s.get("ridge_x", true), s.get("door_side", Side.FRONT),
				s.get("door_at", 0.0), s.get("chimney", true), s.get("variant", 0))
		Piece.SHED:
			k.shed(w, d, s.get("door_side", Side.FRONT), s.get("door_at", 0.0))
		Piece.WALL:
			k.low_wall(w, h, s.get("thickness", 0.5))
		Piece.FENCE:
			k.fence(w, h)
		Piece.TOWN_WALL:
			k.town_wall(w, s.get("wall_height", 3.2), s.get("thickness", 0.9), s.get("crenels", true), s.get("gate", 0.0), s.get("gate_floor", 0.0))
		Piece.TOWER:
			k.tower(s.get("wall_height", 3.2) + 1.2, s.get("thickness", 1.8))
		Piece.STAIRS:
			k.stairs(w, h, d)
	return k.brushes


func look(image: String, moss := 0.0, chip := 0.0, rough := 0.0, color := Color.WHITE) -> PixelSurface:
	var s := PixelSurface.new()
	s.image = image
	s.moss = moss
	s.chip = chip
	s.rough = rough
	s.color = color
	return s


## A box between two corners.
func box(a: Vector3, b: Vector3, s: PixelSurface, mode := LevelBrush.BakeMode.VISUAL_AND_COLLISION) -> LevelBrush:
	var br := LevelBrush.new()
	br.shape = BrushShapes.Shape.BLOCK
	var lo := a.min(b)
	var hi := a.max(b)
	br.size = hi - lo
	br.tag = _tag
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
	brushes.append(br)
	return br


## A shaped brush, its footprint centred on `p` and its foot at p.y, turned by `yaw`.
func place(shape: BrushShapes.Shape, size: Vector3, p: Vector3, s: PixelSurface, yaw := 0.0, segments := 1, mode := LevelBrush.BakeMode.VISUAL_AND_COLLISION) -> LevelBrush:
	var br := LevelBrush.new()
	br.shape = shape
	br.size = size
	br.segments = segments
	br.tag = _tag
	br.bake_mode = mode
	br.ensure_geometry()
	var bb := AABB(br.vertices[0], Vector3.ZERO)
	for v in br.vertices:
		bb = bb.expand(v)
	br.transform = Transform3D(Basis(Vector3.UP, yaw), p) * Transform3D(Basis.IDENTITY, -Vector3(bb.get_center().x, bb.position.y, bb.get_center().z))
	br.pixel = s
	brushes.append(br)
	return br


# --- Pieces ----------------------------------------------------------------------------------

## A house `w` x `d`: plaster (timber trim, red shingles) or stone (slate); the ridge along X
## (`ridge_x`) or Z; the door on `side`, `door_at` metres from that face's middle.
func house(w: float, d: float, storeys: int, lk: int, ridge_x: bool, side: int, door_at: float, chimney: bool, variant: int) -> void:
	var lo := Vector3(-w * 0.5, 0.0, -d * 0.5)
	var hi := Vector3(w * 0.5, STOREY * storeys, d * 0.5)
	var stone := lk == Look.STONE
	var wall: PixelSurface
	var trim: PixelSurface
	if stone:
		wall = look("rock/stone_blocks_granite", 0.3, 0.05, 0.0, Color(1.06, 1.04, 1.02))
		wall.grime = 0.6
		trim = look("rock/stone_blocks_granite", 0.0, 0.0, 0.0, Color(1.3, 1.27, 1.2))
	else:
		var tint: Color = [Color(1.12, 1.06, 0.94), Color(1.08, 1.02, 0.96), Color(1.14, 1.1, 1.0), Color(1.04, 0.98, 0.9)][posmod(variant, 4)]
		wall = look("rock/travertine", 0.15, 0.0, 0.0, tint)
		wall.grime = 0.55
		trim = look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.5, 0.36, 0.26))
	var plinth := look("rock/stone_wall_rubble", 0.45, 0.0, 0.0, Color(0.85, 0.84, 0.86))
	box(lo, hi, wall)
	box(lo - Vector3(0.06, 0, 0.06), Vector3(hi.x + 0.06, lo.y + 0.3, hi.z + 0.06), plinth)
	if not stone:
		for cx in [lo.x, hi.x - 0.16]:
			for cz in [lo.z, hi.z - 0.16]:
				box(Vector3(cx - 0.02, lo.y + 0.3, cz - 0.02), Vector3(cx + 0.18, hi.y, cz + 0.18), trim)
		for k in storeys:
			var by := lo.y + STOREY * (k + 1) - 0.16
			box(Vector3(lo.x - 0.03, by, lo.z - 0.03), Vector3(hi.x + 0.03, by + 0.16, hi.z + 0.03), trim)
	else:
		box(Vector3(lo.x - 0.08, hi.y - 0.2, lo.z - 0.08), Vector3(hi.x + 0.08, hi.y, hi.z + 0.08), trim)
	facade(lo, hi, side, door_at, storeys, trim)
	var tiles: PixelSurface
	if stone:
		tiles = look("roof/shingles_3", 0.15, 0.0, 0.0, Color(0.62, 0.8, 1.15))
	else:
		tiles = look("roof/red_shingles_1", 0.12, 0.0, 0.0, [Color(1.0, 0.95, 0.9), Color(1.05, 0.9, 0.85), Color(0.95, 0.92, 0.9)][posmod(variant, 3)])
	tiles.contrast = 1.0
	var span := d if ridge_x else w
	roof(lo, hi, not ridge_x, clampf(span * 0.45, 1.0, 1.9), 0.3, tiles, wall)
	if chimney:
		var chim := look("brick/brick_3", 0.2, 0.0, 0.0, Color(0.9, 0.82, 0.78))
		box(Vector3(lo.x + 0.6, hi.y, lo.z + 0.6), Vector3(lo.x + 1.1, hi.y + 1.6, lo.z + 1.1), chim)


## A door (dark recess, wooden leaf, lintel, step) and shuttered windows on the `side` face.
func facade(lo: Vector3, hi: Vector3, side: int, door_at: float, storeys: int, trim: PixelSurface) -> void:
	var dark := look("", 0.0, 0.0, 0.0, Color(0.07, 0.05, 0.05))
	var leaf := look("wood/wood_planks_8", 0.0, 0.0, 0.0, Color(0.6, 0.4, 0.28))
	var shutter := look("wood/boards_weathered_blue", 0.0, 0.0, 0.0, Color(0.95, 1.0, 1.05))
	var along_x := side == Side.FRONT or side == Side.BACK
	var face := hi.z if side == Side.FRONT else (lo.z if side == Side.BACK else (lo.x if side == Side.LEFT else hi.x))
	var out := 1.0 if side == Side.FRONT or side == Side.RIGHT else -1.0
	var a0 := lo.x if along_x else lo.z
	var a1 := hi.x if along_x else hi.z
	var dpos := clampf((a0 + a1) * 0.5 + door_at, a0 + 0.7, a1 - 0.7)
	var on_face := func(a: float, b: float, y0: float, y1: float, inset: float, proud: float, s: PixelSurface, mode := LevelBrush.BakeMode.VISUAL_ONLY) -> void:
		var f0 := face - out * inset
		var f1 := face + out * proud
		if along_x:
			box(Vector3(a, y0, f0), Vector3(b, y1, f1), s, mode)
		else:
			box(Vector3(f0, y0, a), Vector3(f1, y1, b), s, mode)
	on_face.call(dpos - 0.45, dpos + 0.45, lo.y + 0.3, lo.y + 2.0, 0.12, 0.01, dark)
	on_face.call(dpos - 0.4, dpos + 0.4, lo.y + 0.3, lo.y + 1.9, 0.1, 0.02, leaf)
	on_face.call(dpos - 0.55, dpos + 0.55, lo.y + 2.0, lo.y + 2.14, 0.02, 0.08, trim)
	var step := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.1, 1.08, 1.04))
	on_face.call(dpos - 0.55, dpos + 0.55, lo.y, lo.y + 0.12, 0.0, 0.35, step, LevelBrush.BakeMode.VISUAL_AND_COLLISION)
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
		on_face.call(wx - 0.25, wx + 0.25, wy, wy + 0.6, 0.12, 0.01, dark)
		on_face.call(wx - 0.55, wx - 0.27, wy - 0.02, wy + 0.62, 0.0, 0.05, shutter)
		on_face.call(wx + 0.27, wx + 0.55, wy - 0.02, wy + 0.62, 0.0, 0.05, shutter)
		on_face.call(wx - 0.32, wx + 0.32, wy - 0.08, wy, 0.0, 0.1, trim)


## A gable roof over lo..hi (eaves at hi.y), ridge along Z (`ridge_z`) or X.
func roof(lo: Vector3, hi: Vector3, ridge_z: bool, rise: float, over: float, tiles: PixelSurface, wall: PixelSurface) -> void:
	var cx := (lo.x + hi.x) * 0.5
	var cz := (lo.z + hi.z) * 0.5
	var y0 := hi.y
	var along := (hi.z - lo.z + over * 2.0) if ridge_z else (hi.x - lo.x + over * 2.0)
	var across := (hi.x - lo.x + over * 2.0) if ridge_z else (hi.z - lo.z + over * 2.0)
	var drop := over * rise / ((across - over * 2.0) * 0.5)
	var y := y0 - drop
	var hgt := rise + drop
	if ridge_z:
		place(BrushShapes.Shape.RAMP, Vector3(along, hgt, across * 0.5), Vector3(cx + across * 0.25, y, cz), tiles, PI * 0.5)
		place(BrushShapes.Shape.RAMP, Vector3(along, hgt, across * 0.5), Vector3(cx - across * 0.25, y, cz), tiles, -PI * 0.5)
	else:
		place(BrushShapes.Shape.RAMP, Vector3(along, hgt, across * 0.5), Vector3(cx, y, cz + across * 0.25), tiles, 0.0)
		place(BrushShapes.Shape.RAMP, Vector3(along, hgt, across * 0.5), Vector3(cx, y, cz - across * 0.25), tiles, PI)
	for i in 4:
		var t0 := float(i) / 4
		var t1 := float(i + 1) / 4
		if ridge_z:
			var half := (hi.x - lo.x) * 0.5 * (1.0 - t1)
			for ze in [lo.z, hi.z - 0.3]:
				box(Vector3(cx - half, y0 + rise * t0, ze), Vector3(cx + half, y0 + rise * t1, ze + 0.3), wall)
		else:
			var half := (hi.z - lo.z) * 0.5 * (1.0 - t1)
			for xe in [lo.x, hi.x - 0.3]:
				box(Vector3(xe, y0 + rise * t0, cz - half), Vector3(xe + 0.3, y0 + rise * t1, cz + half), wall)
	var cap := look("wood/wood_weathered_grey", 0.0, 0.0, 0.0, Color(0.7, 0.62, 0.58))
	if ridge_z:
		box(Vector3(cx - 0.12, y0 + rise - 0.02, lo.z - over), Vector3(cx + 0.12, y0 + rise + 0.14, hi.z + over), cap)
	else:
		box(Vector3(lo.x - over, y0 + rise - 0.02, cz - 0.12), Vector3(hi.x + over, y0 + rise + 0.14, cz + 0.12), cap)


## A plank shed under a flat roof with a lip.
func shed(w: float, d: float, side: int, door_at: float) -> void:
	var lo := Vector3(-w * 0.5, 0.0, -d * 0.5)
	var hi := Vector3(w * 0.5, 2.0, d * 0.5)
	var planks := look("wood/wood_weathered_grey", 0.0, 0.0, 0.0, Color(1.4, 1.32, 1.22))
	planks.grime = 0.6
	var post := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.55, 0.42, 0.32))
	box(lo - Vector3(0.05, 0, 0.05), Vector3(hi.x + 0.05, lo.y + 0.25, hi.z + 0.05), look("rock/stone_wall_rubble", 0.5))
	box(lo + Vector3(0.05, 0.25, 0.05), hi - Vector3(0.05, 0, 0.05), planks)
	for cx in [lo.x, hi.x - 0.18]:
		for cz in [lo.z, hi.z - 0.18]:
			box(Vector3(cx, lo.y + 0.25, cz), Vector3(cx + 0.18, hi.y, cz + 0.18), post)
	box(Vector3(lo.x - 0.25, hi.y, lo.z - 0.25), Vector3(hi.x + 0.25, hi.y + 0.2, hi.z + 0.25), look("wood/wood_planks_5", 0.2, 0.0, 0.0, Color(0.75, 0.6, 0.45)))
	facade(lo, hi, side, door_at, 1, post)


## A low stone wall along X, `length` long, `h` tall, a coping on top.
func low_wall(length: float, h: float, t: float) -> void:
	var stone := look("rock/stone_wall_stacked", 0.35, 0.05)
	var coping := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.15, 1.12, 1.06))
	box(Vector3(-length * 0.5, 0, -t * 0.5), Vector3(length * 0.5, h - 0.12, t * 0.5), stone)
	box(Vector3(-length * 0.5 - 0.05, h - 0.12, -t * 0.5 - 0.05), Vector3(length * 0.5 + 0.05, h, t * 0.5 + 0.05), coping)


## A fence along X: posts a metre apart and two rails.
func fence(length: float, h: float) -> void:
	var wood := look("wood/wood_2", 0.0, 0.0, 0.0, Color(0.7, 0.55, 0.4))
	var posts := maxi(int(length / 1.0), 1)
	for i in posts + 1:
		var x := -length * 0.5 + length * i / posts
		box(Vector3(x - 0.07, 0, -0.07), Vector3(x + 0.07, h, 0.07), wood)
	for ry in [h * 0.4, h * 0.85]:
		box(Vector3(-length * 0.5, ry, -0.04), Vector3(length * 0.5, ry + 0.1, 0.04), wood)


## The town wall along X, `length` long: stacked stone, a coping, merlons every other metre
## (`crenels`); a gate `gate` metres wide in the middle (0: none) - open below, the wall carried
## over it at `gate_floor` + 2.6 - with a tower either side.
func town_wall(length: float, h: float, t: float, crenels: bool, gate: float, gate_floor: float) -> void:
	var stone := look("rock/stone_wall_stacked", 0.4, 0.05, 0.0, Color(0.95, 0.94, 0.92))
	var coping := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.12, 1.1, 1.04))
	var a := -length * 0.5
	while a < length * 0.5 - 0.01:
		var b := minf(a + 1.0, length * 0.5)
		var mid := (a + b) * 0.5
		var lo := Vector3(a, -0.5, -t * 0.5)
		var hi := Vector3(b, h, t * 0.5)
		if gate > 0.0 and absf(mid) < gate * 0.5:
			box(Vector3(lo.x, gate_floor + 2.6, lo.z), Vector3(hi.x, maxf(hi.y, gate_floor + 3.1), hi.z), coping)
		else:
			box(lo, Vector3(hi.x, hi.y - 0.15, hi.z), stone)
			box(Vector3(lo.x, hi.y - 0.15, lo.z - 0.05), hi + Vector3(0, 0, 0.05), coping)
			if crenels and posmod(floori(a - (-length * 0.5)), 2) == 0:
				box(Vector3(lo.x, hi.y, lo.z), Vector3(hi.x - 0.5, hi.y + 0.55, hi.z), coping)
		a = b
	if gate > 0.0:
		for sd: float in [-1.0, 1.0]:
			var c := Vector3(sd * (gate * 0.5 + 0.9), 0, 0)
			_tower_at(c, h + 1.2, 1.8, stone, coping)


## A square tower `w` across, `h` tall, a capping course round its top.
func tower(h: float, w: float) -> void:
	var stone := look("rock/stone_wall_stacked", 0.4, 0.05, 0.0, Color(0.95, 0.94, 0.92))
	var coping := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.12, 1.1, 1.04))
	_tower_at(Vector3.ZERO, h, w, stone, coping)


func _tower_at(c: Vector3, h: float, w: float, stone: PixelSurface, coping: PixelSurface) -> void:
	var r := w * 0.5
	box(c - Vector3(r, 1.0, r), c + Vector3(r, h, r), stone)
	box(c + Vector3(-r - 0.1, h, -r - 0.1), c + Vector3(r + 0.1, h + 0.2, r + 0.1), coping)


## Stairs `w` wide climbing `rise` (whole 0.5 m steps) towards -Z over `run`, the foot at +Z.
func stairs(w: float, rise: float, run: float) -> void:
	var stone := look("rock/stone_blocks_granite", 0.2, 0.0, 0.0, Color(1.1, 1.08, 1.04))
	var n := maxi(roundi(rise / STEP), 1)
	place(BrushShapes.Shape.STAIRS, Vector3(w, n * STEP, run), Vector3.ZERO, stone, 0.0, n)
