class_name LocoSpringArm
extends ClimbState
## The spring arm (a hookshot; ItemTargeting starts it at a picked HookPoint - start()), after
## Twilight Princess's clawshots (the user's reference):
##   - Out: the arm shoots from the hand at the item's speed, the body planted; anything in the
##     way first and it springs back.
##   - Bite: at a valid target the claw bites in over BITE_TIME, its prongs closing.
##   - Reel: pulled along the arm - quickly up to REEL_PEAK, easing off over the last stretch -
##     arm first: the body pitched along the line (pivoting at the hand), the legs trailing
##     (MotionPose pose_fly), the spring drawn taut.
##   - Arrive: on a top the user lands there; on a wall with a ledge within reach above, hangs
##     from the ledge (Hang); on a climbable wall, holds it (Climb); otherwise clings at the claw
##     (Hold): the body swings in from the flight and settles leaning out from the wall, knees
##     bent with the feet on it, the arm up on the claw, the other out. A ceiling target: hangs
##     under it on the arm, swinging (a damped pendulum about the hand), stick down lowers on it
##     (up to CEILING_MAX), up climbs back.
##   - Hold: Jump / Interact drops; up with a ledge above pulls up; with two arms (AimItem.arms)
##     the picker fires the other arm from the free hand - the first claw keeps hold until the
##     new one bites, then lets go and the user is reeled to the new one (hook to hook).
## Arriving: a landing's crouch (MotionPose pose_land). No grip spent; gravity and input off.

enum Phase { OUT, BITE, REEL, HOLD, BACK }

## Seconds the claw takes to bite into a valid target before the pull starts.
const BITE_TIME := 0.18
## Reel: m/s2 getting going, the peak, m/s2 easing off towards the end (the speed never under
## REEL_MIN until there).
const REEL_ACCEL := 600.0
const REEL_PEAK := 40.0
const REEL_EASE := 140.0
const REEL_MIN := 5.0
const BACK_SPEED := 45.0
## A hit closer than this short of the target counts as blocked.
const BLOCK_SLACK := 0.25
## Flight: the body in a straight line along the path, feet to head pointing at the target
## (pitched about the hand); Actor._pose_body's lean is positive BACK, so forward is negative.
## At most this far past level (a dive down to a low target).
const FLY_MAX := 2.0
## Clinging to a wall (as Link on a clawshot target): the back to the wall, the claw up behind
## the head, knees bent out with the feet back against the wall - the body's lean about the hand
## (radians; negative: forward, the feet swinging back in to the wall); the settle spring's rate
## (rad/s) and damping (per second) for anything left swinging.
const WALL_LEAN := -0.25
## Holding on: turning to face (rad/s) - out from the wall on arriving, round to the next target
## while lining it up (at most WALL_TURN_MAX off straight out: the wall's behind).
const HOLD_TURN := 10.0  # (rad/s, real time: ~0.15 s round to a target beside, as the reference)
const WALL_TURN_MAX := deg_to_rad(100.0)
const SETTLE_W := 9.0
const SETTLE_DAMP := 6.0
## Hanging from a ceiling: the pendulum's damping (per second) and the least swing an arrival
## gives it (radians).
const SWAY_DAMP := 1.6
const SWAY_MIN := 0.12
const SWAY_MAX := 0.3
const CEILING_MIN := 0.25
const CEILING_MAX := 5.0
const LOWER_SPEED := 2.2

var phase := Phase.OUT
var target := Vector3.ZERO
var normal := Vector3.UP
var arm_speed := 38.0
var arms := 1
var _tip := Vector3.ZERO
var _len := 0.0
var _chain: SpringArmChain
var _chain2: SpringArmChain  # (the holding claw's, while the other arm goes out)
var _arrive := Vector3.ZERO
var _bite := 0.0
var _ceiling := false
var _drop := 0.0
var _lands := false
var _reel_v := 0.0
var _tilt := 0.0  # (the body's pitch about the hand: flight, settle, sway)
var _tilt_v := 0.0
var _settle_t := -1.0
var _arm_side := "R"  # (the arm firing; with two, they take turns)
var _holding := false  # (chaining: the other claw still bites into the last target)
var _hold_target := Vector3.ZERO
var _hold_side := "L"
var _chaining := false
var _skel: Skeleton3D
var _face_want := Vector3.ZERO  # (holding on: the way the body turns to)
var normal_held := Vector3.ZERO  # (chaining: the held claw's surface normal)


func _init() -> void:
	super()
	grip_still = 0.0
	grip_moving = 0.0


## Fires the arm at `p` (on a surface whose normal is `n`). From holding on with two arms, the
## other arm (chaining); the first claw holds until the new one bites.
func start(p: Vector3, n: Vector3, p_arm_speed := 38.0, p_arms := 1) -> bool:
	arms = p_arms
	_chaining = machine.current == self and phase == Phase.HOLD and arms >= 2
	if _chaining:
		normal_held = normal
		_hold_target = target
		_hold_side = _arm_side
		_arm_side = "L" if _arm_side == "R" else "R"
	else:
		_arm_side = "R"
		_hold_side = "L"  # (not the one firing: after a chain it was left on it, and cleared its aim)
	target = p
	normal = n.normalized() if n.length() > 0.01 else Vector3.UP
	arm_speed = p_arm_speed
	return machine.request(name, true, true)


## Holding on, lining up the next shot (the picker): the free arm (the one that fires next)
## reaching out at `at`, weight `w` (0: back at the side).
func aim_free(at: Vector3, w: float) -> void:
	if phase != Phase.HOLD:
		return
	_aim("L" if _arm_side == "R" else "R", at, w)
	# the body turns round to face it (on a wall: kept off it), back out when it's put away
	var out := flat(normal) if not _ceiling else Vector3.ZERO
	var want := flat(at - actor.global_position) if w > 0.0 else Vector3.ZERO
	if want == Vector3.ZERO:
		_face_want = out if out != Vector3.ZERO else actor.facing
		return
	if out != Vector3.ZERO:
		var a := out.signed_angle_to(want, Vector3.UP)
		want = out.rotated(Vector3.UP, clampf(a, -WALL_TURN_MAX, WALL_TURN_MAX))
	_face_want = want.normalized()


## The body's turn while the other arm goes out from a hold (as aim_free's, without the arm).
func aim_free_turn(at: Vector3) -> void:
	var out := flat(normal_held) if not _ceiling and normal_held != Vector3.ZERO else Vector3.ZERO
	var want := flat(at - actor.global_position)
	if want == Vector3.ZERO:
		return
	if out != Vector3.ZERO:
		var a := out.signed_angle_to(want, Vector3.UP)
		want = out.rotated(Vector3.UP, clampf(a, -WALL_TURN_MAX, WALL_TURN_MAX))
	_face_want = want.normalized()


## Can the picker fire from here: holding on with a second arm free.
func can_chain() -> bool:
	return phase == Phase.HOLD and arms >= 2


func enter(_previous: ActorState) -> void:
	read_capsule()
	actor.velocity = Vector3.ZERO
	phase = Phase.OUT
	_len = 0.0
	_reel_v = 0.0
	_settle_t = -1.0
	_holding = _chaining
	_chaining = false
	if not _holding:
		_tilt = 0.0
		_tilt_v = 0.0
	_tip = _hand(_arm_side)
	var f := flat(target - actor.global_position)
	if f != Vector3.ZERO and not _holding:
		actor.facing = f.normalized()
	# (chaining from a wall: already turned round at it while lining up - kept off the wall)
	if _holding:
		aim_free_turn(target)
	if _chain == null or not is_instance_valid(_chain):
		_chain = SpringArmChain.new()
		actor.get_parent().add_child(_chain)
	if _chain2 == null or not is_instance_valid(_chain2):
		_chain2 = SpringArmChain.new()
		actor.get_parent().add_child(_chain2)
	_chain.visible = true
	_chain2.visible = _holding
	_arrive = _arrive_point()
	_aim(_arm_side, target, 1.0)
	_aim(_hold_side, _hold_target, 1.0 if _holding else 0.0)
	actor.set_meta(&"pose_fly", 0.0)


func exit(_next: ActorState) -> void:
	for c in [_chain, _chain2]:
		if c and is_instance_valid(c):
			c.visible = false
	for s in ["R", "L"]:
		_aim(s, Vector3.ZERO, 0.0)
	actor.set_meta(&"pose_crouch", 0.0)
	actor.set_meta(&"pose_wall", 0.0)
	actor.set_meta(&"pose_arm_up", 0.0)
	actor.set_meta(&"pose_fly", 0.0)
	actor.set_meta(&"pose_free_out", 1.0)


## One arm pointed at `at` (MotionPose pose_aim_R / _L).
func _aim(side: String, at: Vector3, w: float) -> void:
	actor.set_meta(StringName("pose_aim_" + side), w)
	if w > 0.0:
		actor.set_meta(StringName("pose_aim_%s_at" % side), at)


## The hand (`side`) an arm leaves from: the hand bone's, a little past the wrist along the
## forearm; without a skeleton, a guess.
func _hand(side := "R") -> Vector3:
	if _skel == null or not is_instance_valid(_skel):
		var sk := actor.find_children("*", "Skeleton3D", true, false)
		_skel = sk[0] if not sk.is_empty() else null
	# (an arm aimed at its claw - MotionPose straightens it at it after the animation, which the
	# bone poses read here don't show: the hand from the shoulder out along the arm's length
	# towards it, as it's drawn)
	var aim_at := Vector3.INF
	if side == _arm_side and phase != Phase.BACK:
		aim_at = target
	elif _holding and side == _hold_side:
		aim_at = _hold_target
	if _skel and aim_at != Vector3.INF:
		var si := _skel.find_bone(StringName("upper_arm_" + side))
		var ei := _skel.find_bone(StringName("forearm_" + side))
		var wi := _skel.find_bone(StringName("hand_" + side))
		if si >= 0 and ei >= 0 and wi >= 0:
			var sp := _skel.global_transform * _skel.get_bone_global_pose(si).origin
			var ep := _skel.global_transform * _skel.get_bone_global_pose(ei).origin
			var wp := _skel.global_transform * _skel.get_bone_global_pose(wi).origin
			var reach := sp.distance_to(ep) + ep.distance_to(wp) + 0.07 * body_k()
			var to := aim_at - sp
			return sp + to.normalized() * minf(reach, to.length())
	if _skel:
		var hi := _skel.find_bone(StringName("hand_" + side))
		var fi := _skel.find_bone(StringName("forearm_" + side))
		if hi >= 0 and fi >= 0:
			var h := _skel.global_transform * _skel.get_bone_global_pose(hi).origin
			var f := _skel.global_transform * _skel.get_bone_global_pose(fi).origin
			return h + (h - f).normalized() * 0.07 * body_k()
	if phase == Phase.HOLD:
		return actor.global_position + Vector3.UP * 2.05 * body_k()
	return actor.global_position + Vector3.UP * 1.25 * body_k() + actor.facing * 0.25 * body_k()


## Hanging under a ceiling claw on `_drop` m of arm: the feet that far below.
func _ceiling_origin() -> Vector3:
	return target - Vector3.UP * (_drop + 2.05 * body_k())


## Where the user ends up: standing on a top; on a wall, hands at the claw.
func _arrive_point() -> Vector3:
	_ceiling = normal.y < -0.6
	if _ceiling:
		_drop = CEILING_MIN
		return _ceiling_origin()
	if normal.y > 0.7:
		return target + Vector3.UP * 0.02
	var n := flat(normal)
	if n == Vector3.ZERO:
		n = -actor.facing
	var hang := target + n.normalized() * (_radius + (MARGIN) * body_k()) - Vector3.UP * 1.45 * body_k()
	# (a hook low on a wall - hanging there the feet would be in the ground: stood at its foot)
	var down := ray(hang + Vector3.UP * 1.45 * body_k(), Vector3.DOWN, 1.45 * body_k() + 0.05)
	if is_floor(down) and (down.position as Vector3).y > hang.y - 0.05:
		_lands = true
		return Vector3(hang.x, (down.position as Vector3).y + 0.02, hang.z)
	_lands = false
	return hang


## The body's pitch about the hand (Actor._pose_body): flight, the settle, the sway.
func body_lean() -> Array:
	return [_tilt, 1.95 * body_k(), Vector3.ZERO]


func update(_delta: float) -> void:
	if phase != Phase.HOLD:
		return
	if actor.intent.take(&"jump") or actor.intent.take(&"interact"):
		let_go(flat(normal) * 1.2, true)
		return
	if _ceiling or flat(normal) == Vector3.ZERO:
		return  # (lowering / climbing: move_actor)
	# up with a ledge just over the claw: pull up onto it
	var st: Vector2 = actor.intent.stick if actor.intent.get(&"stick") != null else Vector2.ZERO
	if st.y > 0.6 or (actor.intent.move.length() > 0.6 and actor.intent.move.normalized().dot(-flat(normal)) > 0.6):
		var ledge := find_ledge(actor.global_position, -flat(normal), 1.2 * body_k(), 2.6 * body_k())
		if not ledge.is_empty():
			var spot := pull_up_spot(ledge.edge, -flat(normal))
			var up := sibling(pull_up_state) as LocoPullUp
			if spot != Vector3.INF and up:
				up.start(spot, tune.pull_up_time)


func move_actor(delta: float) -> bool:
	var hand := _hand(_arm_side)
	match phase:
		Phase.OUT:
			var to := target - hand
			var dist := to.length()
			_len = minf(_len + arm_speed * delta, dist)
			_tip = hand + to.normalized() * _len
			# (anything in the way, short of the target: springs back)
			var hit := ray(hand, to.normalized(), _len)
			if not hit.is_empty() and hand.distance_to(hit.position) < dist - BLOCK_SLACK:
				phase = Phase.BACK
			elif _len >= dist - 0.001:
				phase = Phase.BITE
				_bite = 0.0
			_hold_pose(delta)
		Phase.BITE:
			_tip = target
			_bite += delta
			_hold_pose(delta)
			if _bite >= BITE_TIME:
				phase = Phase.REEL
				# (chaining: the old claw lets go now the new one bites)
				_holding = false
				_aim(_hold_side, Vector3.ZERO, 0.0)
				_chain2.visible = false
				actor.set_meta(&"pose_crouch", 0.0)
				actor.set_meta(&"pose_wall", 0.0)
		Phase.REEL:
			_reel(delta)
			if phase != Phase.REEL:
				return true
			_tip = target
		Phase.HOLD:
			_tip = target
			actor.velocity = Vector3.ZERO
			_turn_to_want(delta)
			if _ceiling:
				_sway(delta)
			else:
				_settle(delta)
		Phase.BACK:
			_len = maxf(_len - BACK_SPEED * delta, 0.0)
			_tip = hand + (_tip - hand).normalized() * _len if _len > 0.0 else hand
			_hold_pose(delta)
			if _len <= 0.0:
				if _holding:
					# (a miss while hanging on: still holding the old claw)
					target = _hold_target
					_arm_side = _hold_side
					_holding = false
					_chain2.visible = false
					phase = Phase.HOLD
					_aim(_arm_side, target, 1.0)
				else:
					go(idle_or_fall(), true)
	if _chain and is_instance_valid(_chain) and (phase != Phase.BACK or _len > 0.0):
		var open := 1.0 if phase == Phase.OUT else (1.0 - 0.7 * clampf(_bite / BITE_TIME, 0.0, 1.0) if phase == Phase.BITE else 0.3)
		var coil := 1.0 if phase == Phase.OUT or phase == Phase.BACK else (0.25 if phase != Phase.BITE else 1.0 - 0.75 * clampf(_bite / BITE_TIME, 0.0, 1.0))
		_chain.set_ends(_hand(_arm_side), _tip, open, coil)
	if _holding and _chain2 and is_instance_valid(_chain2):
		_chain2.set_ends(_hand(_hold_side), _hold_target, 0.3, 0.25)
	return true


## Holding on: the body turned towards _face_want at HOLD_TURN.
func _turn_to_want(delta: float) -> void:
	if _face_want == Vector3.ZERO:
		return
	var a := actor.facing.signed_angle_to(_face_want, Vector3.UP)
	# (in real time: lining up a shot slows the world, the turn round to it stays quick)
	var real := delta / maxf(Engine.time_scale, 0.01)
	var step := clampf(a, -HOLD_TURN * real, HOLD_TURN * real)
	actor.facing = actor.facing.rotated(Vector3.UP, step).normalized()


## While the other arm goes out from holding on: the holding pose kept (sway / settle).
func _hold_pose(delta: float) -> void:
	if not _holding:
		return
	_turn_to_want(delta)
	if _ceiling:
		_sway(delta)
	else:
		_settle(delta)


## Pulled along the arm, arm first.
func _reel(delta: float) -> void:
	var to := _arrive - actor.global_position
	var dist := to.length()
	_reel_v = minf(_reel_v + REEL_ACCEL * delta, REEL_PEAK)
	_reel_v = minf(_reel_v, maxf(sqrt(2.0 * REEL_EASE * dist), REEL_MIN))
	var step := _reel_v * delta
	# the body pitched along the line (less climbing steeply), the legs trailing
	# (from the hand's height: the line the body lies along runs feet - hand - claw)
	var dir := (target - (actor.global_position + Vector3.UP * 1.95 * body_k())).normalized()
	var off_vertical := acos(clampf(dir.y, -1.0, 1.0))  # (0 straight up, PI/2 level)
	var want := -minf(off_vertical, FLY_MAX) * clampf(_reel_v / 4.0, 0.0, 1.0)
	_tilt = lerpf(_tilt, want, clampf(14.0 * delta, 0.0, 1.0))
	actor.set_meta(&"pose_fly", clampf(_reel_v / 8.0, 0.0, 1.0))
	if dist <= step:
		actor.global_position = _arrive
		_on_arrive()
		return
	var col := actor.move_and_collide(to.normalized() * step)
	if col and col.get_normal().y > 0.7:
		# (the ground on the way: slid along it)
		col = actor.move_and_collide(col.get_remainder().slide(col.get_normal()))
	if col and dist > 0.6 * body_k():
		# (hit something on the way: the claw lets go)
		let_go(Vector3.ZERO, false)


## Clinging to a wall: the body swings in from its flight pitch and settles leaning out.
func _settle(delta: float) -> void:
	if _settle_t < 0.0:
		return
	_settle_t += delta
	var acc := -SETTLE_W * SETTLE_W * (_tilt - WALL_LEAN) - 2.0 * SETTLE_DAMP * _tilt_v * 0.5
	_tilt_v += acc * delta
	_tilt += _tilt_v * delta


## Hanging under a ceiling: a damped pendulum about the hand; lowering / climbing on the arm.
func _sway(delta: float) -> void:
	var st: Vector2 = actor.intent.stick if actor.intent.get(&"stick") != null else Vector2.ZERO
	if phase == Phase.HOLD:
		var want := clampf(_drop - st.y * LOWER_SPEED * delta, CEILING_MIN, CEILING_MAX * body_k())
		if want > _drop:
			# (not into the floor: stop a little above it)
			var floor := ray(actor.global_position + Vector3.UP * 0.3, Vector3.DOWN, want - _drop + 0.35)
			if not floor.is_empty():
				want = _drop
		# (letting out / taking in sets it swinging a little)
		_tilt_v += (want - _drop) * 0.6 * signf(_tilt_v + 0.001)
		_drop = want
		actor.global_position = _ceiling_origin()
	var L := maxf(_drop + 1.0 * body_k(), 0.5)
	var acc := -(9.8 / L) * sin(_tilt) - 2.0 * SWAY_DAMP * _tilt_v
	_tilt_v += acc * delta
	_tilt += _tilt_v * delta


func _on_arrive() -> void:
	actor.set_meta(&"pose_fly", 0.0)
	var n := flat(normal)
	if _ceiling:
		n = Vector3.ZERO
	elif normal.y > 0.7 or _lands:
		if n != Vector3.ZERO and _lands:
			actor.facing = -n
		actor.set_meta(&"pose_land", 1.0)
		_tilt = 0.0
		go(&"Idle", true)
		return
	# a ledge within reach above the claw: hang from it
	var hang := sibling(&"Hang") as LocoHang
	if hang and n != Vector3.ZERO and not _ceiling:
		var ledge := find_ledge(actor.global_position, -n, 1.4 * body_k(), 2.3 * body_k())
		if not ledge.is_empty() and hang.hang_at(ledge):
			return
	# a climbable wall: hold it
	if not _ceiling:
		var wall := ray(actor.global_position + Vector3.UP * _center, -n, 1.0)
		var climb := sibling(&"Climb") as LocoClimb
		if climb and climbable(wall) and climb.has_method(&"grab_at") and climb.call(&"grab_at", wall, false):
			return
	phase = Phase.HOLD
	# (on a wall: turning round out from it - the back to the wall, as Link)
	_face_want = n if n != Vector3.ZERO else actor.facing
	actor.set_meta(&"pose_crouch", 0.0)
	actor.set_meta(&"pose_wall", 0.0 if _ceiling else 1.0)  # (on a wall: knees up and out, feet back on it)
	# (snapped into the hold: no ragdoll swing from the flight pose)
	if _ceiling:
		# hanging straight under the claw, the arm up; a small swing left from the flight
		_tilt = clampf(-_tilt * 0.15, -SWAY_MAX, SWAY_MAX)
		if absf(_tilt) < SWAY_MIN:
			_tilt = SWAY_MIN * signf(_tilt + 0.001)
		_tilt_v = 0.0
		actor.set_meta(&"pose_free_out", 0.0)  # (the free arm hangs)
	else:
		# crouched on the wall at once: leaning out, knees bent, feet on it
		_tilt = WALL_LEAN
		_tilt_v = 0.0
		_settle_t = -1.0
		actor.set_meta(&"pose_free_out", 1.0)
	actor.lean_snap = true
	actor.set_meta(&"pose_snap", true)


## Back on the ground or falling.
func idle_or_fall() -> StringName:
	return &"Idle" if actor.is_on_floor() else fall_state
