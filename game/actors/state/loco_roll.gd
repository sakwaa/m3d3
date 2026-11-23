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


func _init() -> void:
	speed = -1.0  # (sets the velocity itself: momentum kept by the Actor)
	can_turn = false
	tags = PackedStringArray(["rolling"])


func enter(_previous: ActorState) -> void:
	var t := CombatTuning.shared()
	length = t.roll_time + t.roll_getup
	var m := actor.intent.move
	m.y = 0.0
	_dir = m.normalized() if m.length() > 0.2 else actor.facing
	actor.facing = _dir
	_air = 0.0
	_buffered = false
	actor.set_meta(&"pose_snap", false)


func exit(_next: ActorState) -> void:
	actor.set_meta(&"pose_roll", Vector2.ZERO)
	actor.remove_meta(&"invulnerable")
	if _buffered:
		actor.intent.press(&"attack")


## An attack pressed mid-tumble (the player's input): swung as the get-up starts.
func buffer_attack() -> void:
	_buffered = CombatTuning.shared().roll_buffer_attack


## Still in the tumble (not the get-up).
func tumbling() -> bool:
	return time < CombatTuning.shared().roll_time


func update(delta: float) -> void:
	var t := CombatTuning.shared()
	var k := actor.size
	var T := t.roll_time
	# speed: the tumble's distance with a fast start easing off (1.5 (1 - u^2) integrates to 1),
	# the get-up drifting to a stop
	var v := 0.0
	if time < T:
		var u := time / T
		v = t.roll_distance * k / T * 1.5 * (1.0 - u * u)
	else:
		var g := clampf((time - T) / maxf(t.roll_getup, 0.01), 0.0, 1.0)
		v = t.roll_getup_distance * k / maxf(t.roll_getup, 0.01) * 2.0 * (1.0 - g)
	actor.velocity.x = _dir.x * v
	actor.velocity.z = _dir.z * v
	var inv := time >= t.roll_iframes_from and time < t.roll_iframes_from + t.roll_iframes
	if inv:
		actor.set_meta(&"invulnerable", true)
	elif actor.has_meta(&"invulnerable"):
		actor.remove_meta(&"invulnerable")
	actor.set_meta(&"pose_roll", Vector2(clampf(time / T, 0.0, 1.0) * t.roll_turns, 1.0 if time < T else 1.0 - clampf((time - T) / maxf(t.roll_getup, 0.01), 0.0, 1.0)))
	if time >= T and _buffered:
		# (the get-up given up for the swing: back on the feet, the attack pressed on exit)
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
	if time >= T + t.roll_getup * t.roll_chain_from and actor.intent.take(&"roll"):
		enter(self)  # (chained: the next roll from here)
		time = 0.0
		return
	if time >= length:
		var m := actor.intent.move.length()
		go(idle_state if m < 0.1 else (run_state if m > 0.7 else walk_state), true)
