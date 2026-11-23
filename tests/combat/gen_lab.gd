extends Node
# Generates res://zones/debug/combat_lab/ (zones/debug: never exported, never findable): the
# combat lab - a pixel-art zone with the game's settings, a paved yard inside a low wall (gaps
# each side), four pillars to roll round (getting behind shields), a raised platform on the
# north side (steps up the west end; run off it for the ledge jump). The lab's tools are the
# CombatLab node (zones/debug/combat_lab/combat_lab.gd): spawn pads, reset, the frame meter.
#   tools/godot_run.sh --headless --path . tests/combat/gen_lab.tscn   (editor closed on it)

const PATH := "res://zones/debug/combat_lab/combat_lab.tscn"
const LAB_SCRIPT := "res://zones/debug/combat_lab/combat_lab.gd"

var data: LevelData
const T_PAVE := 0
const T_STONE := 1
const T_GRASS := 2


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PATH.get_base_dir()))
	if not FileAccess.file_exists(PATH):
		var err: Error = load("res://addons/n64_level_tools/zone_templates.gd").create(PATH, true)
		print("create: ", error_string(err))
	var data_path := PATH.get_basename() + "_level.res"
	data = load(data_path)
	var uid := ResourceLoader.get_resource_uid(data_path)
	data.textures.assign([load("res://textures/rock/cobblestone_square.res"), load("res://textures/rock/granite_1.res"),
		load("res://textures/grass/grass_meadow.res")])
	data.brushes = []
	data.pixel_mode = true  # (the game's look: every level the same settings)
	_build()
	var res := LevelBaker.bake(data, false)
	data.baked_mesh = res.mesh
	data.baked_chunks = res.chunks
	data.baked_collision = null
	data.baked_collision_parts = res.collision_parts
	data.baked_collision_surfaces = res.collision_surfaces
	var err := ResourceSaver.save(data, data_path, ResourceSaver.FLAG_COMPRESS)
	if uid != ResourceUID.INVALID_ID:
		ResourceSaver.set_uid(data_path, uid)
	print("saved %s: %s, %d brushes, %d tris" % [data_path, error_string(err), data.brushes.size(), res.stats.baked_tris])
	_finish_scene()
	get_tree().quit()


## The spawn (south of the yard, facing in) and the lab node.
func _finish_scene() -> void:
	var scene: PackedScene = load(PATH)
	var root := scene.instantiate()
	var spawn: Node3D = root.get_node("Spawn_default")
	spawn.position = Vector3(0, 0, 9)
	if root.get_node_or_null(^"CombatLab") == null:
		var lab := Node3D.new()
		lab.name = "CombatLab"
		lab.set_script(load(LAB_SCRIPT))
		root.add_child(lab)
		lab.owner = root
	if root.get(&"display_name") != null:
		root.set(&"display_name", "Combat Lab")
	var packed := PackedScene.new()
	packed.pack(root)
	ResourceSaver.save(packed, PATH)
	root.free()


func block(pos: Vector3, size: Vector3, tex: int, top := -1) -> LevelBrush:
	var b := LevelBrush.new()
	b.shape = BrushShapes.Shape.BLOCK
	b.size = size
	b.generate_from_shape()
	b.transform = Transform3D(Basis(), pos)
	var ft := PackedInt32Array()
	for f in b.get_faces():
		var a := b.vertices[f[0]]
		var n := (b.vertices[f[1]] - a).cross(b.vertices[f[2]] - a).normalized()
		ft.append(top if top >= 0 and absf(n.y) > 0.7 else tex)
	b.face_textures = ft
	data.add_brush(b)
	return b


func _build() -> void:
	# the ground: paving in the yard's middle, grass round it (one grid, painted per face)
	var g := LevelBrush.new()
	g.shape = BrushShapes.Shape.GRID
	g.size = Vector3(64, 0, 64)
	g.segments = 16  # (4 m faces)
	g.generate_from_shape()
	g.transform = Transform3D(Basis(), Vector3.ZERO)
	var gt := PackedInt32Array()
	for f in g.get_faces():
		var c := Vector3.ZERO
		for i in f:
			c += g.vertices[i]
		c /= f.size()
		gt.append(T_PAVE if absf(c.x) < 14.0 and absf(c.z) < 14.0 else T_GRASS)
	g.face_textures = gt
	data.add_brush(g)
	# the low wall round the yard (28 m square, 0.7 m high), a 4 m gap mid-side
	var h := 0.7
	var t := 0.6
	for side in [-1.0, 1.0]:
		for half in [-1.0, 1.0]:
			# north / south runs, each half of the side
			block(Vector3(half * 8.0, 0, side * 14.0), Vector3(12.0, h, t), T_STONE)
			# east / west
			block(Vector3(side * 14.0, 0, half * 8.0), Vector3(t, h, 12.0), T_STONE)
	# pillars to roll round
	for x in [-6.0, 6.0]:
		for z in [-4.0, 4.0]:
			block(Vector3(x, 0, z), Vector3(1.2, 3.5, 1.2), T_STONE)
	# the north platform (1.5 m), steps up its west end; run off its south edge: the ledge jump
	block(Vector3(2, 0, -10.5), Vector3(12, 1.5, 4), T_STONE, T_PAVE)
	for i in 2:
		block(Vector3(-4.5 - i * 1.0, 0, -10.5), Vector3(1.0, 1.0 - i * 0.5, 4), T_STONE, T_PAVE)
