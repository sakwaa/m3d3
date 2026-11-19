extends Node
## PixelEdit headless: sculpt raise / lower / smooth / flatten on a grid, add a pond, paint
## grass in and out - prints what changed.
func _ready() -> void:
	var data := LevelData.new()
	var g := LevelBrush.new()
	g.shape = BrushShapes.Shape.GRID
	g.size = Vector3(16, 0, 16)
	g.segments = 32
	g.generate_from_shape()
	data.brushes.append(g)
	var ymax := func() -> Vector2:
		var lo := INF
		var hi := -INF
		for v in g.vertices:
			lo = minf(lo, (g.transform * v).y)
			hi = maxf(hi, (g.transform * v).y)
		return Vector2(lo, hi)
	for i in 5:
		PixelEdit.sculpt(g, Vector3(2, 0, 2), 1.5, 0.05, PixelEdit.Sculpt.RAISE)
	print("EDIT raise x5: y range ", ymax.call())
	PixelEdit.sculpt(g, Vector3(-3, 0, -3), 1.5, 0.3, PixelEdit.Sculpt.LOWER)
	print("EDIT lower: y range ", ymax.call())
	for i in 20:
		PixelEdit.sculpt(g, Vector3(2, 0, 2), 2.0, 0.0, PixelEdit.Sculpt.SMOOTH)
	print("EDIT smooth x20: y range ", ymax.call())
	for i in 30:
		PixelEdit.sculpt(g, Vector3(-3, 0, -3), 2.0, 0.0, PixelEdit.Sculpt.FLATTEN)
	print("EDIT flatten (to 0) x30: y range ", ymax.call())
	var pond := PixelEdit.add_pond(data, g, Vector2(4, -4), 3.0)
	print("EDIT pond: brushes %d, water %s, y range %s" % [data.brushes.size(), pond.pixel.water, ymax.call()])
	PixelEdit.paint_grass(data, Vector3(1, 0, 1), 1.0, false)
	PixelEdit.paint_grass(data, Vector3(1.2, 0, 1), 1.0, false)
	PixelEdit.paint_grass(data, Vector3(5, 0, 5), 1.0, true)
	print("EDIT grass spots ", data.pixel_grass_spots)
	get_tree().quit()
