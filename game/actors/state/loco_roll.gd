class_name LocoRoll
extends ActorState
## The dodge roll (the Roll button; TUNIC's): a forward tumble the way the stick points (or
## facing, stick at rest), quick off the mark and slowing, then a short get-up. Invincible for
## CombatTuning.roll_iframes from roll_iframes_from (tag "invulnerable": Combat lets those hits
## through nothing). An attack pressed mid-tumble swings as the get-up starts; another roll in
## the get-up's end chains. Off a ledge mid-roll it falls. MotionPose draws the tumble (meta
## "pose_roll": progress through the tumble, weight).

@export var fall_state: StringName = &"Fall"
@export var idle_state: StringName = &"Idle"
@export var walk_state: StringName = &"Walk"
@export var run_state: StringName = &"Run"

var _dir := Vector3.FORWARD
var _air := 0.0
var _buffered := false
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
	_dir = m.normalized() if m.length() > 0.2 else actor.facing
	actor.facing = _dir
	_air = 0.0
	_t = 0.0
	_buffered = false
	actor.set_meta(&"pose_snap", false)


func exit(_next: ActorState) -> void:
	# (upright - a whole turn - weight 0: MotionPose eases the curl out from here)
	actor.set_meta(&"pose_roll", Vector2(1.0, 0.0))
	actor.remove_meta(&"invulnerable")
	if _buffered:
		actor.intent.press(&"attack")


## The speed the tumble ends at: the run (or walk) the stick asks for along the roll, 0 at rest.
func _end_speed() -> float:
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
	return _t < CombatTuning.shared().roll_time


func update(delta: float) -> void:
	_t += delta
	var t := CombatTuning.shared()
	var k := actor.size
	var T := t.roll_time
	# speed: the stick held, the tumble ends at the speed the stick asks (a run: run -> roll ->
	# run with no stop), faster at the start so it still covers roll_distance - v_end + (peak -
	# v_end)(1 - u^2), which averages v_end + 2/3 (peak - v_end); the stick let go, it eases to
	# a stop and the get-up drifts.
	var v := 0.0
	var v_end := _end_speed()
	if _t < T:
		var u := _t / T
		var avg := t.roll_distance * k / T
		var peak := v_end + 1.5 * maxf(avg - v_end, 0.0)
		v = v_end + (peak - v_end) * (1.0 - u * u)
	elif v_end > 0.0:
		v = v_end  # (handing back to the run this frame)
	else:
		var g := clampf((_t - T) / maxf(t.roll_getup, 0.01), 0.0, 1.0)
		v = t.roll_getup_distance * k / maxf(t.roll_getup, 0.01) * 2.0 * (1.0 - g)
	actor.velocity.x = _dir.x * v
	actor.velocity.z = _dir.z * v
	var inv := _t >= t.roll_iframes_from and _t < t.roll_iframes_from + t.roll_iframes
	if inv:
		actor.set_meta(&"invulnerable", true)
	elif actor.has_meta(&"invulnerable"):
		actor.remove_meta(&"invulnerable")
	actor.set_meta(&"pose_roll", Vector2(clampf(_t / T, 0.0, 1.0) * t.roll_turns, 1.0 if _t < T else 1.0 - clampf((_t - T) / maxf(t.roll_getup, 0.01), 0.0, 1.0)))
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
	if _t >= T + t.roll_getup * t.roll_chain_from and actor.intent.take(&"roll"):
		enter(self)  # (chained: the next roll from here)
		_t = 0.0
		return
	if _t >= T + t.roll_getup:
		var m := actor.intent.move.length()
		go(idle_state if m < 0.1 else (run_state if m > 0.7 else walk_state), true)
