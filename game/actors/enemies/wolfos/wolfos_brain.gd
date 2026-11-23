class_name WolfosBrain
extends RefCounted
## Wolfos-style sword fighter: notices, chases, loses track; squares off by circling at a
## distance, punishes openings, guards or backs off when swung at, counters after a block.
## Wounded: keeps further away, attacks less, guards more. Critical (if the profile says)
## flees. Each state is a small class; build() makes the Brain machine.


static func build() -> StateMachine:
	var m := StateMachine.new()
	m.name = Enemy.BRAIN
	m.buffer_time = 0.0
	for s: BrainState in [Idle.new(), Notice.new(), Chase.new(), Lost.new(), SquareOff.new(),
			Attack.new(), Defend.new(), Flee.new(), Death.new()]:
		s.name = _name_of(s)
		m.add_child(s)
	return m


static func _name_of(s: BrainState) -> StringName:
	if s is Idle: return &"Idle"
	if s is Notice: return &"Notice"
	if s is Chase: return &"Chase"
	if s is Lost: return &"Lost"
	if s is SquareOff: return &"SquareOff"
	if s is Attack: return &"Attack"
	if s is Defend: return &"Defend"
	if s is Flee: return &"Flee"
	return &"Death"


## Unaware: stands at home (back there after losing the target).
class Idle extends BrainState:
	func enter(_p: ActorState) -> void:
		enemy.face_target = null

	func update(_d: float) -> void:
		if enemy.global_position.distance_to(enemy.home) > 0.6:
			enemy.move_toward(enemy.home, 0.5)
		else:
			enemy.stop()
		if enemy.sees_target():
			go(&"Notice")


## Spotted: freezes and stares (a howl later) before giving chase.
class Notice extends BrainState:
	func _init() -> void:
		length = 0.6
		exit_mode = Exit.FINISH
		next_state = &"Chase"

	func enter(_p: ActorState) -> void:
		enemy.stop()
		enemy.face_target = target()


## Runs to where the target was last seen.
class Chase extends BrainState:
	func enter(_p: ActorState) -> void:
		enemy.face_target = null

	func update(_d: float) -> void:
		if target() == null or target().is_dead():
			go(&"Lost")
			return
		enemy.move_toward(enemy.last_seen, 1.0)
		if enemy.sees_target() and dist() < profile().engage_range:
			go(&"SquareOff")
		elif enemy.since_seen > profile().memory:
			go(&"Lost")


## Lost track: checks the last known spot, looks around, then goes home.
class Lost extends BrainState:
	func enter(_p: ActorState) -> void:
		enemy.face_target = null

	func update(_d: float) -> void:
		if enemy.sees_target() and target() and not target().is_dead():
			go(&"Chase")
			return
		if enemy.global_position.distance_to(enemy.last_seen) > 0.8 and time < 4.0:
			enemy.move_toward(enemy.last_seen, 0.5)
		else:
			enemy.stop()
			if time > 6.0:
				go(&"Idle")


## Faces the target and circles it, waiting for an opening; now and then stands with its
## guard up (get round it, or wait for its attack). Strikes when walked into.
class SquareOff extends BrainState:
	## (only when it's this one's turn: another's attacking, keep circling)
	func _attack() -> void:
		if enemy.token_free():
			go(&"Attack")

	var _side := 1.0
	var _next_turn := 0.0
	var _next_decision := 0.0
	var _stance := false  # guard up, standing (a shield to get round or wait out)
	var _was_hurt := false

	func enter(_p: ActorState) -> void:
		enemy.face_target = target()
		_side = 1.0 if randf() < 0.5 else -1.0
		_next_turn = time + randf_range(1.5, 3.0)
		_next_decision = time + randf_range(profile().decision_time.x, profile().decision_time.y)
		_stance = randf() < enemy.by_condition(profile().guard_chance) * profile().stance_chance
		_was_hurt = false

	func exit(_n: ActorState) -> void:
		enemy.intent.hold(&"guard", false)

	func update(_d: float) -> void:
		var t := target()
		if t == null or t.is_dead():
			go(&"Lost")
			return
		if enemy.condition_index() == 2 and profile().flee_when_critical:
			go(&"Flee")
			return
		if dist() > profile().engage_range * 1.6 or enemy.since_seen > 0.5:
			go(&"Chase")
			return
		var guarding := actor.state_of(Actor.ACTION) is GuardState
		if body_reeling():
			_was_hurt = true
			_stance = false
			enemy.intent.hold(&"guard", false)
		if not body_ready() and not guarding:
			enemy.stop()
			return
		# Hit and over it: sometimes snaps back at once (with its tell), else squares off.
		if _was_hurt:
			_was_hurt = false
			if randf() < enemy.by_condition(profile().aggression) * 0.6:
				_attack()
				return
		# Punish: the target is open (recovering from a swing, reeling) or we just blocked.
		if enemy.counter_left > 0.0 or (t.in_window(&"opening") and dist() < profile().attack_range + 1.5):
			_attack()
			return
		# Threat: the target has been swinging close by for a moment (a reaction: the first
		# cuts of a string land).
		if t.has_tag(&"attacking") and dist() < 3.0 and enemy.threat_time >= profile().guard_reaction:
			go(&"Defend")
			return
		# Walked into its reach: it strikes (the tell gives time to roll or back off).
		if dist() < profile().attack_range and not t.has_tag(&"attacking") and not _stance:
			_attack()
			return
		if time > _next_turn:
			_side = -_side
			_next_turn = time + randf_range(1.5, 3.0)
			_stance = randf() < enemy.by_condition(profile().guard_chance) * profile().stance_chance
		if _stance:
			# (inching in behind it, if the profile says, to striking distance)
			if profile().stance_advance > 0.0 and dist() > profile().attack_range * 0.9:
				enemy.move_toward(t.global_position, profile().stance_advance)
			else:
				enemy.stop()
			enemy.intent.hold(&"guard", true)
		else:
			enemy.intent.hold(&"guard", false)
			var keep := profile().circle_distance + (profile().wounded_distance if enemy.condition_index() > 0 else 0.0)
			enemy.circle(t.global_position, keep, _side)
		if time > _next_decision:
			_next_decision = time + randf_range(profile().decision_time.x, profile().decision_time.y)
			if randf() < enemy.by_condition(profile().aggression):
				_attack()


## Closes in, flashes the tell (stood still), strikes once, then backs off to square off
## again. Hit during the tell: the attack is off.
class Attack extends BrainState:
	var _struck := false
	var _tell := -1.0
	var _turn := false  # holds the attack token (else another's attacking: back to circling)

	func enter(_p: ActorState) -> void:
		enemy.face_target = target()
		enemy.intent.hold(&"guard", false)
		_struck = false
		_tell = -1.0
		_turn = enemy.take_token()

	func update(_d: float) -> void:
		var t := target()
		if t == null or t.is_dead():
			go(&"Lost")
			return
		if not _struck and not _turn:
			_turn = enemy.take_token()
			if not _turn:
				go(&"SquareOff")  # (another one's turn)
				return
		if not _struck:
			if body_reeling() or (_tell < 0.0 and time > 2.5):
				go(&"SquareOff")
				return
			if _tell < 0.0:
				if dist() > profile().attack_range:
					enemy.move_toward(t.global_position, 1.0)
				elif body_ready():
					enemy.stop()
					enemy.tell()
					_tell = time
					# (from the flash to the blow it is committed: hits hurt it but don't stop
					# it - get out of the way, or trade)
					actor.set_meta(&"committed", true)
				else:
					enemy.stop()
			else:
				enemy.stop()
				var claw := _claw()
				# the blow lands tell_flash after the flash: the wind-up is part of it
				var windup := claw.windows[&"active"].x * claw.length if claw else 0.0
				if time - _tell >= maxf(CombatTuning.shared().tell_flash - windup, 0.0):
					if claw:
						# (lunge to weapon range, not into the target)
						claw.lunge = Actor.impulse_for(clampf(dist() - profile().strike_distance, 0.0, 1.5))
					enemy.intent.press(&"attack")
					_struck = true
		else:
			enemy.stop()
			var claw := _claw()
			if actor.has_meta(&"committed") and time > 0.2 and (actor.state_of(Actor.ACTION) != claw or claw.progress() > claw.windows[&"active"].y):
				actor.remove_meta(&"committed")
			if body_ready() and time > 0.3:
				go(&"SquareOff")

	func exit(_n: ActorState) -> void:
		actor.remove_meta(&"committed")
		enemy.release_token()

	func _claw() -> AttackState:
		var m := actor.machine(Actor.ACTION)
		return m.states.get(&"Claw") as AttackState if m else null


## Shield up while the target swings; counters right after a block, else backs off.
class Defend extends BrainState:
	func _attack() -> void:
		if enemy.token_free():
			go(&"Attack")

	var _guard := true

	func enter(_p: ActorState) -> void:
		enemy.face_target = target()
		_guard = randf() < enemy.by_condition(profile().guard_chance)

	func exit(_n: ActorState) -> void:
		enemy.intent.hold(&"guard", false)

	func update(_d: float) -> void:
		var t := target()
		if t == null or t.is_dead():
			go(&"Lost")
			return
		if enemy.counter_left > 0.0:
			_attack()
			return
		if _guard:
			enemy.stop()
			enemy.intent.hold(&"guard", true)
		else:
			# Back off out of reach.
			enemy.move_toward(enemy.global_position * 2.0 - t.global_position, 1.0)
		if (not t.has_tag(&"attacking") and time > 0.3) or time > 1.5:
			go(&"SquareOff")


## Critical and cowardly: runs from the target until far enough, then squares off.
class Flee extends BrainState:
	func enter(_p: ActorState) -> void:
		enemy.face_target = null

	func update(_d: float) -> void:
		var t := target()
		if t == null or t.is_dead():
			go(&"Lost")
			return
		enemy.move_toward(enemy.global_position * 2.0 - t.global_position, 1.0)
		if dist() > profile().engage_range * 2.0:
			enemy.face_target = t
			enemy.stop()


## Dead: stops thinking; the body is removed after a moment.
class Death extends BrainState:
	func _init() -> void:
		priority = 100

	func enter(_p: ActorState) -> void:
		enemy.face_target = null
		enemy.intent.clear()

	func update(_d: float) -> void:
		if time > 2.0:
			enemy.queue_free()
