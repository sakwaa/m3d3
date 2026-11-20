extends Node
## The town's market square as a pixel-art room, for trying a real zone: a copy of its level
## (zones/town1/market_pixel_level.res) in pixel_mode with pixel_auto_looks - every brush's
## faces drawn from their textures' converted pixel images (or flat colours) - and a copy of
## its scene on it (zones/town1/market_pixel.tscn). The original is untouched.
## Then rebuild and store the bake (tests/zones/build_store.tscn ZONE=res://zones/town1/market_pixel.tscn)
## and build the palette (addons/n64_pixel_tools/room_palette.tscn).
##   godot --headless --path . tests/pixel/setup_market.tscn   (editor closed)

const SRC_LEVEL := "res://zones/town1/town_1_market_square_level.res"
const SRC_SCENE := "res://zones/town1/town_1_market_square.tscn"
const LEVEL := "res://zones/town1/market_pixel_level.res"
const SCENE := "res://zones/town1/market_pixel.tscn"


func _ready() -> void:
	var src: LevelData = ResourceLoader.load(SRC_LEVEL, "", ResourceLoader.CACHE_MODE_IGNORE)
	var data: LevelData = src.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)  # (its own sub-resources; textures stay external)
	data.pixel_mode = true
	data.pixel_auto_looks = true
	data.pixel_ground_skirt = true
	data.pixel_outline = 0.6  # (the town's roofs and walls are dark: 0.3 barely shows on them)
	data.pixel_bake = {}
	data.pixel_grass_density = 1.6
	data.pixel_palette = load("res://zones/town1/market_palette.png") if ResourceLoader.exists("res://zones/town1/market_palette.png") else null
	print("market pixel level: ", error_string(ResourceSaver.save(data, LEVEL, ResourceSaver.FLAG_COMPRESS)))
	# the scene: the market's, on the copy
	var text := FileAccess.get_file_as_string(SRC_SCENE)
	var lines := text.split("\n")
	for i in lines.size():
		var l := lines[i]
		if i == 0:
			lines[i] = "[gd_scene format=3]"
		elif l.contains(SRC_LEVEL):
			lines[i] = '[ext_resource type="Resource" path="%s" id="7_quiwk"]' % LEVEL
	var f := FileAccess.open(SCENE, FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	print("market pixel scene: ", SCENE)
	get_tree().quit()
