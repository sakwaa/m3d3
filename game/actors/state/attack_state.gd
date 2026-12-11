class_name AttackState
extends ActionState
## A strike. While its "active" window is open, Combat checks every actor of another team
## inside `reach` / `arc` in front of the attacker: a hit, a block (target guarding and
## facing it) or a clash (target mid-swing at us too). Each target is resolved once per
## swing.

@export var damage := 1
## Metres from the attacker's centre to the target's surface.
@export var reach := 1.4
## Degrees in front of the attacker.
@export var arc := 120.0
## Clashes: the heavier attack wins and staggers the other; equal ones both recoil.
@export var weight := 1
## Push given to the target on a hit.
@export var knockback := 4.0
## The blade's line through the swing, in the attacker's space (x right, y up, z forward):
## the impact burst lies along it (OoT remake: vertical chop -> a pillar, side slash -> a
## streak, stab -> forward).
@export var slash_axis := Vector3.UP
## Forward burst when the active window opens (lunges; m/s, fading as `impulse` does).
@export var lunge := 0.0
## Finishers (MM): the blade's trigger starts this much longer and shrinks back to normal
## over `boost_time` seconds.
@export var trigger_boost := 1.0
@export var boost_time := 0.3
## Set by the picker for the next start: step in as the strike lands (MM's forward lunge).
var lunge_next := false
## Its distance (metres).
const STEP_LUNGE := 0.9
## Presses before the "cancel" window (during the swing itself) are dropped, not saved
## (MM: the next attack can only start in the recovery).
@export var drop_early_presses := true
## The last cut of a string (finishers): no attack starts for CombatTuning.string_rest once its
## chain window opens (Actor.attack_rest).
@export var ends_string := false
## The player's swings: their speed from CombatTuning.attack_speed, and once the blow is done
## (attack_move_cancel of the swing) the stick ends the recovery into movement.
@export var player_tuned := false
## Which way the body turns through the cut (MotionPose's swing layer: meta pose_swing): +1 a
## forehand (right to left), -1 a backhand, 0 a chop or stab (the back bends into it instead).
@export var twist := 1.0
## Leaps on starting, if on the ground: speed forward and up (jump slash).
@export var launch := Vector2.ZERO
## Airborne attack (jump slash, OoT): its animation holds its last pose for as long as the
## actor is in the air, then `land_state` (the strike and landing) takes over when the
## ground is `land_lead` seconds away at the current fall speed, so the blow lands on
## contact whatever the height.
@export var land_state: StringName
@export var land_lead := 0.17  # (~0.13 s actual: the fall keeps speeding up)

## Actors this swing already resolved against.
var resolved := {}
## The strike point this swing aims at (Combat.aim_swing), or null.
var aim: StrikePoint
## The blade (base, tip: world) last frame, for sweeping it (Combat).
var last_blade: Array = []
## Targets in reach the blade hasn't touched yet (Combat.settle when the window closes).
var pending := {}
var _lunged := false
var _queued := false  # an early press held for the cancel window (CombatTuning.attack_buffer)
var _lunge_now := false
var _was_active := false
var _rested := false
var _swing_time := 0.0  # (s in this swing, game time: hitstops not counted)


func enter(previous: ActorState) -> void:
	super.enter(previous)
	resolved.clear()
	pending.clear()
	_lunge_now = lunge_next
	lunge_next = false
	_was_active = false
	last_blade = []
	_lunged = false
	_queued = false
	_rested = false
	_swing_time = 0.0
	if player_tuned:
		time_scale = _beat_speed(0.0)
		reach = CombatTuning.shared().sword_reach * actor.size
	Combat.aim_swing(self)
	if launch != Vector2.ZERO and actor.is_on_floor():
		actor.velocity = actor.facing * launch.x + Vector3.UP * launch.y


## The playback rate at progress `p` (CombatTuning.swing_beats): see there.
func _beat_speed(p: float) -> float:
	var t := CombatTuning.shared()
	if not t.swing_beats or not windows.has(&"active"):
		return t.attack_speed
	var w: Vector2 = windows[&"active"]
	if p < w.x:
		return t.beat_apex if p >= w.x * (1.0 - t.beat_apex_share) else t.beat_windup
	if p < w.y:
		return t.beat_strike
	if p < w.y + t.beat_follow / maxf(length, 0.01):
		return t.beat_follow_speed
	return t.beat_settle


## Whether the next cut may start now: the chain ("cancel") window, and for the player's
## swings CombatTuning.chain_after since this one started.
func chain_open() -> bool:
	return in_window(&"cancel") and (not player_tuned or _swing_time >= CombatTuning.shared().chain_after)


## Seconds (real, at the playback rate now) until the chain window opens; <= 0 once it has.
func _to_cancel() -> float:
	var w: Vector2 = windows[&"cancel"]
	return (w.x - progress()) * length / maxf(time_scale, 0.01)


## Where the swing is (MotionPose): -1 the wind-up's peak, through 0 to +1 at the end of the
## blow, holding there through the follow-through, back to 0 by the end.
func swing_phase() -> float:
	if not windows.has(&"active"):
		return 0.0
	var w: Vector2 = windows[&"active"]
	var p := progress()
	if p < w.x:
		return -smoothstep(0.0, w.x, p)
	if p < w.y:
		return lerpf(-1.0, 1.0, (p - w.x) / maxf(w.y - w.x, 1e-3))
	var hold := w.y + CombatTuning.shared().beat_follow / maxf(length, 0.01)
	return 1.0 - smoothstep(hold, 1.0, p)


func update(delta: float) -> void:
	if player_tuned:
		time_scale = _beat_speed(progress())
		actor.set_anim_speed(time_scale)
		actor.set_meta(&"pose_swing", Vector3(swing_phase(), twist, 1.0))
	if land_state != &"" and time > 0.1 and _ground_close():
		go(land_state, true)
		return
	_swing_time += delta
	var t := CombatTuning.shared()
	# (the player's next cut waits for the chain window AND chain_after: whichever is later)
	var open := chain_open()
	if drop_early_presses and windows.has(&"cancel") and not open:
		if actor.intent.take(&"attack") and player_tuned and t.attack_buffer \
				and maxf(_to_cancel(), t.chain_after - _swing_time) <= t.attack_buffer_lead:
			_queued = true  # (held for the window - TUNIC; MM drops it; mashed early: dropped)
	if ends_string and player_tuned and not _rested and open:
		_rested = true
		actor.attack_rest = t.string_rest
	if _queued and open:
		_queued = false
		actor.intent.press(&"attack")
	super.update(delta)
	if machine.current != self:
		return  # (a press just chained the next cut: nothing below is this swing's any more)
	var active := in_window(&"active")
	if _was_active and not active and not pending.is_empty():
		Combat.settle(self)
	_was_active = active
	if (lunge > 0.0 or _lunge_now) and not _lunged and in_window(&"active"):
		_lunged = true
		actor.impulse = actor.facing * maxf(lunge, Actor.impulse_for(STEP_LUNGE) if _lunge_now else 0.0)
		actor.set_meta(&"pose_lunge", int(actor.get_meta(&"pose_lunge", 0)) + 1)  # (MotionPose: the back foot pushes off)
	# moving off: the recovery given up for the stick (an attack press waiting still chains)
	if player_tuned and land_state == &"" and progress() >= _move_cancel_at() \
			and actor.intent.move.length() > 0.3 and not actor.intent.pressed(&"attack") and not _queued and next_state != &"":
		if go(next_state, true):
			# (off at a stride, not from a standstill: part of the run's speed at once)
			var loco := actor.machine(&"Locomotion")
			var run := loco.states.get(&"Run") as ActorState if loco else null
			var mv := actor.intent.move
			mv.y = 0.0
			if loco and loco.current and loco.current.name == &"Idle":
				loco.request(&"Run" if mv.length() > 0.7 else &"Walk", true)  # (not a frame stood in Idle)
			if run and run.speed > 0.0 and actor.is_on_floor():
				var v := mv.normalized() * run.speed * CombatTuning.shared().attack_move_kick * minf(mv.length(), 1.0)
				actor.velocity.x = v.x
				actor.velocity.z = v.z


func exit(next: ActorState) -> void:
	super.exit(next)
	if player_tuned:
		actor.set_meta(&"pose_swing", Vector3(0.0, twist, 0.0))


## Where (progress) the stick may end this swing: its blow's end (the "active" window's) plus
## CombatTuning.attack_move_after seconds; without windows, attack_move_cancel of it.
func _move_cancel_at() -> float:
	var t := CombatTuning.shared()
	if windows.has(&"active"):
		return windows[&"active"].y + t.attack_move_after * time_scale / maxf(length, 0.01)
	return t.attack_move_cancel


## How long the blade's trigger is now (1 = as made; finishers start longer).
func trigger_scale() -> float:
	return lerpf(trigger_boost, 1.0, clampf(time / maxf(boost_time, 0.01), 0.0, 1.0))


## Whether `target` is inside this swing's reach and arc. With strike points, measured to
## the nearest of them (a long body's head is far from its middle).
func reaches(target: Actor) -> bool:
	var points := StrikePoint.of(target)
	if not points.is_empty():
		for p in points:
			p.place()
			var tp := p.global_position - actor.global_position
			var h := Vector2(tp.x, tp.z)
			if h.length() - p.radius > reach or absf(tp.y) > 2.2:
				continue
			if h.length() < 0.01 or Vector2(actor.facing.x, actor.facing.z).dot(h.normalized()) >= cos(deg_to_rad(arc * 0.5)):
				return true
		return false
	var to := target.global_position - actor.global_position
	if absf(to.y) > 1.5:
		return false
	to.y = 0.0
	var d := to.length()
	if d > reach + target.radius:
		return false
	return d < 0.01 or actor.facing.dot(to / d) >= cos(deg_to_rad(arc * 0.5))


## (Reused every call: no per-ray allocation.)
var _ray_q := PhysicsRayQueryParameters3D.new()
var _ray_hit := PhysicsIntersectRayResult3D.new()


func _ground_close() -> bool:
	if actor.is_on_floor():
		return true
	if actor.velocity.y >= 0.0:
		return false
	var from := actor.global_position + Vector3.UP * 0.1
	_ray_q.from = from
	_ray_q.to = from + Vector3.DOWN * (0.1 - actor.velocity.y * land_lead)
	_ray_q.collision_mask = actor.collision_mask
	_ray_q.exclude = [actor.get_rid()]
	return actor.get_world_3d().direct_space_state.intersect_ray_into(_ray_q, _ray_hit)
