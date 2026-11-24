@tool
class_name KitPiece
extends Node3D
## A piece of the tactics building kit placed as a prop brush (Props > Kit): a house, a shed, a
## low wall, a fence, a town wall with its gate and towers, a tower, or stairs. In the editor
## the level makes the piece's own brushes from these settings (TacticsKit, LevelRoot's kit
## sync) - real level brushes, baked and lit like the rest - and makes them again whenever the
## settings change or the piece moves; deleting the piece takes them with it. In the game this
## node is nothing (its brushes are the level's). Footprint centred on the node, +Z the front;
## long pieces run along X.

enum Piece { HOUSE, SHED, WALL, FENCE, TOWN_WALL, TOWER, STAIRS }
enum Look { PLASTER, STONE }
enum Side { FRONT, BACK, LEFT, RIGHT }

@export var piece := Piece.HOUSE
## Along X: a house's or shed's width, a wall's or fence's length, the stairs' width.
@export_range(0.5, 60.0, 0.5, "suffix:m") var width := 5.0
## Along Z: a house's or shed's depth, the stairs' run (the foot at +Z, climbing to -Z).
@export_range(0.5, 30.0, 0.5, "suffix:m") var depth := 4.0
## A low wall's or fence's height; the stairs' rise (whole 0.5 m steps).
@export_range(0.25, 6.0, 0.25, "suffix:m") var height := 1.0
@export_group("House")
@export_range(1, 3) var storeys := 2
@export var look := Look.PLASTER
## The roof's ridge along X (else along Z).
@export var ridge_x := true
@export var door_side := Side.FRONT
## The door's place along its face, from the middle (metres).
@export var door_at := 0.0
@export var chimney := true
## Picks the plaster's and the tiles' tint.
@export var variant := 0
@export_group("Town wall")
## The wall's (and a tower's top's) height over the ground.
@export_range(1.0, 10.0, 0.1, "suffix:m") var wall_height := 3.2
## The wall's thickness (a low wall's, a tower's width); 0 = the piece's own.
@export_range(0.0, 4.0, 0.05, "suffix:m") var thickness := 0.0
@export var crenels := true
## A gate this wide in the middle (0: none), with a tower either side.
@export_range(0.0, 10.0, 0.5, "suffix:m") var gate := 0.0
## The floor under the gate (its arch at this + 2.6 m): a lane raised through it.
@export var gate_floor := 0.0


## The settings TacticsKit.build reads.
func kit_settings() -> Dictionary:
	var t := thickness
	if t <= 0.0:
		t = {Piece.WALL: 0.5, Piece.TOWN_WALL: 0.9, Piece.TOWER: 1.8}.get(piece, 0.5)
	return {piece = piece, width = width, depth = depth, height = height, storeys = storeys, look = look, ridge_x = ridge_x,
		door_side = door_side, door_at = door_at, chimney = chimney, variant = variant, wall_height = wall_height,
		thickness = t, crenels = crenels, gate = gate, gate_floor = gate_floor}


func prop_bounds() -> AABB:
	match piece:
		Piece.WALL, Piece.FENCE:
			return AABB(Vector3(-width * 0.5, 0, -0.3), Vector3(width, height, 0.6))
		Piece.TOWN_WALL:
			return AABB(Vector3(-width * 0.5, 0, -0.5), Vector3(width, wall_height, 1.0))
		Piece.TOWER:
			return AABB(Vector3(-1, 0, -1), Vector3(2, wall_height + 1.2, 2))
		Piece.STAIRS:
			return AABB(Vector3(-width * 0.5, 0, -depth * 0.5), Vector3(width, height, depth))
	return AABB(Vector3(-width * 0.5, 0, -depth * 0.5), Vector3(width, 2.2 * storeys + 1.5, depth))
