class_name ParryState
extends ActionState
## The parry (TUNIC's): a fresh Guard press swipes the shield out for CombatTuning.parry_swipe,
## parrying for its first parry_window (window "parry"). A hit landing then is parried
## (Combat._parry: the freeze, the ring, the attacker stunned); later in the swipe it lands in
## full - a late parry is a hit. Still held at the end of the swipe: the block (`hold_state`);
## let go: `release_state`. Every attacker striking inside the window is parried (one parry
## covers them all).

@export var hold_action: StringName = &"guard"
@export var hold_state: StringName = &"Guard"
@export var release_state: StringName = &"Ready"
## Degrees in front that it covers.
@export var arc := 160.0
## Set by Combat on a parry: the swipe ends (into release_state) once the freeze is over.
var succeeded := false


func _init() -> void:
	exit_mode = Exit.ANYTIME
	can_turn = false
	tags = PackedStringArray(["parrying"])
	animation = &"Guard"
	blend_time = 0.04


func enter(previous: ActorState) -> void:
	var t := CombatTuning.shared()
	length = t.parry_swipe
	windows = {&"parry": Vector2(0.0, clampf(t.parry_window / maxf(t.parry_swipe, 0.01), 0.0, 1.0))}
	succeeded = false
	super.enter(previous)


func update(delta: float) -> void:
	if succeeded:
		# (after the freeze: free - attack out of it at once, or back to standing)
		if not actor.in_hitstop():
			super.update(delta)
			if machine.current == self:
				go(hold_state if actor.intent.held(hold_action) else release_state)
		return
	if time >= length:
		go(hold_state if actor.intent.held(hold_action) else release_state)


## In the parry window now.
func parrying() -> bool:
	return not succeeded and in_window(&"parry")


func covers(attacker: Actor) -> bool:
	var to := attacker.global_position - actor.global_position
	to.y = 0.0
	return to.length() < 0.01 or actor.facing.dot(to.normalized()) >= cos(deg_to_rad(arc * 0.5))
