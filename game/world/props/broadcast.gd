@tool
class_name Broadcast
extends Node3D
## The collectors' broadcast (references/story/made_and_living.md, "The broadcast"): a prop -
## PropSpec BROADCAST. Grown from the dead machines' bronze and lenses, always on:
##   speaker  a horn on an iron post, tipped down at the street, a lens under it pulsing green
##            as the voice swells
##   screen   a squat cabinet on legs, its face a big round lens flickering with the broadcast -
##            bands rolling down it - a dial and a pulse lamp beside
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

@export_enum("speaker", "screen") var style := "speaker":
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
		# legs, the cabinet, a bronze bezel round the lens, a dial, the lamp, a grille
		for lx in [-0.32, 0.32]:
			for lz in [-0.2, 0.2]:
				_bx(Vector3(lx, 0.22, lz), Vector3(0.035, 0.22, 0.035), IRON)
		_bx(Vector3(0, 0.82, 0), Vector3(0.42, 0.38, 0.28), BRONZE)
		_bx(Vector3(0, 1.22, 0), Vector3(0.44, 0.03, 0.3), VERDIGRIS)
		_bx(Vector3(-0.08, 0.84, -0.285), Vector3(0.3, 0.3, 0.012), VERDIGRIS)  # (the bezel)
		_bx(Vector3(0.32, 0.98, -0.29), Vector3(0.05, 0.05, 0.015), IRON)  # (the dial)
		for gy in [0.56, 0.62, 0.68]:
			_bx(Vector3(0.32, gy, -0.29), Vector3(0.06, 0.012, 0.01), IRON)  # (the grille)
		_bx(Vector3(0, 1.32, 0.1), Vector3(0.012, 0.1, 0.012), IRON)  # (an aerial)
		_flush()
		# the lens screen: a dark disc of glass (stepped), the broadcast's bands over it
		var sc := SurfaceTool.new()
		sc.begin(Mesh.PRIMITIVE_TRIANGLES)
		for row in 7:
			var y := 0.84 + (row - 3) * 0.075
			var w := sqrt(maxf(1.0 - pow((row - 3) / 3.6, 2.0), 0.0)) * 0.26
			Parts._box(sc, Vector3(-0.08, y, -0.3), Vector3(w, 0.0375, 0.008), Color.WHITE)
		_screen_mat = _mat(DARK_GLASS)
		_part(sc.commit(), _screen_mat)
		for b in 2:
			var bm := _mat(LIVE)
			_band_mats.append(bm)
			var bs := SurfaceTool.new()
			bs.begin(Mesh.PRIMITIVE_TRIANGLES)
			Parts._box(bs, Vector3(-0.08, 0.0, -0.312), Vector3(0.2, 0.022, 0.004), Color.WHITE)
			var band := _part(bs.commit(), bm)
			band.set_meta(&"band", b)
		_lamp(Vector3(0.32, 1.1, -0.29), Vector3(0.035, 0.035, 0.02))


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
		_screen_mat.set_shader_parameter(&"albedo_color", DARK_GLASS.lerp(Color(0.3, 0.62, 0.5), 0.35 + 0.3 * swell))
		for c in get_children(true):
			if c.has_meta(&"band"):
				var b := int(c.get_meta(&"band"))
				var t := fposmod(f * 0.45 + b * 0.5 + _seed, 1.0)
				(c as Node3D).position = Vector3(0, 1.06 - t * 0.44, 0)
				_band_mats[b].set_shader_parameter(&"albedo_color", Color(0.5, 0.95, 0.7).lerp(Color(0.85, 1.0, 0.9), swell))
