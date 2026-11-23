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
##   Run weight (a run cycle tutorial built on Richard Williams' run pages): the hips down at
##   the stance's middle (squash), up in the air (stretch), held at both and quick between - the
##   clip had them backwards (highest on the planted foot, so the feet never seemed to land);
##   the hips shifted out over the planted foot and back to the middle by the next contact, the
##   torso in over it, the head tilted away from it (stepping on the right, the head goes left);
##   the planted foot held on the floor (two-bone IK) under the moved hips.
## Rotations are about the model's own axes (the model faces -Z), each on top of its parent's.

var actor: Actor
## Seconds to blend a skid in / out.
const SKID_IN := 0.08
const SKID_OUT := 0.22
## The turn's weight follows Actor's bank through this smoothing (per second).
const TURN_SMOOTH := 8.0

var _skid := 0.0
var _turn := 0.0
## Held poses (actor metas, 0..1, smoothed here in real time): "pose_crouch" (knees bent, hips
## down - aiming, clinging to a wall), "pose_land" (a landing's give, set to 1 and decaying),
## "pose_arm_up" (the right arm up over the head - holding the spring arm's claw).
var _crouch := 0.0
var _arm_up := 0.0
var _land := 0.0
## "pose_aim" (0..1) / "pose_aim_at" (world): the right arm pointed straight at a point - the
## spring arm's target while picking, out, reeling and holding on.
var _aim := {"R": 0.0, "L": 0.0}
var _aim_at := {"R": Vector3.ZERO, "L": Vector3.ZERO}
## "pose_fly" (0..1): flying arm first - the legs trailing, together, knees a little bent.
var _fly := 0.0
## "pose_wall" (0..1): hung on a wall by the claw, back to it (a reference clawshot cling):
## knees drawn up and splayed out from the wall, the feet folded back to it.
var _wall := 0.0
var _base_pos := Vector3.ZERO
var _out_pos := Vector3.INF
## Run weight: the clip it rides on, where each foot lands (fraction of the cycle) and how long
## it stays down (measured from the clip: the ankle at the floor 0.0 - 0.27, 0.5 - 0.77).
const RUN_CLIP := &"Run"
const RUN_CONTACT := {"L": 0.0, "R": 0.5}
const RUN_STANCE := 0.27
const RUN_BOB := 0.055     # hips, m each way: down mid-stance, up mid-air
const RUN_DOWN_AT := 0.27  # (of the step - contact to contact: lowest just after landing)
const RUN_SHIFT := 0.05    # hips out over the planted foot (m)
const RUN_LEAN := 7.0      # torso in over it (deg)
const RUN_HEAD := 16.0     # head away from it (deg, on top of the torso's: ~9 deg in the world)
const RUN_FADE := 10.0     # weight in / out (per second)
var _run := 0.0
var _run_mean := NAN       # the clip's own mean hips height (its bob taken out)
var _ankle_flat := NAN
const CROUCH_DEG := 38.0
const CROUCH_DROP := 0.17
const POSE_SMOOTH := 14.0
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
	var hb := skel.find_bone(&"hips")
	if hb >= 0:
		var hp := skel.get_bone_pose_position(hb)
		if not hp.is_equal_approx(_out_pos):
			_base_pos = hp
		else:
			skel.set_bone_pose_position(hb, _base_pos)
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
	# held poses
	var real := delta / maxf(Engine.time_scale, 0.01)
	var k := clampf(POSE_SMOOTH * real, 0.0, 1.0)
	# ("pose_snap": the held poses jump to their targets this frame - snapping into a pose)
	var snap := bool(actor.get_meta(&"pose_snap", false))
	if snap:
		actor.set_meta(&"pose_snap", false)
		k = 1.0
	_crouch = lerpf(_crouch, float(actor.get_meta(&"pose_crouch", 0.0)), k)
	_arm_up = lerpf(_arm_up, float(actor.get_meta(&"pose_arm_up", 0.0)), k)
	var land_in := float(actor.get_meta(&"pose_land", 0.0))
	if land_in > 0.0:
		_land = maxf(_land, land_in)
		actor.set_meta(&"pose_land", 0.0)
	_land = move_toward(_land, 0.0, real / 0.28)
	var cw := clampf(_crouch + _land * (1.0 - _land) * 4.0 * 0.8, 0.0, 1.2)  # (the land: a quick dip and back)
	if cw > 0.001:
		_apply_crouch(skel, cw)
	if _arm_up > 0.001:
		_apply_arm_up(skel, _arm_up)
	_fly = lerpf(_fly, float(actor.get_meta(&"pose_fly", 0.0)), k)
	if _fly > 0.001:
		for t in [["thigh_L", -18.0], ["thigh_R", -24.0], ["shin_L", -30.0], ["shin_R", -42.0], ["spine", 6.0]]:
			_add(skel, t[0], Vector3.RIGHT, float(t[1]) * _fly)
	var run := _run_weight(skel, delta, sk)
	_wall = lerpf(_wall, float(actor.get_meta(&"pose_wall", 0.0)), k)
	if _wall > 0.001:
		for t in [["thigh_L", Vector3.RIGHT, 72.0], ["thigh_R", Vector3.RIGHT, 64.0], ["thigh_L", Vector3.BACK, 24.0], ["thigh_R", Vector3.BACK, -24.0], ["shin_L", Vector3.RIGHT, -104.0], ["shin_R", Vector3.RIGHT, -96.0], ["spine", Vector3.RIGHT, -8.0], ["head", Vector3.RIGHT, 6.0]]:
			_add(skel, t[0], t[1], float(t[2]) * _wall)
	# arms aimed (pose_aim_R / _L, "pose_aim" the right too: the picker); the free one out a
	# little for balance while the other holds or aims
	for side in ["R", "L"]:
		var w := float(actor.get_meta(StringName("pose_aim_" + side), 0.0))
		if side == "R":
			w = maxf(w, float(actor.get_meta(&"pose_aim", 0.0)))
		_aim[side] = lerpf(_aim[side], w, k)
		var key := StringName("pose_aim_%s_at" % side)
		if actor.has_meta(key) and float(actor.get_meta(StringName("pose_aim_" + side), 0.0)) > 0.0:
			_aim_at[side] = actor.get_meta(key)
		elif side == "R" and actor.has_meta(&"pose_aim_at") and float(actor.get_meta(&"pose_aim", 0.0)) > 0.0:
			_aim_at[side] = actor.get_meta(&"pose_aim_at")
	for side in ["R", "L"]:
		var other := "L" if side == "R" else "R"
		if _aim[side] > 0.001:
			_aim_arm(skel, _aim_at[side], _aim[side], side)
		elif _aim[other] > 0.3 and float(actor.get_meta(&"pose_free_out", 1.0)) > 0.0:
			_add(skel, "upper_arm_" + side, Vector3.BACK, (28.0 if side == "L" else -28.0) * _aim[other])
	# the hips' height: the animation's own (restored above) less the drops, plus the run's
	if hb >= 0:
		var drop := SKID_DROP * sk + CROUCH_DROP * cw
		skel.set_bone_pose_position(hb, _base_pos + Vector3.DOWN * drop + run.hips)
		_out_pos = skel.get_bone_pose_position(hb)
	# (the planted foot back on the floor under the moved hips)
	if run.plant > 0.001:
		_leg_ik(skel, run.side, run.ankle, run.plant)
	for bi in touched:
		_out[bi] = skel.get_bone_pose_rotation(bi)


## The run's weight (see the top): rolls the torso / head here; returns the hips' offset and the
## planted foot to hold on the floor {hips, side, ankle (skeleton space), plant (0..1)}.
func _run_weight(skel: Skeleton3D, delta: float, sk: float) -> Dictionary:
	var res := {"hips": Vector3.ZERO, "side": "L", "ankle": Vector3.ZERO, "plant": 0.0}
	var ap: AnimationPlayer = actor._anim
	var on := ap != null and ap.current_animation == RUN_CLIP and actor.is_on_floor()
	_run = move_toward(_run, 1.0 if on else 0.0, RUN_FADE * delta)
	var w := _run * (1.0 - sk)
	if w < 0.001 or ap == null or not ap.has_animation(RUN_CLIP):
		return res
	var anim := ap.get_animation(RUN_CLIP)
	if is_nan(_run_mean):
		_run_mean = _clip_mean_hips(anim)
	if is_nan(_ankle_flat):
		var fb := skel.find_bone(&"foot_L")
		_ankle_flat = skel.get_bone_global_rest(fb).origin.y if fb >= 0 else 0.076
	var ph := fposmod(ap.current_animation_position / maxf(anim.length, 1e-3), 1.0)
	# the step under way: the foot that landed last, and how far through (contact to contact)
	var side := "L" if fposmod(ph - RUN_CONTACT["L"], 1.0) < 0.5 else "R"
	var u := fposmod(ph - RUN_CONTACT[side], 1.0) * 2.0
	var sgn := 1.0 if side == "R" else -1.0  # (the model's right is +x)
	# up / down: lowest RUN_DOWN_AT into the step, highest half a step on; held at both ends
	var c := cos(TAU * (u - RUN_DOWN_AT))
	var bob := -RUN_BOB * signf(c) * pow(absf(c), 0.6)
	if not is_nan(_run_mean):
		bob += _run_mean - _base_pos.y  # (the clip's own bob out)
	# out over the planted foot, back in the middle by the next landing
	var over := sin(PI * pow(clampf(u, 0.0, 1.0), 0.75))
	res.hips = Vector3(sgn * RUN_SHIFT * over, bob, 0.0) * w
	_add(skel, "spine", Vector3.BACK, -sgn * RUN_LEAN * over * w)
	_add(skel, "head", Vector3.BACK, sgn * RUN_HEAD * over * w)
	# the planted foot (eased on at the landing, off at the push): where the clip has it, on the floor
	var stance := RUN_STANCE * 2.0  # (of the step)
	var plant := clampf(u / 0.06, 0.0, 1.0) * clampf((stance + 0.04 - u) / 0.1, 0.0, 1.0)
	var fb2 := skel.find_bone("foot_" + side)
	if fb2 >= 0 and plant > 0.0:
		var a := skel.get_bone_global_pose(fb2).origin
		# (flat on the floor, the heel lifting into the push-off: rolling up onto the toes)
		a.y = _ankle_flat + maxf(u - 0.3, 0.0) * 0.3
		res.side = side
		res.ankle = a
		res.plant = plant * w
	return res


## The clip's mean hips height (its hips position track, sampled).
static func _clip_mean_hips(anim: Animation) -> float:
	for i in anim.get_track_count():
		if anim.track_get_type(i) == Animation.TYPE_POSITION_3D and String(anim.track_get_path(i)).ends_with("hips"):
			var sum := 0.0
			for k in 32:
				sum += anim.position_track_interpolate(i, anim.length * k / 32.0).y
			return sum / 32.0
	return NAN


## Two-bone IK: thigh_<side> / shin_<side> turned so the ankle (foot_<side>) reaches `target`
## (skeleton space), weight `w`: the knee placed in its current bend's plane, the thigh aimed at
## it, the shin at the target. (The bones are scaled - the pixel build: torso narrowed, legs
## longer - so each aim is worked out in the parent's full frame, and it's repeated: lengths shift as it turns)
func _leg_ik(skel: Skeleton3D, side: String, target: Vector3, w: float) -> void:
	var ti := skel.find_bone("thigh_" + side)
	var si := skel.find_bone("shin_" + side)
	var fi := skel.find_bone("foot_" + side)
	if ti < 0 or si < 0 or fi < 0:
		return
	var T := skel.get_bone_global_pose(fi).origin.lerp(target, w)
	for it in 4:
		var A := skel.get_bone_global_pose(ti).origin
		var B := skel.get_bone_global_pose(si).origin
		var C := skel.get_bone_global_pose(fi).origin
		var l1 := (B - A).length()
		var l2 := (C - B).length()
		var to := T - A
		if l1 < 1e-4 or l2 < 1e-4 or to.length() < 1e-4:
			return
		var dir := to.normalized()
		var d := clampf(to.length(), absf(l1 - l2) + 1e-3, l1 + l2 - 1e-3)
		var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
		var h := sqrt(maxf(l1 * l1 - along * along, 0.0))
		var pole := (B - A) - dir * (B - A).dot(dir)
		pole = pole.normalized() if pole.length() > 1e-4 else Vector3.FORWARD  # (knee ahead: -z)
		var K := A + dir * along + pole * h
		_aim_bone(skel, ti, B - A, K - A)
		B = skel.get_bone_global_pose(si).origin
		C = skel.get_bone_global_pose(fi).origin
		_aim_bone(skel, si, C - B, T - B)


## Bone `bi` turned so its direction `from` (skeleton space) points along `to`: worked out in
## its parent's full frame (scale too), so it lands exactly.
func _aim_bone(skel: Skeleton3D, bi: int, from: Vector3, to: Vector3) -> void:
	var pi := skel.get_bone_parent(bi)
	var P := skel.get_bone_global_pose(pi).basis if pi >= 0 else Basis.IDENTITY
	var inv := P.inverse()
	var a := (inv * from).normalized()
	var b := (inv * to).normalized()
	if a.length() < 0.5 or b.length() < 0.5 or a.dot(b) > 0.999999:
		return
	skel.set_bone_pose_rotation(bi, (Quaternion(a, b) * skel.get_bone_pose_rotation(bi)).normalized())


## A bone turned by `q` in model space (on top of its parent's).
func _rot_bone(skel: Skeleton3D, bi: int, q: Quaternion) -> void:
	var parent := _global_basis(skel, skel.get_bone_parent(bi))
	var local := Basis(skel.get_bone_pose_rotation(bi))
	var posed := parent.inverse() * Basis(q) * parent * local
	skel.set_bone_pose_rotation(bi, posed.orthonormalized().get_rotation_quaternion())


## Knees bent, hips down (the drop applied above), the body over the feet.
func _apply_crouch(skel: Skeleton3D, w: float) -> void:
	for t in [["thigh_L", CROUCH_DEG], ["thigh_R", CROUCH_DEG], ["shin_L", -CROUCH_DEG * 2.0], ["shin_R", -CROUCH_DEG * 2.0], ["spine", -10.0], ["head", 6.0]]:
		_add(skel, t[0], Vector3.RIGHT, float(t[1]) * w)


## The right arm up over the head (and the left out a little: balance).
func _apply_arm_up(skel: Skeleton3D, w: float) -> void:
	_add(skel, "upper_arm_R", Vector3.RIGHT, 165.0 * w)
	_add(skel, "upper_arm_L", Vector3.BACK, 25.0 * w)


## The right upper arm, then the forearm, turned (in model space) so each points at `at`
## (world): the arm straight out at it, weight `w`.
func _aim_arm(skel: Skeleton3D, at: Vector3, w: float, side := "R") -> void:
	var to := skel.global_transform.affine_inverse() * at
	for pair in [["upper_arm_" + side, "forearm_" + side], ["forearm_" + side, "hand_" + side]]:
		var bi := skel.find_bone(pair[0])
		var ci := skel.find_bone(pair[1])
		if bi < 0 or ci < 0:
			return
		var a := skel.get_bone_global_pose(bi).origin
		var b := skel.get_bone_global_pose(ci).origin
		if (b - a).length() < 1e-4 or (to - a).length() < 1e-3:
			return
		var d0 := (b - a).normalized()
		var d1 := (to - a).normalized()
		var q: Quaternion
		if d0.dot(d1) < -0.6:
			# (near opposite - an arm hanging down, a claw straight overhead: the arc between them
			# is undefined, and came back as no turn at all) raised through the front
			var m := Vector3(0.0, 0.0, -1.0)
			if absf(m.dot(d0)) > 0.9:
				m = Vector3.RIGHT
			q = Quaternion(m, d1) * Quaternion(d0, m)
		else:
			q = Quaternion(d0, d1)
		q = Quaternion.IDENTITY.slerp(q, w)
		var parent := _global_basis(skel, skel.get_bone_parent(bi))
		var local := Basis(skel.get_bone_pose_rotation(bi))
		var posed := parent.inverse() * Basis(q) * parent * local
		skel.set_bone_pose_rotation(bi, posed.orthonormalized().get_rotation_quaternion())


func _add(skel: Skeleton3D, bone: String, axis: Vector3, deg: float) -> void:
	var bi := skel.find_bone(bone)
	if bi < 0:
		return
	var parent := _global_basis(skel, skel.get_bone_parent(bi))
	var local := Basis(skel.get_bone_pose_rotation(bi))
	var posed := parent.inverse() * Basis(axis, deg_to_rad(deg)) * parent * local
	skel.set_bone_pose_rotation(bi, posed.orthonormalized().get_rotation_quaternion())


const BONES := ["spine", "chest", "neck", "head", "thigh_L", "thigh_R", "shin_L", "shin_R", "upper_arm_L", "upper_arm_R", "forearm_R", "hand_R", "forearm_L", "hand_L"]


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
