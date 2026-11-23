@tool
class_name HookTarget
extends Node3D
## A spring arm target (a prop brush, PropSpec HOOK_TARGET): a ring on a back plate, set on a
## wall or post facing +Z (or on the ground facing up), that the spring arm hooks onto - a
## HookPoint at its middle - and whose face is painted Hookshot for anything else that asks.

@export_range(0.2, 1.0, 0.05, "suffix:m") var radius := 0.35:
	set(v):
		radius = v
		_rebuild()
@export var ring_color := Color(0.82, 0.68, 0.3)
@export var plate_color := Color(0.32, 0.3, 0.34)

var _parts: Node3D


func _ready() -> void:
	_rebuild()


func prop_bounds() -> AABB:
	return AABB(Vector3(-radius, -radius, 0.0), Vector3(radius * 2.0, radius * 2.0, 0.2))


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _parts:
		_parts.queue_free()
	_parts = Node3D.new()
	_parts.name = "Parts"
	add_child(_parts, false, INTERNAL_MODE_BACK)
	# the plate: a square of dark metal flat on the surface
	var plate := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(radius * 2.0, radius * 2.0, 0.05)
	plate.mesh = pm
	plate.position = Vector3(0, 0, 0.025)
	plate.material_override = N64Materials.actor(plate_color)
	_parts.add_child(plate)
	# the ring: a torus standing off the plate
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius * 0.55
	tm.outer_radius = radius * 0.8
	tm.rings = 12
	tm.ring_segments = 6
	ring.mesh = tm
	ring.rotation = Vector3(PI * 0.5, 0, 0)
	ring.position = Vector3(0, 0, 0.09)
	ring.material_override = N64Materials.actor(ring_color)
	_parts.add_child(ring)
	# collision: the plate, its face Hookshot
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(radius * 2.0, radius * 2.0, 0.12)
	cs.shape = bs
	cs.position = Vector3(0, 0, 0.06)
	cs.set_meta(&"n64_surface", Surface.HOOKSHOT)
	body.add_child(cs)
	_parts.add_child(body)
	if not Engine.is_editor_hint():
		var hp := HookPoint.new()
		hp.name = "Hook"
		hp.position = Vector3(0, 0, 0.12)
		hp.normal_source = self
		_parts.add_child(hp)
