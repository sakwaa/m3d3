class_name ReleaseMotes
extends Node3D
## An enemy finished: a ring of pale motes breaks out of the body and drifts up, fading
## (~0.9 s). Neutral on purpose - it reads as dying or as something set free (the story's
## call, references/combat/combat_spec.md decision 4). A dozen additive billboards.

const TEX := preload("res://game/effects/sprites/soft_dot.png")
const COUNT := 14
const LIFE := 0.9

var _motes: Array[MeshInstance3D] = []
var _vel: Array[Vector3] = []
var _t := 0.0
var _mat: StandardMaterial3D


static func spawn(at: Vector3, tint := Color(1.0, 0.92, 0.7)) -> ReleaseMotes:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return null
	var r := ReleaseMotes.new()
	tree.current_scene.add_child(r)
	r.global_position = at
	r._build(tint)
	return r


func _build(tint: Color) -> void:
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mat.albedo_texture = TEX
	_mat.albedo_color = tint
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var q := QuadMesh.new()
	q.size = Vector2(0.32, 0.32)
	for i in COUNT:
		var m := MeshInstance3D.new()
		m.mesh = q
		m.material_override = _mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		var a := TAU * i / COUNT + randf_range(-0.2, 0.2)
		_motes.append(m)
		_vel.append(Vector3(cos(a) * randf_range(3.0, 4.2), randf_range(0.8, 2.2), sin(a) * randf_range(3.0, 4.2)))


func _process(delta: float) -> void:
	_t += delta
	var u := clampf(_t / LIFE, 0.0, 1.0)
	for i in _motes.size():
		_vel[i] = _vel[i] * (1.0 - 3.0 * delta) + Vector3.UP * 2.2 * delta  # (burst out, slow, rise)
		_motes[i].position += _vel[i] * delta
		_motes[i].scale = Vector3.ONE * (1.0 - u * 0.6)
	_mat.albedo_color.a = 1.0 - u * u
	if u >= 1.0:
		queue_free()
