class_name SporeAir
extends MultiMeshInstance3D
## Spores in the air round the player (Zone.spores): pale motes a game pixel across, drifting
## up and on the wind, brighter as the lamps come on (n64_spore.gdshader places them - this only
## follows the player and the night). The wild's breath: references/style/nausicaa_study.md.

const SHADER := preload("res://addons/n64_runtime/shaders/n64_spore.gdshader")
const MAX := 1400

## How thick (0..1): the share of the motes shown.
var amount := 0.6
var _mat: ShaderMaterial


func _ready() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mm.mesh = box
	mm.instance_count = MAX
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in MAX:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	multimesh = mm
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter(&"amount", amount)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-1e4, -1e3, -1e4), Vector3(2e4, 2e3, 2e4))
	top_level = true


func _process(_delta: float) -> void:
	var p := get_tree().get_first_node_in_group(&"player") as Node3D
	if p:
		_mat.set_shader_parameter(&"centre", p.global_position)
	_mat.set_shader_parameter(&"night", PixelRoomView.lamps_on())
