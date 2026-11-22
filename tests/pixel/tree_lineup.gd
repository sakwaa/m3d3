extends Node
## Every PixelSurface.tree_style in a row on a grass plot, two sizes each (the back row taller):
## a level for pixel_shot / play_override LEVEL_OVERRIDE (with the tactics zone's scene).
##   LEVEL_OUT=/abs/trees.res godot --headless --path . tests/pixel/tree_lineup.tscn

func _ready() -> void:
	var data := LevelData.new()
	var tt := TileTerrain.new()
	tt.size = Vector2i(26, 12)
	tt.tile = 1.0
	tt.step = 0.5
	tt.base = -2.0
	tt.water_level = 0
	var looks: Array[PixelSurface] = []
	looks.resize(TileTerrain.Kind.WATER + 1)
	var grass := PixelSurface.new()
	grass.image = "rock/stone_blocks_granite"
	grass.cap = true
	grass.cap_depth = 0.55
	grass.moss = 0.35
	looks[TileTerrain.Kind.GRASS] = grass
	tt.looks = looks
	for z in tt.size.y:
		for x in tt.size.x:
			tt.set_tile(Vector2i(x, z), 2, TileTerrain.Kind.GRASS)
	var b := LevelBrush.new()
	b.tag = &"tile_terrain"
	var s := PixelSurface.new()
	s.terrain = tt
	b.pixel = s
	b.transform = Transform3D(Basis.IDENTITY, Vector3(-13, 0, -6))
	tt.build_into(b)
	data.brushes.append(b)
	for style in 6:
		for row in 2:
			var ts := PixelSurface.new()
			ts.tree = true
			ts.tree_style = style
			var hgt := 3.4 if row == 0 else 4.6
			var tb := LevelBrush.new()
			tb.shape = BrushShapes.Shape.CYLINDER
			tb.size = Vector3(hgt * 0.7, hgt, hgt * 0.7)
			tb.segments = 8
			tb.tag = &"pixel_tree"
			tb.ensure_geometry()
			var bb := AABB(tb.vertices[0], Vector3.ZERO)
			for v in tb.vertices:
				bb = bb.expand(v)
			var p := Vector3(-10.5 + style * 4.2, 1.0, 2.0 - row * 5.0)
			tb.transform = Transform3D(Basis.IDENTITY, p) * Transform3D(Basis.IDENTITY, -Vector3(bb.get_center().x, bb.position.y, bb.get_center().z))
			tb.pixel = ts
			data.brushes.append(tb)
	data.pixel_mode = true
	data.pixel_cap_lift = 1.0
	data.pixel_outline = 0.5
	data.pixel_ao = 1.0
	data.pixel_wall_shade = 0.5
	data.pixel_sun = Vector3(-0.62, 0.62, 0.48)
	data.pixel_cap_tint = Color(0.66, 0.78, 0.76)
	data.pixel_grade = Vector3(1.2, 0.95, 0.6)
	data.pixel_bevel = 0.6
	data.pixel_soften = 0.5
	data.pixel_backdrop = Color(0.04, 0.04, 0.06)
	data.pixel_light_shafts = 0.0
	if ResourceLoader.exists("res://zones/tactics/tactics_palette.png"):
		data.pixel_palette = load("res://zones/tactics/tactics_palette.png")
	print("tree lineup: ", error_string(ResourceSaver.save(data, OS.get_environment("LEVEL_OUT"), ResourceSaver.FLAG_COMPRESS)))
	get_tree().quit()
