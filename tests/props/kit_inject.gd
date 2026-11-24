extends Node
## pixel_shot INJECT probe: one of each kit piece (KitPiece prop brushes, made into brushes by
## LevelRoot's kit sync, the room redrawn) in front of the player's spot (PROP_AT="x,z", PROP_Y).
## Prints KIT <n> brushes.

func _ready() -> void:
	for i in 3:
		await get_tree().process_frame
	var root: LevelRoot
	for n in get_tree().current_scene.find_children("*", "", true, false):
		if n is LevelRoot:
			root = n
	var at := Vector3.ZERO
	if OS.get_environment("PROP_AT") != "":
		var two := OS.get_environment("PROP_AT").split(",")
		at = Vector3(float(two[0]), 0, float(two[1]))
	at.y = float(OS.get_environment("PROP_Y")) if OS.get_environment("PROP_Y") != "" else 1.0
	var pieces := [
		[{piece = KitPiece.Piece.HOUSE, width = 5.0, depth = 4.0}, Vector3(-6, 0, -3), 0.0],
		[{piece = KitPiece.Piece.HOUSE, width = 4.0, depth = 4.0, storeys = 1, look = KitPiece.Look.STONE, ridge_x = false}, Vector3(0, 0, -4), 0.0],
		[{piece = KitPiece.Piece.SHED, width = 3.0, depth = 2.5}, Vector3(5, 0, -3), 0.0],
		[{piece = KitPiece.Piece.TOWN_WALL, width = 12.0, gate = 3.0}, Vector3(0, 0, 4), 0.0],
		[{piece = KitPiece.Piece.WALL, width = 4.0}, Vector3(-6, 0, 1), 0.0],
		[{piece = KitPiece.Piece.FENCE, width = 4.0}, Vector3(5, 0, 1), 0.0],
		[{piece = KitPiece.Piece.STAIRS, width = 2.0, depth = 2.0, height = 1.0}, Vector3(9, 0, -2), 0.0],
		[{piece = KitPiece.Piece.TOWER}, Vector3(-10, 0, 3), 0.0],
	]
	var n := 0
	for p in pieces:
		var spec := PropSpec.new()
		spec.kind = PropSpec.Kind.KIT
		spec.settings = p[0]
		var b := LevelBrush.new()
		b.tag = StringName("kit_test_%d" % n)
		b.prop = spec
		b.transform = root.global_transform.affine_inverse() * Transform3D(Basis(Vector3.UP, p[2]), at + p[1])
		root.data.add_brush(b)
		n += 1
	root._sync_props()
	root._sync_kits()
	var made := root.data.brushes.filter(func(b): return b.has_meta(LevelRoot.KIT_OWNER)).size()
	print("KIT %d brushes from %d pieces" % [made, n])
	# moving one remakes its brushes in the new place; a second sync with nothing changed is a no-op
	var before := root.data.brushes.size()
	root._sync_kits()
	print("KIT resync %d -> %d" % [before, root.data.brushes.size()])
	root.queue_pixel_room()
