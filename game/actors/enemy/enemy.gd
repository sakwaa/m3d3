class_name Enemy
extends Actor
## Base for enemies: senses, condition (health bands), and machines built by the type.
## Machines tick in order: Brain (decides, fills `intent` like a controller would),
## Locomotion, Action (the body), Condition.
##
## A type extends this, overrides build() to make its body and machines, and writes its
## own brain states (BrainState) — behaviour is per enemy; the helpers here (senses,
## moving, circling) are shared.

const BRAIN := &"Brain"
const CONDITION := &"Condition"

@export var profile: EnemyProfile
const TELL_COLOR := Color(0.78, 0.45, 1.0, 1.0)  # (violet: reads on pale and dark bodies; red is a hit)

## The actor being fought / watched (the player for now).
var target: Actor
var last_seen := Vector3.ZERO
## Seconds since the target was last seen or heard (INF = never).
var since_seen := INF
## Seconds since last hit.
var since_hit := INF
var home := Vector3.ZERO
## How long the target has been swinging close by, without a break (guards react to it).
var threat_time := 0.0
var targetable: Targetable
var _sight_q := PhysicsRayQueryParameters3D.new()  # (can_see's ray, reused)
var _sight_hit := PhysicsIntersectRayResult3D.new()


func _ready() -> void:
	if profile == null:
		profile = EnemyProfile.new()
	max_health = profile.max_health
	team = 1
	home = global_position
	build()
	targetable = Targetable.new()
	targetable.kind = Targetable.Kind.ENEMY
	targetable.position.y = 1.0
	add_child(targetable)
	super._ready()
	died.connect(_on_died)
	damaged.connect(_on_damaged)


## Override: body visuals / collision and the machines (Brain first).
func build() -> void:
	pass


func drive(delta: float) -> void:
	target = get_tree().get_first_node_in_group(&"player") as Actor
	since_hit += delta
	if target and target.has_tag(&"attacking") and distance_to_target() < 3.0:
		threat_time += delta
	else:
		threat_time = 0.0
	since_seen += delta
	if target and not target.is_dead() and (can_see(target) or can_hear(target)):
		last_seen = target.global_position
		since_seen = 0.0


func can_see(t: Actor) -> bool:
	var to := t.global_position - global_position
	to.y = 0.0
	var d := to.length()
	if d > profile.sight_range:
		return false
	# Once fighting it keeps track all around; otherwise only in front.
	var alert := since_seen < profile.memory
	if not alert and d > 0.01 and rad_to_deg(facing.angle_to(to / d)) > profile.sight_angle * 0.5:
		return false
	_sight_q.from = global_position + Vector3.UP * 1.0
	_sight_q.to = t.global_position + Vector3.UP * 1.0
	_sight_q.exclude = [get_rid(), t.get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray_into(_sight_q, _sight_hit)


func can_hear(t: Actor) -> bool:
	var v := Vector2(t.velocity.x, t.velocity.z).length()
	return v > 3.5 and global_position.distance_to(t.global_position) <= profile.hear_range


func sees_target() -> bool:
	return since_seen == 0.0


func distance_to_target() -> float:
	if target == null:
		return INF
	return Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z).length()


## Healthy / Wounded / Critical as 0 / 1 / 2.
func condition_index() -> int:
	var c := state_of(CONDITION)
	match c.name if c else &"Healthy":
		&"Wounded":
			return 1
		&"Critical":
			return 2
	return 0


## Picks the value for the current condition from a (healthy, wounded, critical) vector.
func by_condition(v: Vector3) -> float:
	return v[condition_index()]


# --- Movement helpers for brain states ----------------------------------------------------

## Head for `pos` at `strength` (input strength: < 0.6 walks, > 0.7 runs).
func move_toward(pos: Vector3, strength := 1.0) -> void:
	var to := pos - global_position
	to.y = 0.0
	intent.move = to.normalized() * strength if to.length() > 0.2 else Vector3.ZERO


## Circle `around` at `distance`, `side` = +1 / -1 (direction), at walking strength.
func circle(around: Vector3, distance: float, side: float, strength := 0.5) -> void:
	var to := global_position - around
	to.y = 0.0
	var d := to.length()
	if d < 0.01:
		return
	var out := to / d
	var tangent := Vector3(-out.z, 0.0, out.x) * side
	var radial := out * clampf((distance - d) * 1.5, -1.0, 1.0)
	intent.move = (tangent + radial).normalized() * strength


func stop() -> void:
	intent.move = Vector3.ZERO


# --- Health bands, death ------------------------------------------------------------------

func _on_damaged(_amount: int, by: Actor) -> void:
	since_hit = 0.0
	last_seen = by.global_position
	since_seen = 0.0
	var r := float(health) / maxf(max_health, 1)
	var cond := machine(CONDITION)
	if cond:
		if r < profile.critical_below:
			cond.request(&"Critical", true)
		elif r < profile.wounded_below:
			cond.request(&"Wounded", true)


## The attack tell (TUNIC): the whole body flickers pale twice, CombatTuning.tell_flash
## before the blow lands.
func tell() -> void:
	flash(TELL_COLOR, 5.0 / 60.0, 2.0 / 60.0)
	get_tree().create_timer(9.0 / 60.0, false).timeout.connect(func():
		if is_instance_valid(self) and not is_dead():
			flash(TELL_COLOR, 5.0 / 60.0, 6.0 / 60.0))


## Taking turns (TUNIC: a crowd mostly attacks one at a time): one attack token per target;
## an enemy must hold it to attack (WolfosBrain.Attack), and the next can't take it until
## TOKEN_GAP after the last let go.
const TOKEN_GAP := 0.35
static var _tokens := {}  # target -> [holder, released at (s)]


func take_token() -> bool:
	if target == null:
		return true
	var now := Time.get_ticks_msec() / 1000.0
	var e: Array = _tokens.get(target, [null, -INF])
	var holder = e[0]
	if holder == self:
		return true
	if holder != null and is_instance_valid(holder) and not (holder as Actor).is_dead():
		return false
	if now - float(e[1]) < TOKEN_GAP:
		return false
	_tokens[target] = [self, now]
	return true


## Whether take_token() would succeed now (without taking it).
func token_free() -> bool:
	if target == null:
		return true
	var e: Array = _tokens.get(target, [null, -INF])
	var holder = e[0]
	if holder == self:
		return true
	if holder != null and is_instance_valid(holder) and not (holder as Actor).is_dead():
		return false
	return Time.get_ticks_msec() / 1000.0 - float(e[1]) >= TOKEN_GAP


func release_token() -> void:
	if target and _tokens.has(target) and _tokens[target][0] == self:
		_tokens[target] = [null, Time.get_ticks_msec() / 1000.0]


## Finished: after the body has gone down, it blinks white and is gone in a burst of motes
## (ReleaseMotes; the Death brain state frees it).
const RELEASE_AFTER := 0.7

func _on_died() -> void:
	release_token()
	targetable.enabled = false
	collision_layer = 0
	intent.clear()
	# (not a dither fade: in pixel mode its dropped pixels outline into a dark checker - a white
	# blink, then gone in the burst)
	var tw := create_tween()
	tw.tween_interval(RELEASE_AFTER)
	tw.tween_callback(func(): flash(Color(1, 1, 1, 0.95), 3.0 / 60.0, 0.01))
	tw.tween_interval(3.0 / 60.0)
	tw.tween_callback(func():
		var at := global_position + Vector3.UP * 0.5 * size
		if body:
			at = body.global_position + Vector3.UP * 0.5 * size
			body.visible = false
		for c in get_children():
			if c is ProjectedShadow:
				(c as Node3D).visible = false
		remove_from_group(&"actors")  # (the pixel room's floor blob goes with it)
		ReleaseMotes.spawn(at))
	var brain := machine(BRAIN)
	if brain and brain.states.has(&"Death"):
		brain.request(&"Death", true)


## Standard condition machine (Healthy / Wounded / Critical); brain states read it.
static func make_condition_machine() -> StateMachine:
	var m := StateMachine.new()
	m.name = CONDITION
	for n in [&"Healthy", &"Wounded", &"Critical"]:
		var s := ActorState.new()
		s.name = n
		s.tags = PackedStringArray([String(n).to_lower()])
		m.add_child(s)
	return m
