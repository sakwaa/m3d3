extends SceneTree
## Warms the pixel-room cache (LevelRoot._cached_pixel_room, user://dev_cache/pixel_room) for
## zones, so the game from the editor and previews don't stall 5-10 s on a zone's first frame
## after its level, a look or a runtime shader changed. Each zone is put in the tree and held a few
## frames: a stale or missing room is built and stored; a current one just loads. Prints the time
## each took (ms) - a cache hit is ~0.3 s.
##   tools/godot_run.sh --path . --resolution 640x360 -s res://tests/zones/warm_rooms.gd   (ZONES=a.tscn,b.tscn; default every pixel zone)
## tools/pixel_maps.sh runs it after building and baking.

const DIRS := ["market_tactics", "desert_tactics", "bay_tactics", "snow_tactics", "forest_tactics", "fog_tactics", "tiers"]


func _initialize() -> void:
	_run.call_deferred()


func _zones() -> PackedStringArray:
	var env := OS.get_environment("ZONES")
	if env != "":
		return env.split(",", false)
	var out := PackedStringArray()
	for d in DIRS:
		for f in DirAccess.get_files_at("res://zones/" + d):
			if f.ends_with(".tscn"):
				out.append("res://zones/%s/%s" % [d, f])
	return out


func _run() -> void:
	for path in _zones():
		var t := Time.get_ticks_msec()
		var ps := load(path) as PackedScene
		if ps == null:
			print("WARM %s failed to load" % path)
			continue
		var z := ps.instantiate()
		var old := current_scene
		root.add_child(z)
		current_scene = z
		if old:
			old.free()
		for i in 3:
			await process_frame
		print("WARM %s %d ms" % [path, Time.get_ticks_msec() - t])
	if current_scene:
		current_scene.free()
	quit()
