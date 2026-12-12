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
const MOON := preload("res://game/story/intro/intro_moon.gdshader")
const SUN := Vector3(0.9, 0.22, -0.3)  # (from the right, a little behind: the moon's left in shadow)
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


## The broken moon, big in the sky: cratered, half lit, a jagged bite blown out of its lower
## right and the raw rock showing in it; a long stream of its pieces running diagonally across
## the sky, drifting along it (references: a big lit moon behind the ship; a bitten moon in a
## band of debris).
var _moon_node: Node3D
var _stream: Array = []  # [node, along, across, depth, speed, spin axis, spin speed]
const STREAM_DIR := Vector3(1.0, -0.42, 0.0)
const MOON_AT := Vector3(3.0, 1.0, -90.0)
const MOON_R := 8.5


func _moon() -> void:
	_moon_node = Node3D.new()
	_moon_node.position = MOON_AT
	add_child(_moon_node)
	var sm := SphereMesh.new()
	sm.radius = MOON_R
	sm.height = MOON_R * 2.0
	sm.radial_segments = 48
	sm.rings = 24
	var body := MeshInstance3D.new()
	body.mesh = sm
	var m := ShaderMaterial.new()
	m.shader = MOON
	m.set_shader_parameter(&"sun", SUN)
	body.material_override = m
	_moon_node.add_child(body)
	# the raw rock in the bite: a dark, rough mass sat in the hole, turning with the moon
	var bite := Vector3(0.6, -0.45, 0.65).normalized()
	for k in 3:
		var rub := _rock(MOON_R * (0.5 - k * 0.1), Color(0.3, 0.25, 0.24) * (1.0 - k * 0.1), 900 + k, 0.55)
		rub.position = bite * MOON_R * (0.42 + k * 0.06) + Vector3(k * 0.4, -k * 0.3, 0.0)
		_moon_node.add_child(rub)
	# the stream: pieces strung along a diagonal band, thickest near the moon
	var d := STREAM_DIR.normalized()
	for i in 150:
		var along := _rng.randf_range(-34.0, 34.0)
		var near := 1.0 - clampf(absf(along) / 34.0, 0.0, 1.0)
		var across := _rng.randfn(0.0, 1.6 + near * 1.6)
		var depth := _rng.randf_range(-10.0, 12.0)
		var big := _rng.randf() < 0.12 * (0.4 + near)
		var size := _rng.randf_range(0.7, 1.6) if big else _rng.randf_range(0.08, 0.5)
		var rk := _rock(size, Color(0.72, 0.7, 0.66) * _rng.randf_range(0.7, 1.05), 300 + i)
		add_child(rk)
		var axis := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
		_stream.append([rk, along, across, depth, _rng.randf_range(0.15, 0.45), axis, _rng.randf_range(0.1, 0.6)])
	_place_stream()


func _place_stream() -> void:
	var d := STREAM_DIR.normalized()
	var perp := Vector3(-d.y, d.x, 0.0)
	for e in _stream:
		var along := fposmod(float(e[1]) + 34.0, 68.0) - 34.0
		(e[0] as Node3D).position = MOON_AT + d * along + perp * float(e[2]) + Vector3(0, 0, float(e[3]))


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
	var hull := Color(0.74, 0.76, 0.8)
	var dark := Color(0.4, 0.42, 0.47)
	var rust := Color(0.62, 0.38, 0.28)
	# the hull: a long hexagonal body narrowing to the bow (left), a raised spine along its back
	var body := CylinderMesh.new()
	body.top_radius = 0.18
	body.bottom_radius = 0.55
	body.height = 4.6
	body.radial_segments = 6
	_part(body, Vector3.ONE, Vector3(-0.2, 0, 0), hull, Vector3(0, 0, PI * 0.5))
	_part(BoxMesh.new(), Vector3(2.4, 0.18, 0.22), Vector3(0.2, 0.52, 0), dark)          # the spine
	_part(BoxMesh.new(), Vector3(0.5, 0.26, 0.32), Vector3(-1.2, 0.5, 0), dark)          # the bridge
	_part(BoxMesh.new(), Vector3(1.2, 0.3, 0.7), Vector3(0.7, -0.5, 0), rust)            # a cargo pod
	# swept fins, top and bottom
	_part(BoxMesh.new(), Vector3(1.1, 0.06, 0.5), Vector3(1.4, 0.75, 0), hull, Vector3(0, 0, -0.55))
	_part(BoxMesh.new(), Vector3(1.1, 0.06, 0.5), Vector3(1.4, -0.75, 0), hull, Vector3(0, 0, 0.55))
	# the crew ring round the waist
	var ring := CylinderMesh.new()
	ring.top_radius = 0.95
	ring.bottom_radius = 0.95
	ring.height = 0.22
	ring.radial_segments = 12
	_part(ring, Vector3.ONE, Vector3(-0.3, 0, 0), dark, Vector3(0, 0, PI * 0.5))
	# engine bells at the stern (right), glowing
	for k in 3:
		var eng := CylinderMesh.new()
		eng.top_radius = 0.16
		eng.bottom_radius = 0.3
		eng.height = 0.55
		eng.radial_segments = 8
		_part(eng, Vector3.ONE, Vector3(2.25, -0.25 + k * 0.25, -0.12 + k * 0.12), dark, Vector3(0, 0, -PI * 0.5))
		var g := _glow(0.55, Color(1.0, 0.74, 0.4, 1.0))
		g.position = Vector3(2.6, -0.25 + k * 0.25, 0.4)
		_ship.add_child(g)
		_glows.append(g)
	# a running light at the bow
	var nav := _glow(0.25, Color(1.0, 0.35, 0.3, 1.0))
	nav.position = Vector3(-2.4, 0.1, 0.3)
	_ship.add_child(nav)
	# windows along the hull
	for k in 6:
		var wdw := _quad(Vector2(0.08, 0.06), Color(1.0, 0.85, 0.55, 1.0))
		wdw.position = Vector3(-1.5 + k * 0.45, 0.12, 0.5)
		_ship.add_child(wdw)
	_ship.scale = Vector3.ONE * 2.6
	_ship.position = Vector3(22.0, -5.5, -40.0)
	_ship.rotation = Vector3(0.12, 0.0, 0.04)
	_trail = FxTrail.make(Color(0.75, 0.88, 1.0), 0.5, 0.9, 2.0, 1.0)
	_trail.emitting = false
	_trail.top_level = true
	_trail.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_trail)
	_trail.global_basis = Basis(Vector3.FORWARD, Vector3.RIGHT, Vector3.UP)  # (wide across its run, left-right: up square to it)
	_flash = _glow(10.0, Color(0.9, 0.95, 1.0, 0.0))
	_flash.visible = false
	add_child(_flash)
	_ring = _glow(4.0, Color(0.75, 0.88, 1.0, 0.0), 0.7)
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
	_moon_node.rotate_y(delta * 0.012)
	for e in _stream:
		e[1] = float(e[1]) + float(e[4]) * delta
		(e[0] as Node3D).rotate(e[5], float(e[6]) * delta)
	_place_stream()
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


var _every := int(OS.get_environment("CAPTURE_EVERY"))
var _frame := 0


func _capture_beats() -> void:
	if _every > 0:
		# (every n-th frame to frame_####.png, the whole shot: a clip of it)
		if _frame % _every == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_capture.path_join("frame_%04d.png" % (_frame / _every)))
		_frame += 1
		if _t >= LENGTH:
			get_tree().quit()
		return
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
		var e := 1.0 - pow(1.0 - k, 1.6)
		_ship.position.x = lerpf(22.0, -8.0, e)
		_ship.position.y = lerpf(-5.5, -2.0, e) + sin(_t * 0.4) * 0.08
		var charge := clampf((_t - PASSED) / (JUMP - PASSED), 0.0, 1.0)
		for g in _glows:
			g.scale = Vector3.ONE * (1.0 + charge * 1.8)
		# (gathering: a ring of light opening round the engines)
		if charge > 0.0:
			_ring.visible = true
			_ring.global_position = _ship.global_position + Vector3(7.0, 0.0, 1.5)
			_ring.scale = Vector3.ONE * (0.4 + charge * 1.6)
			_set_alpha(_ring, charge * 0.8)
		return
	# the jump: stretched to a streak along its way and gone in a quarter of a second, a flash
	# where it was and the streak fading after it
	var j := _t - JUMP
	if j < 0.25:
		var p := j / 0.25
		_ship.scale = Vector3(1.0 + p * 9.0, 1.0 - p * 0.85, 1.0) * 2.6
		_ship.position.x -= delta * (20.0 + p * 400.0)
		if not _trail.emitting:
			_trail.emitting = true
			for g in _glows:
				g.visible = false
			_flash.visible = true
			_flash.global_position = _ship.global_position + Vector3(0.0, 0.0, 1.0)
	elif _ship.visible:
		_ship.visible = false
		_trail.emitting = false
		_ring.visible = false
	if _ship.visible:
		_trail.global_position = _ship.global_position + Vector3(6.0, 0.0, 2.0)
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
