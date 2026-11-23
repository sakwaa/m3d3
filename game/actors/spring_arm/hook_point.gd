class_name HookPoint
extends Targetable
## A place the spring arm can hook (ItemTargeting picks among them while the equipped item is
## a hook): on a HookTarget prop, or found on a face painted Hookshot while the picker is open
## (`scanned`: made and freed by ItemTargeting). `normal`: the surface's, out of it.

var normal := Vector3.UP
var scanned := false
## A prop's own node: its +Z is the surface normal (moves and turns with it).
var normal_source: Node3D


func _init() -> void:
	kind = Kind.POI
	hostile = false
	label = "Hook"


## Distances from the point itself (not a parent's origin: a scanned point's parent is a holder).
func origin() -> Vector3:
	return global_position


## Out of the surface it's on.
func surface_normal() -> Vector3:
	return normal_source.global_basis.z.normalized() if normal_source and is_instance_valid(normal_source) else normal
