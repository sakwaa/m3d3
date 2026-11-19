extends SceneTree
## Lists a level file's baked materials (shader, base texture) for comparing bakes.
##   LEVEL=/abs/or/res/path.res godot --headless --path . -s tests/pixel/level_mats.gd

func _init() -> void:
	var data: LevelData = ResourceLoader.load(OS.get_environment("LEVEL"), "", ResourceLoader.CACHE_MODE_IGNORE)
	var meshes: Array = [data.baked_mesh]
	for c in data.baked_chunks:
		meshes.append(c)
	var seen := {}
	var tally := {}
	for m in meshes:
		if not (m is Mesh):
			continue
		for i in m.get_surface_count():
			var mat = m.surface_get_material(i)
			if mat == null or seen.has(mat):
				continue
			seen[mat] = true
			var sh: String = mat.shader.resource_path.get_file() if mat is ShaderMaterial and mat.shader else str(mat)
			var t = mat.get_shader_parameter(&"base_tex") if mat is ShaderMaterial else null
			var tp: String = "none"
			if t is Texture2D:
				tp = "embedded" if (t.resource_path.contains("::") or t.resource_path == "") else "file"
				if t.has_meta(&"grade_source"):
					tp += "+grade_source"
			var k := "%s | %s" % [sh, tp]
			tally[k] = tally.get(k, 0) + 1
	print("chunks %d, materials %d" % [data.baked_chunks.size(), seen.size()])
	for k in tally:
		print("  %4d  %s" % [tally[k], k])
	quit()
