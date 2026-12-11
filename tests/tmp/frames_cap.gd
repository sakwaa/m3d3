extends Node
## Debug inject (play_override): from CAP_WAIT s, saves a frame every CAP_EVERY frames, CAP_N of
## them, to CAP_OUT/f_<n>.png, then quits.
var _t := 0.0
var _k := 0
var _imgs: Array[Image] = []
func _process(d: float) -> void:
	_t += d
	if _t < float(OS.get_environment("CAP_WAIT")):
		return
	_k += 1
	if _k % int(OS.get_environment("CAP_EVERY")) != 0:
		return
	var im := get_viewport().get_texture().get_image()
	if OS.get_environment("CAP_SCALE") != "":
		var k := float(OS.get_environment("CAP_SCALE"))
		im.resize(int(im.get_width() * k), int(im.get_height() * k), Image.INTERPOLATE_NEAREST)
	_imgs.append(im)
	if _imgs.size() >= int(OS.get_environment("CAP_N")):
		for i in _imgs.size():
			_imgs[i].save_png(OS.get_environment("CAP_OUT").path_join("f_%02d.png" % i))
		print("CAP saved ", _imgs.size())
		get_tree().quit()
