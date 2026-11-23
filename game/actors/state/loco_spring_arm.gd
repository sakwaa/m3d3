class_name LocoSpringArm
extends ClimbState
## The spring arm (a hookshot; ItemTargeting starts it at a picked HookPoint - start()):
##   - Out: the arm shoots from the hand at the item's speed; anything in the way first and it
##     springs back (the user stays put).
##   - Bite: at a valid target the claw bites in over BITE_TIME, its prongs closing, the user
##     still.
##   - Reel: the user is pulled along the arm at REEL_SPEED, straight.
##   - Arrive: on a top (floor, ledge top) the user lands there; on a wall with a ledge within
##     reach above, hangs from the ledge (Hang); on a climbable wall, holds it (Climb);
##     otherwise clings to the wall at the claw (Hold: crouched, feet on the wall, the arm up) -
##     Jump / Interact drops, up with a ledge above pulls up. A ceiling target: hangs under it on
##     the arm (Hold), stick down lowers on it (up to CEILING_MAX), up climbs back.
## Arriving: a landing's crouch (MotionPose "pose_land").
## No grip spent. While out or reeling gravity and input are off.

enum Phase { OUT, BITE, REEL, HOLD, BACK }

const REEL_SPEED := 17.0
## Seconds the claw takes to bite into a valid target before the pull starts (its prongs close
## meanwhile; the user holds still).
const BITE_TIME := 0.18
const BACK_SPEED := 45.0
## A hit closer than this short of the target counts as blocked.
const BLOCK_SLACK := 0.25

var phase := Phase.OUT
var target := Vector3.ZERO
var normal := Vector3.UP
var arm_speed := 38.0
var _tip := Vector3.ZERO
var _len := 0.0
var _chain: SpringArmChain
var _arrive := Vector3.ZERO
var _bite := 0.0
var _ceiling := false  # (the target is under a ceiling: hanging on the arm)
var _drop := 0.0  # (hanging from a ceiling: how much arm let out below the claw, m)
const CEILING_MIN := 0.25
const CEILING_MAX := 5.0
const LOWER_SPEED := 2.2
var _lands := false  # (arriving stood on the ground: a low hook on a wall)


func _init() -> void:
	super()
	grip_still = 0.0
	grip_moving = 0.0


## Fires the arm at `p` (on a surface whose normal is `n`) at `arm_speed` m/s.
func start(p: Vector3, n: Vector3, arm_speed := 38.0) -> bool:
	target = p
	normal = n.normalized() if n.length() > 0.01 else Vector3.UP
	self.arm_speed = arm_speed
	return go(name, true)


func enter(_previous: ActorState) -> void:
	read_capsule()
	actor.velocity = Vector3.ZERO
	phase = Phase.OUT
	_len = 0.0
	_tip = _hand()
	var f := flat(target - actor.global_position)
	if f != Vector3.ZERO:
		actor.facing = f.normalized()
	if _chain == null or not is_instance_valid(_chain):
		_chain = SpringArmChain.new()
		actor.get_parent().add_child(_chain)
	_chain.visible = true
	_arrive = _arrive_point()
	actor.set_meta(&"pose_aim", 1.0)
	actor.set_meta(&"pose_aim_at", target)


func exit(_next: ActorState) -> void:
	if _chain and is_instance_valid(_chain):
		_chain.visible = false
	actor.set_meta(&"pose_aim", 0.0)
	actor.set_meta(&"pose_crouch", 0.0)


## The hand the arm leaves from: the right hand bone's (the arm is pointed at the target -
## MotionPose pose_aim), a little past the wrist along the forearm; without a skeleton, a guess.
var _skel: Skeleton3D

func _hand() -> Vector3:
	if _skel == null or not is_instance_valid(_skel):
		var sk := actor.find_children("*", "Skeleton3D", true, false)
		_skel = sk[0] if not sk.is_empty() else null
	if _skel:
		var hi := _skel.find_bone(&"hand_R")
		var fi := _skel.find_bone(&"forearm_R")
		if hi >= 0 and fi >= 0:
			var h := _skel.global_transform * _skel.get_bone_global_pose(hi).origin
			var f := _skel.global_transform * _skel.get_bone_global_pose(fi).origin
			return h + (h - f).normalized() * 0.07 * body_k()
	return _hand_guess()


func _hand_guess() -> Vector3:
	if phase == Phase.HOLD:
		return actor.global_position + Vector3.UP * 2.05 * body_k() + (actor.facing * 0.12 * body_k() if not _ceiling else Vector3.ZERO)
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


func update(_delta: float) -> void:
	if phase == Phase.HOLD:
		if actor.intent.take(&"jump") or actor.intent.take(&"interact"):
			let_go(flat(normal) * 1.2, true)
			return
		# up with a ledge just over the claw: pull up onto it
		var st: Vector2 = actor.intent.stick if actor.intent.get(&"stick") != null else Vector2.ZERO
		if _ceiling:
			return  # (lowering / climbing: move_actor)
		if flat(normal) == Vector3.ZERO:
			return
		if st.y > 0.6 or (actor.intent.move.length() > 0.6 and actor.intent.move.normalized().dot(-flat(normal)) > 0.6):
			var ledge := find_ledge(actor.global_position, -flat(normal), 1.2 * body_k(), 2.6 * body_k())
			if not ledge.is_empty():
				var spot := pull_up_spot(ledge.edge, -flat(normal))
				var up := sibling(pull_up_state) as LocoPullUp
				if spot != Vector3.INF and up:
					up.start(spot, tune.pull_up_time)


func move_actor(delta: float) -> bool:
	var hand := _hand()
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
		Phase.BITE:
			_tip = target
			_bite += delta
			if _bite >= BITE_TIME:
				phase = Phase.REEL
		Phase.REEL:
			var to := _arrive - actor.global_position
			var step := REEL_SPEED * delta
			if to.length() <= step:
				actor.global_position = _arrive
				_on_arrive()
			else:
				var col := actor.move_and_collide(to.normalized() * step)
				if col and col.get_normal().y > 0.7:
					# (the ground on the way: slid along it)
					col = actor.move_and_collide(col.get_remainder().slide(col.get_normal()))
				if col and to.length() > 0.6 * body_k():
					# (hit something on the way: the claw lets go)
					let_go(Vector3.ZERO, false)
					return true
			_tip = target
		Phase.HOLD:
			_tip = target
			actor.velocity = Vector3.ZERO
			if _ceiling:
				# stick down (towards the camera / back) lets arm out, up takes it in
				var st: Vector2 = actor.intent.stick if actor.intent.get(&"stick") != null else Vector2.ZERO
				var want := _drop - st.y * LOWER_SPEED * delta
				want = clampf(want, CEILING_MIN, CEILING_MAX * body_k())
				if want > _drop:
					# (not into the floor: stop a little above it)
					var floor := ray(actor.global_position + Vector3.UP * 0.3, Vector3.DOWN, want - _drop + 0.35)
					if not floor.is_empty():
						want = _drop
				_drop = want
				actor.global_position = _ceiling_origin()
		Phase.BACK:
			_len = maxf(_len - BACK_SPEED * delta, 0.0)
			_tip = hand + (_tip - hand).normalized() * _len if _len > 0.0 else hand
			if _len <= 0.0:
				go(idle_or_fall(), true)
	if _chain and is_instance_valid(_chain) and (phase != Phase.BACK or _len > 0.0):
		var open := 1.0 if phase == Phase.OUT else (1.0 - 0.7 * clampf(_bite / BITE_TIME, 0.0, 1.0) if phase == Phase.BITE else 0.3)
		_chain.set_ends(_hand(), _tip, open)
	return true


func _on_arrive() -> void:
	var n := flat(normal)
	if _ceiling:
		n = Vector3.ZERO
	elif normal.y > 0.7 or _lands:
		if n != Vector3.ZERO and _lands:
			actor.facing = -n
		actor.set_meta(&"pose_land", 1.0)
		go(&"Idle", true)
		return
	# a ledge within reach above the claw: hang from it
	var hang := sibling(&"Hang") as LocoHang
	if hang and n != Vector3.ZERO and not _ceiling:
		var ledge := find_ledge(actor.global_position, -n, 1.4 * body_k(), 2.3 * body_k())
		if not ledge.is_empty() and hang.hang_at(ledge):
			return
	# a climbable wall: hold it
	var wall := ray(actor.global_position + Vector3.UP * _center, -n, 1.0)
	var climb := sibling(&"Climb") as LocoClimb
	if climb and not _ceiling and climbable(wall) and climb.has_method(&"grab_at") and climb.call(&"grab_at", wall, false):
		return
	phase = Phase.HOLD
	actor.facing = -n if n != Vector3.ZERO else actor.facing
	actor.set_meta(&"pose_land", 1.0)
	actor.set_meta(&"pose_crouch", 0.15 if _ceiling else 0.8)  # (on a wall: knees bent, feet on it)


## Back on the ground or falling.
func idle_or_fall() -> StringName:
	return &"Idle" if actor.is_on_floor() else fall_state
