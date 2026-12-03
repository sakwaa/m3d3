extends Node
## The Map screen in a window (MAP=<id>, OUT=<png>): opened on that map, screenshotted.
const View := preload("res://addons/n64_map_editor/map_view.gd")

func _ready() -> void:
	var v: Control = View.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(v)
	await get_tree().process_frame
	var want := OS.get_environment("MAP")
	var maps: Array = v._maps
	for i in maps.size():
		if maps[i].id == want:
			v._map_pick.select(i)
			v._open(i)
	if OS.get_environment("LAYER") != "":
		v._layer_pick.select(int(OS.get_environment("LAYER")))
		v._layer_selected(int(OS.get_environment("LAYER")))
	if OS.get_environment("ZOOM") != "":
		v._zoom = float(OS.get_environment("ZOOM"))
		v._place_camera()
	for i in 30:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT"))
	print("view shot")
	get_tree().quit()
