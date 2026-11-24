@tool
class_name UndergroundZone
extends Node3D
## Where a pixel-art room's underground is (LevelData.pixel_underground: the cut and switch
## heights): the player inside any of these boxes counts as underground, and everything above
## the cut dissolves away. The room adds each box to LevelData.pixel_underground_boxes
## (PixelRoom); with none of them and no boxes there, anywhere below the switch height counts.
## Centred on the node, `size` across (turned with the brush: its bounds); seen only in the
## editor (blue). Placed from the level tools' Props menu (Underground).

@export var size := Vector3(6.0, 4.0, 6.0):
	set(v):
		size = v.max(Vector3(0.1, 0.1, 0.1))
		_show()

var _box: MeshInstance3D


func _enter_tree() -> void:
	_show()


## The box in level space for a prop brush of this kind.
static func level_box(b: LevelBrush) -> AABB:
	var s: Vector3 = b.prop.settings.get("size", Vector3(6.0, 4.0, 6.0))
	return b.transform * AABB(-s * 0.5, s)


func prop_bounds() -> AABB:
	return AABB(-size * 0.5, size)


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
	mat.albedo_color = Color(0.2, 0.45, 1.0, 0.18)
	m.material = mat
	_box.mesh = m
	_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
