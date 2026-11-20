@tool
class_name FloorSwitch
extends Node3D
## A pressure plate (a machine part prop): a stone slab set flush in the floor that sinks
## while something heavy rests on it - a push block standing square on it (Sokoban: the block
## has to stay there), and the player too when `by_player` (a door held open only while you
## stand on it) - and writes 1 to `output` while it's down, 0 when it rises (MachineBus: a
## gate, a door on the same channel opens). Flush with the floor: blocks slide on and off it
## like any floor (it adds no collision - the ground under it carries them).
## Origin: on the floor, the plate's middle.

@export var output := &""
## The plate's footprint (metres; a push block's by default).
@export var size := Vector2(2.4, 2.4):
	set(v):
		size = v
		_rebuild()
## How far a block's middle may be off the plate's (metres) and still press it.
@export_range(0.0, 1.5, 0.05, "suffix:m") var tolerance := 0.4
## The player pressing it too (standing on it).
@export var by_player := false
## How far it sinks when pressed (looks only).
@export_range(0.0, 0.2, 0.01, "suffix:m") var sink := 0.05
@export var texture: Texture2D = preload("res://textures/rock/granite_1.res"):
	set(v):
		texture = v
		_rebuild()
@export var color := Color(0.62, 0.6, 0.56):
	set(v):
		color = v
		_rebuild()
## The plate's colour while pressed (a lit rune, a lighter stone).
@export var pressed_color := Color(0.85, 0.78, 0.5):
	set(v):
		pressed_color = v
		_rebuild()

## Pressed now.
var pressed := false
var _plate: MeshInstance3D
var _rim: MeshInstance3D
var _lift := 0.0  # 0 up .. 1 down (eased)


func _ready() -> void:
	_rebuild()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or _plate == null:
		return
	var now := _weighed()
	if now != pressed:
		pressed = now
		Sfx.play(&"block_bound" if pressed else &"block_slide", global_position, 1.3 if pressed else 1.5, -6.0)
		_paint()
	_lift = move_toward(_lift, 1.0 if pressed else 0.0, delta * 6.0)
	_plate.position.y = -0.02 - sink * _lift  # (its top 2 cm proud of the floor, sinking below it)
	MachineBus.set_value(output, 1.0 if pressed else 0.0)


## Something on it: a resting push block square on the plate, or the player when by_player.
func _weighed() -> bool:
	var inv := global_transform.affine_inverse()
	for n in get_tree().get_nodes_in_group(PushBlock.GROUP):
		var b := n as PushBlock
		if b == null or b.state == PushBlock.FALL:
			continue
		var l := inv * b.pos
		if absf(l.y) < 0.3 and absf(l.x) <= tolerance and absf(l.z) <= tolerance:
			return true
	if by_player:
		for p in get_tree().get_nodes_in_group(&"player"):
			var l := inv * (p as Node3D).global_position
			if absf(l.y) < 0.4 and absf(l.x) <= size.x * 0.5 and absf(l.z) <= size.y * 0.5:
				return true
	return false


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for c in [_plate, _rim]:
		if c:
			c.queue_free()
	# the plate: a slab sunk to its top at the floor (no collision: the floor carries things)
	_plate = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x - 0.16, 0.08, size.y - 0.16)
	_plate.mesh = bm
	_plate.position.y = -0.02
	add_child(_plate, false, INTERNAL_MODE_BACK)
	# a dark rim round it (the gap it sinks into)
	_rim = MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(size.x, 0.04, size.y)
	_rim.mesh = rm
	_rim.position.y = -0.01
	_rim.material_override = N64Materials.textured(color * 0.45, texture)
	add_child(_rim, false, INTERNAL_MODE_BACK)
	_paint()


func _paint() -> void:
	if _plate:
		_plate.material_override = N64Materials.textured(pressed_color if pressed else color, texture)


func prop_bounds() -> AABB:
	return AABB(Vector3(-size.x * 0.5, -0.1, -size.y * 0.5), Vector3(size.x, 0.12, size.y))
