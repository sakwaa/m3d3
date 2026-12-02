extends Node
## Renders the icon catalog (tools/ldtk/icon_catalog.py: every prop, feature, house and wall laid
## out on grass) from straight above for the map design tile sets: LEVEL=<catalog_level.res> (the
## builder's CATALOG output), OUT=<png>; the plan rect shown goes in OUT's .json. Plan east to the
## right, south down (the level is turned 180: world -X, -Z).
##   LEVEL=/abs/catalog_level.res OUT=/abs/icon_render.png tools/godot_run.sh --path . --resolution 1320x1360 tests/ldtk/icon_sheet.tscn

func _ready() -> void:
	var lvl: Resource = load(OS.get_environment("LEVEL"))
	lvl.set("pixel_light_shafts", 0.0)  # (no shafts and drifting dust over the picture)
	# (a bare stage: the level, a flat dark backdrop - no zone, no weather, shafts or dust; the room's
	# own baked light lights it)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.6)
	we.environment = env
	add_child(we)
	var root: Node3D = load("res://addons/n64_level_tools/level_root.gd").new()
	root.set("data", lvl)
	add_child(root)
	var cells: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://references/zones/ldtk/icon_cells.json"))
	var sz: Array = cells["size"]
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = float(sz[1])
	cam.near = 0.1
	cam.far = 200.0
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 60, 0), Vector3.ZERO, Vector3(0, 0, 1))
	cam.make_current()
	for i in 400:
		await get_tree().process_frame
		cam.make_current()
	var img := get_viewport().get_texture().get_image()
	var out := OS.get_environment("OUT")
	img.save_png(out)
	var aspect := float(img.get_width()) / float(img.get_height())
	var hw := float(sz[1]) * aspect * 0.5
	var hd := float(sz[1]) * 0.5
	var f := FileAccess.open(out.get_basename() + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"rect": [-hw, -hd, hw, hd]}))
	f.close()
	print("icon render: ", out, " ", img.get_size())
	get_tree().quit()
