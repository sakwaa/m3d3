extends Node
## Makes the overworld test room a pixel-art room (LevelData.pixel_mode): a PixelSurface on
## each brush (by index, below) and two rough grass-capped outcrops and the diorama's earth
## slab as brushes. Then rebuild it (tests/zones/build_store.tscn) for their collision.
##   godot --headless --path . tests/pixel/setup_pixel_room.tscn   (editor closed)

const LEVEL := "res://zones/overworld/overworld_level.res"


func spec(image: String, moss := 0.0, cap := false, rough := 0.0, color := Color.WHITE) -> PixelSurface:
	var s := PixelSurface.new()
	s.image = image
	s.moss = moss
	s.cap = cap
	s.rough = rough
	s.color = color
	return s


func _ready() -> void:
	var data: LevelData = ResourceLoader.load(LEVEL, "", ResourceLoader.CACHE_MODE_IGNORE)
	var stone := "brick/brick_3"
	var looks := {
		0: spec("grass/157_green_grass"),
		1: spec("brick/brick_2", 0.5, true), 2: spec("brick/brick_2", 0.5, true),
		3: spec("rock/cobblestone_square", 0.7, true),
		4: spec("wood/wood_2"),
		5: spec(stone, 0.9, true), 6: spec(stone, 0.9, true),
		7: spec("roof/shingles_2", 0.35),
		8: spec(stone, 0.9, true), 9: spec(stone, 0.9, true), 10: spec(stone, 0.9, true),
		11: spec(stone, 0.9, true), 12: spec(stone, 0.9, true), 13: spec(stone, 0.9, true),
		14: spec("rock/cobblestone_square"),
		15: spec("", 0.0, false, 0.0, Color(0.1, 0.09, 0.09)), 16: spec("", 0.0, false, 0.0, Color(0.1, 0.09, 0.09)),
		17: spec("", 0.0, false, 0.0, Color(0.1, 0.09, 0.09)),
	}
	# (re-running: drop the brushes this script added before)
	var keep: Array[LevelBrush] = []
	for b in data.brushes:
		if b and not String(b.tag).begins_with("pixel_"):
			keep.append(b)
	data.brushes = keep
	for i in data.brushes.size():
		if looks.has(i):
			data.brushes[i].pixel = looks[i]
	for extra in [["pixel_outcrop", Vector3(-6.6, 0.75, -5.15), Vector3(2.8, 1.5, 3.3), spec("rock/stone_blocks_granite", 0.6, true, 0.09)],
			["pixel_outcrop_top", Vector3(-7.2, 2.0, -5.95), Vector3(1.6, 1.0, 1.7), spec("rock/stone_blocks_granite", 0.6, true, 0.08)],
			["pixel_earth", Vector3(0.0, -1.015, 0.0), Vector3(16.0, 1.97, 16.0), spec("rock/stone_blocks_granite", 0.0, false, 0.12)]]:
		var b := LevelBrush.new()
		b.shape = BrushShapes.Shape.BLOCK
		b.size = extra[2]
		b.tag = StringName(extra[0])
		b.ensure_geometry()
		var box := AABB(b.vertices[0], Vector3.ZERO)
		for v in b.vertices:
			box = box.expand(v)
		b.transform.origin = extra[1] - box.get_center()  # (centred where asked)
		b.pixel = extra[3]
		data.brushes.append(b)
	# broken edges: the stone wall's top and the outcrops' rims chipped (rough needed for it)
	for i in [5]:
		data.brushes[i].pixel.rough = 0.02
		data.brushes[i].pixel.chip = 0.18
	for b in data.brushes:
		if String(b.tag).begins_with("pixel_outcrop"):
			b.pixel.chip = 0.25
	# a sign on the stone wall's front (faces +z, wall front at z -6.75)
	var sign := PixelSign.new()
	sign.image = load("res://game/pixel/signs/inn.png")
	sign.transform = Transform3D(Basis.IDENTITY, Vector3(-1.6, 1.5, -6.75))
	var signs: Array[PixelSign] = [sign]
	data.pixel_signs = signs
	# painted moss round the cylinder's foot and along the wall's base
	data.pixel_moss_spots = PackedVector4Array([Vector4(4.3, 0.2, 3.3, 0.7), Vector4(5.6, 0.3, 4.9, 0.6),
		Vector4(2.0, 0.3, -6.6, 0.8), Vector4(2.8, 0.2, -6.4, 0.6)])
	# a pond round the cylinder (water a hair above the ground)
	var pond := LevelBrush.new()
	pond.shape = BrushShapes.Shape.BLOCK
	pond.size = Vector3(6.5, 0.03, 6.0)
	pond.tag = &"pixel_pond"
	pond.bake_mode = LevelBrush.BakeMode.VISUAL_ONLY
	pond.ensure_geometry()
	var pbox := AABB(pond.vertices[0], Vector3.ZERO)
	for v in pond.vertices:
		pbox = pbox.expand(v)
	pond.transform.origin = Vector3(4.5, 0.015, 4.0) - pbox.get_center()
	var ws := PixelSurface.new()
	ws.water = true
	pond.pixel = ws
	data.brushes.append(pond)
	data.pixel_mode = true
	# (the room's palette: tools/pixel/make_palette.py from its renders)
	if ResourceLoader.exists("res://game/pixel/overworld_palette.png"):
		data.pixel_palette = load("res://game/pixel/overworld_palette.png")
	print("pixel room: ", ResourceSaver.save(data, LEVEL), " brushes ", data.brushes.size())
	get_tree().quit()
