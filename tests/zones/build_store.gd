extends Node
## Build & Play's "store", headless: builds a zone as the export does (ExportBake: cull,
## Blender dissolve, relight, Grade, simplify, never-seen) and stores each built level as the
## level file's bake (meshes, decals, collision, build key), as the editor's Build & Play does
## (plugin._store_build). The brushes and textures stay as edited. Windowed (the bake renders).
##   ZONE=res://zones/....tscn tools/godot_run.sh --path . --resolution 640x360 tests/zones/build_store.tscn   (editor closed)
## [OUT=/abs/copy.res: save the first level there instead, for LEVEL_OVERRIDE renders;
##  LEVEL_IN=/abs/level.res: build that level file instead of the zone's own]
const ExportBake := preload("res://addons/n64_level_tools/export/export_bake.gd")
const BuildCache := preload("res://addons/n64_level_tools/export/build_cache.gd")


func _ready() -> void:
	var path := OS.get_environment("ZONE")
	var scene: Node = (load(path) as PackedScene).instantiate()
	var roots: Array = ([scene] if scene is LevelRoot else []) + scene.find_children("*", "Node3D", true, false).filter(func(n): return n is LevelRoot)
	if OS.get_environment("LEVEL_IN") != "":
		# LEVEL_IN=/abs/level.res: the first level built from this file instead (with OUT: a copy)
		for root: LevelRoot in roots:
			root.data = ResourceLoader.load(OS.get_environment("LEVEL_IN"), "", ResourceLoader.CACHE_MODE_IGNORE)
			break
	# (shared assets' copies brought up to date in the stored level too - AssetSync)
	for root: LevelRoot in roots:
		preload("res://addons/n64_level_tools/assets/asset_sync.gd").refresh(root.data)
	# The levels as saved (the build swaps in private copies): keys and hashes from them.
	var edited := {}
	for root: LevelRoot in roots:
		if root.data:
			edited[root] = {data = root.data, key = BuildCache.level_key(root, path), hash = root.compute_hash()}
	if OS.get_environment("STEPS") != "":
		# STEPS=/abs/file: the build's steps with their times (BuildProgress), one a line
		BuildProgress.to_file(OS.get_environment("STEPS"))
	var t := Time.get_ticks_msec()
	var out: Dictionary = ExportBake.bake_scene(scene, self, path, true)
	print("built in %.1f s, failed: %s" % [(Time.get_ticks_msec() - t) / 1000.0, out.failed])
	var copy_to := OS.get_environment("OUT")
	for root: LevelRoot in roots:
		if not edited.has(root) or root.data == null or not root.data.has_bake():
			continue
		var built: LevelData = root.data
		var data: LevelData = edited[root].data
		data.baked_mesh = built.baked_mesh
		data.baked_chunks = built.baked_chunks
		data.baked_decals = built.baked_decals
		data.baked_collision = null
		data.baked_collision_parts = built.baked_collision_parts
		data.baked_collision_surfaces = built.baked_collision_surfaces
		data.bake_hash = edited[root].hash
		data.build_key = edited[root].key
		var tris := 0
		for m in built.baked_meshes():
			tris += m.get_faces().size() / 3
		data.bake_summary = "build: %d tris in %d chunks%s" % [tris, maxi(built.baked_chunks.size(), 1),
			" (hidden: the pixel room draws the level)" if data.pixel_mode else ""]
		data.rain_cover_built()  # (else rebuilt on every load)
		if data.pixel_mode:
			# (a pixel-art room's light baked now, kept with the level: no bake at load)
			var holder := LevelRoot.new()
			holder.data = data
			OS.set_environment("PIXEL_STORE_BAKE", "1")
			var pt := Time.get_ticks_msec()
			add_child(holder)
			var room: Node = holder.get(&"_pixel_room")
			if room == null:
				room = load("res://addons/n64_level_tools/pixel/pixel_room.gd").attach(holder)
			print("pixel bake stored: %s (%.1f s)" % [not (data.get(&"pixel_bake") as Dictionary).is_empty(), (Time.get_ticks_msec() - pt) / 1000.0])
			remove_child(holder)
			holder.free()
		var file := copy_to if copy_to != "" else data.resource_path
		var uid := ResourceLoader.get_resource_uid(data.resource_path)
		var st := Time.get_ticks_msec()
		var err := ResourceSaver.save(data, file, ResourceSaver.FLAG_COMPRESS)
		print("saved in %.1f s" % ((Time.get_ticks_msec() - st) / 1000.0))
		if file == data.resource_path and uid != ResourceUID.INVALID_ID:
			ResourceSaver.set_uid(file, uid)
		print("stored %s -> %s: %s, %s" % [root.name, file, error_string(err), data.bake_summary])
		if copy_to != "":
			break
	scene.queue_free()
	get_tree().quit()
