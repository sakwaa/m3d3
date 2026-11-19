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
	# the room twice the size: a 32 m ground (0.5 m cells, so it can be sculpted) and earth base
	var ground: LevelBrush = data.brushes[0]
	ground.size = Vector3(32.0, 0.0, 32.0)
	ground.segments = 64
	ground.generate_from_shape()
	for b in data.brushes:
		if String(b.tag) == "pixel_earth":
			b.size = Vector3(32.0, 1.97, 32.0)
			b.generate_from_shape()
			var eb := AABB(b.vertices[0], Vector3.ZERO)
			for v in b.vertices:
				eb = eb.expand(v)
			b.transform.origin = Vector3(0.0, -1.015, 0.0) - eb.get_center()
			b.pixel.no_top = true  # (the sculpted ground dips below its top)
			b.bake_mode = LevelBrush.BakeMode.VISUAL_ONLY  # (seen, never stood on: its top blocked the pond's bowl)
	# trees: a brush's box each (PixelSurface.tree)
	for t in [[Vector3(-10.0, 0.0, 8.0), Vector3(3.2, 4.6, 3.2), Color(1, 1, 1)], [Vector3(12.0, 0.0, -6.0), Vector3(3.8, 5.4, 3.8), Color(0.92, 1.05, 0.9)],
			[Vector3(13.5, 0.0, 11.0), Vector3(2.6, 3.8, 2.6), Color(1.08, 1.04, 0.85)]]:
		var tb := LevelBrush.new()
		tb.shape = BrushShapes.Shape.CYLINDER
		tb.size = t[1]
		tb.tag = &"pixel_tree"
		tb.ensure_geometry()
		var tbox := AABB(tb.vertices[0], Vector3.ZERO)
		for v in tb.vertices:
			tbox = tbox.expand(v)
		tb.transform.origin = t[0] - Vector3(tbox.get_center().x, tbox.position.y, tbox.get_center().z)
		var ts := PixelSurface.new()
		ts.tree = true
		ts.color = t[2]
		tb.pixel = ts
		data.brushes.append(tb)
	# a natural pond (PixelEdit: the bowl sculpted, the water brush)
	PixelEdit.add_pond(data, ground, Vector2(9.0, 5.0), 6.2)
	# the cylinder down into the bowl (it stands in the water)
	var cyl: LevelBrush = data.brushes[6]
	var cb := AABB(cyl.transform * cyl.vertices[0], Vector3.ZERO)
	for v in cyl.vertices:
		cb = cb.expand(cyl.transform * v)
	if cb.position.y > -0.3:
		cyl.size = Vector3(cyl.size.x, 2.0 + 0.6, cyl.size.z)
		cyl.generate_from_shape()
		var cb2 := AABB(cyl.vertices[0], Vector3.ZERO)
		for v in cyl.vertices:
			cb2 = cb2.expand(v)
		cyl.transform.origin = Vector3(cb.get_center().x, 0.7, cb.get_center().z) - cb2.get_center()
	if OS.get_environment("DESERT") != "":
		# the desert room: warm earth, cream sandstone, a teal building, gravel, straw in
		# patches and pebbles, dry olive trees; saved as zones/desert/desert_level.res
		var looks2 := {0: "ground/brown_earth_1", 3: "ground/gravel_path", 4: "wood/wood_2", 7: "roof/red_shingles_1"}
		for i in looks2:
			data.brushes[i].pixel.image = looks2[i]
		for i in [5, 6, 8, 9, 10, 11, 12, 13]:
			data.brushes[i].pixel.image = "ground/stone_blocks_sandstone"
			data.brushes[i].pixel.color = Color(1.4, 1.27, 1.04)  # (the texture's grey beige to warm cream)
			data.brushes[i].pixel.moss = 0.0
			data.brushes[i].pixel.cap = false
		for i in [1, 2]:
			data.brushes[i].pixel.image = "ground/stone_blocks_sandstone"
			data.brushes[i].pixel.color = Color(0.66, 1.25, 1.62)  # (a teal plastered building)
			data.brushes[i].pixel.moss = 0.0
			data.brushes[i].pixel.cap = false
		for b in data.brushes:
			if String(b.tag) == "pixel_earth" or String(b.tag).begins_with("pixel_outcrop"):
				b.pixel.image = "rock/sandstone_2"
				b.pixel.moss = 0.0
				b.pixel.cap = String(b.tag).begins_with("pixel_outcrop")
			elif String(b.tag) == "pixel_tree":
				b.pixel.color = Color(1.45, 0.98, 1.3) * b.pixel.color  # (dry olive leaves: the green base to khaki)
				b.pixel.bark = Color(1.9, 1.75, 1.45)  # (pale, weathered bark)
		data.pixel_cap_image = "ground/brown_earth_1"
		data.pixel_moss_spots = PackedVector4Array()
		data.pixel_grass_sheet = load("res://game/pixel/grass/tufts_dry.png")
		data.pixel_grass_mode = 1
		data.pixel_grass_own_colour = true
		data.pixel_grass_density = 2.2
		data.pixel_palette = load("res://zones/desert/desert_palette.png") if ResourceLoader.exists("res://zones/desert/desert_palette.png") else null
		data.pixel_bake = {}
		data.pixel_mode = true
		print("pixel room (desert): ", ResourceSaver.save(data, "res://zones/desert/desert_level.res"), " brushes ", data.brushes.size())
		get_tree().quit()
		return
	data.pixel_mode = true
	# (the room's palette: tools/pixel/make_palette.py from its renders)
	if ResourceLoader.exists("res://game/pixel/overworld_palette.png"):
		data.pixel_palette = load("res://game/pixel/overworld_palette.png")
	print("pixel room: ", ResourceSaver.save(data, LEVEL), " brushes ", data.brushes.size())
	get_tree().quit()
