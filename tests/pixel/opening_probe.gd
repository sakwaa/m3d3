extends Node
## Opening brushes as the baker sees them: window / door / passage, bake mode, colliding tris.
##   LEVEL=path godot --headless --path . tests/pixel/opening_probe.tscn


func _ready() -> void:
	var data: LevelData = ResourceLoader.load(OS.get_environment("LEVEL"), "", ResourceLoader.CACHE_MODE_IGNORE)
	var n := {}
	for br: LevelBrush in data.brushes:
		if br == null or br.opening_spec() == null:
			continue
		var kind := "window" if br.window else ("door" if br.door else "passage")
		var col := 0
		for f in br.get_face_count():
			if br.face_collides(f):
				col += br.face_counts[f] - 2
		var k := "%s mode=%d collide_tris" % [kind, br.bake_mode]
		n[k] = n.get(k, 0) + col
		n[kind] = n.get(kind, 0) + 1
	print(n)
	get_tree().quit()
