class_name MapView
extends SubViewportContainer
## Draws the current ZoneMap in its own little 3D world: an orthographic camera looking down at
## `pitch` degrees, turned to `yaw`, centred on `target`, `span` metres tall; the player as an
## arrow drawn over everything. Rendered small (stretch_shrink) and blown up nearest-filtered so
## it's in pixels like the game. follow = true (the HUD minimap): centred on the player, turned
## as the game camera. The map screen moves it itself.

const SHADER := preload("res://game/world/map/zone_map.gdshader")

var follow := true
var target := Vector3.ZERO
var yaw := 0.0  # radians; map-screen up = this heading (the direction yaw 0 looks: -Z)
var pitch := 60.0  # degrees down from level
var span := 36.0
var cut_y := 100000.0
var arrow_scale := 1.0 / 22.0  # of span

var vp: SubViewport
var cam: Camera3D
var _map: MeshInstance3D
var _arrow: MeshInstance3D
var _mat: ShaderMaterial
var _bound: ZoneMap


func _init(pixel_size := 3) -> void:
	stretch = true
	stretch_shrink = pixel_size
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.5
	cam.far = 2000.0
	cam.current = true
	vp.add_child(cam)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter(&"pixel", 1.0)
	_map = MeshInstance3D.new()
	_map.material_override = _mat
	vp.add_child(_map)
	_arrow = MeshInstance3D.new()
	_arrow.mesh = _arrow_mesh()
	vp.add_child(_arrow)


## True when there's a map to show (the zone has one).
func has_map() -> bool:
	return _bound != null and _bound.mesh != null


func _process(_delta: float) -> void:
	_bind(ZoneMap.current)
	if not has_map():
		return
	var player := ZoneManager.player as Node3D
	var ppos := player.get_global_transform_interpolated().origin if player else target
	if follow and player:
		target = ppos
		var gc := player.get_viewport().get_camera_3d()
		if gc:
			var f := -gc.global_basis.z
			f.y = 0.0
			if f.length_squared() > 1e-4:
				yaw = atan2(-f.x, -f.z)
	cam.size = span
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -deg_to_rad(pitch))
	cam.global_transform = Transform3D(b, target + b.z * 600.0)
	_mat.set_shader_parameter(&"cut_y", cut_y)
	if player:
		var face: Vector3 = player.get(&"facing") if player.get(&"facing") is Vector3 else -player.global_basis.z
		face.y = 0.0
		var ay := atan2(-face.x, -face.z) if face.length_squared() > 1e-4 else yaw
		var s := span * arrow_scale
		_arrow.global_transform = Transform3D(Basis(Vector3.UP, ay).scaled(Vector3(s, s, s)), ppos + Vector3.UP * 0.3)


func _bind(m: ZoneMap) -> void:
	if m == _bound:
		return
	_bound = m
	_map.mesh = m.mesh if m else null
	if m and m.mesh:
		_mat.set_shader_parameter(&"reveal", m.reveal_texture)
		_mat.set_shader_parameter(&"grid", Vector4(m.origin.x, m.origin.y,
			1.0 / (m.size.x * m.cell), 1.0 / (m.size.y * m.cell)))


## The player marker: a yellow arrowhead in a dark rim, flat, pointing -Z, drawn over the map.
static func _arrow_mesh() -> ArrayMesh:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 10
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	for layer in [[1.45, Color(0.12, 0.08, 0.05)], [1.0, Color(1.0, 0.86, 0.25)]]:
		var k: float = layer[0]
		st.set_color(layer[1])
		var y := 0.0 if k > 1.0 else 0.05
		var tip := Vector3(0, y, -1.0) * k
		var l := Vector3(-0.7, y, 0.75) * k
		var notch := Vector3(0, y, 0.35) * k
		var r := Vector3(0.7, y, 0.75) * k
		for v in [tip, l, notch, tip, notch, r]:
			st.add_vertex(v)
	return st.commit()
