class_name MotionPose
extends SkeletonModifier3D
## Skids and turns laid over the run animation (a child of the actor's Skeleton3D; weights from
## Actor._ground_feel): the animation keeps running underneath, these poses blended on top by
## how hard the actor is skidding or turning.
##   Skid (a sharp reversal): low and reclined, the front leg out ahead, the back knee under,
##   the front arm up (SKID: read from a reference skid) - the legs eased towards that pose over the running
##   ones (an additive brace on a mid-stride leg read as a stumble), the rest added.
##   Turn: the chest and head twist into the turn and lean in past the body's bank, the outside
##   arm swings out.
## Rotations are about the model's own axes (the model faces -Z), each on top of its parent's.

var actor: Actor
## Seconds to blend a skid in / out.
const SKID_IN := 0.08
const SKID_OUT := 0.22
## The turn's weight follows Actor's bank through this smoothing (per second).
const TURN_SMOOTH := 8.0

var _skid := 0.0
var _turn := 0.0
var _base := {}
var _out := {}


func _init(p_actor: Actor = null) -> void:
	actor = p_actor
	name = "MotionPose"


func _process_modification_with_delta(delta: float) -> void:
	var skel := get_skeleton()
	if skel == null or actor == null:
		return
	var want := 1.0 if actor.get(&"_skidding") else 0.0
	_skid = move_toward(_skid, want, delta / (SKID_IN if want > _skid else SKID_OUT))
	var turn_want := float(actor.get(&"_turn_roll")) / maxf(Actor.TURN_ROLL, 1e-4)  # (-1 .. 1)
	_turn = lerpf(_turn, turn_want, clampf(TURN_SMOOTH * delta, 0.0, 1.0))
	var turn := _turn
	# (eased in and out - smoothstep - not a straight ramp: no visible start or stop)
	var sk := _skid * _skid * (3.0 - 2.0 * _skid)
	# (the animation's own pose where it hasn't moved since this last wrote: stepped at 24 fps)
	var touched: Array[int] = []
	for bn: String in BONES:
		var bi := skel.find_bone(bn)
		if bi < 0:
			continue
		touched.append(bi)
		var q := skel.get_bone_pose_rotation(bi)
		if _out.has(bi) and q.is_equal_approx(_out[bi]):
			skel.set_bone_pose_rotation(bi, _base[bi])
		else:
			_base[bi] = q
	if sk > 0.001:
		_apply_skid(skel, sk)
	if absf(turn) > 0.02:
		_apply_turn(skel, turn)
	for bi in touched:
		_out[bi] = skel.get_bone_pose_rotation(bi)
	if sk > 0.001:
		var hb := skel.find_bone(&"hips")
		if hb >= 0:
			var h := skel.get_bone_pose_position(hb)
			skel.set_bone_pose_position(hb, h + Vector3.DOWN * SKID_DROP * sk)


const BONES := ["spine", "chest", "neck", "head", "thigh_L", "thigh_R", "shin_L", "shin_R", "upper_arm_L", "upper_arm_R"]


## [bone, model axis, degrees, eased (towards: legs) or added] - read from a reference skid
## (a third-person platformer's turn-around slide, 24 fps: ~8 frames low in a dust trail):
## the hips right down, the torso reclined well back, the front leg shot out nearly flat ahead,
## the back knee folded under, the front arm up and forward, the back one down behind.
const SKID := [
	["spine", Vector3.RIGHT, 24.0, false],     # (top tips back: reclined)
	["chest", Vector3.RIGHT, 10.0, false],
	["neck", Vector3.RIGHT, -18.0, false],     # (the head kept up, looking ahead)
	["head", Vector3.RIGHT, -12.0, false],
	["thigh_L", Vector3.RIGHT, 58.0, true],    # (the front leg out ahead, near flat)
	["shin_L", Vector3.RIGHT, 4.0, true],
	["thigh_R", Vector3.RIGHT, -6.0, true],    # (the back knee folded under)
	["shin_R", Vector3.RIGHT, -78.0, true],
	["upper_arm_L", Vector3.RIGHT, 70.0, false],  # (the front arm up and forward)
	["upper_arm_R", Vector3.RIGHT, -35.0, false], # (the back arm down behind)
]
## How far the hips drop in the full skid (m: the legs' new shape still reaches the ground).
const SKID_DROP := 0.22


func _apply_skid(skel: Skeleton3D, w: float) -> void:
	for t: Array in SKID:
		var bi := skel.find_bone(t[0])
		if bi < 0:
			continue
		var parent := _global_basis(skel, skel.get_bone_parent(bi))
		var local := Basis(skel.get_bone_pose_rotation(bi))
		var r := Basis(t[1], deg_to_rad(float(t[2])))
		var posed: Basis
		if t[3]:
			# (eased towards the brace pose: the bone's rest in model space, turned)
			var rest_model := parent * Basis(skel.get_bone_rest(bi).basis.get_rotation_quaternion())
			var target := parent.inverse() * r * rest_model
			posed = Basis(local.get_rotation_quaternion().slerp(target.get_rotation_quaternion(), w))
		else:
			posed = parent.inverse() * Basis(t[1], deg_to_rad(float(t[2]) * w)) * parent * local
		skel.set_bone_pose_rotation(bi, posed.orthonormalized().get_rotation_quaternion())


func _apply_turn(skel: Skeleton3D, t: float) -> void:
	# (t > 0: turning to the model's left - the roll sign Actor gives the body)
	var parts := [
		["chest", Vector3.UP, 9.0], ["head", Vector3.UP, 14.0],        # (twist into the turn)
		["spine", Vector3.BACK, -5.0], ["neck", Vector3.BACK, -4.0],   # (lean in past the bank)
	]
	for p: Array in parts:
		var bi := skel.find_bone(p[0])
		if bi < 0:
			continue
		var parent := _global_basis(skel, skel.get_bone_parent(bi))
		var local := Basis(skel.get_bone_pose_rotation(bi))
		var posed := parent.inverse() * Basis(p[1], deg_to_rad(float(p[2]) * t)) * parent * local
		skel.set_bone_pose_rotation(bi, posed.orthonormalized().get_rotation_quaternion())
	# the outside arm swings out
	var arm := "upper_arm_R" if t > 0.0 else "upper_arm_L"
	var ai := skel.find_bone(arm)
	if ai >= 0:
		var parent := _global_basis(skel, skel.get_bone_parent(ai))
		var local := Basis(skel.get_bone_pose_rotation(ai))
		var out := -22.0 if t > 0.0 else 22.0
		var posed := parent.inverse() * Basis(Vector3.BACK, deg_to_rad(out * absf(t))) * parent * local
		skel.set_bone_pose_rotation(ai, posed.orthonormalized().get_rotation_quaternion())


static func _global_basis(skel: Skeleton3D, bi: int) -> Basis:
	var b := Basis.IDENTITY
	while bi >= 0:
		b = Basis(skel.get_bone_pose_rotation(bi)) * b
		bi = skel.get_bone_parent(bi)
	return b
