extends Node
# Copies the tactics level with the terrain looks' wall_blend set (env WB), to OUT.
func _ready() -> void:
	var d: LevelData = ResourceLoader.load("res://zones/tactics/tactics_level.res", "", ResourceLoader.CACHE_MODE_IGNORE)
	var n := 0
	for b in d.brushes:
		if b.pixel and b.pixel.terrain:
			for lk in b.pixel.terrain.looks:
				if lk and lk.cap:
					lk.wall_blend = float(OS.get_environment("WB"))
					n += 1
	print("set ", n, " save ", ResourceSaver.save(d, OS.get_environment("OUT"), ResourceSaver.FLAG_COMPRESS))
	get_tree().quit()
