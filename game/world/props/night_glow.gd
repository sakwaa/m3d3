class_name NightGlow
extends MeshInstance3D
## A light that comes on with the street lamps (PixelRoomView.lamps_on): a lantern carried by a
## townsperson, a lit sign. Its material is the FX glow (n64_fx_glow): `tint`'s alpha follows
## the lamps.


func _process(_delta: float) -> void:
	var m := material_override as ShaderMaterial
	if m == null:
		return
	var on := PixelRoomView.lamps_on()
	var c: Color = m.get_shader_parameter(&"tint")
	if absf(c.a - on) > 0.01:
		c.a = on
		m.set_shader_parameter(&"tint", c)
