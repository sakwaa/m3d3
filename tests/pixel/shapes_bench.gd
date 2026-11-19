extends Node3D
## Pixel-art shading bench: basic shapes (box, sphere, cylinder, pyramid, cone, torus, a
## stepped block) in flat colours on a ground, under flat ambient light - all shading is the
## pixel stage's (facets, terminator, highlight, outlines). Orthographic like the game's
## pixel camera. OUT=dir saves bench.png; EDGES=1 the edge debug; SIZE=view height (m).
##   godot --path . --resolution 1280x960 tests/pixel/shapes_bench.tscn OUT=dir

const SHADER := preload("res://addons/n64_runtime/shaders/n64_textured.gdshader")


func _mat(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter(&"has_texture", false)
	m.set_shader_parameter(&"albedo_color", c)
	return m


func _add(mesh: Mesh, c: Color, at: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	mi.position = at
	mi.rotation = rot
	add_child(mi)


func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.62, 0.7)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = 1.0
	env.environment = e
	add_child(env)
	var ground := PlaneMesh.new()
	ground.size = Vector2(40, 40)
	_add(ground, Color(0.42, 0.58, 0.26), Vector3.ZERO)
	var box := BoxMesh.new(); box.size = Vector3(2, 2, 2)
	_add(box, Color(0.72, 0.42, 0.3), Vector3(-5, 1, -1), Vector3(0, 0.6, 0))
	var sph := SphereMesh.new(); sph.radius = 1.2; sph.height = 2.4; sph.radial_segments = 48; sph.rings = 24
	_add(sph, Color(0.35, 0.5, 0.8), Vector3(-1.5, 1.2, -1))
	var cyl := CylinderMesh.new(); cyl.top_radius = 0.9; cyl.bottom_radius = 0.9; cyl.height = 2.4; cyl.radial_segments = 32
	_add(cyl, Color(0.85, 0.72, 0.3), Vector3(2, 1.2, -1))
	# (a true pyramid - flat faces: CylinderMesh's 4-sided one has smooth, cone-like normals)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tip := Vector3(0, 1.1, 0)
	var cs: Array[Vector3] = []
	for i in 4:
		var a := i * PI * 0.5
		cs.append(Vector3(sin(a) * 1.5, -1.1, cos(a) * 1.5))
	for i in 4:  # (Godot: clockwise seen from outside is the front)
		st.add_vertex(cs[(i + 1) % 4]); st.add_vertex(cs[i]); st.add_vertex(tip)
	st.add_vertex(cs[0]); st.add_vertex(cs[1]); st.add_vertex(cs[2])
	st.add_vertex(cs[0]); st.add_vertex(cs[2]); st.add_vertex(cs[3])
	st.generate_normals()
	_add(st.commit(), Color(0.8, 0.75, 0.62), Vector3(5.5, 1.1, -1), Vector3(0, PI * 0.25 + 0.3, 0))
	var cone := CylinderMesh.new(); cone.top_radius = 0.0; cone.bottom_radius = 1.0; cone.height = 2.2; cone.radial_segments = 32
	_add(cone, Color(0.55, 0.4, 0.65), Vector3(-4, 1.1, 3))
	var tor := TorusMesh.new(); tor.inner_radius = 0.5; tor.outer_radius = 1.2; tor.rings = 32; tor.ring_segments = 16
	_add(tor, Color(0.75, 0.3, 0.35), Vector3(0, 0.36, 3))
	for k in 3:  # (a stepped block: stairs-like ledges)
		var b := BoxMesh.new(); b.size = Vector3(3.0 - k * 0.8, 0.6, 2.0 - k * 0.5)
		_add(b, Color(0.6, 0.6, 0.6), Vector3(4, 0.3 + k * 0.6, 3))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = float(OS.get_environment("SIZE")) if OS.get_environment("SIZE") != "" else 12.0
	cam.near = 0.1
	cam.far = 200.0
	var yaw := deg_to_rad(float(OS.get_environment("YAW"))) if OS.get_environment("YAW") != "" else PI
	cam.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-35.0), yaw, 0.0)), Vector3(0, 0, 0))
	cam.position = Vector3(0.5, 1.0, 1.0) + cam.transform.basis.z * 40.0
	add_child(cam)
	cam.make_current()
	for i in 20:
		await get_tree().process_frame
	var px = RenderScale.video_out().get(&"pixel_art") if RenderScale.video_out() else null
	if px and OS.get_environment("EDGES") != "":
		px.show_edges = true
	if OS.get_environment("NORMALS") != "":
		RenderScale.video_out().set(&"pixel_art_debug_normals", true)
	if px and OS.get_environment("RULES") == "0":
		px.set(&"form_rules", false)
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if OS.get_environment("OUT") != "":
		get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT").path_join("bench.png"))
	get_tree().quit()
