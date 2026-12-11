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
##   Air (a vertical jump tutorial: stand, squat, up with the legs straight off the ground, the
##   legs straightened again to meet it, a chicken squat landing, overlap down the spine): the
##   Jump / Fall clips replaced by poses picked from how it's really moving - pushing off
##   (straight up from a stand, a leap from a run: the planted leg pushing, the swinging one
##   leading), tucked rising to the top, the Fall the descent's second half: the leading leg
##   reaching down, arms up and out; straightened just before the ground (a ray); landing, a
##   squash and an uneven arm flap by how hard (less running on), the run / walk picked up from
##   the leading foot's contact so the stride carries on. Spine, neck, head follow a little late.
##   Reaching for a hold coming up (wall or ledge): both arms out at it before the catch.
##   Long falls flail: arms windmilling, legs pedalling, head down - back to the reach to land.
##   Walk (a walk cycle tutorial built on Richard Williams' walk: contact, down, passing, up), by
##   Actor.gait (1 the run .. 0 the walk), over the same run clip so the two blend on the stick:
##   both feet placed by IK - each down 62% of the cycle (both down after each contact, no
##   flight), swept back under the body at its speed, heel striking toes-up, rolling onto the
##   toes into the push, a quick swing that reaches the front early and settles; the hips
##   lowest at the down just after contact, highest just after passing, shifted and dropped on
##   the free side over the planted foot, twisted with the leg ahead and the chest against them a
##   frame behind; the torso upright, the head steady; the arms near straight, swinging against
##   the legs, the forearms trailing.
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
const WALK_STANCE := 0.62   # of the cycle each foot is down
const WALK_REACH := 0.965   # the planted leg at most this much of its length (knees never locked)
const WALK_LIFT := 0.055    # the swinging ankle's top over its rise (m, skeleton)
const WALK_DOWN := 0.015    # extra sink at the down (m)
const WALK_DOWN_AT := 0.15  # (of the step: contact to contact) the down
const WALK_UP_AT := 0.68    # and the up (just after passing)
const WALK_SHIFT := 0.03    # hips over the planted foot (m)
const WALK_ROLL := 4.0      # hips: the free side dropped (deg)
const WALK_TWIST := 7.0     # hips turned with the leg ahead (deg); the chest against them
const WALK_ARM := Vector2(15.0, 11.0)  # arm swing forward / back (deg)
const WALK_ARM_IN := 12.0   # arms in from the rest pose's A towards the sides (deg)
const WALK_ELBOW := 10.0    # forearms bent (deg; more as it swings forward)
const WALK_HEEL := 14.0     # toes up at the heel strike (deg)
const WALK_TOE := 30.0      # toes down at the push-off (deg)
const FOOT_LEN := 0.11      # ankle to the ball of the foot (m, skeleton: the heel's rise rolling over it)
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
	_handover_check()
	var squash := _air_pose(skel, delta)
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
	var cw := clampf(_crouch + _land * (1.0 - _land) * 4.0 * 0.8 + squash, 0.0, 1.2)  # (the land: a quick dip and back)
	if cw > 0.001:
		_apply_crouch(skel, cw)
	if _arm_up > 0.001:
		_apply_arm_up(skel, _arm_up)
	_fly = lerpf(_fly, float(actor.get_meta(&"pose_fly", 0.0)), k)
	if _fly > 0.001:
		for t in [["thigh_L", -18.0], ["thigh_R", -24.0], ["shin_L", -30.0], ["shin_R", -42.0], ["spine", 6.0]]:
			_add(skel, t[0], Vector3.RIGHT, float(t[1]) * _fly)
	var gait := clampf(float(actor.get(&"gait")) if actor.get(&"gait") != null else 1.0, 0.0, 1.0)
	var run := _run_weight(skel, delta, sk, gait)
	var walk := _walk_pose(skel, sk, gait)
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
		var hp: Vector3 = _base_pos + Vector3.DOWN * drop + run.hips
		if walk.w > 0.001:
			hp += Vector3(float(walk.shift), float(walk.hip_y) - _base_pos.y, 0.0) * float(walk.w)
		skel.set_bone_pose_position(hb, hp)
		_out_pos = skel.get_bone_pose_position(hb)
	# the dodge roll (LocoRoll: meta pose_roll = turns through the tumble, weight)
	# (eased: curling in fast, uncurling over ROLL_OUT into whatever's next - the run's stride
	# already going under it)
	var rp: Vector2 = actor.get_meta(&"pose_roll", Vector2.ZERO)
	if rp.x > 0.0:
		_roll_turns = rp.x  # (the exit's (1, 0): a whole turn - upright - while the curl eases out)
	_roll_w = move_toward(_roll_w, rp.y, real / (ROLL_IN if rp.y > _roll_w else ROLL_OUT))
	var lift_want := float(actor.get_meta(&"pose_roll_lift", 0.0))
	if lift_want > 0.0:
		_roll_lift = lift_want
		_lift_v = 0.0
	elif _roll_lift > 0.0:
		# (a backflip stopped in the air by a wall: drops back down under gravity, hip heights)
		_lift_v += 9.8 / 0.95 * real
		_roll_lift = maxf(_roll_lift - _lift_v * real, 0.0)
	if _roll_w > 0.001 and hb >= 0:
		var rw := _roll_w * _roll_w * (3.0 - 2.0 * _roll_w)
		_roll_pose(skel, hb, _roll_turns, rw, actor.get_meta(&"pose_roll_axis", Vector3.LEFT), _roll_lift)
		run.plant = float(run.plant) * (1.0 - rw)
		walk.w = float(walk.w) * (1.0 - rw)
	# dizzy (DizzyState: bumped a wall out of a side roll / backflip): eased in from whatever
	# pose was showing, out into the idle
	var dz := float(actor.get_meta(&"pose_dizzy", 0.0))
	_dizzy_w = move_toward(_dizzy_w, dz, real / (DIZZY_IN if dz > _dizzy_w else DIZZY_OUT))
	_dizzy_t = _dizzy_t + real if _dizzy_w > 0.0 else 0.0
	if _dizzy_w > 0.001:
		_dizzy_pose(skel, _dizzy_w * _dizzy_w * (3.0 - 2.0 * _dizzy_w), _dizzy_t)
	# a swing (AttackState, the player's: meta pose_swing = phase, twist, on): the body throws
	# the cut, and the shield arm tucked in to the chest out of the blade's way
	var sw: Vector3 = actor.get_meta(&"pose_swing", Vector3.ZERO)
	_swing_w = move_toward(_swing_w, sw.z, real / (SWING_IN if sw.z > _swing_w else SWING_OUT))
	if _swing_w > 0.001:
		var e := _swing_w * _swing_w * (3.0 - 2.0 * _swing_w)
		_swing_body(skel, sw.x, sw.y, e)
		if actor.get(&"_shield") != null:
			_shield_tuck(skel, e)
	_lunge_feet(skel, real)
	# (the planted foot back on the floor under the moved hips)
	if run.plant > 0.001:
		_leg_ik(skel, run.side, run.ankle, run.plant)
	if walk.w > 0.001:
		for side in ["L", "R"]:
			_leg_ik(skel, side, walk.feet[side][0], walk.w, Vector3.FORWARD)
			_foot_pitch(skel, side, walk.feet[side][1], walk.w)
	if _hand_t < 1.0:
		# (from the last pose shown before the switch to this one: min-jerk)
		_hand_t = minf(_hand_t + delta / HANDOVER_T, 1.0)
		var e := _hand_t * _hand_t * _hand_t * (10.0 - 15.0 * _hand_t + 6.0 * _hand_t * _hand_t)
		for bi in _hand_from:
			skel.set_bone_pose_rotation(bi, (_hand_from[bi] as Quaternion).slerp(skel.get_bone_pose_rotation(bi), e))
	for bi in touched:
		_out[bi] = skel.get_bone_pose_rotation(bi)


## The run's weight (see the top): rolls the torso / head here; returns the hips' offset and the
## planted foot to hold on the floor {hips, side, ankle (skeleton space), plant (0..1)}.
func _run_weight(skel: Skeleton3D, delta: float, sk: float, gait := 1.0) -> Dictionary:
	var res := {"hips": Vector3.ZERO, "side": "L", "ankle": Vector3.ZERO, "plant": 0.0}
	var ap: AnimationPlayer = actor._anim
	var on := ap != null and ap.current_animation == RUN_CLIP and actor.is_on_floor()
	_run = move_toward(_run, 1.0 if on else 0.0, RUN_FADE * delta)
	var w := _run * (1.0 - sk) * gait
	if is_nan(_ankle_flat):
		var fb0 := skel.find_bone(&"foot_L")
		_ankle_flat = skel.get_bone_global_rest(fb0).origin.y if fb0 >= 0 else 0.076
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


## The walk (see the top), weight (1 - gait) as the run fades: the upper body turned here; returns
## {w, hip_y (the hips' height, skeleton), shift (x), feet {side: [ankle (skeleton), pitch deg]}}.
func _walk_pose(skel: Skeleton3D, sk: float, gait: float) -> Dictionary:
	var res := {"w": 0.0}
	var w := _run * (1.0 - sk) * (1.0 - gait)
	var ap: AnimationPlayer = actor._anim
	var hb := skel.find_bone(&"hips")
	var ti := {"L": skel.find_bone(&"thigh_L"), "R": skel.find_bone(&"thigh_R")}
	var si := skel.find_bone(&"shin_L")
	var fi := skel.find_bone(&"foot_L")
	if w < 0.001 or ap == null or not ap.has_animation(RUN_CLIP) or is_nan(_ankle_flat) or hb < 0 or ti["L"] < 0 or ti["R"] < 0 or si < 0 or fi < 0:
		return res
	var anim := ap.get_animation(RUN_CLIP)
	var ph := fposmod(ap.current_animation_position / maxf(anim.length, 1e-3), 1.0)
	# the leg's length (as scaled) and the stride: the planted foot swept back under the body at
	# its speed over the stance (the cycle's rate from the clip's)
	# (standing: the hips' depth scale stretches a thigh swung forward or back, so not as posed)
	var leg := (skel.get_bone_global_rest(si).origin - skel.get_bone_global_rest(ti["L"]).origin).length() \
		+ (skel.get_bone_global_rest(fi).origin - skel.get_bone_global_rest(si).origin).length()
	var sc := maxf(skel.global_transform.basis.get_scale().y, 1e-3)
	var rate := maxf(ap.speed_scale / maxf(anim.length, 1e-3), 0.5)
	var v := Vector2(actor.velocity.x, actor.velocity.z).length() / sc
	var stride := minf(v * WALK_STANCE / rate, leg * 0.9)
	var feet := {}
	for s1 in ["L", "R"]:
		var f := _walk_foot(fposmod(ph - RUN_CONTACT[s1], 1.0), stride)
		var x := skel.get_bone_global_rest(skel.find_bone("foot_" + s1)).origin.x * 0.85
		feet[s1] = [Vector3(x, _ankle_flat + f[1], f[0]), f[2]]
	# the step under way (the foot that landed last) and how far through it
	var side := "L" if fposmod(ph - RUN_CONTACT["L"], 1.0) < 0.5 else "R"
	var u := fposmod(ph - RUN_CONTACT[side], 1.0) * 2.0
	var sgn := 1.0 if side == "R" else -1.0
	# hips: down just after contact, up just after passing (as high as the planted legs reach)
	var reach := WALK_REACH * leg
	var hi := _ankle_flat + reach
	var low_f := _walk_foot(WALK_DOWN_AT * 0.5, stride)
	var lo := _ankle_flat + sqrt(maxf(reach * reach - low_f[0] * low_f[0], 0.0)) - WALK_DOWN
	var k: float
	var rise := WALK_UP_AT - WALK_DOWN_AT
	var uu := fposmod(u - WALK_DOWN_AT, 1.0)
	if uu < rise:
		k = 0.5 - 0.5 * cos(PI * uu / rise)
	else:
		k = 0.5 + 0.5 * cos(PI * (uu - rise) / (1.0 - rise))
	var hip := lerpf(lo, hi, k)
	var over := sin(PI * pow(clampf(u, 0.0, 1.0), 0.75))
	var shift := sgn * WALK_SHIFT * over
	# (never higher than a planted foot reaches; the hip joints sit this far off the hips bone)
	var hips_o := skel.get_bone_global_pose(hb).origin
	var hy := skel.get_bone_global_pose(ti["L"]).origin.y - hips_o.y
	for s2 in ["L", "R"]:
		var p := fposmod(ph - RUN_CONTACT[s2], 1.0)
		if p < WALK_STANCE:
			var a: Vector3 = feet[s2][0]
			var hx := skel.get_bone_global_pose(ti[s2]).origin.x - hips_o.x + shift
			var d := Vector2(a.x - hx, a.z)
			hip = minf(hip, a.y + sqrt(maxf(reach * reach - d.length_squared(), 0.0)))
	res.w = w
	res.hip_y = hip - hy
	res.shift = shift
	res.feet = feet
	# the upper body: the run's pumping eased out to stand upright, then the walk's turns
	for bn in ["hips", "spine", "chest", "neck", "head", "upper_arm_L", "upper_arm_R", "forearm_L", "forearm_R"]:
		var bi := skel.find_bone(bn)
		if bi >= 0:
			var rest := skel.get_bone_rest(bi).basis.get_rotation_quaternion()
			skel.set_bone_pose_rotation(bi, skel.get_bone_pose_rotation(bi).slerp(rest, w))
	var tw := cos(TAU * ph)  # (+1: the left leg ahead, at its contact)
	var tw_late := cos(TAU * (ph - 0.04))
	_add(skel, "hips", Vector3.BACK, sgn * WALK_ROLL * over * w)
	_add(skel, "hips", Vector3.UP, -WALK_TWIST * tw * w)
	_add(skel, "spine", Vector3.BACK, -sgn * (WALK_ROLL + 1.5) * over * w)
	_add(skel, "spine", Vector3.RIGHT, -3.0 * w)  # (a little forward)
	_add(skel, "chest", Vector3.UP, WALK_TWIST * 1.6 * tw_late * w)
	_add(skel, "head", Vector3.BACK, sgn * 1.5 * over * w)
	# arms against the legs (the right forward with the left leg), a frame behind; forearms later still
	for s3 in ["R", "L"]:
		var c := cos(TAU * (ph - 0.05)) * (1.0 if s3 == "R" else -1.0)
		var sw := c * (WALK_ARM.x if c > 0.0 else WALK_ARM.y)
		_add(skel, "upper_arm_" + s3, Vector3.BACK, (-WALK_ARM_IN if s3 == "R" else WALK_ARM_IN) * w)
		_add(skel, "upper_arm_" + s3, Vector3.RIGHT, sw * w)
		var c2 := cos(TAU * (ph - 0.11)) * (1.0 if s3 == "R" else -1.0)
		_add(skel, "forearm_" + s3, Vector3.RIGHT, (WALK_ELBOW + 8.0 * maxf(c2, 0.0)) * w)
	return res


## One foot `p` through its cycle (0 its contact) at stride `stride`: [z (ahead -), rise over the
## flat ankle, pitch (deg, toes up +)]. Down the first WALK_STANCE: from half a stride ahead to half
## behind at an even pace, toes up at the strike and flat by a tenth, the heel rolling up over the
## ball into the push; then the swing: quick from the back, reaching the front early and settling,
## lifted most just after toe-off.
func _walk_foot(p: float, stride: float) -> Array:
	if p < WALK_STANCE:
		var s := p / WALK_STANCE
		var pitch := WALK_HEEL * (1.0 - smoothstep(0.0, 0.12, s)) - WALK_TOE * smoothstep(0.62, 1.0, s)
		var rise := FOOT_LEN * sin(deg_to_rad(maxf(-pitch, 0.0)))
		return [stride * (s - 0.5), rise, pitch]
	var t := (p - WALK_STANCE) / (1.0 - WALK_STANCE)
	var e := 1.0 - pow(1.0 - t, 2.2)
	var z := stride * (0.5 - e)
	var off := FOOT_LEN * sin(deg_to_rad(WALK_TOE)) * (1.0 - smoothstep(0.0, 0.5, t))
	var lift := WALK_LIFT * sin(PI * pow(t, 0.7))
	var pitch2 := lerpf(-WALK_TOE, 0.0, smoothstep(0.0, 0.5, t)) + WALK_HEEL * smoothstep(0.6, 1.0, t)
	return [z, off + lift, pitch2]


## The foot `side` turned to `pitch` degrees off flat (toes up +; the rest pose's foot is flat),
## weight `w`.
func _foot_pitch(skel: Skeleton3D, side: String, pitch: float, w: float) -> void:
	var fi := skel.find_bone("foot_" + side)
	var pi := skel.get_bone_parent(fi) if fi >= 0 else -1
	if fi < 0 or pi < 0:
		return
	var want := Basis(Vector3.RIGHT, deg_to_rad(pitch)) * skel.get_bone_global_rest(fi).basis.orthonormalized()
	var parent := skel.get_bone_global_pose(pi).basis.orthonormalized()
	var local := (parent.inverse() * want).orthonormalized().get_rotation_quaternion()
	skel.set_bone_pose_rotation(fi, skel.get_bone_pose_rotation(fi).slerp(local, w))


## The air (see the top): the Jump / Fall clips' legs, arms and body replaced by poses picked from how
## the actor's really moving - [lead thigh, lead shin, lead foot, trail thigh, trail shin, trail foot,
## lead-side arm forward, out, forearm, other arm forward, out, forearm, spine, head] (deg; thighs /
## arms + forward, shins + would bend the wrong way, feet + toes up, spine / head + back), _V
## straight up from a stand, _R a running leap, mixed by the speed at the take-off.
const AIR_STRETCH_V := [-6.0, -4.0, -35.0, -6.0, -4.0, -35.0, 150.0, 5.0, 10.0, 150.0, 5.0, 10.0, 5.0, 6.0]
const AIR_STRETCH_R := [55.0, -70.0, -10.0, -22.0, -25.0, -40.0, -30.0, 5.0, 30.0, 50.0, 5.0, 40.0, -6.0, 0.0]
const AIR_TUCK_V := [70.0, -105.0, -15.0, 55.0, -90.0, -15.0, 30.0, 28.0, 45.0, 25.0, 25.0, 40.0, -10.0, -4.0]
const AIR_TUCK_R := [70.0, -90.0, -10.0, 20.0, -95.0, -25.0, 20.0, 22.0, 40.0, 22.0, 20.0, 45.0, -10.0, -2.0]
const AIR_REACH_V := [22.0, -30.0, -20.0, 10.0, -25.0, -20.0, 20.0, 40.0, 60.0, 15.0, 35.0, 55.0, 3.0, -10.0]
const AIR_REACH_R := [35.0, -20.0, -10.0, -5.0, -65.0, -30.0, 10.0, 28.0, 45.0, 18.0, 25.0, 45.0, -2.0, -8.0]
const AIR_PRE_V := [10.0, -10.0, -10.0, 6.0, -10.0, -10.0, 25.0, 35.0, 50.0, 20.0, 32.0, 50.0, 0.0, -10.0]
const AIR_PRE_R := [28.0, -8.0, 5.0, -8.0, -45.0, -25.0, 15.0, 22.0, 40.0, 20.0, 20.0, 40.0, -2.0, -6.0]
const AIR_CLIPS := [&"Jump", &"Fall"]
const AIR_IN := 14.0     # weight in / out (per second): the run's stride eases into the take-off
const AIR_OUT := 10.0
const AIR_PRE_T := 0.14  # seconds from the ground the legs are straightened to meet it
const TOUCH_T := 0.34    # the landing's squash and arm flap (seconds)
## A long fall: flailing - the arms windmilling (opposite each other), the legs pedalling, the
## head down at the ground - in from FLAIL_FROM to FLAIL_FULL seconds of coming down (a jump's
## own descent is ~0.3 s: never), back to the reach to meet the ground.
const FLAIL_FROM := 0.35
const FLAIL_FULL := 0.7
const FLAIL_ARM := 560.0  # deg a second round (about 1.5 turns)
const FLAIL_LEG := 2.6    # pedals a second
var _air_desc := 0.0     # seconds coming down
## Reaching for a hold: in the air, a climbable wall or a ledge coming up within reach along the
## way it's going (the climb states' own tests, REACH_LOOK seconds ahead): both arms reach out
## at it (shoulder width), head up, knees up towards a wall - the hands already there as the
## catch plants them (the climb rig blends in under the air pose fading out).
const REACH_LOOK := 0.22
var _reach := 0.0
var _reach_at := Vector3.ZERO
var _reach_want := 0.0
var _reach_wall := false
var _flail_t := 0.0      # seconds flailing (the windmill's angle)
var _air := 0.0
## Air <-> climbing (a catch from a jump, a leap or let-go off a hold): the last pose shown
## crossfaded into the new one over HANDOVER_T (min-jerk) - not each faded through the rest
## pose (the arms dropped to the sides for a moment at a catch). The air pose goes / comes at
## once under it.
const HANDOVER_T := 0.22
var _hand_from := {}
var _hand_t := 1.0
var _family := &""
var _air_on := false
var _air_jumped := false # (went up: a jump, not walking off an edge - no tuck)
var _air_lead := "L"     # the leg reaching ahead (lands first); the run carries on from its contact
var _air_hs := 0.0       # speed at the take-off, 0 standing .. 1 running
var _air_vl := 7.0       # the jump's launch speed (the scale for "fast")
var _air_vy := 0.0       # held at 24 fps (the hand-drawn steps)
var _air_tg := 9.0       # seconds to the ground at this speed
var _air_q := PhysicsRayQueryParameters3D.new()  # (the ground ray, reused)
var _air_hit := PhysicsIntersectRayResult3D.new()
var _air_acc := 1.0
var _air_last_vy := 0.0
var _last_run_ph := -1.0
var _touch := 9.0        # seconds since touching down
var _touch_k := 0.0      # its strength
var _touch_seek := false # the run / walk clip still to be lined up with the landing foot
var _ov := {}            # spine / neck / head pitch, each following a little later (overlap)


func _air_pose(skel: Skeleton3D, delta: float) -> float:
	var ap: AnimationPlayer = actor._anim
	if ap == null:
		return 0.0
	# (the Fall clip doesn't loop: a long fall outlasts it, the player then has none playing)
	var on := (ap.current_animation in AIR_CLIPS or (ap.current_animation == &"" and actor.has_tag(&"airborne") and not actor.is_on_floor())) and _family != &"climb"
	if ap.current_animation == RUN_CLIP and ap.has_animation(RUN_CLIP):
		_last_run_ph = fposmod(ap.current_animation_position / maxf(ap.get_animation(RUN_CLIP).length, 1e-3), 1.0)
	var hv := Vector2(actor.velocity.x, actor.velocity.z).length()
	var vrun := maxf(float(actor.get(&"size")) * 6.0, 1.0)
	if on and not _air_on:
		# taking off (or walking off an edge): which leg leads - from a run, the one swinging
		# forward (the planted one pushes); standing, the other one from last time
		_air_jumped = actor.velocity.y > 0.5
		_air_hs = clampf(hv / vrun, 0.0, 1.0)
		if _last_run_ph >= 0.0 and _run > 0.3:
			_air_lead = "R" if fposmod(_last_run_ph - RUN_CONTACT["L"], 1.0) < 0.5 else "L"
		else:
			_air_lead = "R" if _air_lead == "L" else "L"
		var loco: StateMachine = actor.machine(&"Locomotion") if actor.has_method(&"machine") else null
		var js = loco.states.get(&"Jump") if loco else null
		if js and float(js.get(&"launch_velocity")) > 0.0:
			_air_vl = float(js.get(&"launch_velocity"))
		_air_acc = 1.0
		_reach = 0.0
		_reach_want = 0.0
	elif not on and _air_on and _air > 0.3 and actor.is_on_floor():
		# touching down: a squash and flap by how hard (less running on), the run / walk
		# picked up from the leading foot's contact
		_touch = 0.0
		_touch_k = clampf(-_air_last_vy / _air_vl, 0.35, 1.3) * (1.0 - 0.65 * clampf(hv / vrun, 0.0, 1.0))
		_touch_seek = true
	_air_on = on
	_air = move_toward(_air, 1.0 if on else 0.0, (AIR_IN if on else AIR_OUT) * delta)
	if on:
		_air_last_vy = actor.velocity.y
		_air_desc = _air_desc + delta if actor.velocity.y < -0.1 else 0.0
	else:
		_air_desc = 0.0
	_touch += delta
	if _touch_seek:
		if ap.current_animation == RUN_CLIP and ap.has_animation(RUN_CLIP):
			var len := ap.get_animation(RUN_CLIP).length
			ap.seek(fposmod(RUN_CONTACT[_air_lead] + 0.04, 1.0) * len, false)
			_touch_seek = false
		elif _touch > 0.12:
			_touch_seek = false
	# the landing: squash (added to the crouch by the caller) and the arms flapping out unevenly
	var squash := 0.0
	if _touch < TOUCH_T:
		var q := sin(_touch / 0.05 * PI * 0.5) if _touch < 0.05 else 1.0 - smoothstep(0.05, TOUCH_T, _touch)
		squash = q * _touch_k * 0.9
		var f := sin(PI * _touch / 0.14) if _touch < 0.14 else -0.25 * sin(PI * (_touch - 0.14) / (TOUCH_T - 0.14))
		_add(skel, "upper_arm_L", Vector3.BACK, -34.0 * f * _touch_k)
		_add(skel, "upper_arm_R", Vector3.BACK, 26.0 * f * _touch_k)
		_add(skel, "forearm_L", Vector3.RIGHT, 30.0 * f * _touch_k)
		_add(skel, "forearm_R", Vector3.RIGHT, 22.0 * f * _touch_k)
	var w := _air
	if w < 0.001:
		_ov.clear()
		return squash
	# what it's doing, held at 24 fps
	_air_acc += delta
	if _air_acc >= 1.0 / 24.0:
		_air_acc = 0.0
		_air_vy = actor.velocity.y
		_air_tg = 9.0
		if _air_vy < -0.1 and actor.is_inside_tree():
			var from := actor.global_position + Vector3.UP * 0.05
			_air_q.from = from
			_air_q.to = from + Vector3.DOWN * 6.0
			_air_q.collision_mask = actor.collision_mask
			_air_q.exclude = [actor.get_rid()]
			if actor.get_world_3d().direct_space_state.intersect_ray_into(_air_q, _air_hit):
				_air_tg = (from.y - 0.05 - _air_hit.position.y) / -_air_vy
		_find_hold()
	var up := _air_vy / _air_vl
	var s := smoothstep(0.7, 1.0, up) if _air_jumped else 0.0
	var e := smoothstep(0.0, 0.55, -up)
	var pre := 1.0 - smoothstep(AIR_PRE_T * 0.4, AIR_PRE_T, _air_tg)
	var tuck := (1.0 - s) * (1.0 - e) if _air_jumped else 0.0
	var reach := (1.0 - s) * (1.0 - tuck) * (1.0 - pre)
	var wp := (1.0 - s) * (1.0 - tuck) * pre
	var flail := smoothstep(FLAIL_FROM, FLAIL_FULL, _air_desc) * (1.0 - pre)
	if flail > 0.001:
		_flail_t += delta
	else:
		_flail_t = 0.0
	var h := _air_hs
	var pose := []
	for i in AIR_STRETCH_V.size():
		var v := lerpf(AIR_STRETCH_V[i], AIR_STRETCH_R[i], h) * s
		v += lerpf(AIR_TUCK_V[i], AIR_TUCK_R[i], h) * tuck
		v += lerpf(AIR_REACH_V[i], AIR_REACH_R[i], h) * reach
		v += lerpf(AIR_PRE_V[i], AIR_PRE_R[i], h) * wp
		pose.append(v)
	if flail > 0.001:
		# (stepped at 24 fps like the rest: the angles from the held time)
		var ft := floorf(_flail_t * 24.0) / 24.0
		var arm := FLAIL_ARM * ft
		var leg := TAU * FLAIL_LEG * ft
		var fl := [20.0 + 35.0 * sin(leg), -55.0 - 30.0 * cos(leg), -15.0, 20.0 - 35.0 * sin(leg), -55.0 + 30.0 * cos(leg), -15.0,
			pose[6] + arm, 40.0, 25.0, pose[9] + arm + 180.0, 40.0, 25.0, 6.0, -14.0]
		for i in pose.size():
			if i == 6 or i == 9:
				pose[i] = pose[i] + (fl[i] - pose[i]) * flail  # (the windmill turning on from where the arm is)
			else:
				pose[i] = lerpf(pose[i], fl[i], flail)
	# the clip's own pose eased out, the air's in
	for bn in ["spine", "chest", "neck", "head", "thigh_L", "thigh_R", "shin_L", "shin_R", "foot_L", "foot_R", "upper_arm_L", "upper_arm_R", "forearm_L", "forearm_R"]:
		var bi := skel.find_bone(bn)
		if bi >= 0:
			skel.set_bone_pose_rotation(bi, skel.get_bone_pose_rotation(bi).slerp(skel.get_bone_rest(bi).basis.get_rotation_quaternion(), w))
	var ld := _air_lead
	var tr := "R" if ld == "L" else "L"
	_add(skel, "thigh_" + ld, Vector3.RIGHT, pose[0] * w)
	_add(skel, "shin_" + ld, Vector3.RIGHT, pose[1] * w)
	_add(skel, "foot_" + ld, Vector3.RIGHT, pose[2] * w)
	_add(skel, "thigh_" + tr, Vector3.RIGHT, pose[3] * w)
	_add(skel, "shin_" + tr, Vector3.RIGHT, pose[4] * w)
	_add(skel, "foot_" + tr, Vector3.RIGHT, pose[5] * w)
	for a in [[ld, 6], [tr, 9]]:
		var sd: String = a[0]
		var o: int = a[1]
		_add(skel, "upper_arm_" + sd, Vector3.BACK, (pose[o + 1] if sd == "R" else -pose[o + 1]) * w)
		_add(skel, "upper_arm_" + sd, Vector3.RIGHT, pose[o] * w)
		_add(skel, "forearm_" + sd, Vector3.RIGHT, pose[o + 2] * w)
	# the body after the hips, each part a little later (spine, then neck, then head: 1-3 frames)
	for t in [["spine", pose[12] * 0.6, 30.0], ["chest", pose[12] * 0.4, 22.0], ["neck", pose[13] * 0.4, 15.0], ["head", pose[13] * 0.6, 11.0]]:
		var cur := float(_ov.get(t[0], t[1]))
		cur = lerpf(cur, t[1], clampf(float(t[2]) * delta, 0.0, 1.0))
		_ov[t[0]] = cur
		_add(skel, t[0], Vector3.RIGHT, cur * w)
	_reach = move_toward(_reach, _reach_want if on else _reach, 8.0 * delta)
	var rw := _reach * w
	if rw > 0.001:
		var right := actor.facing.cross(Vector3.UP).normalized()
		_aim_arm(skel, _reach_at - right * 0.18 * float(actor.get(&"size")), rw, "L")
		_aim_arm(skel, _reach_at + right * 0.18 * float(actor.get(&"size")), rw, "R")
		_add(skel, "head", Vector3.RIGHT, 12.0 * rw)
		if _reach_wall:
			for t2 in [["thigh_L", 35.0], ["thigh_R", 20.0], ["shin_L", -50.0], ["shin_R", -40.0]]:
				_add(skel, t2[0], Vector3.RIGHT, float(t2[1]) * rw)
	return squash


## Air <-> climb switches: start the handover crossfade (see HANDOVER_T).
func _handover_check() -> void:
	var fam := &""
	var loco: StateMachine = actor.machine(&"Locomotion") if actor.has_method(&"machine") else null
	if loco and loco.current is ClimbState:
		fam = &"climb"
	elif actor.has_tag(&"airborne") and not actor.is_on_floor():
		fam = &"air"
	if fam != _family and fam != &"" and _family != &"" and not _out.is_empty():
		_hand_from = _out.duplicate()
		_hand_t = 0.0
		if fam == &"climb":
			_air = 0.0       # (no fade through the rest pose: the crossfade carries it)
			_air_on = false
		else:
			_air = 1.0
	_family = fam


## (24 fps, in the air) a hold coming up: sets _reach_want (0..1 as it nears) and _reach_at.
func _find_hold() -> void:
	_reach_want = 0.0
	var loco: StateMachine = actor.machine(&"Locomotion") if actor.has_method(&"machine") else null
	if loco == null:
		return
	var climb := loco.states.get(&"Climb") as LocoClimb
	var hang := loco.states.get(&"Hang") as LocoHang
	var hv := Vector3(actor.velocity.x, 0.0, actor.velocity.z)
	var dir := hv.normalized() if hv.length() > 0.5 else actor.facing
	var k := float(actor.get(&"size"))
	var look := maxf(hv.length() * REACH_LOOK, 0.35 * k)
	var o := actor.global_position
	if climb and climb.can_grab():
		climb.read_capsule()
		var grab := climb._radius + LocoClimb.REACH * k
		for h in [climb._center + 0.6 * k, climb._center]:
			var hit := climb.ray(o + Vector3.UP * h, dir, grab + look)
			if climb.holds_wall(hit) and hit.normal.dot(dir) < -0.3:
				var d: float = (hit.position - (o + Vector3.UP * h)).length() - grab
				_reach_want = 1.0 - smoothstep(0.0, look, d)
				_reach_at = hit.position + Vector3.UP * 0.45 * k + hit.normal * 0.05
				_reach_wall = true
				return
	if hang and hang.can_grab():
		hang.read_capsule()
		# (from where it'll be: ahead, and up while it's still rising)
		var lift := Vector3.UP * maxf(actor.velocity.y * REACH_LOOK * 0.5, 0.0)
		for ahead in [0.0, look * 0.5, look]:
			var ledge := hang.find_ledge(o + dir * ahead + lift, dir, hang.catch_low - 0.3 * k, hang.catch_high + 0.3 * k)
			if not ledge.is_empty():
				_reach_want = 1.0 - (ahead / maxf(look, 0.01)) * 0.3
				_reach_at = ledge.edge + Vector3.UP * 0.05
				_reach_wall = false
				return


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
func _leg_ik(skel: Skeleton3D, side: String, target: Vector3, w: float, pole_hint := Vector3.ZERO) -> void:
	var ti := skel.find_bone("thigh_" + side)
	var si := skel.find_bone("shin_" + side)
	var fi := skel.find_bone("foot_" + side)
	if ti < 0 or si < 0 or fi < 0:
		return
	var T := skel.get_bone_global_pose(fi).origin.lerp(target, w)
	# (the scaled bones shear as they turn - a shin's length changes with the knee's bend - so
	# the knee's fold is searched for (secant on how far past the target the ankle lands), the
	# shin always aimed straight at the target)
	var d0 := (T - skel.get_bone_global_pose(ti).origin).length()
	_leg_pass(skel, ti, si, fi, T, d0, pole_hint)  # (out of the clip's pose first: the pole's plane)
	var e0 := _leg_pass(skel, ti, si, fi, T, d0, pole_hint)
	if absf(e0) < 0.002:
		return
	var d1 := d0 - e0
	for it in 5:
		var e1 := _leg_pass(skel, ti, si, fi, T, d1, pole_hint)
		if absf(e1) < 0.002 or absf(e1 - e0) < 1e-6:
			return
		var d2 := d1 - e1 * (d1 - d0) / (e1 - e0)
		d0 = d1
		e0 = e1
		d1 = clampf(d2, 0.05, 2.0)


## One IK pass: the knee placed for a reach of `d` (its current bend's plane, or `pole_hint`),
## the thigh aimed at it, the shin at T. Returns how far past T the ankle lands (along the shin; - short).
func _leg_pass(skel: Skeleton3D, ti: int, si: int, fi: int, T: Vector3, d: float, pole_hint: Vector3) -> float:
	var A := skel.get_bone_global_pose(ti).origin
	var B := skel.get_bone_global_pose(si).origin
	var C := skel.get_bone_global_pose(fi).origin
	# (the knee placed from the standing lengths: the same fold for the same reach, whatever pose it's in)
	var l1 := (skel.get_bone_global_rest(si).origin - skel.get_bone_global_rest(ti).origin).length()
	var l2 := (skel.get_bone_global_rest(fi).origin - skel.get_bone_global_rest(si).origin).length()
	var to := T - A
	if l1 < 1e-4 or l2 < 1e-4 or to.length() < 1e-4:
		return 0.0
	var dir := to.normalized()
	d = clampf(d, absf(l1 - l2) + 1e-3, l1 + l2 - 1e-3)
	var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - along * along, 0.0))
	var pole := (B - A) - dir * (B - A).dot(dir)
	if pole_hint != Vector3.ZERO:
		pole = pole_hint - dir * pole_hint.dot(dir)  # (the knee bent this way: ahead)
	pole = pole.normalized() if pole.length() > 1e-4 else Vector3.FORWARD  # (knee ahead: -z)
	var K := A + dir * along + pole * h
	_aim_bone(skel, ti, B - A, K - A)
	B = skel.get_bone_global_pose(si).origin
	C = skel.get_bone_global_pose(fi).origin
	_aim_bone(skel, si, C - B, T - B)
	C = skel.get_bone_global_pose(fi).origin
	return (C - B).length() - (T - B).length()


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


## A lunging swing (AttackState: meta pose_lunge counts them): the body is pushed forward while
## the clip's feet go with it - a slide. The back foot stays where it stood (pushing off, as
## far as the leg reaches) for LUNGE_PLANT, then steps through to the clip's place with a lift.
const LUNGE_PLANT := 0.2
const LUNGE_STEP := 0.12
const LUNGE_LIFT := 0.07
const LUNGE_STRETCH := 0.9  # (of the leg's reach: planted no longer than this)
var _lunge_id := 0
var _lunge_t := -1.0
var _lunge_side := "L"
var _lunge_at := Vector3.ZERO  # (world)

func _lunge_feet(skel: Skeleton3D, real: float) -> void:
	var id := int(actor.get_meta(&"pose_lunge", 0))
	if id != _lunge_id:
		_lunge_id = id
		var fl := skel.find_bone(&"foot_L")
		var fr := skel.find_bone(&"foot_R")
		if fl < 0 or fr < 0:
			return
		var pl := skel.get_bone_global_pose(fl).origin
		var pr := skel.get_bone_global_pose(fr).origin
		# (the model faces -Z: the back foot is the one further +Z)
		_lunge_side = "L" if pl.z > pr.z else "R"
		_lunge_at = skel.global_transform * (pl if _lunge_side == "L" else pr)
		_lunge_t = 0.0
	if _lunge_t < 0.0:
		return
	_lunge_t += real
	var w := 1.0
	var lift := 0.0
	if _lunge_t > LUNGE_PLANT:
		var k := (_lunge_t - LUNGE_PLANT) / LUNGE_STEP
		if k >= 1.0:
			_lunge_t = -1.0
			return
		w = 1.0 - k * k * (3.0 - 2.0 * k)
		lift = LUNGE_LIFT * sin(PI * k)
	var ti := skel.find_bone("thigh_" + _lunge_side)
	var si := skel.find_bone("shin_" + _lunge_side)
	var fi := skel.find_bone("foot_" + _lunge_side)
	if ti < 0 or si < 0 or fi < 0:
		return
	var target := skel.global_transform.affine_inverse() * (_lunge_at + Vector3.UP * lift * float(actor.get(&"size")))
	# (no further than the leg reaches: past that the foot comes along)
	var hip := skel.get_bone_global_pose(ti).origin
	var reach := (skel.get_bone_global_pose(si).origin - hip).length() + (skel.get_bone_global_pose(fi).origin - skel.get_bone_global_pose(si).origin).length()
	var to := target - hip
	if to.length() > reach * LUNGE_STRETCH and _lunge_t <= LUNGE_PLANT:
		_lunge_t = LUNGE_PLANT + 0.001  # (the leg near straight: it steps through now)
	if to.length() > reach * 0.97:
		target = hip + to.normalized() * reach * 0.97
	_leg_ik(skel, _lunge_side, target, w, Vector3.FORWARD)


## The dodge roll's tumble: curled into a ball (knees to the chest, head down, arms in) and
## turned forward head over heels `turns` times round the hips, which sink to the ball's middle.
## Weight `w` (the get-up uncurls it).
const ROLL_IN := 0.05
const ROLL_OUT := 0.16
const ROLL_HEAD_UP := Vector2(0.45, 0.8)  # (of the tumble: the head uncurls over this)
const ROLL_BACK_OPEN := Vector2(0.75, 1.0)  # (and the back opens out over this)
var _roll_w := 0.0
var _roll_turns := 0.0
const ROLL_TUCK := [["thigh_L", 95.0], ["thigh_R", 85.0], ["shin_L", -120.0], ["shin_R", -115.0],
	["spine", -40.0], ["chest", -35.0], ["neck", -50.0], ["head", -55.0],
	["upper_arm_L", 55.0], ["upper_arm_R", 45.0], ["forearm_L", 95.0], ["forearm_R", 90.0]]

var _roll_lift := 0.0
var _lift_v := 0.0

## `axis` (model space, signed): the turn's - forward roll round -RIGHT (head over heels),
## backflip +RIGHT, side roll round FORWARD. `lift`: the hips raised (hip heights: the
## backflip's arc).
func _roll_pose(skel: Skeleton3D, hb: int, turns: float, w: float, axis := Vector3.LEFT, lift := 0.0) -> void:
	# (the clip's own pose - the run's stride, carrying on under it - eased out, the ball in)
	for t in ROLL_TUCK:
		var bi := skel.find_bone(t[0])
		if bi >= 0:
			skel.set_bone_pose_rotation(bi, skel.get_bone_pose_rotation(bi).slerp(skel.get_bone_rest(bi).basis.get_rotation_quaternion(), w))
	# (the head comes up first: neck and head uncurl over the tumble's last part, ROLL_HEAD_UP,
	# so it's looking ahead as the feet come round)
	# (never back past the body's line: only the tuck is taken off, nothing added the other way)
	var turn := fposmod(turns, 1.0) if turns < 1.0 else 1.0
	var head_k := 1.0 - smoothstep(ROLL_HEAD_UP.x, ROLL_HEAD_UP.y, turn)
	# (and the back opens out of the ball at the very end, so the body's near upright as it
	# hands back - the head up with it, not bowed over a curled chest)
	var back_k := 1.0 - 0.75 * smoothstep(ROLL_BACK_OPEN.x, ROLL_BACK_OPEN.y, turn)
	for t in ROLL_TUCK:
		var k: float = head_k if t[0] == "neck" or t[0] == "head" else (back_k if t[0] == "spine" or t[0] == "chest" else 1.0)
		_add(skel, t[0], Vector3.RIGHT, float(t[1]) * w * k)
	# (not weighted: a whole turn is upright again, the get-up only uncurls)
	# (eased out with the curl to the nearer upright: a whole turn, or none - a tumble stopped
	# part way by a wall comes back up smoothly, not in one frame; a finished one is already
	# upright)
	var a := 360.0 * fposmod(turns, 1.0)
	var upright := 360.0 if a > 180.0 else 0.0
	_add(skel, "hips", axis, lerpf(upright, a, w))
	var hp := skel.get_bone_pose_position(hb)
	hp.y = lerpf(hp.y, _base_pos.y * 0.5, w) + _base_pos.y * lift
	skel.set_bone_pose_position(hb, hp)
	_out_pos = hp


## Dizzy: the head rolling round in a slow circle, the body swaying under it, arms hanging out
## from the sides, a little sag in the back. `t`: seconds in (the wobble slows as it wears off).
const DIZZY_IN := 0.12
const DIZZY_OUT := 0.2
var _dizzy_w := 0.0
var _dizzy_t := 0.0

func _dizzy_pose(skel: Skeleton3D, w: float, t: float) -> void:
	var ph := TAU * (2.2 * t - 0.6 * t * t)  # (2.2 Hz, slowing)
	var c := cos(ph)
	var sn := sin(ph)
	_add(skel, "spine", Vector3.BACK, 5.0 * sn * w)
	_add(skel, "spine", Vector3.RIGHT, 6.0 * w)  # (a sag forward)
	_add(skel, "chest", Vector3.BACK, 4.0 * sn * w)
	_add(skel, "neck", Vector3.BACK, 10.0 * sn * w)
	_add(skel, "neck", Vector3.RIGHT, (6.0 + 8.0 * c) * w)
	_add(skel, "head", Vector3.BACK, 12.0 * sn * w)
	_add(skel, "head", Vector3.RIGHT, 8.0 * c * w)
	_add(skel, "upper_arm_L", Vector3.BACK, (18.0 + 6.0 * c) * w)
	_add(skel, "upper_arm_R", Vector3.BACK, -(18.0 - 6.0 * c) * w)
	_add(skel, "forearm_L", Vector3.RIGHT, 20.0 * w)
	_add(skel, "forearm_R", Vector3.RIGHT, 20.0 * w)


## A swing's body (meta pose_swing): `phase` -1 the wind-up's peak .. +1 the blow's end (held
## through the follow-through) .. 0; `twist` +1 a forehand (the chest wound back to the right,
## then round to the left through the cut), -1 a backhand, 0 a chop (the back arches up, then
## bends down into it). The hips turn a little against the chest, the head leads the cut.
const SWING_IN := 0.05
const SWING_OUT := 0.12
const SWING_CHEST := 28.0  # deg, each way
const SWING_HIPS := 0.35   # of the chest, against it
const SWING_HEAD := 0.3    # of the chest, ahead
const SWING_CHOP := 16.0   # deg (twist 0: the back's arch / bend)
var _swing_w := 0.0

func _swing_body(skel: Skeleton3D, phase: float, twist: float, w: float) -> void:
	var a := phase * w
	if absf(twist) > 0.01:
		# (about +Y: + turns the model - facing -Z - to its left; a forehand winds to the right,
		# phase -1, and cuts round to the left)
		var turn := SWING_CHEST * a * twist
		_add(skel, "chest", Vector3.UP, turn * 0.6)
		_add(skel, "spine", Vector3.UP, turn * 0.4)
		_add(skel, "hips", Vector3.UP, -turn * SWING_HIPS)
		_add(skel, "head", Vector3.UP, -turn * (1.0 - SWING_HEAD))  # (kept mostly to the front: it leads, the chest follows)
	else:
		_add(skel, "spine", Vector3.RIGHT, -SWING_CHOP * a * 0.6)
		_add(skel, "chest", Vector3.RIGHT, -SWING_CHOP * a * 0.4)


## The shield arm through a swing: the upper arm in to the side, the forearm folded across the
## chest - the shield held against the body (it hung by the shins).
const SHIELD_TUCK := [["upper_arm_L", Vector3.RIGHT, 30.0], ["upper_arm_L", Vector3.BACK, 18.0], ["forearm_L", Vector3.RIGHT, 125.0]]

func _shield_tuck(skel: Skeleton3D, w: float) -> void:
	for t in SHIELD_TUCK:
		var bi := skel.find_bone(t[0])
		if bi < 0:
			continue
		# (the clip's arm eased to rest, the tuck on that)
		skel.set_bone_pose_rotation(bi, skel.get_bone_pose_rotation(bi).slerp(skel.get_bone_rest(bi).basis.get_rotation_quaternion(), w))
	for t in SHIELD_TUCK:
		_add(skel, t[0], t[1], float(t[2]) * w)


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


const BONES := ["hips", "spine", "chest", "neck", "head", "thigh_L", "thigh_R", "shin_L", "shin_R", "foot_L", "foot_R", "upper_arm_L", "upper_arm_R", "forearm_R", "hand_R", "forearm_L", "hand_L"]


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
