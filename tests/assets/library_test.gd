extends Node
## The Assets dock outside the editor: the plugin and dock parse, the dock lists the assets, and
## a thumbnail renders (saved to OUT; THUMBS=1: each asset's thumb.png, as the dock keeps them).
## Run windowed (it renders).
##   OUT=/abs/dir tools/godot_run.sh --path . tests/assets/library_test.tscn


func _ready() -> void:
	var plug = load("res://addons/n64_level_tools/plugin.gd")
	print("LIB plugin parses: ", plug != null and (plug as GDScript).can_instantiate())
	var Lib := load("res://addons/n64_level_tools/assets/asset_library.gd")
	var sync := load("res://addons/n64_level_tools/assets/asset_sync.gd")
	var all: Array = sync.all()
	print("LIB assets: ", all.map(func(a): return a.name))
	for a in all:
		var img: Image = await Lib.render_thumb(a.path, self)
		var out := OS.get_environment("OUT")
		if img and out != "":
			img.save_png(out.path_join("%s.png" % a.name))
		if img and OS.get_environment("THUMBS") != "":
			img.save_png(ProjectSettings.globalize_path(String(a.path).get_base_dir().path_join("thumb.png")))
		print("LIB thumb %s: %s" % [a.name, img.get_size() if img else "none"])
	get_tree().quit()
