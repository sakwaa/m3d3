extends Node
## Builds the grass-and-stone Sokoban test level (zones/puzzle/push_puzzle.tscn): a walled
## courtyard on a 2.4 m grid - a push block's size and step - with one block (push only, a whole
## cell a push), two stone pillars in the way, a floor switch in the far corner and a stone
## gate in the north wall that lifts while the block rests on the switch (channel "gate").
## A pixel-art room. Rebuild and store its bake after (tests/zones/build_store.tscn
## ZONE=res://zones/puzzle/push_puzzle.tscn).
##   godot --headless --path . tests/puzzle/setup_push_puzzle.tscn   (editor closed)
##
## Cells (cx 0..5 west to east, cz 0..5 north to south; centre x = -6 + 2.4 cx, z = -6 + 2.4 cz):
##   block (1,3), pillars (3,3) and (1,1), switch (4,1), gate in the north wall (x -1.2..1.2).
##   Solution: push it north from (1,4) to (1,2); east from (0,2) to (4,2); north from (4,3).

const LEVEL := "res://zones/puzzle/push_puzzle_level.res"
const SCENE := "res://zones/puzzle/push_puzzle.tscn"
const CELL := 2.4
const WALL_H := 2.6


static func cell(cx: float, cz: float) -> Vector3:
	return Vector3(-6.0 + CELL * cx, 0.0, -6.0 + CELL * cz)


func spec(image: String, moss := 0.0, cap := false, rough := 0.0, color := Color.WHITE) -> PixelSurface:
	var s := PixelSurface.new()
	s.image = image
	s.moss = moss
	s.cap = cap
	s.rough = rough
	s.color = color
	return s


## A box brush with its bounds' middle at `center`.
func box(data: LevelData, tag: String, center: Vector3, size: Vector3, look: PixelSurface, mode := LevelBrush.BakeMode.VISUAL_AND_COLLISION) -> LevelBrush:
	var b := LevelBrush.new()
	b.shape = BrushShapes.Shape.BLOCK
	b.size = size
	b.tag = StringName(tag)
	b.bake_mode = mode
	b.ensure_geometry()
	var bb := AABB(b.vertices[0], Vector3.ZERO)
	for v in b.vertices:
		bb = bb.expand(v)
	b.transform.origin = center - bb.get_center()
	b.pixel = look
	data.brushes.append(b)
	return b


func prop(data: LevelData, kind: PropSpec.Kind, settings: Dictionary, at: Vector3, yaw := 0.0) -> void:
	var ps := PropSpec.new()
	ps.kind = kind
	ps.settings = settings
	var b := LevelBrush.new()
	b.tag = &"prop"
	b.hand_edited = true
	b.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	b.prop = ps
	data.brushes.append(b)


func _ready() -> void:
	var data := LevelData.new()
	var grass := spec("grass/157_green_grass")
	var stone := spec("rock/stone_wall_stacked", 0.45, true, 0.02)
	var pillar := spec("ground/stone_blocks_sandstone", 0.6, true, 0.015, Color(0.95, 0.95, 0.92))
	var cobble := spec("rock/cobblestone_square", 0.3)
	# the ground (grass, a slab whose top is the floor) and the path out past the gate
	box(data, "ground", Vector3(0.0, -1.0, -3.0), Vector3(34.0, 2.0, 40.0), grass)
	box(data, "path", Vector3(0.0, 0.01, -12.6), Vector3(2.4, 0.02, 8.0), cobble, LevelBrush.BakeMode.VISUAL_ONLY)
	# the courtyard walls (inside x, z -7.2..7.2), the north one split round the gate's gap
	var t := 1.2
	box(data, "wall_s", Vector3(0.0, WALL_H * 0.5, 7.2 + t * 0.5), Vector3(14.4 + 2.0 * t, WALL_H, t), stone)
	box(data, "wall_w", Vector3(-7.2 - t * 0.5, WALL_H * 0.5, 0.0), Vector3(t, WALL_H, 14.4), stone)
	box(data, "wall_e", Vector3(7.2 + t * 0.5, WALL_H * 0.5, 0.0), Vector3(t, WALL_H, 14.4), stone)
	box(data, "wall_nw", Vector3(-(1.2 + 7.2 + t) * 0.5, WALL_H * 0.5, -7.2 - t * 0.5), Vector3(7.2 + t - 1.2, WALL_H, t), stone)
	box(data, "wall_ne", Vector3((1.2 + 7.2 + t) * 0.5, WALL_H * 0.5, -7.2 - t * 0.5), Vector3(7.2 + t - 1.2, WALL_H, t), stone)
	# pillars (a cell each, immovable)
	for c in [Vector2(3, 3), Vector2(1, 1)]:
		box(data, "pillar", cell(c.x, c.y) + Vector3(0.0, 1.2, 0.0), Vector3(CELL, CELL, CELL), pillar)
	# the block (push only, a cell a push), the switch, the gate
	prop(data, PropSpec.Kind.PUSH_BLOCK, {step = CELL, pullable = false}, cell(1, 3))
	prop(data, PropSpec.Kind.FLOOR_SWITCH, {output = &"gate"}, cell(4, 1))
	prop(data, PropSpec.Kind.MACHINE_DOOR, {input = &"gate", move = Vector3(0.0, 3.0, 0.0), latch = false, speed = 1.2,
		size = Vector3(2.4, WALL_H, 1.0)}, Vector3(0.0, 0.0, -7.2 - t * 0.5))
	# past the gate: a tree at the path's end
	var tr := box(data, "pixel_tree", Vector3(3.4, 2.3, -15.0), Vector3(3.2, 4.6, 3.2), spec(""))
	tr.shape = BrushShapes.Shape.CYLINDER
	tr.generate_from_shape()
	var tb := AABB(tr.vertices[0], Vector3.ZERO)
	for v in tr.vertices:
		tb = tb.expand(v)
	tr.transform.origin = Vector3(3.4, 0.0, -15.0) - Vector3(tb.get_center().x, tb.position.y, tb.get_center().z)
	tr.pixel.tree = true
	# the pixel room
	data.pixel_mode = true
	data.pixel_ground_skirt = true
	data.pixel_grass_spots = PackedVector4Array([Vector4(cell(4, 1).x, 0.0, cell(4, 1).z, -1.6)])  # (no tufts over the switch)
	if ResourceLoader.exists("res://game/pixel/overworld_palette.png"):
		data.pixel_palette = load("res://game/pixel/overworld_palette.png")
	print("push puzzle level: ", error_string(ResourceSaver.save(data, LEVEL, ResourceSaver.FLAG_COMPRESS)), " brushes ", data.brushes.size())
	_write_scene()
	get_tree().quit()


## The zone: the pond room's sky, sun and environment; this level; a spawn south in the
## courtyard facing north.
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
			l = l.replace("Overworld", "PushPuzzle")
		elif l.begins_with("zone_id"):
			l = "zone_id = &\"push_puzzle\""
		elif l.begins_with("display_name"):
			l = "display_name = \"Push Puzzle\""
		out.append(l)
	var text := "\n".join(out)
	# the spawn: the courtyard's south, facing north (the default faces -Z)
	text = text.replace("transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 3)", "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 5.4)")
	var f := FileAccess.open(SCENE, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	print("push puzzle scene: ", SCENE)
