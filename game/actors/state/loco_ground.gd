class_name LocoGround
extends ActorState
## Locomotion on the ground (idle, walk, run): picks the next ground state from the
## movement input's strength, jumps on "jump", falls when the floor drops away.
## Separate up / down thresholds (`faster_above` > `slower_below`) stop an input held near
## the boundary from flickering between walk and run.

## Below this input strength: go to `idle_state` (empty = this is idle).
@export var min_input := 0.1
@export var idle_state: StringName = &"Idle"
## From idle: the state to start moving in.
@export var move_state: StringName
@export var faster: StringName
@export_range(0.0, 1.0) var faster_above := 0.7
@export var slower: StringName
@export_range(0.0, 1.0) var slower_below := 0.6
@export var jump_state: StringName = &"Jump"
## The dodge roll (intent "roll").
@export var roll_state: StringName
## Running off a ledge this fast (CombatTuning.ledge_jump_above of run_speed) jumps from it
## (OoT's auto-jump; there's no jump button) instead of falling.
@export var ledge_jump_state: StringName
@export var fall_state: StringName = &"Fall"
## Walking into a climbable wall grabs it (a LocoClimb state; empty = can't climb).
@export var climb_state: StringName
## Walking into a ledge low enough climbs it, OoT style (ClimbTuning "Ledge climb"): hops up
## onto it (ledge_hop_state, a LocoAir jump), climbs up (this LocoPullUp state), or jumps up
## and hangs from it (ledge_hop_state again; the air state's climb_state catches it). Not over
## a NoClimbZone or a wall / top painted No ledge grab. Empty = never.
@export var ledge_climb_state: StringName
@export var ledge_hop_state: StringName
## Holding Grab facing a PushBlock's face takes hold of it (a LocoPush state; empty = can't).
@export var push_state: StringName
## Holding Grab beside a Capstan's spoke takes hold of it (a LocoCapstan state; empty = can't).
@export var capstan_state: StringName
## Seconds off the floor before falling (walking off ledges; small bumps don't count).
@export var coyote_time := 0.12
@export_group("Z-targeting")
## While Z-targeting (Actor.z_targeting): standing is `z_stance` (battle-ready), moving left /
## right / back relative to the facing are the strafes, forward is `z_forward` (walking at
## the target as usual). Empty = no change.
@export var z_stance: StringName
@export var z_left: StringName
@export var z_right: StringName
@export var z_back: StringName
@export var z_forward: StringName
## One of those: without Z-targeting it hands back to `idle_state` / `z_forward`.
@export var z_only := false
@export_group("Analog gait")
## > 0: the speed follows the stick (a controller's) instead of the state's fixed `speed`: from
## `creep` x `walk_speed` at the lightest push up to `walk_speed` at `walk_full`, then blending
## into the run up to `run_speed` at `run_full`. Actor.gait (the pose: MotionPose's walk over
## the run clip) and the clip's rate (steps a second) follow. Walk / run states both set: each
## clamps the stick at its own switch (`faster_above` / `slower_below`), so the hand-over is
## seamless and a state held in the walk (guarding) walks at most that fast.
@export var run_speed := 0.0
@export var walk_speed := 0.0
@export var creep := 0.45
@export var walk_full := 0.5
@export var run_full := 0.95
## Walk cycles a second at the creep and at `walk_speed` (the run clip's own at the run: 24
## frames a step at the slow end - the walk cycle tutorial's 24-frame cycle).
@export var walk_rate := Vector2(0.95, 1.3)
@export_group("")

## (the pose's gait eased - a stick snapped full doesn't snap the body into the run)
const GAIT_RATE := 3.0

var _air := 0.0
var _gait_fresh := false
var _into_wall := 0.0  # seconds pushed into a wall (ledge climbs)


## Crossfade into this state's clip from another ground state's (idle / walk / run): in pixel
## rooms the animation steps at 24 fps, and the base 0.1 s was two or three visible steps -
## a cut. (Only when it's left at the base value.)
const GROUND_BLEND := 0.2


func _ready() -> void:
	if is_equal_approx(blend_time, 0.1):
		blend_time = GROUND_BLEND


func enter(previous: ActorState) -> void:
	_air = 0.0
	# (starting off: straight into the gait the stick asks for, not eased from the last)
	_gait_fresh = not (previous is LocoGround and (previous as LocoGround).run_speed > 0.0)


func update(delta: float) -> void:
	if not actor.is_on_floor():
		_air += delta
		# (off the edge at a run: jumps from it at once - the jump state is forced, it normally
		# needs the floor)
		var hv := Vector2(actor.velocity.x, actor.velocity.z).length()
		if ledge_jump_state != &"" and run_speed > 0.0 and actor.velocity.y <= 0.5 \
				and hv >= run_speed * CombatTuning.shared().ledge_jump_above:
			go(ledge_jump_state, true)
			return
		if _air > coyote_time and fall_state != &"":
			go(fall_state)
			return
	else:
		_air = 0.0
	if push_state != &"" and actor.intent.held(&"grab"):
		var push := machine.states.get(push_state) as LocoPush
		if push and push.try_grab():
			return
	if capstan_state != &"" and actor.intent.held(&"grab"):
		var cap := machine.states.get(capstan_state) as LocoCapstan
		if cap and cap.try_grab():
			return
	if climb_state != &"" and actor.intent.move.length() > 0.3:
		var climb := machine.states.get(climb_state) as LocoClimb
		if climb and climb.try_grab(actor.intent.move):
			return
	if ledge_climb_state != &"" and _try_ledge_climb(delta):
		return
	if roll_state != &"" and actor.intent.take(&"roll"):
		go(roll_state)
		return
	if jump_state != &"" and actor.intent.take(&"jump"):
		go(jump_state)
		return
	var m := actor.intent.move.length()
	if run_speed > 0.0:
		_analog(m, delta)
	if z_stance != &"" and actor.z_targeting():
		var want := _z_state(m)
		if want != &"" and want != name:
			go(want)
			return
		if want != &"" or z_only:
			return
	elif z_only:
		go(idle_state if m < min_input else z_forward)
		return
	if m < min_input:
		if idle_state != &"" and idle_state != name:
			go(idle_state)
	elif move_state != &"":
		go(move_state)
	elif faster != &"" and m > faster_above:
		go(faster)
	elif slower != &"" and m < slower_below:
		go(slower)


## OoT's ledge climbs: pushed into a wall long enough with a ledge in reach over it - a hop,
## a climb up (short or full) or a jump up to hang, by its height. True if one started.
func _try_ledge_climb(delta: float) -> bool:
	var mv := Vector3(actor.intent.move.x, 0.0, actor.intent.move.z)
	if not actor.is_on_floor() or mv.length() < 0.5:
		_into_wall = 0.0
		return false
	var wall := Vector3.ZERO
	for i in actor.get_slide_collision_count():
		var n := actor.get_slide_collision(i).get_normal()
		if absf(n.y) < 0.5 and Vector3(n.x, 0.0, n.z).normalized().dot(-mv.normalized()) > 0.7:
			wall = Vector3(n.x, 0.0, n.z).normalized()
			break
	if wall == Vector3.ZERO:
		_into_wall = 0.0
		return false
	_into_wall += delta
	var t := ClimbTuning.shared()
	if _into_wall < minf(t.hop_delay, t.climb_delay):
		return false
	var pull := machine.states.get(ledge_climb_state) as LocoPullUp
	if pull == null:
		return false
	pull.read_capsule()
	var k := actor.size
	var tall := 1.6 * k
	var top_band := 0.0
	for b in [t.hop_max, t.low_max, t.high_max, t.grab_max]:
		if b <= 0.0:
			break
		top_band = b
	if top_band <= 0.0:
		return false
	var feet := actor.global_position
	# (from just under the step-up's top: the two overlap - a 2 cm gap between them left a 0.3 m
	# step neither stepped nor hopped once the player grew to 0.91)
	var ledge := pull.find_ledge(feet, -wall, Actor.STEP_MAX * k - 0.01, top_band * tall)
	if ledge.is_empty() or NoClimbZone.blocks(get_tree(), ledge.edge):
		return false
	var h: float = ledge.top.y - feet.y
	var band := 0
	for b in [t.hop_max, t.low_max, t.high_max, t.grab_max]:
		if h <= b * tall:
			break
		band += 1
	if _into_wall < (t.hop_delay if band == 0 else t.climb_delay):
		return false
	var into: Vector3 = -ledge.normal
	if band < 3:
		var spot := pull.pull_up_spot(ledge.edge, into)
		if spot == Vector3.INF:
			return false
		actor.facing = into
		if band == 0:
			return _launch(sqrt(2.0 * _jump_gravity() * (h + t.hop_clear * k)), into * t.hop_speed * sqrt(k))
		_into_wall = 0.0
		return pull.start(spot, t.low_time if band == 1 else t.high_time)
	# (too high to climb: a jump straight up, the hands to the edge - the air state hangs from it)
	if not pull.can_grab():
		return false
	actor.facing = into
	var rise := maxf(h - ClimbState.HANDS * k + 0.1 * k, 0.1)
	return _launch(sqrt(2.0 * _jump_gravity() * rise), into * 0.3)


func _launch(up: float, across: Vector3) -> bool:
	var air := machine.states.get(ledge_hop_state) as LocoAir
	if air == null:
		return false
	air.launch_once = up
	air.carry_once = across
	actor.velocity.x = across.x
	actor.velocity.z = across.z
	_into_wall = 0.0
	if go(ledge_hop_state, true):
		return true
	air.launch_once = 0.0
	air.carry_once = Vector3.ZERO
	return false


func _jump_gravity() -> float:
	var air := machine.states.get(ledge_hop_state) as ActorState
	return actor._gravity * (air.gravity_scale if air else 1.0)


## Speed from the stick's strength `m` (clamped at this state's switches), the pose's gait and the
## clip's rate (see Analog gait).
func _analog(m: float, delta: float) -> void:
	var mm := m
	if faster != &"":
		mm = minf(mm, faster_above)
	if slower != &"":
		mm = maxf(mm, slower_below)
	var g := clampf((mm - walk_full) / maxf(run_full - walk_full, 1e-3), 0.0, 1.0)
	if mm < walk_full:
		speed = walk_speed * lerpf(creep, 1.0, clampf((mm - min_input) / maxf(walk_full - min_input, 1e-3), 0.0, 1.0))
	else:
		speed = lerpf(walk_speed, run_speed, g)
	if m < min_input:
		return  # (letting go: held as it was while it comes to a stop)
	var want := smoothstep(0.0, 0.75, g)
	actor.gait = want if _gait_fresh else move_toward(actor.gait, want, GAIT_RATE * delta)
	_gait_fresh = false
	var ap := actor._anim
	var anim := actor.state_animation(self)
	if ap == null or actor.in_hitstop() or ap.current_animation != anim or not ap.has_animation(anim):
		return
	# steps a second from the speed it's really going: a walk's cadence, the run clip's own at the
	# run (a little slower when slower), blended by the gait
	var v := Vector2(actor.velocity.x, actor.velocity.z).length()
	var fw := lerpf(walk_rate.x, walk_rate.y, clampf(inverse_lerp(walk_speed * creep, walk_speed, v), 0.0, 1.0))
	var len := ap.get_animation(anim).length
	var fr := 1.0 / maxf(len, 1e-3) * lerpf(0.8, 1.0, clampf(inverse_lerp(walk_speed, run_speed, v), 0.0, 1.0))
	ap.speed_scale = lerpf(fw, fr, actor.gait) * len


func exit(next: ActorState) -> void:
	if run_speed > 0.0 and not (next is LocoGround and (next as LocoGround).run_speed > 0.0):
		actor.gait = 1.0
		if actor._anim and not actor.in_hitstop():
			actor._anim.speed_scale = 1.0


## The Z-targeting state for input strength `m`: the stance, a strafe by the stick's side of
## the facing, or z_forward ahead (empty: as usual).
func _z_state(m: float) -> StringName:
	if m < min_input:
		return z_stance
	var mv := Vector3(actor.intent.move.x, 0.0, actor.intent.move.z)
	var f := actor.facing
	var a := rad_to_deg(atan2(mv.dot(f.cross(Vector3.UP).normalized()), mv.dot(f)))
	if absf(a) <= 45.0:
		return z_forward if z_only else &""
	if absf(a) >= 135.0:
		return z_back
	return z_right if a > 0.0 else z_left
