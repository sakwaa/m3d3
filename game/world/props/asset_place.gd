@tool
extends Node3D
## Where a shared model asset stands (PropSpec ASSET; addons/n64_level_tools/assets/asset_sync.gd).
## The level keeps the asset's brushes here as copies, remade when the asset changes; this
## node only names it.

## The asset (res://assets/<name>/<name>.res).
@export_file("*.res", "*.tres") var asset := ""

const GLOW := preload("res://addons/n64_runtime/shaders/n64_fx_glow.gdshader")
var _glows: Array[ShaderMaterial] = []


## The asset's lights (its meta "glows": [[centre, size, colour]], asset space): drawn as light
## (the FX glow - no palette, tint or outline) as the lamps come on at night.
func _ready() -> void:
	if Engine.is_editor_hint() or asset == "" or not ResourceLoader.exists(asset):
		return
	var d := ResourceLoader.load(asset) as LevelData
	for g in d.get_meta(&"glows", []):
		var mi := MeshInstance3D.new()
		# (vertex colours white: the glow shader multiplies by them - a plain BoxMesh has none)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		preload("res://game/world/animals/fauna.gd")._box(st, Vector3.ZERO, (g[1] as Vector3) * 0.5, Color.WHITE)
		mi.mesh = st.commit()
		var m := ShaderMaterial.new()
		m.shader = GLOW
		m.set_shader_parameter(&"on_top", true)  # (a light: over the glass round it - depth-tested, the glass hid it)
		m.set_shader_parameter(&"tint", Color(g[2].r, g[2].g, g[2].b, PixelRoomView.lamps_on()))
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = g[0]
		add_child(mi, false, Node.INTERNAL_MODE_BACK)
		_glows.append(m)
	set_process(not _glows.is_empty())


func _process(_delta: float) -> void:
	var on := PixelRoomView.lamps_on()
	for m in _glows:
		var c: Color = m.get_shader_parameter(&"tint")
		if absf(c.a - on) > 0.01:
			c.a = on
			m.set_shader_parameter(&"tint", c)


## The pick box: the asset's own bounds.
func prop_bounds() -> AABB:
	if asset == "" or not ResourceLoader.exists(asset):
		return AABB(Vector3(-0.3, 0, -0.3), Vector3(0.6, 0.6, 0.6))
	var d := ResourceLoader.load(asset) as LevelData
	var box := AABB()
	var first := true
	for b in d.brushes:
		if b == null or b.is_prop():
			continue
		b.ensure_geometry()
		for v in b.vertices:
			var p := b.transform * v
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	return box if not first else AABB(Vector3(-0.3, 0, -0.3), Vector3(0.6, 0.6, 0.6))
