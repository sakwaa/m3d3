class_name PixelPosture
extends SkeletonModifier3D
## A standing posture laid over whatever the animation poses (pixel-art characters - a
## stiff, dead-upright body read as a post side-on): the legs slanting back from the hips
## (the feet behind them), the body tipped forward from the waist up, the neck and head
## straightening out of it so the face is level.
## Each tilt is about the model's own left-right axis (not a bone's: an animation that turns
## the hips - a battle stance - would turn a bone's axis with it), scaled by `strength`.

## How much of the posture (0 none, 1 the standing reference).
@export_range(0.0, 2.0, 0.05) var strength := 1.0
## The arms brought in towards the body (degrees about the model's forward axis): the model's
## hang 18 degrees out - at pixel-art size a thin arm apart from the body broke into specks.
@export_range(0.0, 30.0, 0.5) var arm_tuck := 16.0

## Bone -> degrees about the model's left-right axis (+: its top tips back, away from the
## facing; the model faces -Z). Applied down the hierarchy, each on top of its parent's.
const TILTS := [
	["thigh_L", -7.0],
	["thigh_R", -7.0],
	["spine", -8.0],
	["chest", -3.0],
	["neck", 6.0],
	["head", 5.0],
]
## Bones held at the orientation the animation gave them.
const HELD := []


## The animation's own pose of each bone this touches, and what it last set them to: the
## animation doesn't rewrite a pose every frame (stepped at 24 fps in pixel rooms), so a pose
## still equal to this modifier's output is its base again - else the tilts piled up frame on
## frame until the next step snapped them back (the body wobbled, shimmering at its edges).
var _base := {}
var _out := {}


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	var touched: Array[int] = []
	for bn: String in ["upper_arm_L", "upper_arm_R"] + TILTS.map(func(t): return t[0]):
		var bi := skel.find_bone(bn)
		if bi < 0:
			continue
		touched.append(bi)
		var q := skel.get_bone_pose_rotation(bi)
		if _out.has(bi) and q.is_equal_approx(_out[bi]):
			skel.set_bone_pose_rotation(bi, _base[bi])
		else:
			_base[bi] = q
	_apply(skel)
	for bi in touched:
		_out[bi] = skel.get_bone_pose_rotation(bi)


func _apply(skel: Skeleton3D) -> void:
	for side: Array in [["upper_arm_L", 1.0], ["upper_arm_R", -1.0]]:
		var ai := skel.find_bone(side[0])
		if ai < 0 or arm_tuck <= 0.0:
			continue
		var ap := _global_basis(skel, skel.get_bone_parent(ai))
		var tuck := Basis(Vector3.BACK, deg_to_rad(arm_tuck * float(side[1])))
		skel.set_bone_pose_rotation(ai, (ap.inverse() * tuck * ap * Basis(skel.get_bone_pose_rotation(ai))).orthonormalized().get_rotation_quaternion())
	if strength <= 0.0:
		return
	# (the legs' orientation in model space before the pelvis moves)
	var held := {}
	for bn: String in HELD:
		var bi := skel.find_bone(bn)
		if bi >= 0:
			held[bi] = _global_basis(skel, bi)
	for t: Array in TILTS:
		var bi := skel.find_bone(t[0])
		if bi < 0:
			continue
		var parent := _global_basis(skel, skel.get_bone_parent(bi))
		var local := Basis(skel.get_bone_pose_rotation(bi))
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(float(t[1]) * strength))
		# (L' = P^-1 * R * P * L: the bone turned about the model's axis, in its parent's frame)
		var turned := parent.inverse() * tilt * parent * local
		skel.set_bone_pose_rotation(bi, turned.orthonormalized().get_rotation_quaternion())
	for bi: int in held:
		var parent := _global_basis(skel, skel.get_bone_parent(bi))
		skel.set_bone_pose_rotation(bi, (parent.inverse() * held[bi]).orthonormalized().get_rotation_quaternion())


## A bone's orientation in the skeleton's space from the current poses (rotations only; -1:
## the skeleton's own frame).
static func _global_basis(skel: Skeleton3D, bi: int) -> Basis:
	var b := Basis.IDENTITY
	while bi >= 0:
		b = Basis(skel.get_bone_pose_rotation(bi)) * b
		bi = skel.get_bone_parent(bi)
	return b
