class_name Actor
extends CharacterBody3D
## Character driven by StateMachines (its children): the player, NPCs, enemies. A driver
## (player input or AI) fills `intent` every physics frame; the machines' states react to
## it and decide movement (speed, rooting, turning); the actor then moves.
##
## Combat: health, team, hit reactions (the Action machine's Hurt / Stagger / Recoil /
## Death states, see add_reaction_states()) and the counter window after a block; hits
## themselves are worked out by Combat while an AttackState's "active" window is open.
##
## Ground: the Surface under the actor (floor_surface) sets footstep sounds and reacts to
## slippery, damage and void-out floors (respawn at the last safe spot).
##
## Debug: a label over each actor lists its machines' states, timers and open windows
## (F8 toggles); `debug_log` prints every state change.

signal damaged(amount: int, by: Actor)
signal died
## Sent back to the last safe ground after touching a void-out surface.
signal voided

## Machine that holds attacks, guarding and hit reactions.
const ACTION := &"Action"

## Labels over actors (debug builds; F8 in the DebugHud toggles).
static var show_debug := false  # (debug HUD toggles it; off by default)

@export var turn_speed := 12.0
## Print state changes to the console.
@export var debug_log := false
## Visual pivot turned to face the movement (the collision capsule doesn't turn).
@export var body: Node3D
## Actors on the same team don't hit each other (0 = player side).
@export var team := 0
@export var max_health := 8
## Body size (1 = as built): the player's model, capsule, reaches, speeds and jump scaled
## by it; locomotion's body-relative distances (hand heights, reaches, catch heights) and the
## climbing tuning (ClimbTuning.for_size) follow it.
@export var size := 1.0


## Every character's size (player, townspeople) times n64/characters/scale (0.75, user
## 2026-12-05: the people read too big against the town at pitch 15).
static func char_scale() -> float:
	return float(ProjectSettings.get_setting("n64/characters/scale", 1.0))

## Body radius for attack reach.
@export var radius := 0.35
## Footstep sounds from the ground's Surface (Sfx "step_<sound>"), a stride apart.
@export var footsteps := false
## Metres between footsteps at walking speed (grows a little with speed).
@export var stride := 0.7
## Falls ending this far (m) below the highest point hurt (a heart, more every 4 m
## further); 0 = never.
@export var fall_damage_height := 0.0

var health := 8
## 1 solid .. 0 gone: the actor drawn with pixels dropped by the RDP's dither (n64_actor /
## n64_textured `fade`, G_AC_DITHER), not blended: vanishing, ghosts, cutscene fades.
## 0 whole .. 1 gone: the actor burning / crumbling away (threshold dissolve, glowing rim).
var dissolve := 0.0:
	set(v):
		dissolve = clampf(v, 0.0, 1.0)
		_apply_param(self, &"dissolve", dissolve)
var fade := 1.0:
	set(v):
		v = clampf(v, 0.0, 1.0)
		if v != fade:
			fade = v
			_apply_fade(self)
## While set (and the states allow turning), face this instead of the movement (lock-on,
## enemies squaring off).
var face_target: Node3D
## Sword chains (ActionState): the attack pressed last and how many times in a row.
var combo_attack := &""
var combo_count := 0
## No attack starts while this is above 0 (s, counted down in game time): a string's rest
## (AttackState.ends_string).
var attack_rest := 0.0
## Facing to hold when there's no face_target (Z-targeting Parallel); zero = none.
var face_dir := Vector3.ZERO
## Extra horizontal velocity that fades out (knockback, lunges), IMPULSE_FADE m/s each second.
var impulse := Vector3.ZERO
## How hard this body is to push (1 = the player): knockback divides by it.
@export var mass := 1.0
## The spring-loaded hit reaction on the skeleton (HitReact), if the actor has one.
var hit_react: HitReact
## The aiming pose and bow (AimState), when the actor can aim.
var aim_rig: AimRig
# A hit's shove and pop, held until the hitstop freeze ends (impact, then the slide).
var _queued_impulse := Vector3.ZERO
var _queued_pop := 0.0
const IMPULSE_FADE := 14.0
## Seconds left to punish a blocked attacker (set when this actor blocks).
var counter_left := 0.0

var intent := Intent.new()
var machines: Array[StateMachine] = []
## Horizontal facing (world, unit).
var facing := Vector3.FORWARD
## The gait on the ground (MotionPose): 0 a walk built over the run clip .. 1 the run as it is.
## Set by analog ground states (LocoGround run_speed) from the stick's strength.
var gait := 1.0

## Surface (sound | flags) of the floor stood on, 0 in the air.
var floor_surface := 0
## A cutscene drives this actor: `intent` is set from outside (the actor's own driver
## leaves it alone).
var scripted := false
## A cutscene's animation clip playing instead of the states' ("" = none).
var cue_animation := &""
## Climbing stamina (a Grip child); null = unlimited.
var grip: Grip
## When the actor last let go of a wall or ledge (ClimbState: no grabbing straight back).
var let_go_time := -1000.0
## That let-go was the player's own (let go, drop, jump off): no catching anything they
## don't push towards on the way down.
var let_go_deliberate := false
## How far the last landing fell (m): states tell a hard landing from a soft one.
var last_drop := 0.0
var _dip_depth := 0.0
var _dip_t := 1.0  # seconds into the landing dip (LAND_DIP_TIME = done)

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _safe_position := Vector3.ZERO
var _has_safe := false
var _hazard_wait := 0.0
var _step_left := 0.0
var _was_on_floor := true
var _air_top := 0.0  # highest point since leaving the ground (fall damage)
## The next landing does no fall damage (DropPortal: falling in from another zone's sky).
var cushion_landing := false
var _lean := 0.0  # body lean (radians) and where it pivots, eased (_pose_body)
## Set: the next _pose_body takes its lean at once, not eased (snapping into a pose - the spring
## arm's wall crouch).
var lean_snap := false
var _lean_pivot := 0.8
var _lean_shift := Vector3.ZERO
## Pixel-art camera: a world offset that puts the drawn body exactly on the view's pixel grid
## (CameraDirector sets it every frame; zero otherwise). Looks only - collision stays put.
var view_snap := Vector3.ZERO
var _body_pose_pos := Vector3.ZERO
## Step up (_step_up): the body drawn this far below the capsule after a step, eased back up.
var _step_drop := 0.0
var _lean_roll := 0.0
var _anim: AnimationPlayer
var _label: Label3D


## What the driver wants this frame: a move direction (world, length 0..1 = analog
## strength) and button presses, which stay available briefly until a state takes them.
class Intent:
	var move := Vector3.ZERO
	## The raw stick (x right, y up), for screen-relative controls like climbing; zero
	## when the driver has no stick (AI): states fall back to `move`.
	var stick := Vector2.ZERO
	## The view's right (world, flat), which way the stick's x points on screen.
	var view_right := Vector3.RIGHT
	var _presses := {}  # action -> seconds left
	var _held := {}

	## Buttons held down (guard).
	func hold(action: StringName, down: bool) -> void:
		if down:
			_held[action] = true
		else:
			_held.erase(action)

	func held(action: StringName) -> bool:
		return _held.has(action)

	func clear() -> void:
		move = Vector3.ZERO
		stick = Vector2.ZERO
		_presses.clear()
		_held.clear()

	func press(action: StringName, keep := 0.15) -> void:
		_presses[action] = keep

	## True once per press (consumes it).
	func take(action: StringName) -> bool:
		return _presses.erase(action)

	func pressed(action: StringName) -> bool:
		return _presses.has(action)

	func tick(delta: float) -> void:
		for a in _presses.keys():
			_presses[a] -= delta
			if _presses[a] <= 0.0:
				_presses.erase(a)


## This actor's coverage object ID (1..62, handed out in turn; N64VideoOut outline_code =
## 64 + it, visible_pixels(it)).
var object_id := 0
static var _next_object_id := 0


func _ready() -> void:
	add_to_group(&"actors")
	health = max_health
	# Stand on no-camera level faces too (the camera arm skips that layer).
	collision_mask |= Surface.NO_CAMERA_LAYER
	_safe_position = global_position
	for child in get_children():
		if child is StateMachine and not machines.has(child):
			machines.append(child)
	var players := find_children("*", "AnimationPlayer", true, false)
	_anim = players[0] if not players.is_empty() else null
	for m in machines:
		m.state_changed.connect(func(_from, _to): play_state_animation())
		if m.current:
			_bind_animation(m.current)
	play_state_animation()
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	# Last of the transparent pass: no-depth-test effects (a passage's darkness) don't cover it.
	_label.render_priority = 127
	_label.outline_render_priority = 126
	_label.fixed_size = true
	_label.pixel_size = 0.0012
	_label.font_size = 22
	_label.outline_size = 6
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.position.y = 2.2
	add_child(_label, false, INTERNAL_MODE_BACK)
	# One coverage ID for all of this actor's meshes (n64_actor object_id): the video output
	# treats it as one object - its own parts never outline, seam or count against each other.
	_next_object_id = _next_object_id % 60 + 1  # (1..60: 61 -> code 125 is the detail decals', 62 the ladders')
	object_id = _next_object_id
	_apply_param.call_deferred(self, &"object_id", object_id)


## Adds a machine built in code (scenes can just have StateMachine children).
func add_machine(machine: StateMachine) -> StateMachine:
	add_child(machine)
	machines.append(machine)
	return machine


func machine(machine_name: StringName) -> StateMachine:
	for m in machines:
		if m.name == machine_name:
			return m
	return null


## Current state of a machine, or null.
func state_of(machine_name: StringName) -> ActorState:
	var m := machine(machine_name)
	return m.current if m else null


## Any machine's current state carries `tag` ("guarding", "airborne"...).
func has_tag(tag: StringName) -> bool:
	return machines.any(func(m): return m.current and m.current.has_tag(tag))


## Any machine's current state has `window` open ("active", "opening"...).
func in_window(window: StringName) -> bool:
	return machines.any(func(m): return m.current and m.current.in_window(window))


## Override: fill `intent` (player input, AI).
func drive(_delta: float) -> void:
	pass


func _physics_process(delta: float) -> void:
	if _stop_left > 0.0:
		# Hitstop: the fighters hold their poses for a moment (UI and the rest go on). Input
		# is still read (and kept buffered: no intent.tick), so a press during it isn't lost.
		_stop_left -= delta
		if _stop_left <= 0.0 and _anim:
			_anim.speed_scale = _anim_speed
		if _stop_left <= 0.0:
			_release_shove()
		if not (not scripted and Cutscenes.is_playing()):
			drive(delta)
		return
	# During a cutscene, actors not in it hold still (no AI, no attacks), like OoT.
	# (Brains are machines too: frozen actors don't tick theirs at all.)
	var frozen := not scripted and Cutscenes.is_playing()
	if frozen:
		intent.clear()
	else:
		drive(delta)
		for m in machines:
			m.tick(delta)
		Combat.update_attacks(self)
	_move(delta)
	intent.tick(delta)
	attack_rest = maxf(attack_rest - delta, 0.0)
	_dip_t += delta
	counter_left = maxf(counter_left - delta, 0.0)
	_update_label()


# --- Combat -------------------------------------------------------------------------------

var _stop_left := 0.0
var _anim_speed := 1.0
var _flash_mat: StandardMaterial3D
var _flash_left := 0.0
var _flash_hold := 0.0
var _flash_fade := 0.1
var _flash_color := Color.RED
var _flash_alt := Color(0, 0, 0, 0)  # (strobing: the other colour)
var _flash_period := 0.0


## The striking stretch of the blade swung by this actor ([low end, high end], world), or []
## (no blade: hits by reach and arc only).
func blade() -> Array:
	return []


## The blade's strength (BladeTrigger.power): armour no harder turns it.
func blade_power() -> int:
	return 1


## Where the blade's trigger sits in the sword hand's prop bone space (StrikeRig aims it).
func blade_trigger_local() -> Vector3:
	return Vector3(0, 0.5, 0)


## Z-targeting: locked onto something or holding the facing (Parallel).
func z_targeting() -> bool:
	return is_instance_valid(face_target) or face_dir != Vector3.ZERO


## In a hitstop freeze.
func in_hitstop() -> bool:
	return _stop_left > 0.0


## Freezes this actor for `seconds` (hitstop): no thinking, moving or animating.
func hitstop(seconds: float) -> void:
	if _stop_left <= 0.0 and _anim:
		_anim_speed = _anim.speed_scale
		_anim.speed_scale = 0.0
	_stop_left = maxf(_stop_left, seconds)


## The animation's playback rate now (kept through a hitstop: applied when it ends).
func set_anim_speed(s: float) -> void:
	if _anim == null:
		return
	if _stop_left > 0.0:
		_anim_speed = s
	else:
		_anim.speed_scale = s


## Tints the whole model `color` for `hold` seconds, then fades it out over `fade` (hit flash).
## With `alt` and `period`: strobes color / alt every `period` seconds through the hold (an
## enemy hit: TUNIC's orange / black silhouette).
func flash(color: Color, hold: float, fade: float, alt := Color(0, 0, 0, 0), period := 0.0) -> void:
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		# The model only (not shadows or other helpers on the actor).
		var model: Node = body if body else self
		for g in model.find_children("*", "MeshInstance3D", true, false):
			(g as MeshInstance3D).material_overlay = _flash_mat
	_flash_color = color
	_flash_alt = alt
	_flash_period = period
	_flash_hold = hold
	_flash_fade = maxf(fade, 0.01)
	_flash_left = hold + fade
	_flash_mat.albedo_color = color
	set_process(true)


func _process(delta: float) -> void:
	if _flash_mat == null or _flash_left <= 0.0:
		return
	_flash_left = maxf(_flash_left - delta, 0.0)
	var a := 1.0 if _flash_left > _flash_fade else _flash_left / _flash_fade
	var c := _flash_color
	if _flash_period > 0.0 and _flash_left > _flash_fade:
		var since := _flash_hold + _flash_fade - _flash_left
		if int(since / _flash_period) % 2 == 1:
			c = _flash_alt
	_flash_mat.albedo_color = Color(c, c.a * a)

func is_dead() -> bool:
	return health <= 0


## The attack of this actor that is mid-swing (active window open), or null.
func active_attack() -> AttackState:
	var a := state_of(ACTION) as AttackState
	return a if a and a.in_window(&"active") else null


## Switches the Action machine to a reaction state (Hurt, Stagger, Recoil, Death) if it
## has one; reactions have high priority, so they cut anything.
func react(state: StringName) -> void:
	var m := machine(ACTION)
	if m and m.states.has(state):
		m.request(state)


## `hit` (Combat): dir (world, which way the blow pushed: the blade's travel at contact
## blended with away from the attacker), at (world, where it landed), strength (about 1 =
## an ordinary hit, more for strong blades / finishers), heavy (finishers: a small upward
## pop). Knockback goes along `dir`, divided by `mass`, after any hitstop freeze; the
## skeleton's HitReact springs from `at` the same way.
func take_hit(damage: int, by: Actor, knockback: float, hit := {}) -> void:
	if is_dead():
		return
	health = maxi(health - damage, 0)
	var away := global_position - by.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else -facing
	var dir: Vector3 = hit.get("dir", away)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else away
	var strength: float = hit.get("strength", 1.0)
	var heavy: bool = hit.get("heavy", false)
	_queued_impulse = dir * knockback * strength / maxf(mass, 0.1) * (0.2 if has_meta(&"committed") or has_tag(&"stunned") else 1.0)  # (committed / stunned: holds its ground - a stun is a punish window, not a chase)
	_queued_pop = (2.6 if heavy or health <= 0 else 0.0) / maxf(mass, 0.1)
	if not in_hitstop():
		_release_shove()
	if hit_react:
		hit_react.kick(dir, strength / maxf(mass, 0.1) * (1.4 if heavy else 1.0), hit.get("at", global_position + Vector3.UP * 1.0))
	damaged.emit(damage, by)
	if is_dead():
		react(&"Death")
		died.emit()
	elif not has_meta(&"committed") and not has_tag(&"stunned"):  # (mid-attack, committed to it / stunned: takes the hit, no flinch)
		react(&"Hurt")


## The held shove of the last hit (after its hitstop).
func _release_shove() -> void:
	if _queued_impulse != Vector3.ZERO:
		impulse = _queued_impulse
		_queued_impulse = Vector3.ZERO
	if _queued_pop > 0.0:
		velocity.y = maxf(velocity.y, _queued_pop)
		_queued_pop = 0.0


func heal_full() -> void:
	health = max_health
	var m := machine(ACTION)
	if m:
		m.request(m.initial_state if m.initial_state != &"" else m.get_child(0).name, true)


## Standard reaction states for an Action machine (placeholder timings). All leave an
## "opening" (free hits); Death holds until the actor is removed / respawned.
static func add_reaction_states(action: StateMachine, ready_state: StringName) -> void:
	for spec in [[&"Hurt", 0.4, 50], [&"Stagger", 0.8, 40], [&"Recoil", 0.5, 40], [&"Death", 0.0, 100]]:
		var r := ActorState.new()
		r.name = spec[0]
		r.length = spec[1]
		r.priority = spec[2]
		r.exit_mode = ActorState.Exit.FINISH
		r.can_turn = false
		r.restrict = {&"Locomotion": PackedStringArray(["Idle"])}
		r.windows = {&"opening": Vector2(0.0, 1.0)}
		if spec[0] == &"Death":
			r.exit_mode = ActorState.Exit.FINISH
			r.length = 0.0
			r.tags = PackedStringArray(["dead"])
			r.restrict = {&"Locomotion": PackedStringArray()}
			r.windows = {}
		else:
			r.next_state = ready_state
			r.tags = PackedStringArray(["reeling"])
		action.add_child(r)
	# (parried: Combat._parry)
	var stun := StunnedState.new()
	stun.name = "Stunned"
	stun.next_state = ready_state
	action.add_child(stun)


func _move(delta: float) -> void:
	for m in machines:
		if m.current and m.current.move_actor(delta):
			_pose_body(delta, m.current.body_lean() if m.current.has_method(&"body_lean") else [0.0, _lean_pivot, Vector3.ZERO])
			floor_surface = 0
			_was_on_floor = false
			_air_top = global_position.y  # holding on: falls count from here
			return
	var speed := -1.0
	var scale := 1.0
	var turn := true
	var grav := 1.0
	for m in machines:
		var s := m.current
		if s == null:
			continue
		speed = maxf(speed, s.speed)
		scale *= s.move_scale
		turn = turn and s.can_turn
		grav *= s.gravity_scale
	if not is_on_floor():
		velocity.y -= _gravity * grav * delta
	# Direction from the input; the state sets the speed (analog strength only picks the
	# state), so movement always matches the state's animation.
	var dir := Vector3(intent.move.x, 0.0, intent.move.z).limit_length(1.0)
	if dir.length() > 0.1:
		dir = dir.normalized()
	var roll := 0.0
	var tilt := 0.0
	if speed >= 0.0:
		var h := dir * speed * scale
		if floor_surface & Surface.SLIPPERY:
			# Ice: speed builds up and dies away slowly instead of following the stick.
			var v := Vector2(velocity.x, velocity.z).move_toward(Vector2(h.x, h.z), SLIP_ACCEL * delta)
			h = Vector3(v.x, 0.0, v.y)
		elif is_on_floor():
			h = _ground_feel(h, delta)
			roll = _turn_roll
			tilt = SKID_LEAN if _skidding else 0.0  # (the lean is positive back: reclined into the skid)
		velocity.x = h.x
		velocity.z = h.z
	# speed < 0 everywhere (e.g. in the air): keep momentum.
	var look := dir
	var sv := Vector3(velocity.x, 0.0, velocity.z)
	if _skidding:
		# (skidding: facing the way it's still sliding, leaning back against it - MotionPose)
		_skid_hold = true
		look = sv if sv.length() > 0.3 else facing  # (stopped in the skid: held, not turned yet)
	elif _skid_hold:
		# (out of the skid: the facing held until it's running the new way - turning round while
		# it drifted to a stop read as floating - then round at the usual rate)
		if dir.length() > 0.1 and sv.dot(dir.normalized()) > SKID_RELEASE:
			_skid_hold = false
		elif dir.length() <= 0.1 and sv.length() < 0.05:
			_skid_hold = false  # (let go: stopped where it is)
		else:
			look = facing
	if is_instance_valid(face_target):
		look = face_target.global_position - global_position
		look.y = 0.0
	elif face_dir != Vector3.ZERO:
		look = face_dir
	if turn and look.length() > 0.1:
		var target := look.normalized()
		# Turned by heading angle (Vector3.slerp trips over near-opposite directions).
		var ts := turn_speed
		if facing.dot(target) > -0.99:
			var yaw := lerp_angle(atan2(facing.x, facing.z), atan2(target.x, target.z), clampf(ts * delta, 0.0, 1.0))
			facing = Vector3(sin(yaw), 0.0, cos(yaw))
		else:
			# (straight round: through the side, not a flip)
			facing = facing.rotated(Vector3.UP, ts * delta * 2.0).normalized()
	_pose_body(delta, [tilt, 0.9 if tilt != 0.0 else _lean_pivot, Vector3.ZERO, roll])
	velocity.x += impulse.x
	velocity.z += impulse.z
	var before := global_transform
	var was_floor := is_on_floor()
	var want := Vector3(velocity.x, 0.0, velocity.z) * delta
	move_and_slide()
	_step_up(before, was_floor, want)
	velocity.x -= impulse.x
	velocity.z -= impulse.z
	_step_drop = move_toward(_step_drop, 0.0, STEP_EASE * delta)
	impulse = impulse.move_toward(Vector3.ZERO, IMPULSE_FADE * delta)
	_update_ground(delta)


## Turns the body to `facing` and eases it into a lean ([tilt, pivot height, shift, roll],
## see ClimbState.body_lean): climbing slanted walls lies the body along them, and the
## weight shifts side to side (roll: + lifts the right shoulder).
func _pose_body(delta: float, lean: Array) -> void:
	if body == null:
		return
	var k := clampf(10.0 * delta, 0.0, 1.0)
	_lean = lean[0] if lean_snap else lerpf(_lean, lean[0], k)
	if lean_snap:
		_lean_pivot = lean[1]
		lean_snap = false
	_lean_shift = _lean_shift.lerp(lean[2], k)
	_lean_roll = lerpf(_lean_roll, lean[3] if lean.size() > 3 else 0.0, k)
	if absf(lean[0]) > 0.001:
		_lean_pivot = lean[1]
	var r := Basis.from_euler(Vector3(_lean, atan2(-facing.x, -facing.z), _lean_roll))
	body.basis = r
	var pivot := Vector3.UP * _lean_pivot
	_body_pose_pos = pivot - r * pivot + _lean_shift
	apply_view_snap()


## The posed body position plus view_snap (in the actor's space).
func apply_view_snap() -> void:
	if body:
		body.position = _body_pose_pos + global_basis.inverse() * view_snap + Vector3.DOWN * _step_drop


## How far the hips are dipping from a soft landing right now (m; LandDip applies it):
## quickly down, then eased back up.
func land_dip() -> float:
	if _dip_t >= LAND_DIP_TIME:
		return 0.0
	var down := 0.06
	if _dip_t < down:
		return _dip_depth * sin(_dip_t / down * PI * 0.5)
	return _dip_depth * (1.0 - smoothstep(down, LAND_DIP_TIME, _dip_t))


# --- Ground -------------------------------------------------------------------------------

const DUST_EFFECT := preload("res://game/effects/dust_puff.tres")
## Skidding: a puff of this from the sliding front foot every SKID_DUST_EVERY seconds.
const SKID_DUST := preload("res://game/effects/skid_dust.tres")
const SKID_DUST_EVERY := 0.045
const SPLASH_EFFECT := preload("res://game/effects/water_splash.tres")
const RIPPLE_EFFECT := preload("res://game/effects/splash_ring.tres")

## Seconds a soft landing's dip lasts.
const LAND_DIP_TIME := 0.26
## m/s² of speed change on slippery floors.
const SLIP_ACCEL := 5.0
## Ground feel (_ground_feel): speed builds up over a moment (GROUND_ACCEL m/s2) and dies
## away in a short slide (GROUND_STOP) instead of following the stick at once; a sharp
## reversal at speed skids (SKID_DECEL, the body leaning back SKID_LEAN rad) before running the
## other way; a turn bends the run round (TURN_RATE rad/s at full speed, quicker slower),
## losing a little speed in it (TURN_SLOW at a full-rate turn) with the body banked in
## (TURN_ROLL rad at full rate) - running straight keeps full speed, upright.
const GROUND_ACCEL := 38.0
const GROUND_STOP := 26.0
const SKID_DECEL := 18.0
const SKID_LEAN := 0.12
const SKID_DOT := -0.35
const TURN_RATE := 11.0
const TURN_SLOW := 0.18
const TURN_ROLL := 0.16
var _skidding := false
var _turn_roll := 0.0
var _dust_t := 0.0
var _skid_hold := false  # (out of a skid: the facing held until running the new way)
## Out of a skid the facing is held until it's moving this fast (m/s) the stick's way.
const SKID_RELEASE := 0.8


func _ground_feel(h: Vector3, delta: float) -> Vector3:
	# (velocity holds no impulse here: _move adds it round move_and_slide and takes it off again -
	# taking it off a second time ran away: a lunge threw the body backwards ever faster)
	var v := Vector2(velocity.x, velocity.z)
	var want := Vector2(h.x, h.z)
	var vs := v.length()
	var ws := want.length()
	var roll_to := 0.0
	if ws < 0.05:
		# letting go: a short slide to a stop
		_skidding = false
		v = v.move_toward(Vector2.ZERO, GROUND_STOP * delta)
	elif vs > 1.5 and v.normalized().dot(want / ws) < SKID_DOT or (_skidding and vs > 0.3):
		# a sharp reversal: skid to (near) a stop first
		_skidding = true
		v = v.move_toward(Vector2.ZERO, SKID_DECEL * delta)
		_dust_t -= delta
		if _dust_t <= 0.0 and vs > 0.8:
			_dust_t = SKID_DUST_EVERY
			# (the sliding front foot: ahead along the slide, a little to the side)
			var ahead := Vector3(v.x, 0.0, v.y).normalized()
			var side := ahead.cross(Vector3.UP)
			Effects.spawn(SKID_DUST, global_position + ahead * 0.3 * size + side * 0.06 * size + Vector3.UP * 0.05)
	else:
		_skidding = false
		if vs < 0.3 or v.dot(want) < 0.0:
			# (from a stand, or still drifting the old way: straight towards the new way, through
			# zero - bending the drift round to it read as floating, the body turning with it)
			v = v.move_toward(want, GROUND_ACCEL * delta)
		else:
			# bend the run round towards the stick's way, at a rate (quicker when slow)
			var a := v.angle_to(want)
			var rate := TURN_RATE * clampf(3.0 / maxf(vs, 0.5), 1.0, 3.0)
			var step := clampf(a, -rate * delta, rate * delta)
			var turning := absf(step) / maxf(TURN_RATE * delta, 1e-4)  # (0 straight .. 1 full-rate turn)
			var sp := move_toward(vs, ws * (1.0 - TURN_SLOW * clampf(turning, 0.0, 1.0)), GROUND_ACCEL * delta)
			v = v.normalized().rotated(step) * sp
			roll_to = -signf(step) * TURN_ROLL * clampf(turning, 0.0, 1.0) * clampf(vs / 4.0, 0.0, 1.0)
	_turn_roll = lerpf(_turn_roll, roll_to, clampf(12.0 * delta, 0.0, 1.0))
	return Vector3(v.x, 0.0, v.y)


## Step up: walking into a low edge - a step's lip, a wall's cut-out corner at the top of
## stairs - the player rises over it onto flat ground beyond instead of stopping. Rise up to
## STEP_MAX (x size), a landing at least this flat (normal y), the body eased up from below at
## STEP_EASE m/s (no pop).
const STEP_MAX := 0.32
const STEP_MIN := 0.02
const STEP_FLAT := 0.85
const STEP_EASE := 2.4


var _step_q := PhysicsRayQueryParameters3D.new()  # (_step_up's ray, reused)
var _step_hit := PhysicsIntersectRayResult3D.new()


## After a ground move that a wall cut short: up to STEP_MAX over the start, forward the move
## (at least a few cm, to clear a corner), down onto the ground there; if that's flat and higher
## than where we stood - and nothing blocks the way up or across - stand there.
func _step_up(before: Transform3D, was_floor: bool, want: Vector3) -> void:
	if not was_floor or want.length() < 0.0005 or velocity.y > 0.1:
		return
	var blocked := false
	for i in get_slide_collision_count():
		var n := get_slide_collision(i).get_normal()
		if n.y < 0.5 and Vector2(n.x, n.z).dot(Vector2(want.x, want.z)) < 0.0:
			blocked = true
	var moved := global_position - before.origin
	if not blocked or Vector2(moved.x, moved.z).length() > Vector2(want.x, want.z).length() * 0.8:
		return
	var k := size
	var dir := want.normalized()
	var feet := before.origin.y
	# the step's top: straight down just past the capsule's front (its rounded bottom only
	# touches the edge - a slanted normal, not the top)
	var reach := _capsule_radius() + 0.06 * k
	var from := before.origin + dir * reach + Vector3.UP * (STEP_MAX * k + 0.05)
	_step_q.from = from
	_step_q.to = from + Vector3.DOWN * (STEP_MAX * k + 0.1)
	_step_q.collision_mask = collision_mask
	_step_q.exclude = [get_rid()]
	if not get_world_3d().direct_space_state.intersect_ray_into(_step_q, _step_hit) or _step_hit.normal.y < STEP_FLAT:
		return
	var dy: float = _step_hit.position.y - feet
	if dy < STEP_MIN or dy > STEP_MAX * k:
		return
	# room to rise that far, and then to move on
	var up := PhysicsTestMotionParameters3D.new()
	var res := PhysicsTestMotionResult3D.new()
	var xf := before
	up.from = xf
	up.motion = Vector3.UP * (dy + 0.01)
	if PhysicsServer3D.body_test_motion(get_rid(), up, res):
		return
	xf.origin += Vector3.UP * (dy + 0.01)
	up.from = xf
	up.motion = want
	if PhysicsServer3D.body_test_motion(get_rid(), up, res):
		return  # (still blocked up there: a wall, not a step)
	global_position = xf.origin + want
	velocity.y = 0.0
	_step_drop = minf(_step_drop + dy, STEP_MAX * k)
	apply_floor_snap()


func _capsule_radius() -> float:
	for c in get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is CapsuleShape3D:
			return ((c as CollisionShape3D).shape as CapsuleShape3D).radius
	return 0.3 * size


## Seconds between damage-floor hits (the hop carries the actor off meanwhile).
const HAZARD_INTERVAL := 1.0
const HAZARD_HOP := 5.0


func _update_ground(delta: float) -> void:
	_hazard_wait = maxf(_hazard_wait - delta, 0.0)
	var on_floor := is_on_floor()
	var found := false
	if on_floor:
		var up := get_floor_normal()
		var best := -1.0
		for i in get_slide_collision_count():
			var c := get_slide_collision(i)
			var d := c.get_normal().dot(up)
			if d > best:
				best = d
				floor_surface = Surface.of_collision(c)
				found = true
	if not on_floor:
		floor_surface = 0
		_air_top = maxf(_air_top, global_position.y)
	elif not _was_on_floor:
		_land_from(_air_top - global_position.y)
	if on_floor:
		_air_top = global_position.y
	# On the floor without a contact this frame (snapped): keep the last floor's surface.
	if on_floor and floor_surface & Surface.VOID:
		_void_out()
		return
	if on_floor and floor_surface & Surface.DAMAGE and _hazard_wait <= 0.0 and not is_dead():
		_hazard_wait = HAZARD_INTERVAL
		velocity.y = HAZARD_HOP
		hurt(1)
	elif found and floor_surface & Surface.HAZARDS == 0 and get_floor_normal().y > 0.85:
		_safe_position = global_position
		_has_safe = true
	if footsteps:
		_update_footsteps(on_floor, delta)
	_was_on_floor = on_floor


func _land_from(drop: float) -> void:
	last_drop = drop
	if drop > 0.15 and not (fall_damage_height > 0.0 and drop >= fall_damage_height):
		# A soft landing: the knees give a little (LandDip), more the further it fell.
		_dip_depth = clampf(0.025 + drop * 0.012, 0.025, 0.07)
		_dip_t = 0.0
	if cushion_landing:
		# (a fall that was meant to happen - dropped in from another zone's sky: the hard
		# landing, no harm)
		cushion_landing = false
		return
	if fall_damage_height > 0.0 and drop > fall_damage_height:
		hurt(1 + int((drop - fall_damage_height) / 4.0))


## Dust kicked up on soft ground, ripples (a splash on landing) in water.
func _step_effect(landing: bool) -> void:
	match Surface.sound(floor_surface):
		Surface.Sound.DIRT, Surface.Sound.SAND, Surface.Sound.SNOW:
			Effects.spawn(DUST_EFFECT, global_position + Vector3.UP * 0.15)  # puffs centre on it
		Surface.Sound.WATER:
			Effects.spawn(SPLASH_EFFECT if landing else RIPPLE_EFFECT, global_position + Vector3.UP * 0.03)


## Where a void-out sends the actor until it next stands on safe ground (spawns, warps).
func set_safe_position(at: Vector3) -> void:
	_safe_position = at
	_has_safe = true


## Damage not from an attack (hazard floors, falls): reacts like a hit.
func hurt(amount: int) -> void:
	if is_dead():
		return
	health = maxi(health - amount, 0)
	damaged.emit(amount, null)
	if is_dead():
		react(&"Death")
		died.emit()
	else:
		react(&"Hurt")


## Back to the last safe ground (OoT fall-out), a heart of damage.
func _void_out() -> void:
	if Surface.sound(floor_surface) == Surface.Sound.WATER:
		Effects.spawn(SPLASH_EFFECT, global_position)
	if _has_safe:
		global_position = _safe_position
		reset_physics_interpolation()  # (a jump, not a slide from the hole)
	velocity = Vector3.ZERO
	impulse = Vector3.ZERO
	voided.emit()
	hurt(1)


func _update_footsteps(on_floor: bool, delta: float) -> void:
	if not on_floor:
		_step_left = 0.0
		return
	if not _was_on_floor:
		Sfx.footstep(floor_surface, global_position, 1.3)  # landing
		_step_effect(true)
		_step_left = stride
		return
	var moved := Vector2(velocity.x, velocity.z).length() * delta
	if moved < 0.0005:
		_step_left = minf(_step_left, stride * 0.5)  # the first step comes soon after starting
		return
	_step_left -= moved
	if _step_left <= 0.0:
		Sfx.footstep(floor_surface, global_position)
		_step_effect(false)
		_step_left += stride * (1.0 + 0.08 * Vector2(velocity.x, velocity.z).length())


# --- Animation (optional AnimationPlayer anywhere under the actor) ----------------------

## The animation a state plays: its `animation`, or one named like the state.
func state_animation(state: ActorState) -> StringName:
	if state.animation != &"":
		return state.animation
	return StringName(state.name) if _anim and _anim.has_animation(StringName(state.name)) else &""


## Full-body layering: the last machine (Action after Locomotion) whose current state has
## an animation wins; when it has none (Ready), the earlier machine's shows again.
## Plays a model clip for a cutscene (over the states' animations); "" goes back to them.
## Returns false if the model has no such clip.
func play_cue_animation(anim: StringName) -> bool:
	cue_animation = anim
	if anim == &"" or _anim == null or not _anim.has_animation(anim):
		cue_animation = &""
		play_state_animation()
		return anim == &""
	_anim.play(anim, 0.15)
	return true


func cue_animation_playing() -> bool:
	return _anim != null and cue_animation != &"" and _anim.is_playing() and _anim.current_animation == cue_animation


func play_state_animation(_state: ActorState = null) -> void:
	if _anim == null or cue_animation != &"":
		return
	for i in range(machines.size() - 1, -1, -1):
		var s := machines[i].current
		if s == null:
			continue
		var anim := state_animation(s)
		if anim != &"" and _anim.has_animation(anim):
			if _anim.current_animation != anim or (not _anim.is_playing() and s.time < 0.05):
				_anim.play(anim, s.blend_time)
				if _stop_left <= 0.0:
					_anim.speed_scale = s.time_scale  # (an analog gait's clip rate isn't another clip's)
				else:
					_anim_speed = s.time_scale
			elif s.time < 0.05 and not s.is_loop():
				# The same clip again from its start (a repeated cut): played under a second
				# name, so it blends from where the last one is instead of carrying on. (A
				# looping one carries on: walk -> run on the one cycle keeps the feet in step.)
				_anim.play(_again(anim), s.blend_time)
				if _stop_left <= 0.0:
					_anim.speed_scale = s.time_scale
				else:
					_anim_speed = s.time_scale
			return


## `anim` under a second name (made once) for restarting it with a blend.
func _again(anim: StringName) -> StringName:
	var alias := StringName(String(anim) + "@again")
	if not _anim.has_animation(alias):
		var lib := _anim.get_animation_library(&"")
		if lib == null:
			return anim
		lib.add_animation(alias, _anim.get_animation(anim))
	return alias


func animation_length(anim: StringName) -> float:
	if _anim and anim != &"" and _anim.has_animation(anim):
		return _anim.get_animation(anim).length
	return 0.0


## Gives a state its animation's length and windows (states made before the
## AnimationPlayer existed).
func _bind_animation(s: ActorState) -> void:
	var anim := state_animation(s)
	var l := animation_length(anim)
	if l > 0.0:
		s.length = l
	var w := animation_windows(anim)
	if not w.is_empty():
		var typed: Dictionary[StringName, Vector2] = {}
		for k in w:
			typed[StringName(k)] = w[k]
		s.windows = typed


## Windows an animation carries (fractions of its length), e.g. from the actor tools.
func animation_windows(anim: StringName) -> Dictionary:
	if _anim and anim != &"" and _anim.has_animation(anim):
		return _anim.get_animation(anim).get_meta(&"n64_windows", {})
	return {}


func animation_loops(anim: StringName) -> bool:
	if _anim and anim != &"" and _anim.has_animation(anim):
		return _anim.get_animation(anim).loop_mode != Animation.LOOP_NONE
	return false


# --- Debug ------------------------------------------------------------------------------

func _update_label() -> void:
	_label.visible = show_debug
	var tag := get_node_or_null(^"NameTag") as Node3D
	if tag:
		tag.visible = show_debug
	if not show_debug:
		return
	var lines := PackedStringArray()
	lines.append("HP %d/%d%s" % [health, max_health, "  counter!" if counter_left > 0.0 else ""])
	for m in machines:
		var s := m.current
		if s == null:
			continue
		var t := "%s: %s" % [m.name, s.name]
		if s.length > 0.0 and not s.is_loop():
			t += " %.2f/%.2f" % [minf(s.time, s.length), s.length]
		else:
			t += " %.1fs" % s.time
		var open := PackedStringArray()
		for w in s.windows:
			if s.in_window(w):
				open.append(w)
		if not open.is_empty():
			t += " [%s]" % ", ".join(open)
		if not s.can_leave():
			t += " (locked)"
		if m.pending() != &"":
			t += " -> %s?" % m.pending()
		lines.append(t)
	_label.text = "\n".join(lines)


## The impulse speed that carries the actor `metres` before it fades out (negative: back).
static func impulse_for(metres: float) -> float:
	return signf(metres) * sqrt(2.0 * IMPULSE_FADE * absf(metres))


## The fade onto every mesh under `node` (instance shader parameter, so materials stay shared).
func _apply_fade(node: Node) -> void:
	if node is GeometryInstance3D and node != _label:
		(node as GeometryInstance3D).set_instance_shader_parameter(&"fade", fade)
	for c in node.get_children():
		_apply_fade(c)


func _apply_param(node: Node, param: StringName, value: Variant) -> void:
	if node is GeometryInstance3D and node != _label:
		(node as GeometryInstance3D).set_instance_shader_parameter(param, value)
	for c in node.get_children():
		_apply_param(c, param, value)
