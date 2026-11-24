@tool
class_name NoClimbZone
extends Node3D
## A box where the player can't climb up ledges from the ground (OoT's ledge climbs: the hop,
## the climb ups, the jump up to hang - LocoGround._try_ledge_climb): a ledge whose top edge
## lies inside is left alone, so a low wall or a tier's lip there can't be climbed. With
## `ledges` it also can't be caught or hung from at all (from the air, a climb or a leap), as
## painting its faces No ledge grab would. For places paint can't reach (tile terrain cliffs)
## or a whole stretch at once. Centred on the node, `size` across; seen only in the editor.
## Placed from the level tools' Props menu (or as a prop brush of kind NoClimb).

const GROUP := &"no_climb_zone"

@export var size := Vector3(4.0, 3.0, 4.0):
	set(v):
		size = v.max(Vector3(0.1, 0.1, 0.1))
		_show()
## Also no catching or hanging from ledges in here (not only no climbing up from the ground).
@export var ledges := false:
	set(v):
		ledges = v
		_show()

var _box: MeshInstance3D


func _enter_tree() -> void:
	add_to_group(GROUP)
	_show()


## Whether `p` (world) lies in a zone (`ledge_grab`: only zones that also stop ledge grabs).
static func blocks(tree: SceneTree, p: Vector3, ledge_grab := false) -> bool:
	if tree == null:
		return false
	for z in tree.get_nodes_in_group(GROUP):
		var zone := z as NoClimbZone
		if zone == null or (ledge_grab and not zone.ledges):
			continue
		var local := zone.global_transform.affine_inverse() * p
		var h := zone.size * 0.5
		if absf(local.x) <= h.x and absf(local.y) <= h.y and absf(local.z) <= h.z:
			return true
	return false


func prop_bounds() -> AABB:
	return AABB(-size * 0.5, size)


## The editor's see-through box (orange; red when it stops ledge grabs too).
func _show() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	if _box == null:
		_box = MeshInstance3D.new()
		add_child(_box, false, INTERNAL_MODE_BACK)
	var m := BoxMesh.new()
	m.size = size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.9, 0.15, 0.1, 0.22) if ledges else Color(1.0, 0.55, 0.1, 0.2)
	mat.no_depth_test = false
	m.material = mat
	_box.mesh = m
	_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
