@tool
class_name Rotor
extends Node3D
## Turns part of a pixel room (a prop): a windmill's sails, a wheel. The parts are the room's own
## brushes - drawn by the room in its look - each built tilted (not only turned about up), so
## PixelRoom gives it a mesh of its own ("Brush<n>") instead of merging it; the rotor takes every
## such mesh whose middle lies within `radius` of its origin and turns them about its local Z
## (the axle) at `rpm`. Static brushes, moved only when drawn: collision and the baked light
## stay where they were built (sails are drawn-only).
## Origin: the hub's middle; the axle along local Z.

@export_range(0.5, 20.0, 0.1, "suffix:m") var radius := 4.0
## Turns a minute (positive: clockwise seen from +Z, looking down the axle).
@export_range(-60.0, 60.0, 0.1) var rpm := 6.0
## Steps a second it's drawn at (0: every frame) - pixel art's held frames.
@export_range(0.0, 60.0, 1.0) var steps := 12.0

var _parts: Array[MeshInstance3D] = []
var _rest: Array[Transform3D] = []
var _angle := 0.0
var _look_for := 0.0
var _shown := -1.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _parts.is_empty():
		# (the room builds its meshes once the level is up: look again every half second)
		_look_for -= delta
		if _look_for <= 0.0:
			_look_for = 0.5
			_find()
		return
	_angle = wrapf(_angle - rpm * TAU / 60.0 * delta, 0.0, TAU)
	var a := _angle
	if steps > 0.0:
		var step := TAU * absf(rpm) / 60.0 / steps  # (the angle one held frame covers)
		a = floorf(_angle / step) * step if step > 0.0 else _angle
	if is_equal_approx(a, _shown):
		return
	_shown = a
	var hub := global_transform
	var spin := hub * Transform3D(Basis(Vector3(0, 0, 1), a), Vector3.ZERO) * hub.affine_inverse()
	for i in _parts.size():
		if is_instance_valid(_parts[i]):
			_parts[i].global_transform = spin * _rest[i]


## The room's own-mesh parts round the hub.
func _find() -> void:
	var room := _room()
	if room == null:
		return
	var c := global_position
	for ch in room.get_children(true):
		var m := ch as MeshInstance3D
		if m == null or m.mesh == null or not String(m.name).begins_with("Brush"):
			continue
		var bb := m.global_transform * m.get_aabb()
		if bb.get_center().distance_to(c) <= radius:
			_parts.append(m)
			_rest.append(m.global_transform)
			# (a moving room part: in the mover sun's shadow map - its sails' shadow turns with them)
			m.layers |= PixelRoomView.MOVER_LAYER
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _room() -> Node:
	var n: Node = get_parent()
	while n:
		for ch in n.get_children(true):  # (LevelRoot keeps its room as an internal child)
			if ch is PixelRoomView:
				return ch
		n = n.get_parent()
	return null
