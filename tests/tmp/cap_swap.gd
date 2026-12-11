extends Node
## Debug inject: CAP=grass/<image> - the pixel rooms' grass cap image swapped at runtime (every
## material with use_cap_tex), no rebake. Try tools/pixel_textures/grass.py's tiles in game.
var _tex: Texture2D


var _said := false


func _ready() -> void:
	_tex = load("res://game/pixel/textures/" + OS.get_environment("CAP") + ".png") as Texture2D
	print("CAPSWAP tex ", _tex)


func _process(_d: float) -> void:
	if _tex == null:
		return
	for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		var mats: Array = [g.material_override]
		if g is MeshInstance3D and (g as MeshInstance3D).mesh:
			for s in (g as MeshInstance3D).mesh.get_surface_count():
				mats.append((g as MeshInstance3D).get_active_material(s))
		for m in mats:
			if m is ShaderMaterial and m.get_shader_parameter(&"use_cap_tex"):
				m.set_shader_parameter(&"cap_tex", _tex)
				if not _said:
					_said = true
					print("CAPSWAP set on ", g.get_path())
