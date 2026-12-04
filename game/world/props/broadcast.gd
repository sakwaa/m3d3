@tool
class_name Broadcast
extends Node3D
## The collectors' broadcast (references/story/made_and_living.md, "The broadcast"): a prop -
## PropSpec BROADCAST. Grown from the dead machines' bronze and lenses, always on:
##   speaker  a horn on an iron post, tipped down at the street, a lens under it pulsing green
##            as the voice swells
##   screen   a squat cabinet on legs, its face a big round lens flickering with the broadcast -
##            bands rolling down it - a dial and a pulse lamp beside
##   kiosk    the screen-box under a small canopied booth: a set left outside would be ruined
##            by the rain (user) - out in the open only the horns
##   (the screen-box: retro-futurist - see the build)
## Faces -Z (turn it to face the street). Built in code (vertex-colour boxes on the actor
## shader); the screen and lamp change on held frames.
## (Not yet gated by the story: none should be live at the festival - a world-state flag later.)

const SHADER := preload("res://addons/n64_runtime/shaders/n64_actor.gdshader")
const Parts := preload("res://game/world/animals/fauna.gd")  # (its vertex-colour box)
const BRONZE := Color("8a6e40")
const VERDIGRIS := Color("5e8a74")
const IRON := Color("2a2a2e")
const DARK_GLASS := Color("1c3036")
const LIVE := Color(0.55, 1.0, 0.7)
const IVORY := Color("e2d6b8")
const GRILLE := Color("c4ad84")
const BRASS := Color("c8a050")
const CHARCOAL := Color("34343a")
const GLASS := Color("4e5e58")

@export_enum("speaker", "screen", "kiosk") var style := "speaker":
	set(v):
		style = v
		if is_inside_tree():
			_build()
## Held frames a second for the flicker.
@export_range(1.0, 30.0, 1.0) var steps := 10.0

var _screen_mat: ShaderMaterial
var _band_mats: Array[ShaderMaterial] = []
var _lamp_mat: ShaderMaterial
var _clock := 0.0
var _shown := -1.0
var _seed := 0.0
var _screen_top := 1.06
var _screen_bottom := 0.62


func _ready() -> void:
	_build()


func _build() -> void:
	for c in get_children(true):
		if c.has_meta(&"broadcast_part"):
			c.queue_free()
	_band_mats.clear()
	_seed = fmod(absf(global_position.x * 3.7 + global_position.z * 1.3), 10.0) if is_inside_tree() else 0.0
	_cols.clear()
	_lamp_mat = _mat(LIVE, true)
	if style == "speaker":
		# post, foot, a bracket, the horn (stepped boxes widening to the mouth), the cable
		_bx(Vector3(0, 1.45, 0), Vector3(0.05, 1.45, 0.05), IRON)
		_bx(Vector3(0, 0.08, 0), Vector3(0.16, 0.08, 0.16), IRON)
		_bx(Vector3(0, 2.78, -0.12), Vector3(0.04, 0.04, 0.16), IRON)
		var steps_n := 5
		for i in steps_n:
			var t := float(i) / (steps_n - 1)
			var r := lerpf(0.07, 0.24, t * t)
			var z := -0.2 - t * 0.42
			var y := 2.78 - t * 0.14  # (tipped down at the street)
			_bx(Vector3(0, y, z), Vector3(r, r, 0.045), BRONZE if i < steps_n - 1 else VERDIGRIS)
		_bx(Vector3(0, 2.64, -0.68), Vector3(0.19, 0.19, 0.012), DARK_GLASS)  # (the mouth's dark throat, proud of the rim)
		_bx(Vector3(0.06, 1.4, 0.06), Vector3(0.015, 1.35, 0.015), Color("1a1a1c"))
		_flush()
		_lamp(Vector3(0, 2.5, -0.3), Vector3(0.07, 0.07, 0.05))
	else:
		if style == "kiosk":
			# a shelter for the set (TVs would be ruined by the rain - user): a small booth, its
			# canopy a rounded hood (stepped) on four brass posts, an ivory back panel, a step
			_bx(Vector3(0, 0.05, 0.05), Vector3(0.7, 0.05, 0.55), CHARCOAL.lightened(0.15))
			for px in [-0.64, 0.64]:
				for pz in [-0.45, 0.5]:
					_bx(Vector3(px, 1.15, pz), Vector3(0.025, 1.1, 0.025), BRASS)
			_bx(Vector3(0, 1.1, 0.52), Vector3(0.66, 1.05, 0.02), IVORY)
			for k in 4:
				var t := float(k) / 3.0
				var hw := lerpf(0.78, 0.5, t * t)
				var hd := lerpf(0.66, 0.44, t * t)
				_bx(Vector3(0, 2.28 + k * 0.07, 0.03), Vector3(hw, 0.035, hd), IVORY if k % 2 == 0 else BRASS)
			_bx(Vector3(0, 2.25, -0.64), Vector3(0.78, 0.03, 0.02), BRASS.darkened(0.15))  # (the canopy's lip)
		# Retro-futurist (user's direction, 2026-12-04): the picture tube apart from the cabinet,
		# held up in a brass yoke on a swivel neck; a soft rounded-square screen in a thick dark
		# bezel; a low ivory cabinet - woven grille, one big round dial, a brass trim line and
		# slider - on thin splayed legs with ball feet; a tall rod antenna. Ours: the tube's back
		# grown over in verdigris (dead-machine glass), a live lamp in green.
		var cy := 0.36 + (0.1 if style == "kiosk" else 0.0)  # (the cabinet's middle; on the kiosk's step)
		for lx in [-0.4, 0.4]:
			for lz in [-0.2, 0.2]:
				_bx(Vector3(lx * 1.04, 0.1, lz * 1.1), Vector3(0.012, 0.11, 0.012), BRASS)
				_bx(Vector3(lx * 1.08, 0.02, lz * 1.16), Vector3(0.025, 0.02, 0.025), CHARCOAL)
		_bx(Vector3(0, cy, 0), Vector3(0.46, 0.15, 0.26), IVORY)
		_bx(Vector3(-0.07, cy + 0.03, -0.262), Vector3(0.33, 0.085, 0.004), GRILLE)
		for gx in range(-6, 7):
			_bx(Vector3(-0.07 + gx * 0.05, cy + 0.03, -0.266), Vector3(0.004, 0.08, 0.002), GRILLE.darkened(0.25))
		_bx(Vector3(0.33, cy + 0.03, -0.264), Vector3(0.07, 0.07, 0.006), CHARCOAL)  # (the dial)
		_bx(Vector3(0.33, cy + 0.03, -0.27), Vector3(0.045, 0.045, 0.004), BRASS)
		_bx(Vector3(-0.02, cy - 0.095, -0.264), Vector3(0.38, 0.006, 0.004), BRASS)  # (the trim line)
		_bx(Vector3(0.28, cy - 0.095, -0.27), Vector3(0.022, 0.022, 0.01), CHARCOAL)  # (its slider)
		# the swivel neck and the yoke up round the tube's sides
		_bx(Vector3(0, cy + 0.19, 0.02), Vector3(0.07, 0.04, 0.07), BRASS)
		_bx(Vector3(0, cy + 0.17, 0.02), Vector3(0.1, 0.012, 0.1), BRASS.darkened(0.2))
		for sd in [-1.0, 1.0]:
			_bx(Vector3(sd * 0.2, cy + 0.235, 0.03), Vector3(0.2, 0.012, 0.014), BRASS)
			_bx(Vector3(sd * 0.395, cy + 0.42, 0.03), Vector3(0.012, 0.19, 0.014), BRASS)
			_bx(Vector3(sd * 0.41, cy + 0.6, 0.03), Vector3(0.03, 0.03, 0.03), BRASS)  # (the pivot)
		# the tube: a deep body behind, the bezel round the face (a rounded square)
		var tc := Vector3(0, cy + 0.6, 0.0)
		_bx(tc + Vector3(0, 0, 0.16), Vector3(0.26, 0.24, 0.12), VERDIGRIS)
		_bx(tc + Vector3(0, 0, 0.3), Vector3(0.12, 0.11, 0.06), VERDIGRIS.darkened(0.2))
		for row in 9:
			var yy := (row - 4) / 4.4
			var w := pow(maxf(1.0 - pow(absf(yy), 4.0), 0.0), 0.25)
			_bx(tc + Vector3(0, yy * 0.34, 0.0), Vector3(w * 0.38, 0.034, 0.05), CHARCOAL)
		# the antenna: a tall rod off the cabinet's back corner, a ball at its tip
		_bx(Vector3(0.42, cy + 0.6, 0.2), Vector3(0.008, 0.6, 0.008), BRASS)
		_bx(Vector3(0.42, cy + 1.21, 0.2), Vector3(0.02, 0.02, 0.02), BRASS)
		_flush()
		# the screen's glass: the rounded square, a step in front of the bezel
		var sc := SurfaceTool.new()
		sc.begin(Mesh.PRIMITIVE_TRIANGLES)
		for row in 8:
			var yy := (row - 3.5) / 4.0
			var w := pow(maxf(1.0 - pow(absf(yy), 4.0), 0.0), 0.25)
			Parts._box(sc, tc + Vector3(0, yy * 0.29, -0.054), Vector3(w * 0.31, 0.037, 0.004), Color.WHITE)
		sc.generate_normals()
		_screen_mat = _mat(GLASS)
		_part(sc.commit(), _screen_mat)
		_screen_top = tc.y + 0.26
		_screen_bottom = tc.y - 0.26
		for bnd in 2:
			var bm := _mat(LIVE)
			_band_mats.append(bm)
			var bs := SurfaceTool.new()
			bs.begin(Mesh.PRIMITIVE_TRIANGLES)
			Parts._box(bs, Vector3(0, 0.0, -0.075), Vector3(0.26, 0.03, 0.006), Color.WHITE)
			bs.generate_normals()
			var band := _part(bs.commit(), bm)
			band.set_meta(&"band", bnd)
		_lamp(Vector3(0.33, cy + 0.11, -0.27), Vector3(0.018, 0.018, 0.01))


## Boxes by colour: each colour its own mesh and material (albedo_color) - vertex colour came out
## washed near-white in the pixel room.
var _cols := {}


func _bx(c: Vector3, h: Vector3, col: Color) -> void:
	if not _cols.has(col):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_cols[col] = st
	Parts._box(_cols[col], c, h, Color.WHITE)


func _flush() -> void:
	for col in _cols:
		var st: SurfaceTool = _cols[col]
		st.generate_normals()
		_part(st.commit(), _mat(col, false, true))
	_cols.clear()


func _part(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.set_meta(&"broadcast_part", true)
	add_child(m, false, Node.INTERNAL_MODE_BACK)
	return m


func _lamp(at: Vector3, half: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = half * 2.0
	var m := _part(b, _lamp_mat)
	m.position = at
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _mat(col: Color, glow := false, flat := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter(&"untextured", true)
	m.set_shader_parameter(&"albedo_color", col)
	if glow:
		m.set_shader_parameter(&"glow_part", true)
	elif col == Color.WHITE and not flat:
		m.set_shader_parameter(&"use_vertex_color", true)
	return m


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_clock += delta
	var f := floorf(_clock * steps) / steps
	if f == _shown:
		return
	_shown = f
	# the voice's swell: a slow phrase rhythm with quick syllables over it
	var swell := clampf(0.5 + 0.35 * sin(f * 1.7 + _seed) + 0.25 * sin(f * 9.0 + _seed * 2.0), 0.0, 1.0)
	_lamp_mat.set_shader_parameter(&"albedo_color", LIVE.lerp(Color(0.1, 0.25, 0.18), 1.0 - swell))
	if _screen_mat:
		_screen_mat.set_shader_parameter(&"albedo_color", GLASS.lerp(Color(0.42, 0.7, 0.58), 0.3 + 0.35 * swell))
		for c in get_children(true):
			if c.has_meta(&"band"):
				var b := int(c.get_meta(&"band"))
				var t := fposmod(f * 0.45 + b * 0.5 + _seed, 1.0)
				(c as Node3D).position = Vector3(0, lerpf(_screen_top, _screen_bottom, t), (c as Node3D).position.z)
				_band_mats[b].set_shader_parameter(&"albedo_color", Color(0.5, 0.95, 0.7).lerp(Color(0.85, 1.0, 0.9), swell))
