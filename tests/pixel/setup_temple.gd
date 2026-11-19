extends Node
## Makes the temple's three rooms (entrance, hall, vault) pixel-art rooms in the ruins look:
## cobble floors, pale stone walls with moss, grass-capped chipped tops, dark doorway infills.
## Then rebuild (tests/zones/build_store.tscn ZONE=res://zones/temple/temple.tscn) and build
## the palette (addons/n64_pixel_tools/room_palette.tscn).
##   godot --headless --path . tests/pixel/setup_temple.tscn   (editor closed)


func spec(image: String, moss := 0.0, cap := false, rough := 0.0, chip := 0.0, color := Color.WHITE) -> PixelSurface:
	var s := PixelSurface.new()
	s.image = image
	s.moss = moss
	s.cap = cap
	s.rough = rough
	s.chip = chip
	s.color = color
	return s


func _ready() -> void:
	for l in ["entrance", "hall", "vault"]:
		var path := "res://zones/temple/%s_level.res" % l
		var data: LevelData = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		for b in data.brushes:
			if b == null:
				continue
			if String(b.tag) == "opening_infill":
				b.pixel = spec("", 0.0, false, 0.0, 0.0, Color(0.06, 0.05, 0.05))
			elif b.shape == BrushShapes.Shape.GRID:
				b.pixel = spec("rock/cobbles_round", 0.35)
			else:
				b.pixel = spec("brick/brick_pale", 0.7, true, 0.015, 0.22)
		data.pixel_mode = true
		data.pixel_palette = load("res://zones/temple/temple_palette.png") if ResourceLoader.exists("res://zones/temple/temple_palette.png") else null
		print("temple %s: %s" % [l, error_string(ResourceSaver.save(data, path))])
	get_tree().quit()
