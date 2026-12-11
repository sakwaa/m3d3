extends Node
## Debug inject: SWAP="from=to;..." (library ids, game/pixel/textures/<id>.png) - every shader
## material's texture parameters holding `from` switched to `to` at runtime, no rebake. Tries
## tools/pixel_textures/ tiles in game.
var _map := {}
var _said := {}


func _ready() -> void:
	for kv in OS.get_environment("SWAP").split(";", false):
		var two := kv.split("=")
		var a := "res://game/pixel/textures/%s.png" % two[0]
		var b := load("res://game/pixel/textures/%s.png" % two[1]) as Texture2D
		print("TEXSWAP ", a, " -> ", b)
		if b:
			_map[a] = b


var _next := 0.0
var _clock := 0.0


func _process(d: float) -> void:
	# (not every frame: walking every mesh's every parameter each frame cost the previews half
	# their frame rate - now and then is enough, rooms are built once)
	_clock += d
	if _map.is_empty() or _clock < _next:
		return
	_next = _clock + 2.0
	for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		var mats: Array = [g.material_override]
		if g is MeshInstance3D and (g as MeshInstance3D).mesh:
			for s in (g as MeshInstance3D).mesh.get_surface_count():
				mats.append((g as MeshInstance3D).get_active_material(s))
		for m in mats:
			if not (m is ShaderMaterial) or (m as ShaderMaterial).shader == null:
				continue
			for u in (m as ShaderMaterial).shader.get_shader_uniform_list():
				var v = (m as ShaderMaterial).get_shader_parameter(u.name)
				if v is Texture2D and _map.has((v as Texture2D).resource_path):
					var p := (v as Texture2D).resource_path
					(m as ShaderMaterial).set_shader_parameter(u.name, _map[p])
					if not _said.has(p):
						_said[p] = true
						print("TEXSWAP set ", p, " on ", g.get_path(), " ", u.name)
