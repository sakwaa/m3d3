@tool
class_name SandFlow
extends Node3D
## Shifting sand (the desert's flowing channels, the Oz books' Shifting Sands): a run of sand
## that moves along the node's -Z at `speed`, drawn as a scrolling sand surface over the
## channel's floor, and carrying anything standing in it along with it - an actor can wade
## against it at a run, or climb out; let it, and it takes them downstream (into the deadly sand
## past the map). Centred on the node, `size` (x across, y along); the surface lies at the node.
## Placed from the level tools' Props menu (as a prop brush, kind SandFlow) or a plan feature.

@export var size := Vector2(4.0, 20.0):
	set(v):
		size = v
		_build()
@export_range(0.0, 8.0, 0.1, "suffix:m/s") var speed := 2.6:
	set(v):
		speed = v
		_build()
## How high above the surface an actor still counts as in it (metres).
const REACH := 0.6
const TEXTURE := preload("res://textures/ground/sand_ripples.res")

var _mesh: MeshInstance3D
var _mat: ShaderMaterial


func _ready() -> void:
	_build()


func _build() -> void:
	if not is_inside_tree():
		return
	if _mesh == null:
		_mesh = MeshInstance3D.new()
		add_child(_mesh, false, INTERNAL_MODE_BACK)
	var pm := PlaneMesh.new()
	pm.size = size
	_mesh.mesh = pm
	_mesh.position = Vector3(0, 0.03, 0)
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = N64Materials.textured(Color(1.28, 1.02, 0.78), TEXTURE)
	_mat.set_shader_parameter(&"uv_scale", size / 2.0)
	# (the ripples run downstream with the sand: a repeat every 2 m, towards -Z)
	_mat.set_shader_parameter(&"uv_scroll", Vector2(0.0, speed / 2.0))
	_mesh.material_override = _mat


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var dir := -global_basis.z.normalized()
	for n in get_tree().get_nodes_in_group(&"actors"):
		var a := n as Actor
		if a == null or not a.is_on_floor():
			continue
		var local := global_transform.affine_inverse() * a.global_position
		if absf(local.x) <= size.x * 0.5 and absf(local.z) <= size.y * 0.5 and local.y > -0.2 and local.y < REACH:
			a.impulse = dir * speed


func prop_bounds() -> AABB:
	return AABB(Vector3(-size.x * 0.5, 0, -size.y * 0.5), Vector3(size.x, 0.3, size.y))
