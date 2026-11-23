class_name ShieldWolfos
extends Wolfos
## The Wolfos with a shield (the spec's first lab enemy, references/combat/combat_spec.md): a
## big shield strapped across its chest, held up almost all the time and turned to face Aspect
## slowly (turn_speed). From the front the sword ricochets (its "shield" GUARD point; Aspect
## recoils CombatTuning.ricochet_lock and it counters - with its tell). The ways past:
##   parry its thrust -> stunned, guard down (StrikePoint.defends);
##   get round it - it turns slowly (the side roll);
##   wait for its attack - the shield drops while it thrusts and rests (Wolfos Rest).
## It inches in behind the shield (EnemyProfile.stance_advance).

const SHIELD := preload("res://characters/props/practice_shield.tscn")
## The shield in the body's space (faces -Z): up in front of the chest guarding, down and
## aside otherwise.
static var SHIELD_UP := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-90.0)).scaled(Vector3.ONE * 1.7), Vector3(0.0, 0.62, -0.62))
static var SHIELD_DOWN := Transform3D((Basis(Vector3.FORWARD, deg_to_rad(-35.0)) * Basis(Vector3.RIGHT, deg_to_rad(-30.0))).scaled(Vector3.ONE * 1.7), Vector3(0.3, 0.35, -0.45))

var _shield: Node3D
var _up := 1.0


func build() -> void:
	if profile == null or profile.resource_path == "":
		profile = _shield_profile()
		max_health = profile.max_health
	super.build()
	turn_speed = 1.6  # (rad/s: slow - roll round it)
	_shield = SHIELD.instantiate()
	_shield.name = "Shield"
	body.add_child(_shield)
	_shield.transform = SHIELD_UP
	# the shield's guard point: turns blades from the front while it guards
	add_child(StrikePoint.new(StrikePoint.Kind.GUARD, &"", Vector3(0.0, 0.62, -0.68), Vector3(0, 0, -1), 0.5, 0.0, "shield"))
	# guarding, it can still inch forward
	var g := machine(Actor.ACTION).get_node(^"Guard") as ActorState
	g.restrict = {&"Locomotion": PackedStringArray(["Idle", "Walk"])}
	g.move_scale = 0.5


static func _shield_profile() -> EnemyProfile:
	var p := EnemyProfile.new()
	p.max_health = 8
	p.guard_chance = Vector3(1.0, 1.0, 1.0)
	p.stance_chance = 1.0
	p.stance_advance = 0.35
	p.aggression = Vector3(0.45, 0.35, 0.3)
	p.circle_distance = 2.4
	p.guard_reaction = 0.0  # (it's already behind the shield)
	return p


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _shield == null:
		return
	var want := 1.0 if state_of(Actor.ACTION) is GuardState else 0.0
	_up = move_toward(_up, want, delta / (0.12 if want > _up else 0.08))
	var e := _up * _up * (3.0 - 2.0 * _up)
	_shield.transform = SHIELD_DOWN.interpolate_with(SHIELD_UP, e)
