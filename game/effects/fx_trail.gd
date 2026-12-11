class_name FxTrail
## A Trail3D (Godot 4.8) drawn as light with the FX glow shader: solid, its own colour, tagged
## FX for the pixel stage, fading by ordered dither in whole game pixels, billboarded to the
## view (orthographic too) and never under `min_px` game pixels across. Fades head to tail.
##   var t := FxTrail.make(Color(0.8, 0.9, 1.0), 0.06, 0.12)
##   add_child(t)  # (it follows its parent; emitting = false stops it, the tail ages out)
## Its width is taken across the motion from the node's up (Trail3D): keep the node's up
## square to the way it moves (falling straight down: turn it on its side).

const FX_GLOW := preload("res://addons/n64_runtime/shaders/n64_fx_glow.gdshader")


static func make(color: Color, width: float, lifetime: float, min_px := 2.0, head_alpha := 0.95) -> Trail3D:
	var t := Trail3D.new()
	t.name = "Trail"
	t.width = width
	t.lifetime = lifetime
	t.limit_mode = Trail3D.LIMIT_MODE_LIFETIME
	t.min_section_length = 0.05
	t.mesh_alignment = LineBase3D.MESH_ALIGNMENT_BILLBOARD
	t.material_mode = LineBase3D.MATERIAL_MODE_CUSTOM
	t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (white in the vertices - Trail3D linearises its colours, white survives - the colour in
	# `tint`; alpha along the length: solid at the head, dithered out to the tail)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, head_alpha))
	g.set_color(1, Color(1, 1, 1, 0.0))
	t.color_gradient = g
	var m := ShaderMaterial.new()
	m.shader = FX_GLOW
	m.set_shader_parameter(&"trail", true)
	m.set_shader_parameter(&"trail_min_px", min_px)
	m.set_shader_parameter(&"tint", color)
	# (drawn over what's in front, as the sword's smear: depth-tested, the glow shader's FX
	# tag never reached the pixel stage from a Trail3D - the trail drew nothing in pixel rooms)
	m.set_shader_parameter(&"on_top", true)
	t.material = m
	return t
