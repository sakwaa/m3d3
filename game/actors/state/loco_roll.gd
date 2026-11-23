class_name LocoRoll
extends ActorState
## The dodge roll (the Roll button; TUNIC's): a forward tumble the way the stick points (or
## facing, stick at rest), quick off the mark and slowing, then a short get-up. Invincible for
## CombatTuning.roll_iframes from roll_iframes_from (tag "invulnerable": Combat lets those hits
## through nothing). An attack pressed mid-tumble swings as the get-up starts; another roll in
## the get-up's end chains. Off a ledge mid-roll it falls. MotionPose draws the tumble (meta
## "pose_roll": progress through the tumble, weight; "pose_roll_axis": the turn's model axis,
## signed; "pose_roll_lift": the hips raised, in hip heights).
##
## Z-targeting, the stick picks the kind (CombatTuning side_roll_from / backflip_from):
##   SIDE - Wind Waker's side roll: a sideways tumble round the target, still facing it;
##   BACK - OoT's backflip: a jump back head over heels, facing the same way.
## Either one run into a wall is stopped by it: bounced off, dizzy (DizzyState, open).

enum Kind { FORWARD, SIDE, BACK }

@export var fall_state: StringName = &"Fall"
@export var idle_state: StringName = &"Idle"
@export var walk_state: StringName = &"Walk"
@export var run_state: StringName = &"Run"
## The Action state the wall bump goes to (DizzyState).
@export var dizzy_state: StringName = &"Dizzy"

var kind := Kind.FORWARD
var _side := 1.0  # SIDE: +1 to the actor's right, -1 left
var _radius := 0.0  # SIDE round a target: the distance kept (a circle round it), 0 = none
var _dir := Vector3.FORWARD
var _air := 0.0
var _buffered := false
var _bumped := -1.0  # a wall stopped it: the turn it got to (else < 0)
var _t := 0.0  # (its own clock: `time` follows the run clip's phase - sync_phase)


func _init() -> void:
	speed = -1.0  # (sets the velocity itself: momentum kept by the Actor)
	can_turn = false
	tags = PackedStringArray(["rolling"])
	# (the run's clip carries on under the tumble, in phase: no restart either side)
	animation = &"Run"
	sync_phase = true


func enter(_previous: ActorState) -> void:
	var m := actor.intent.move
	m.y = 0.0
	kind = Kind.FORWARD
	_dir = m.normalized() if m.length() > 0.2 else actor.facing
	if actor.z_targeting() and m.length() > 0.2:
		var ahead := _ahead()
		var off := rad_to_deg(ahead.angle_to(m.normalized()))
		var t := CombatTuning.shared()
		if off >= t.backflip_from:
			kind = Kind.BACK
			actor.facing = ahead
			_dir = -ahead
		elif off >= t.side_roll_from:
			kind = Kind.SIDE
			actor.facing = ahead
			_side = 1.0 if ahead.cross(Vector3.UP).dot(m) > 0.0 else -1.0
			_radius = 0.0
			if is_instance_valid(actor.face_target):
				var to := actor.global_position - actor.face_target.global_position
				to.y = 0.0
				_radius = to.length()
			_dir = _side_dir()
	if kind == Kind.FORWARD:
		actor.facing = _dir
	var axis := Vector3.RIGHT * -1.0  # (forward: head over heels round the model's right axis)
	if kind == Kind.BACK:
		axis = Vector3.RIGHT
	elif kind == Kind.SIDE:
		axis = Vector3.FORWARD * _side  # (model faces -Z: round the forward axis, the way it goes)
	actor.set_meta(&"pose_roll_axis", axis)
	_air = 0.0
	_t = 0.0
	_bumped = -1.0
	_buffered = false
	actor.set_meta(&"pose_snap", false)


func exit(_next: ActorState) -> void:
	# (upright - a whole turn - weight 0: MotionPose eases the curl out from here; stopped by a
	# wall part way, the turn it got to: MotionPose eases that back to upright)
	actor.set_meta(&"pose_roll", Vector2(_bumped if _bumped > 0.0 else 1.0, 0.0))
	actor.set_meta(&"pose_roll_lift", 0.0)
	actor.remove_meta(&"invulnerable")
	if _buffered:
		actor.intent.press(&"attack")


## Where Z-targeting faces: the target, else the held facing (Parallel).
func _ahead() -> Vector3:
	var a := actor.facing
	if is_instance_valid(actor.face_target):
		a = actor.face_target.global_position - actor.global_position
	elif actor.face_dir != Vector3.ZERO:
		a = actor.face_dir
	a.y = 0.0
	return a.normalized() if a.length() > 0.01 else actor.facing


## SIDE: round the target, on a circle at the distance it started from (Z-targeting a target),
## straight across the facing (Parallel); the target let go mid-roll, on the way it was going.
func _side_dir() -> Vector3:
	if not actor.z_targeting():
		return _dir
	var tangent := _ahead().cross(Vector3.UP).normalized() * _side
	if _radius <= 0.0 or not is_instance_valid(actor.face_target):
		return tangent
	var out := actor.global_position - actor.face_target.global_position
	out.y = 0.0
	var r := out.length()
	if r < 0.01:
		return tangent
	# (steered back onto the circle: straight along the tangent drifts outwards)
	var d := tangent - out / r * clampf((r - _radius) * 2.0, -0.6, 0.6)
	return d.normalized()


func _times() -> Vector2:
	var t := CombatTuning.shared()
	match kind:
		Kind.SIDE:
			return Vector2(t.side_roll_time, t.side_roll_getup)
		Kind.BACK:
			return Vector2(t.backflip_time, t.backflip_land)
	return Vector2(t.roll_time, t.roll_getup)


func _distance() -> float:
	var t := CombatTuning.shared()
	match kind:
		Kind.SIDE:
			return t.side_roll_distance
		Kind.BACK:
			return t.backflip_distance
	return t.roll_distance


## The speed the tumble ends at: the run (or walk) the stick asks for along the roll, 0 at rest
## (and after a backflip: it lands).
func _end_speed() -> float:
	if kind == Kind.BACK:
		return 0.0
	var m := actor.intent.move
	m.y = 0.0
	if m.length() < 0.3:
		return 0.0
	var st := machine.states.get(run_state if m.length() > 0.7 else walk_state) as ActorState
	var full := st.speed if st and st.speed > 0.0 else 0.0
	return full * clampf(m.normalized().dot(_dir), 0.0, 1.0)


## An attack pressed mid-tumble (the player's input): swung as the get-up starts.
func buffer_attack() -> void:
	_buffered = CombatTuning.shared().roll_buffer_attack


## Still in the tumble (not the get-up).
func tumbling() -> bool:
	return _t < _times().x


func update(delta: float) -> void:
	_t += delta
	var t := CombatTuning.shared()
	var k := actor.size
	var times := _times()
	var T := times.x
	var getup := times.y
	# (Z-targeting: facing the target throughout; let go mid-roll, it carries on the way it was
	# going, facing as it was)
	if kind == Kind.SIDE:
		_dir = _side_dir()
		if actor.z_targeting():
			actor.facing = _ahead()
	elif kind == Kind.BACK and actor.z_targeting():
		actor.facing = _ahead()
		_dir = -actor.facing
	# Side roll / backflip into a wall: stopped by it, bounced off, dizzy.
	if kind != Kind.FORWARD and t.wall_dizzy and _t > 0.04 and _t < T and _hit_wall():
		return
	# speed: the stick held, the tumble ends at the speed the stick asks (a run: run -> roll ->
	# run with no stop), faster at the start so it still covers its distance - v_end + (peak -
	# v_end)(1 - u^2), which averages v_end + 2/3 (peak - v_end); the stick let go, it eases to
	# a stop and the get-up drifts. (The backflip: even through the air, then lands.)
	var v := 0.0
	var v_end := _end_speed()
	if _t < T:
		var u := _t / T
		var avg := _distance() * k / T
		if kind == Kind.BACK:
			v = avg
		else:
			var peak := v_end + 1.5 * maxf(avg - v_end, 0.0)
			v = v_end + (peak - v_end) * (1.0 - u * u)
	elif v_end > 0.0:
		v = v_end  # (handing back to the run this frame)
	else:
		var g := clampf((_t - T) / maxf(getup, 0.01), 0.0, 1.0)
		v = t.roll_getup_distance * k / maxf(getup, 0.01) * 2.0 * (1.0 - g) * (0.4 if kind == Kind.BACK else 1.0)
	actor.velocity.x = _dir.x * v
	actor.velocity.z = _dir.z * v
	var inv := _t >= t.roll_iframes_from and _t < t.roll_iframes_from + t.roll_iframes
	if inv:
		actor.set_meta(&"invulnerable", true)
	elif actor.has_meta(&"invulnerable"):
		actor.remove_meta(&"invulnerable")
	var u2 := clampf(_t / T, 0.0, 1.0)
	actor.set_meta(&"pose_roll", Vector2(u2 * (t.roll_turns if kind == Kind.FORWARD else 1.0), 1.0 if _t < T else 1.0 - clampf((_t - T) / maxf(getup, 0.01), 0.0, 1.0)))
	# (the backflip's arc: up and down over the flip, in hip heights)
	actor.set_meta(&"pose_roll_lift", t.backflip_height / 0.95 * 4.0 * u2 * (1.0 - u2) if kind == Kind.BACK else 0.0)
	if _t >= T and (_buffered or v_end > 0.0):
		# (moving on: straight back into the run at its speed, no get-up; or the get-up given up
		# for the swing - the attack pressed on exit)
		var mv := actor.intent.move.length()
		go(idle_state if mv < 0.1 else (run_state if mv > 0.7 else walk_state), true)
		return
	if not actor.is_on_floor():
		_air += delta
		if _air > 0.1 and fall_state != &"":
			go(fall_state, true)
			return
	else:
		_air = 0.0
	if _t >= T + getup * t.roll_chain_from and actor.intent.take(&"roll"):
		enter(self)  # (chained: the next roll from here)
		_t = 0.0
		return
	if _t >= T + getup:
		var m := actor.intent.move.length()
		go(idle_state if m < 0.1 else (run_state if m > 0.7 else walk_state), true)


## Moving into a wall (last frame's slide): bounce off it, dizzy. True if it did.
func _hit_wall() -> bool:
	if not actor.is_on_wall():
		return false
	var n := actor.get_wall_normal()
	n.y = 0.0
	if n.length() < 0.1 or n.normalized().dot(-_dir) < 0.5:
		return false  # (a glance along it: slides on)
	n = n.normalized()
	var t := CombatTuning.shared()
	_bumped = maxf(clampf(_t / _times().x, 0.0, 1.0), 0.001)
	actor.velocity.x = 0.0
	actor.velocity.z = 0.0
	actor.impulse = n * Actor.impulse_for(t.dizzy_bounce * actor.size)
	actor.remove_meta(&"invulnerable")
	go(idle_state, true)
	actor.react(dizzy_state)
	return true
