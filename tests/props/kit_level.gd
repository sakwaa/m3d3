extends Node
## Writes a copy of LEVEL (default the tactics green) with one of each kit piece made into
## brushes (TacticsKit from KitPiece's settings), its bakes cleared, to OUT - for pixel_shot
## LEVEL_OVERRIDE renders. AT="x,z" (level space), Y.
##   LEVEL=... OUT=/abs/kit.res AT=0,8 tools/godot_run.sh --headless --path . tests/props/kit_level.tscn

func _ready() -> void:
	var path := OS.get_environment("LEVEL") if OS.get_environment("LEVEL") != "" else "res://zones/market_tactics/green_level.res"
	var d := (ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as LevelData).duplicate(true)
	var two := (OS.get_environment("AT") if OS.get_environment("AT") != "" else "0,8").split(",")
	var at := Vector3(float(two[0]), float(OS.get_environment("Y")) if OS.get_environment("Y") != "" else 1.0, float(two[1]))
	var pieces := [
		[{piece = KitPiece.Piece.HOUSE, width = 5.0, depth = 4.0}, Vector3(6, 0, 3)],
		[{piece = KitPiece.Piece.HOUSE, width = 4.0, depth = 4.0, storeys = 1, look = KitPiece.Look.STONE, ridge_x = false}, Vector3(0, 0, 4)],
		[{piece = KitPiece.Piece.SHED, width = 3.0, depth = 2.5}, Vector3(-5, 0, 3)],
		[{piece = KitPiece.Piece.TOWN_WALL, width = 12.0, gate = 3.0}, Vector3(0, 0, -4)],
		[{piece = KitPiece.Piece.WALL, width = 4.0}, Vector3(6, 0, -1)],
		[{piece = KitPiece.Piece.FENCE, width = 4.0}, Vector3(-5, 0, -1)],
		[{piece = KitPiece.Piece.STAIRS, width = 2.0, depth = 2.0, height = 1.0}, Vector3(-9, 0, 2)],
		[{piece = KitPiece.Piece.TOWER}, Vector3(10, 0, -3)],
	]
	var n := 0
	for p in pieces:
		var kp := KitPiece.new()
		for k in p[0]:
			kp.set(k, p[0][k])
		var s := kp.kit_settings()
		kp.free()
		s.tag = "kit_test"
		for b: LevelBrush in TacticsKit.build(s):
			# (the level is turned 180 degrees: so the pieces face the camera, turn them with it)
			b.transform = Transform3D(Basis(Vector3.UP, PI), at - p[1] * Vector3(1, 1, 1)) * b.transform
			d.brushes.append(b)
			n += 1
	d.baked_mesh = null
	d.baked_chunks = [] as Array[ArrayMesh]
	d.baked_collision = null
	d.baked_collision_parts = [] as Array[ConcavePolygonShape3D]
	d.baked_decals = null
	d.pixel_bake = {}
	d.build_key = 0
	print("KIT LEVEL %d brushes: %s" % [n, error_string(ResourceSaver.save(d, OS.get_environment("OUT")))])
	get_tree().quit()
