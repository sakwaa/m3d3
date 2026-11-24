@tool
class_name TownProp
extends Node3D
## Small town dressing, one prop brush per piece (the pieces the tactics market maps are
## built from): crates, barrels, sacks, clay pots, street lamps, a postbox, benches, a hand
## cart, a well, a flower bed, washing lines, drying racks, a fountain, the potter's kiln, a
## rowing boat, a road gateway and a bell tower. Low-poly boxes and cylinders on the town's
## textures, batched like stalls (PropBatch). Origin = the piece's foot centre on the ground;
## long pieces (line, rack, bench, cart, gateway) run along X by `length`; +Z is the front
## (the lamp's door, the postbox's slot, the kiln's mouth, the tower's door).
## Lamps and the kiln give light (`light`): a bake light where the level is lit (as string
## lights), and a lamp in pixel rooms (PixelRoom gathers them through lights_of()).
## Placed from the level tools' Props menu.

enum Item { CRATE, BARREL, SACK, POT, LAMP, POSTBOX, BENCH, CART, WELL, FLOWER_BED, WASHING_LINE,
	DRYING_RACK, FOUNTAIN, KILN, BOAT, GATEWAY, BELL_TOWER }

@export var item := Item.CRATE:
	set(v):
		item = v
		_rebuild()
## Length along X for the long pieces (washing line, drying rack, bench, cart, gateway's
## opening); ignored by the rest.
@export_range(0.8, 12.0, 0.1, "suffix:m") var length := 3.0:
	set(v):
		length = v
		_rebuild()
## Size of the round / square pieces (1 = as in the market maps).
@export_range(0.5, 2.0, 0.05) var scale_by := 1.0:
	set(v):
		scale_by = v
		_rebuild()
## Picks the sizes, tilts and cloth colours.
@export var seed := 1:
	set(v):
		seed = v
		_rebuild()
## The gateway's paint, the postbox's red, the boat's hull tint.
@export var color := Color(0.62, 0.2, 0.16):
	set(v):
		color = v
		_rebuild()
## Gateway: stone piers and a stone lintel (else painted wooden posts with a board).
@export var stone := false:
	set(v):
		stone = v
		_rebuild()
## Lamp / kiln: light the walls round it at night (bake light + pixel room lamp).
@export var light := true:
	set(v):
		light = v
		_rebuild()

const T_WOOD := preload("res://textures/wood/wood_2.res")
const T_PLANKS := preload("res://textures/wood/wood_planks_5.res")
const T_BOARD := preload("res://textures/wood/wood_planks_8.res")
const T_CLOTH := preload("res://textures/fabric/parchment_1.res")
const T_STACKED := preload("res://textures/rock/stone_wall_stacked.res")
const T_GRANITE := preload("res://textures/rock/stone_blocks_granite.res")
const T_RUBBLE := preload("res://textures/rock/stone_wall_rubble.res")
const T_SHINGLE := preload("res://textures/roof/red_shingles_1.res")
const T_SLATE := preload("res://textures/roof/shingles_3.res")
const T_BRICK := preload("res://textures/brick/brick_3.res")
const T_LEAVES := preload("res://textures/grass/ground_cover_2.res")

const LAMP_COLOR := Color(1.0, 0.72, 0.38)
const KILN_COLOR := Color(1.0, 0.45, 0.15)

var _parts: Node3D
var _surfaces := {}  # Material -> SurfaceTool
var _mats := {}  # Texture (or null) -> Material
var _boxes := []  # collision boxes [size, centre]
var _rng := RandomNumberGenerator.new()
var _lights: Array[OmniLight3D] = []


func _ready() -> void:
	_rebuild()


## The light a piece gives, local to it: [[offset, colour, range, strength]] (empty: none).
static func lights_of(it: int, lit: bool, size := 1.0) -> Array:
	if not lit:
		return []
	match it:
		Item.LAMP:
			return [[Vector3(0, 2.35, 0) * size, LAMP_COLOR, 5.5, 0.9]]
		Item.KILN:
			return [[Vector3(0, 0.5, 1.3 * size + 0.4), KILN_COLOR, 4.0, 1.0]]
	return []


## A prop brush's lights in level space: [Vector4(xyz, range), Color(rgb, strength)] each.
static func level_lights(b: LevelBrush) -> Array:
	var s: Dictionary = b.prop.settings
	var out := []
	for l in lights_of(int(s.get("item", Item.CRATE)), bool(s.get("light", true)), float(s.get("scale_by", 1.0))):
		var p: Vector3 = b.transform * (l[0] as Vector3)
		var c: Color = l[1]
		out.append([Vector4(p.x, p.y, p.z, l[2]), Color(c.r, c.g, c.b, l[3])])
	return out


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _parts:
		_parts.queue_free()
	_parts = Node3D.new()
	_parts.name = "Parts"
	add_child(_parts, false, INTERNAL_MODE_BACK)
	_surfaces.clear()
	_boxes.clear()
	_rng.seed = seed
	var k := scale_by
	match item:
		Item.CRATE: _crate(k)
		Item.BARREL: _barrel(k)
		Item.SACK: _sack(k)
		Item.POT: _pot(Vector3.ZERO, k, Color(0.82, 0.5, 0.34), true)
		Item.LAMP: _lamp(k)
		Item.POSTBOX: _postbox(k)
		Item.BENCH: _bench()
		Item.CART: _cart()
		Item.WELL: _well(k)
		Item.FLOWER_BED: _flower_bed(k)
		Item.WASHING_LINE: _washing_line()
		Item.DRYING_RACK: _drying_rack()
		Item.FOUNTAIN: _fountain(k)
		Item.KILN: _kiln(k)
		Item.BOAT: _boat(k)
		Item.GATEWAY: _gateway()
		Item.BELL_TOWER: _bell_tower(k)
	var mesh := ArrayMesh.new()
	for m: Material in _surfaces:
		PropBatch.commit(_surfaces[m], mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	_parts.add_child(mi)
	if not _boxes.is_empty():
		var body := StaticBody3D.new()
		_parts.add_child(body)
		for b in _boxes:
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = b[0]
			cs.shape = shape
			cs.position = b[1]
			body.add_child(cs)
	_bake_lights()
	PropBatch.add(_parts)


## Bake lights (visible only where the level is lit: editor, build), as StringLights'.
func _bake_lights() -> void:
	for l in _lights:
		if is_instance_valid(l):
			l.queue_free()
	_lights.clear()
	var baking := Engine.is_editor_hint() or Engine.has_meta(&"n64_baking")
	for d in lights_of(item, light, scale_by):
		var l := OmniLight3D.new()
		l.position = d[0]
		l.light_color = d[1]
		l.light_energy = 1.2 * float(d[3])
		l.omni_range = d[2]
		l.light_bake_mode = Light3D.BAKE_STATIC
		l.shadow_enabled = false
		l.visible = baking
		add_child(l)  # (not internal: the bake looks among children; unowned: never saved)
		_lights.append(l)


# --- Pieces ----------------------------------------------------------------------------

func _crate(k: float) -> void:
	var s := _rng.randf_range(0.62, 0.78) * k
	var turn := _rng.randf_range(-0.25, 0.25)
	var b := Basis(Vector3.UP, turn)
	_box_b(_m(Color(0.95, 0.8, 0.62), T_WOOD), Vector3(s, s, s), Vector3(0, s * 0.5, 0), b, true)
	_box_b(_m(Color(0.55, 0.42, 0.32), T_WOOD), Vector3(s + 0.03, 0.08, s + 0.03), Vector3(0, s * 0.95, 0), b, false)


func _barrel(k: float) -> void:
	var r := 0.28 * k
	var h := 0.82 * k
	_cyl(_m(Color(0.8, 0.62, 0.45), T_PLANKS), Vector3(0, h * 0.5, 0), r, r, h, 8)
	for hy in [0.15, 0.62]:
		_cyl(_m(Color(0.18, 0.18, 0.2), null), Vector3(0, (hy + 0.03) * k, 0), r + 0.02, r + 0.02, 0.06 * k, 8)
	_boxes.append([Vector3(r * 1.8, h, r * 1.8), Vector3(0, h * 0.5, 0)])


func _sack(k: float) -> void:
	var cloth := _m(Color(0.95, 0.85, 0.65), T_CLOTH)
	_cyl(cloth, Vector3(0, 0.25 * k, 0), 0.25 * k, 0.21 * k, 0.5 * k, 6)
	_cone(cloth, Vector3(0, 0.5 * k, 0), 0.15 * k, 0.22 * k, 6)
	_boxes.append([Vector3(0.45, 0.5, 0.45) * k, Vector3(0, 0.25 * k, 0)])


func _pot(at: Vector3, k: float, clay: Color, collide: bool) -> void:
	var m := _m(clay, null)
	_cyl(m, at + Vector3(0, 0.25 * k, 0), 0.21 * k, 0.21 * k, 0.5 * k, 8)
	_cyl(m, at + Vector3(0, 0.54 * k, 0), 0.15 * k, 0.15 * k, 0.08 * k, 8)
	if collide:
		_boxes.append([Vector3(0.4, 0.5, 0.4) * k, at + Vector3(0, 0.25 * k, 0)])


func _lamp(k: float) -> void:
	var iron := _m(Color(0.18, 0.18, 0.2), null)
	_block(iron, Vector3(-0.06, 0, -0.06), Vector3(0.06, 2.2 * k, 0.06), true)
	_block(iron, Vector3(-0.08, 0, -0.08), Vector3(0.08, 0.3, 0.08), false)
	_block(_m(Color(1.0, 0.82, 0.45), null), Vector3(-0.16, 2.2 * k, -0.16), Vector3(0.16, 2.2 * k + 0.35, 0.16), false)
	_cone(iron, Vector3(0, 2.2 * k + 0.35, 0), 0.3, 0.22, 4)


func _postbox(k: float) -> void:
	var iron := _m(Color(0.18, 0.18, 0.2), null)
	var red := _m(color, null)
	_block(iron, Vector3(-0.06, 0, -0.06), Vector3(0.06, 1.0 * k, 0.06), true)
	_block(red, Vector3(-0.22, 1.0 * k, -0.16), Vector3(0.22, 1.55 * k, 0.16), true)
	_block(iron, Vector3(-0.26, 1.55 * k, -0.2), Vector3(0.26, 1.55 * k + 0.08, 0.2), false)
	_block(_m(Color(0.05, 0.04, 0.04), null), Vector3(-0.12, 1.38 * k, 0.15), Vector3(0.12, 1.38 * k + 0.04, 0.17), false)


func _bench() -> void:
	var wood := _m(Color(0.6, 0.46, 0.34), T_WOOD)
	var stone_m := _m(Color(1, 1, 1), T_STACKED)
	var lx := length
	_block(wood, Vector3(-lx * 0.5, 0.42, -0.21), Vector3(lx * 0.5, 0.5, 0.21), true)
	for sd in [-0.4, 0.4]:
		_block(stone_m, Vector3(sd * lx - 0.05, 0, -0.19), Vector3(sd * lx + 0.05, 0.42, 0.19), true)


func _cart() -> void:
	var wood := _m(Color(0.6, 0.46, 0.34), T_WOOD)
	var lx := length
	var lz := 1.1
	_block(wood, Vector3(-lx * 0.5, 0.45, -lz * 0.5), Vector3(lx * 0.5, 0.8, lz * 0.5), true)
	for sd: float in [-1.0, 1.0]:
		_cyl_z(wood, Vector3(0, 0.4, sd * (lz * 0.5 + 0.05)), 0.4, 0.1, 8)
	for sd in [-0.3, 0.3]:
		_block(wood, Vector3(lx * 0.5 - 0.05, 0.42, sd - 0.03), Vector3(lx * 0.5 + 0.95, 0.48, sd + 0.03), false)
	_box_b(_m(Color(0.95, 0.8, 0.62), T_WOOD), Vector3(0.5, 0.4, 0.5), Vector3(0, 1.0, 0), Basis(Vector3.UP, 0.2), false)


func _well(k: float) -> void:
	var wood := _m(Color(0.6, 0.46, 0.34), T_WOOD)
	_cyl(_m(Color(1, 1, 1), T_STACKED), Vector3(0, 0.375 * k, 0), 0.75 * k, 0.75 * k, 0.75 * k, 10)
	_cyl(_m(Color(1, 0.98, 0.94), T_GRANITE), Vector3(0, 0.8 * k, 0), 0.81 * k, 0.81 * k, 0.1 * k, 10)
	_cyl(_m(Color(0.16, 0.3, 0.55), null), Vector3(0, 0.645 * k, 0), 0.52 * k, 0.52 * k, 0.05 * k, 10)
	_boxes.append([Vector3(1.4, 0.85, 1.4) * k, Vector3(0, 0.425 * k, 0)])
	for sx in [-0.62, 0.52]:
		_block(wood, Vector3(sx * k, 0.75 * k, -0.06), Vector3(sx * k + 0.1, 2.1 * k, 0.06), false)
	_block(wood, Vector3(-0.65 * k, 1.75 * k, -0.04), Vector3(0.65 * k, 1.83 * k, 0.04), false)
	# (the little roof: two slopes meeting over the beam)
	var sh := _m(Color(1.0, 0.92, 0.88), T_SHINGLE)
	var e := 0.85 * k
	var y0 := 1.95 * k
	var y1 := 2.35 * k
	for sz in [-1.0, 1.0]:
		_quad2(sh, [Vector3(-e, y0, sz * 0.6 * k), Vector3(e, y0, sz * 0.6 * k), Vector3(e, y1, 0), Vector3(-e, y1, 0)], Vector3(0, 1, sz * 0.6))
	for sx in [-1.0, 1.0]:
		_poly(sh, [Vector3(sx * e, y0, -0.6 * k), Vector3(sx * e, y0, 0.6 * k), Vector3(sx * e, y1, 0)], Vector3(sx, 0, 0), true)


func _flower_bed(k: float) -> void:
	_cyl(_m(Color(1, 1, 1), T_STACKED), Vector3(0, 0.15, 0), 1.0 * k, 1.0 * k, 0.3, 10)
	_cyl(_m(Color(0.9, 1.0, 0.7), T_LEAVES), Vector3(0, 0.36, 0), 0.875 * k, 0.875 * k, 0.12, 10)
	_boxes.append([Vector3(1.8, 0.4, 1.8) * k, Vector3(0, 0.2, 0)])
	var bloom := [Color(0.95, 0.35, 0.3), Color(0.98, 0.85, 0.35), Color(0.85, 0.5, 0.85)]
	for i in 9:
		var a := TAU * i / 9.0 + _rng.randf_range(-0.2, 0.2)
		var rr := _rng.randf_range(0.2, 0.72) * k
		var p := Vector3(cos(a) * rr, 0.42, sin(a) * rr)
		_block(_m(bloom[i % 3], null), p - Vector3(0.09, 0, 0.09), p + Vector3(0.09, 0.14, 0.09), false)


## A washing (or yarn) line: a post at each end, the line, cloths hanging along it.
func _washing_line() -> void:
	var wood := _m(Color(0.6, 0.46, 0.34), T_WOOD)
	var hx := length * 0.5
	for sx in [-hx, hx]:
		_block(wood, Vector3(sx - 0.05, 0, -0.05), Vector3(sx + 0.05, 1.9, 0.05), true)
	_block(_m(Color(0.85, 0.8, 0.7), null), Vector3(-hx, 1.8, -0.02), Vector3(hx, 1.83, 0.02), false)
	var cols := [Color(0.75, 0.25, 0.22), Color(0.3, 0.4, 0.7), Color(0.85, 0.7, 0.3), Color(0.92, 0.9, 0.85), Color(0.4, 0.6, 0.35), Color(0.6, 0.3, 0.6)]
	var n := maxi(1, int(length / 0.85))
	for i in n:
		var x := -hx + (i + 0.5) * length / n
		var w := _rng.randf_range(0.2, 0.3)
		var h := _rng.randf_range(0.4, 0.7)
		_block(_m(cols[_rng.randi_range(0, cols.size() - 1)], T_CLOTH), Vector3(x - w, 1.8 - h, -0.02), Vector3(x + w, 1.8, 0.02), false)


## The potter's drying racks: end posts, three shelves, pots set out on them.
func _drying_rack() -> void:
	var wood := _m(Color(0.6, 0.46, 0.34), T_WOOD)
	var hx := length * 0.5
	for sx in [-hx, hx - 0.12]:
		_block(wood, Vector3(sx, 0, -0.06), Vector3(sx + 0.12, 1.6, 0.06), false)
	_boxes.append([Vector3(length, 1.6, 0.5), Vector3(0, 0.8, 0.16)])
	for sy in [0.35, 0.85, 1.35]:
		_block(wood, Vector3(-hx, sy, -0.06), Vector3(hx, sy + 0.05, 0.39), false)
		var n := maxi(1, int(length / 0.7))
		for i in n:
			if _rng.randf() < 0.75:
				var x := -hx + (i + 0.5) * length / n
				var c := Color(0.82, 0.55, 0.4) * _rng.randf_range(0.9, 1.1)
				_cyl(_m(Color(c.r, c.g, c.b), null), Vector3(x, sy + 0.2, 0.16), 0.13, 0.13, 0.3, 6)


func _fountain(k: float) -> void:
	var stone_m := _m(Color(1.0, 0.98, 0.94), T_GRANITE)
	var cap := _m(Color(1.0, 1.0, 1.0), T_GRANITE)
	var water := _m(Color(0.28, 0.48, 0.8), null)
	_cyl(stone_m, Vector3(0, 0.275, 0), 1.3 * k, 1.3 * k, 0.55, 12)
	_cyl(cap, Vector3(0, 0.6, 0), 1.4 * k, 1.4 * k, 0.1, 12)
	_cyl(water, Vector3(0, 0.495, 0), 1.125 * k, 1.125 * k, 0.05, 12)
	_boxes.append([Vector3(2.5, 0.65, 2.5) * Vector3(k, 1, k), Vector3(0, 0.325, 0)])
	_cyl(stone_m, Vector3(0, 0.65, 0), 0.225, 0.225, 1.3, 8)
	_cyl(cap, Vector3(0, 1.39, 0), 0.6 * k, 0.6 * k, 0.18, 10)
	_cyl(water, Vector3(0, 1.47, 0), 0.475 * k, 0.475 * k, 0.04, 10)
	_cyl(_m(Color(0.6, 0.78, 0.95), null), Vector3(0, 1.675, 0), 0.08, 0.08, 0.45, 6)


## The potter's kiln: a brick dome in stepped rings, a chimney, its mouth (+Z) glowing, logs.
func _kiln(k: float) -> void:
	var r := 1.3 * k
	var brick := _m(Color(0.95, 0.72, 0.62), T_BRICK)
	_cyl(brick, Vector3(0, 0.5, 0), r, r, 1.0, 10)
	_cyl(brick, Vector3(0, 1.25, 0), r * 0.85, r * 0.85, 0.5, 10)
	_cyl(brick, Vector3(0, 1.7, 0), r * 0.6, r * 0.6, 0.4, 8)
	_cyl(brick, Vector3(0, 2.05, 0), r * 0.3, r * 0.3, 0.3, 8)
	_boxes.append([Vector3(r * 1.8, 2.0, r * 1.8), Vector3(0, 1.0, 0)])
	_block(brick, Vector3(-0.25, 1.9, -0.25), Vector3(0.25, 3.3, 0.25), false)
	_block(_m(Color(0.08, 0.05, 0.04), null), Vector3(-0.42, 0, r - 0.3), Vector3(0.42, 0.95, r + 0.05), false)
	_block(_m(Color(1.0, 0.5, 0.18), null), Vector3(-0.3, 0.05, r - 0.32), Vector3(0.3, 0.6, r - 0.02), false)
	_block(_m(Color(0.7, 0.52, 0.38), T_WOOD), Vector3(r + 0.15, 0, -0.9), Vector3(r + 0.75, 0.7, 0.6), true)


func _boat(k: float) -> void:
	var hull := _m(Color(0.75, 0.58, 0.42), T_PLANKS)
	var inside := _m(Color(0.45, 0.34, 0.26), T_WOOD)
	var hw := 0.5 * k
	var hl := 1.2 * k
	var h := 0.38 * k
	_block(hull, Vector3(-hw, 0, -hl), Vector3(hw, h, hl), false)
	_block(inside, Vector3(-hw + 0.1, h - 0.08, -hl + 0.15), Vector3(hw - 0.1, h - 0.03, hl - 0.15), false)
	for e in [-1.0, 1.0]:
		# (bow and stern: a wedge closing to a point)
		var z0: float = e * hl
		var z1: float = e * (hl + 0.6 * k)
		_poly(hull, [Vector3(-hw, h, z0), Vector3(hw, h, z0), Vector3(0, h, z1)], Vector3.UP, false)
		_poly(hull, [Vector3(-hw, 0, z0), Vector3(0, 0, z1), Vector3(0, h, z1), Vector3(-hw, h, z0)], Vector3(-1, 0, e), false)
		_poly(hull, [Vector3(hw, 0, z0), Vector3(0, 0, z1), Vector3(0, h, z1), Vector3(hw, h, z0)], Vector3(1, 0, e), false)
	_block(hull, Vector3(-hw + 0.05, h - 0.1, -0.12), Vector3(hw - 0.05, h - 0.04, 0.12), false)


## A gateway over a road (the road runs along Z through it): two posts and a lintel, painted
## `color` with a tie beam and a board, or plain stone piers with a stone lintel.
func _gateway() -> void:
	var half := length * 0.5
	var paint := _m(color.lightened(0.15), T_WOOD)
	var pier := _m(Color(1.0, 0.98, 0.95), T_GRANITE)
	var cap := _m(Color(1, 1, 1), T_GRANITE)
	var base := _m(Color(1, 1, 1), T_RUBBLE)
	var pw := 0.36 if stone else 0.16
	var ph := 2.8 if stone else 3.0
	for sx in [-half, half]:
		_block(base, Vector3(sx - pw - 0.08, 0, -pw - 0.08), Vector3(sx + pw + 0.08, 0.35, pw + 0.08), true)
		_block(pier if stone else paint, Vector3(sx - pw, 0, -pw), Vector3(sx + pw, ph, pw), true)
	if stone:
		var ex := half + 0.7
		_block(cap, Vector3(-ex, ph, -0.45), Vector3(ex, ph + 0.5, 0.45), false)
	else:
		var ex := half + 0.55
		_block(paint, Vector3(-ex, ph - 0.15, -0.2), Vector3(ex, ph + 0.15, 0.2), false)
		_block(paint, Vector3(-half, ph - 0.75, -0.12), Vector3(half, ph - 0.6, 0.12), false)
		_block(_m(Color(0.6, 0.45, 0.32), T_BOARD), Vector3(-0.45, ph - 0.6, -0.05), Vector3(0.45, ph - 0.18, 0.05), false)


## The bell tower: a stone shaft, an open belfry on four posts with the bell, a slate spire,
## a door and slit windows at the front (+Z).
func _bell_tower(k: float) -> void:
	var stone_m := _m(Color(0.95, 0.93, 0.9), T_GRANITE)
	var cap := _m(Color(1, 1, 1), T_GRANITE)
	var dark := _m(Color(0.06, 0.05, 0.05), null)
	var wood := _m(Color(0.55, 0.42, 0.32), T_WOOD)
	var w := 1.45 * k
	_block(_m(Color(1, 1, 1), T_RUBBLE), Vector3(-w - 0.15, 0, -w - 0.15), Vector3(w + 0.15, 0.4, w + 0.15), true)
	_block(stone_m, Vector3(-w, 0, -w), Vector3(w, 5.2, w), true)
	_block(cap, Vector3(-w - 0.15, 5.2, -w - 0.15), Vector3(w + 0.15, 5.42, w + 0.15), false)
	for sx in [-w, w - 0.4]:
		for sz in [-w, w - 0.4]:
			_block(stone_m, Vector3(sx, 5.42, sz), Vector3(sx + 0.4, 7.0, sz + 0.4), false)
	_block(wood, Vector3(-w + 0.25, 6.7, -0.07), Vector3(w - 0.25, 6.82, 0.07), false)
	_cyl(_m(Color(0.78, 0.58, 0.28), null), Vector3(0, 6.25, 0), 0.3, 0.475, 0.8, 8)
	_block(cap, Vector3(-w - 0.25, 7.0, -w - 0.25), Vector3(w + 0.25, 7.2, w + 0.25), false)
	_cone(_m(Color(0.62, 0.8, 1.0), T_SLATE), Vector3(0, 7.2, 0), (w + 0.3) * sqrt(2.0), 2.2, 4, PI * 0.25)
	_block(dark, Vector3(-0.5, 0.4, w - 0.03), Vector3(0.5, 2.3, w + 0.05), false)
	for sy in [2.8, 4.1]:
		_block(dark, Vector3(-0.12, sy, w - 0.03), Vector3(0.12, sy + 0.7, w + 0.05), false)


# --- Building blocks -------------------------------------------------------------------

## A colour on a texture: one material per texture, the colours in the vertices.
func _m(c: Color, tex: Texture2D) -> Dictionary:
	if not _mats.has(tex):
		var m := N64Materials.textured(Color.WHITE, tex)
		m.set_shader_parameter(&"use_vertex_color", true)
		_mats[tex] = m
	return {material = _mats[tex], color = c}


func _st(m: Material) -> SurfaceTool:
	if not _surfaces.has(m):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces[m] = st
	return _surfaces[m]


## A convex polygon facing `normal` (both sides when `both`); planar UVs, 1 repeat a metre.
func _poly(m: Dictionary, pts: Array, normal: Vector3, both := false) -> void:
	var st := _st(m.material)
	var n: Vector3 = (pts[1] - pts[0]).cross(pts[2] - pts[0])
	var ordered: Array = pts.duplicate()
	if n.dot(normal) >= 0.0:
		ordered.reverse()  # (Godot fronts: clockwise)
	var axis := normal.abs()
	for i in range(1, ordered.size() - 1):
		for j in [0, i, i + 1]:
			var p: Vector3 = ordered[j]
			var uv := Vector2(p.x, p.z) if axis.y >= axis.x and axis.y >= axis.z else (Vector2(p.z, -p.y) if axis.x >= axis.z else Vector2(p.x, -p.y))
			st.set_normal(normal.normalized())
			st.set_color(m.color)
			st.set_uv(uv)
			st.add_vertex(p)
	if both:
		_poly(m, pts, -normal, false)


func _quad2(m: Dictionary, pts: Array, normal: Vector3) -> void:
	_poly(m, pts, normal, true)


## A box between two corners (axis-aligned).
func _block(m: Dictionary, lo: Vector3, hi: Vector3, collide: bool) -> void:
	_box_b(m, hi - lo, (lo + hi) * 0.5, Basis.IDENTITY, collide)


## A box of size `s` centred on `c`, turned by `b`.
func _box_b(m: Dictionary, s: Vector3, c: Vector3, b: Basis, collide: bool) -> void:
	var h := s * 0.5
	var p := func(x: float, y: float, z: float) -> Vector3: return c + b * Vector3(x * h.x, y * h.y, z * h.z)
	_poly(m, [p.call(-1, 1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(-1, 1, 1)], b * Vector3.UP)
	_poly(m, [p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1)], b * Vector3.DOWN)
	_poly(m, [p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1)], b * Vector3.BACK)
	_poly(m, [p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(-1, 1, -1)], b * Vector3.FORWARD)
	_poly(m, [p.call(1, -1, -1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(1, 1, -1)], b * Vector3.RIGHT)
	_poly(m, [p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1)], b * Vector3.LEFT)
	if collide:
		var ext := (b * Vector3(h.x, 0, h.z)).abs().max((b * Vector3(h.x, 0, -h.z)).abs())
		_boxes.append([Vector3(ext.x * 2.0, s.y, ext.z * 2.0), c])


## An upright `sides`-sided cylinder centred on `c`: radius `r0` at the bottom, `r1` at the
## top, `h` tall, capped.
func _cyl(m: Dictionary, c: Vector3, r0: float, r1: float, h: float, sides: int) -> void:
	_cyl_axis(m, c, r0, r1, h, sides, Vector3.UP, Vector3.RIGHT)


## A wheel: a disc of radius `r`, `thick`, its axle along Z.
func _cyl_z(m: Dictionary, c: Vector3, r: float, thick: float, sides: int) -> void:
	_cyl_axis(m, c, r, r, thick, sides, Vector3.BACK, Vector3.RIGHT)


func _cyl_axis(m: Dictionary, c: Vector3, r0: float, r1: float, h: float, sides: int, axis: Vector3, u: Vector3) -> void:
	var v := axis.cross(u)
	var a := c - axis * h * 0.5
	var b := c + axis * h * 0.5
	var ring0 := []
	var ring1 := []
	for i in sides:
		var t := TAU * i / sides
		var d := u * cos(t) + v * sin(t)
		ring0.append(a + d * r0)
		ring1.append(b + d * r1)
	for i in sides:
		var j := (i + 1) % sides
		var mid: Vector3 = (ring0[i] + ring0[j] + ring1[i] + ring1[j]) * 0.25 - c
		mid -= axis * mid.dot(axis)
		_poly(m, [ring0[i], ring0[j], ring1[j], ring1[i]], mid)
	_poly(m, ring1, axis)
	_poly(m, ring0, -axis)


## A `sides`-sided cone / pyramid: base radius `r` at `base`, `rise` tall (closed underneath).
func _cone(m: Dictionary, base: Vector3, r: float, rise: float, sides: int, turn := 0.0) -> void:
	var tip := base + Vector3(0, rise, 0)
	var ring := []
	for i in sides:
		var t := TAU * i / sides + turn
		ring.append(base + Vector3(cos(t), 0, sin(t)) * r)
	for i in sides:
		var p0: Vector3 = ring[i]
		var p1: Vector3 = ring[(i + 1) % sides]
		var out := ((p0 + p1) * 0.5 - base).normalized() + Vector3(0, r / maxf(rise, 0.01), 0)
		_poly(m, [p0, p1, tip], out)
	_poly(m, ring, Vector3.DOWN)
