extends SceneTree
func _init() -> void:
	var out := OS.get_environment("OUT")
	for p in OS.get_environment("TEX").split(","):
		var t = load(p)
		var img: Image = t.get_image()
		img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		var n := p.get_file().get_basename() + "__" + p.get_base_dir().get_file()
		img.save_png(out.path_join(n + ".png"))
		print("TEX %s img %s tsize %s mpr %.3f" % [n, img.get_size(), t.get(&"texture_size"), t.call(&"metres_per_repeat")])
	quit()
