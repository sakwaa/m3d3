class_name DizzyState
extends ActorState
## Dizzy (side rolled or backflipped into a wall, LocoRoll): a short wobble, open - no guard,
## no attack, Locomotion held in Idle - for CombatTuning.dizzy_time. A hit still lands on top
## (Hurt outranks it). MotionPose draws the wobble (meta "pose_dizzy": weight), easing it in
## from whatever pose came before.


func _init() -> void:
	priority = 45
	exit_mode = Exit.FINISH
	can_turn = false
	tags = PackedStringArray(["reeling", "dizzy"])
	windows = {&"opening": Vector2(0.0, 1.0)}
	restrict = {&"Locomotion": PackedStringArray(["Idle"])}


func enter(previous: ActorState) -> void:
	super.enter(previous)
	length = CombatTuning.shared().dizzy_time
	actor.set_meta(&"pose_dizzy", 1.0)


func exit(next: ActorState) -> void:
	super.exit(next)
	actor.set_meta(&"pose_dizzy", 0.0)
