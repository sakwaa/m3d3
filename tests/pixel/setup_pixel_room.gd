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
	# a natural pond: a rounded outline with noise in its radius, the ground sunk into a bowl
	# under it, the water just under ground level and a little past the shoreline (the bank
	# hides the water's edge)
	var centre := Vector2(9.0, 5.0)
	var radius := 6.2
	var water_y := -0.06
	var depth := 0.55
	var noise := FastNoiseLite.new()
	noise.frequency = 0.9
	noise.seed = 3
	var shore := func(ang: float) -> float:
		return radius * (1.0 + 0.16 * noise.get_noise_2d(cos(ang) * 1.3, sin(ang) * 1.3) + 0.06 * sin(ang * 3.0 + 1.0))
	var gxf := ground.transform
	var gv := ground.vertices
	for i in gv.size():
		var w: Vector3 = gxf * gv[i]
		var o := Vector2(w.x, w.z) - centre
		var r_edge: float = shore.call(atan2(o.y, o.x))
		var k := o.length() / r_edge
		if k < 1.12:
			# a bowl: deepest in the middle, rising to cross the water level just inside the
			# shoreline and meet the ground level 12% past it
			var y := -depth * (1.0 - smoothstep(0.0, 1.12, k)) * (1.0 - smoothstep(0.9, 1.12, k) * 0.0)
			y = lerpf(-depth, 0.0, smoothstep(0.0, 1.12, k))
			w.y = minf(w.y, y)
			gv[i] = gxf.affine_inverse() * w
	ground.vertices = gv
	var pond := LevelBrush.new()
	pond.shape = BrushShapes.Shape.CYLINDER
	pond.segments = 48
	pond.size = Vector3(2.0, 0.04, 2.0)
	pond.tag = &"pixel_pond"
	pond.bake_mode = LevelBrush.BakeMode.VISUAL_ONLY
	pond.ensure_geometry()
	# (the unit cylinder's rim pushed out to the shoreline + 6%: under the bank)
	var pv := pond.vertices
	var pc := AABB(pv[0], Vector3.ZERO)
	for v in pv:
		pc = pc.expand(v)
	var c0 := pc.get_center()
	for i in pv.size():
		var d := Vector2(pv[i].x - c0.x, pv[i].z - c0.z)
		if d.length() > 0.01:
			var ang := atan2(d.y, d.x)
			var r: float = shore.call(ang) * 1.06
			pv[i] = Vector3(c0.x + cos(ang) * r, pv[i].y, c0.z + sin(ang) * r)
	pond.vertices = pv
	pond.transform.origin = Vector3(centre.x, water_y - 0.02, centre.y) - c0
	var ws := PixelSurface.new()
	ws.water = true
	pond.pixel = ws
	data.brushes.append(pond)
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
	data.pixel_mode = true
	# (the room's palette: tools/pixel/make_palette.py from its renders)
	if ResourceLoader.exists("res://game/pixel/overworld_palette.png"):
		data.pixel_palette = load("res://game/pixel/overworld_palette.png")
	print("pixel room: ", ResourceSaver.save(data, LEVEL), " brushes ", data.brushes.size())
	get_tree().quit()
