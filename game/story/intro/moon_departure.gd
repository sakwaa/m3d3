extends Node3D
## The opening shot (temporary: played when the game starts - Cutscenes._maybe_intro): the
## camera looking up at the broken moon, its pieces hanging in a crescent with debris drifting
## round them; an ark from the leaving years crawls across it, and past it, gathers itself and
## jumps - stretched to a streak and gone, a flash where it was. Then the game (ZoneManager.travel
## to the main scene). Hold Skip (Enter / Start) to skip. Built in code, drawn through the pixel
## stage like the game. CAPTURE=dir: saves frames at the beats and quits (no hand-off).

const BODY := preload("res://game/story/intro/intro_body.gdshader")
const FX_GLOW := preload("res://addons/n64_runtime/shaders/n64_fx_glow.gdshader")
const GLOW := preload("res://game/story/intro/intro_glow.gdshader")
const SUN := Vector3(-0.78, 0.28, -0.56)  # (behind and to the left: the moon a crescent)
const LENGTH := 18.0
## Beats (seconds): the ark enters / is past the moon / jumps; the fade out.
const ENTER := 1.2
const PASSED := 10.0
const JUMP := 11.6
const FADE := 16.6

var _cam: Camera3D
var _rocks: Array = []   # [node, orbit centre, radius, angle, angular speed, spin axis, spin speed]
var _ship: Node3D
var _glows: Array[MeshInstance3D] = []
var _trail: Trail3D
var _flash: MeshInstance3D
var _ring: MeshInstance3D
var _t := 0.0
var _skip_hold := 0.0
var _done := false
var _fade: ColorRect
var _skip_label: Label
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 7
	# (not a zone: the player, if one was made for the main scene, stays out of it)
	var zm := get_tree().root.get_node_or_null(^"ZoneManager")
	if zm:
		zm.call(&"_adopt_current_scene", &"")
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.02, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	we.environment = env
	add_child(we)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 22.5
	_cam.near = 0.1
	_cam.far = 400.0
	add_child(_cam)
	_cam.make_current()
	RenderingServer.global_shader_parameter_set(&"n64_pixel_metres", _cam.size / 360.0)
	_stars()
	_moon()
	_make_ship()
	_ui()


# --- The sky ---------------------------------------------------------------------------------

func _stars() -> void:
	var w := _cam.size * 1.9
	for i in 260:
		var p := Vector3(_rng.randf_range(-w * 0.5, w * 0.5), _rng.randf_range(-_cam.size * 0.5, _cam.size * 0.5), -150.0)
		var b := _rng.randf_range(0.35, 1.0)
		var tint := Color(0.75, 0.82, 1.0) if _rng.randf() < 0.7 else Color(1.0, 0.9, 0.75)
		var s := _quad(Vector2.ONE * _cam.size / 360.0 * (2.0 if _rng.randf() < 0.08 else 1.0), Color(tint.r * b, tint.g * b, tint.b * b, 1.0))
		s.position = p
		add_child(s)


## The broken moon: what's left of its body on the left, the rest of it hung out in a crescent
## round where it was - big pieces along the arc, smaller ones and dust past them - all turning
## slowly about the old middle.
func _moon() -> void:
	var centre := Vector3(1.0, 2.0, -90.0)
	var core := _rock(5.2, Color(0.86, 0.84, 0.78), 101, 0.1)
	core.position = centre
	add_child(core)
	_rocks.append([core, centre, 0.0, 0.0, 0.0, Vector3(0.2, 1, 0.1).normalized(), 0.01])
	# the break: the moon's right side blown out into a crescent of pieces - a few big ones near
	# the body, smaller and sparser further out, scattered (not a chain), all turning slowly
	for i in 46:
		var a := _rng.randf_range(-1.15, 1.2)
		var spread := absf(a) / 1.2  # (thinner towards the horns)
		var r := _rng.randf_range(5.6, 9.8) + spread * _rng.randf_range(0.0, 1.5)
		var big := _rng.randf() < 0.22 * (1.0 - spread)
		var size := _rng.randf_range(0.9, 1.9) if big else _rng.randf_range(0.18, 0.75)
		_add_piece(centre, r, a, size, Color(0.8, 0.78, 0.72) * _rng.randf_range(0.85, 1.05), 200 + i, _rng.randf_range(0.006, 0.016))
	# dust and small debris further out
	for i in 80:
		var a := _rng.randf_range(-1.5, 1.6)
		var r := _rng.randf_range(6.0, 14.0)
		_add_piece(centre, r, a, _rng.randf_range(0.06, 0.25), Color(0.62, 0.62, 0.64) * _rng.randf_range(0.7, 1.1), 400 + i, _rng.randf_range(0.008, 0.03))


func _add_piece(centre: Vector3, r: float, a: float, size: float, col: Color, seed: int, speed: float) -> void:
	var rk := _rock(size, col, seed)
	add_child(rk)
	var axis := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
	_rocks.append([rk, centre, r, a, speed, axis, _rng.randf_range(0.1, 0.6)])
	_place_rock(_rocks[-1])


func _place_rock(e: Array) -> void:
	var node: Node3D = e[0]
	var c: Vector3 = e[1]
	var r: float = e[2]
	var a: float = e[3]
	# (the crescent tilted: the arc seen a little from below, its far side lower)
	node.position = c + Vector3(cos(a) * r, sin(a) * r * 0.82, sin(a) * r * 0.4)


## A rough rock: a low sphere, its corners pushed in and out (the same way wherever a corner is
## shared), faceted.
func _rock(radius: float, col: Color, seed: int, rough := 0.36) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 16 if radius > 3.0 else (8 if radius > 1.0 else 6)
	sm.rings = 10 if radius > 3.0 else (6 if radius > 1.0 else 4)
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		var k := Vector3i((v * 100.0).round())
		var h := float(absi(hash([k, seed])) % 1000) / 1000.0
		verts[i] = v * (1.0 - rough * 0.6 + h * rough)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in idx:
		st.add_vertex(verts[i])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = BODY
	m.set_shader_parameter(&"albedo", col)
	m.set_shader_parameter(&"sun", SUN)
	mi.material_override = m
	mi.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, 0.0)
	return mi


# --- The ark ---------------------------------------------------------------------------------

## A long, patched hull - a cargo spine with a crew ring round its middle and a cluster of
## engines at the back - the kind that left in the digging years (our own design).
func _make_ship() -> void:
	_ship = Node3D.new()
	add_child(_ship)
	var hull := Color(0.62, 0.64, 0.68)
	var dark := Color(0.38, 0.4, 0.44)
	var rust := Color(0.58, 0.42, 0.32)
	_part(BoxMesh.new(), Vector3(4.2, 0.5, 0.6), Vector3.ZERO, hull)                     # the spine
	_part(BoxMesh.new(), Vector3(0.9, 0.7, 0.8), Vector3(-2.3, 0.05, 0), hull)           # the bow
	_part(BoxMesh.new(), Vector3(0.5, 0.35, 0.5), Vector3(-2.7, 0.2, 0), dark)           # the bridge
	_part(BoxMesh.new(), Vector3(1.4, 0.32, 0.9), Vector3(0.6, -0.38, 0), rust)          # a cargo pod
	_part(BoxMesh.new(), Vector3(0.9, 0.3, 0.8), Vector3(-0.9, 0.36, 0), dark)           # another
	var ring := CylinderMesh.new()
	ring.top_radius = 1.0
	ring.bottom_radius = 1.0
	ring.height = 0.3
	ring.radial_segments = 10
	_part(ring, Vector3.ONE, Vector3(-0.4, 0, 0), dark, Vector3(0, 0, PI * 0.5))         # the crew ring
	for k in 3:
		var eng := CylinderMesh.new()
		eng.top_radius = 0.2
		eng.bottom_radius = 0.26
		eng.height = 0.6
		eng.radial_segments = 6
		_part(eng, Vector3.ONE, Vector3(2.35, -0.22 + k * 0.22, -0.1 + k * 0.1), dark, Vector3(0, 0, PI * 0.5))
		var g := _glow(0.55, Color(1.0, 0.74, 0.4, 1.0))
		g.position = Vector3(2.7, -0.22 + k * 0.22, 0.4)
		_ship.add_child(g)
		_glows.append(g)
	# windows along the spine
	for k in 6:
		var wdw := _quad(Vector2(0.09, 0.07), Color(1.0, 0.85, 0.55, 1.0))
		wdw.position = Vector3(-1.7 + k * 0.5, 0.08, 0.31)
		_ship.add_child(wdw)
	_ship.scale = Vector3.ONE * 1.5
	_ship.position = Vector3(19.0, -3.2, -40.0)
	_ship.rotation = Vector3(0.12, 0.0, 0.04)
	_trail = FxTrail.make(Color(0.75, 0.88, 1.0), 0.5, 0.9, 2.0, 1.0)
	_trail.emitting = false
	_trail.top_level = true
	_trail.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_trail)
	_trail.global_basis = Basis(Vector3.FORWARD, Vector3.RIGHT, Vector3.UP)  # (wide across its run, left-right: up square to it)
	_flash = _glow(6.0, Color(0.9, 0.95, 1.0, 0.0))
	_flash.visible = false
	add_child(_flash)
	_ring = _glow(2.2, Color(0.75, 0.88, 1.0, 0.0), 0.7)
	_ring.visible = false
	add_child(_ring)


func _part(mesh: PrimitiveMesh, size: Vector3, at: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	if mesh is BoxMesh:
		(mesh as BoxMesh).size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := ShaderMaterial.new()
	m.shader = BODY
	m.set_shader_parameter(&"albedo", col)
	m.set_shader_parameter(&"sun", SUN)
	m.set_shader_parameter(&"rim", 0.5)
	mi.material_override = m
	mi.position = at
	mi.rotation = rot
	_ship.add_child(mi)


## A flat light (FX glow: solid, its own colour, alpha as ordered dither) facing the camera.
func _quad(size: Vector2, col: Color, on_top := false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size * 0.5
	for p: Vector2 in [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)]:
		st.set_color(Color.WHITE)
		st.set_uv(p / size + Vector2(0.5, 0.5))
		st.add_vertex(Vector3(p.x, p.y, 0.0))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = FX_GLOW
	m.set_shader_parameter(&"tint", col)
	m.set_shader_parameter(&"on_top", on_top)
	mi.material_override = m
	return mi


## A round light (intro_glow): solid middle, dithered edge; `ring` > 0 draws a band instead.
func _glow(size: float, col: Color, ring := 0.0) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = GLOW
	m.set_shader_parameter(&"tint", col)
	m.set_shader_parameter(&"ring", ring)
	mi.material_override = m
	return mi


func _set_alpha(q: MeshInstance3D, a: float) -> void:
	var m := q.material_override as ShaderMaterial
	var c: Color = m.get_shader_parameter(&"tint")
	c.a = clampf(a, 0.0, 1.0)
	m.set_shader_parameter(&"tint", c)


# --- The shot --------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	for e in _rocks:
		e[3] = float(e[3]) + float(e[4]) * delta
		if float(e[2]) > 0.0:
			_place_rock(e)
		(e[0] as Node3D).rotate(e[5], float(e[6]) * delta)
	_fly(delta)
	# the fade in and out
	var a := 1.0 - clampf(_t / 1.2, 0.0, 1.0)
	if _t > FADE:
		a = clampf((_t - FADE) / 1.2, 0.0, 1.0)
	_fade.color.a = a
	# skip: held
	if Input.is_action_pressed(&"skip_cutscene"):
		_skip_hold += delta
	else:
		_skip_hold = 0.0
	_skip_label.modulate.a = clampf(_t - 1.5, 0.0, 1.0) * (0.0 if _t > FADE else 1.0)
	if _capture != "":
		_capture_beats()
		return
	if _skip_hold >= 0.8 or _t >= LENGTH:
		_finish()


var _capture := OS.get_environment("CAPTURE")
var _shots := [2.0, 6.0, 10.4, 11.4, 11.7, 11.85, 12.2, 14.0]
var _shot := 0


func _capture_beats() -> void:
	if _shot < _shots.size() and _t >= float(_shots[_shot]):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_capture.path_join("beat_%d.png" % _shot))
		_shot += 1
	if _shot >= _shots.size():
		get_tree().quit()


func _fly(delta: float) -> void:
	if _t < JUMP:
		# a slow crawl right to left across the moon, easing to a near stop past it
		var k := clampf((_t - ENTER) / (PASSED - ENTER), 0.0, 1.0)
		var x := lerpf(19.0, -5.5, 1.0 - pow(1.0 - k, 1.6))
		_ship.position.x = x
		_ship.position.y = -3.2 + sin(_t * 0.4) * 0.08
		var charge := clampf((_t - PASSED) / (JUMP - PASSED), 0.0, 1.0)
		for g in _glows:
			g.scale = Vector3.ONE * (1.0 + charge * 1.8)
		# (gathering: a ring of light opening round the engines)
		if charge > 0.0:
			_ring.visible = true
			_ring.global_position = _ship.global_position + Vector3(2.6, 0.0, 0.6)
			_ring.scale = Vector3.ONE * (0.4 + charge * 1.6)
			_set_alpha(_ring, charge * 0.8)
		return
	# the jump: stretched to a streak along its way and gone in a quarter of a second, a flash
	# where it was and the streak fading after it
	var j := _t - JUMP
	if j < 0.25:
		var p := j / 0.25
		_ship.scale = Vector3(1.0 + p * 9.0, 1.0 - p * 0.85, 1.0) * 1.5
		_ship.position.x -= delta * (20.0 + p * 400.0)
		if not _trail.emitting:
			_trail.emitting = true
			_flash.visible = true
			_flash.global_position = _ship.global_position + Vector3(0.0, 0.0, 1.0)
	elif _ship.visible:
		_ship.visible = false
		_trail.emitting = false
		_ring.visible = false
	if _ship.visible:
		_trail.global_position = _ship.global_position + Vector3(2.4, 0.0, 0.8)
	var f := clampf(1.0 - j / 0.9, 0.0, 1.0)
	_flash.scale = Vector3(1.0 + j * 4.0, maxf(0.15, 1.0 - j * 1.2), 1.0)
	_set_alpha(_flash, f)
	_set_alpha(_ring, f * 0.6)


func _ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	_skip_label = Label.new()
	_skip_label.text = "Hold Enter to skip"
	_skip_label.add_theme_font_size_override(&"font_size", 14)
	_skip_label.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.7))
	_skip_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip_label.position = Vector2(-170, -40)
	_skip_label.modulate.a = 0.0
	layer.add_child(_skip_label)


func _finish() -> void:
	_done = true
	print("intro: on to ", ProjectSettings.get_setting("application/run/main_scene", ""))
	var main := String(ProjectSettings.get_setting("application/run/main_scene", ""))
	var zm := get_tree().root.get_node_or_null(^"ZoneManager")
	if zm and main != "":
		zm.call(&"travel", main)
	elif main != "":
		get_tree().change_scene_to_file(main)
