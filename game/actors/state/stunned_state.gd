class_name StunnedState
extends ActorState
## Stunned (parried, Combat._parry): guard down, every GUARD point open and ARMOR loosened
## (StrikePoint.defends), standing open for CombatTuning.parry_stun; hits land but don't end
## it (Actor.take_hit: no Hurt while stunned). Stars circle over its head.

## Where the stars circle (m above the actor's origin, at size 1).
@export var marker_height := 1.9
var _marker: Node3D


func _init() -> void:
	priority = 60
	exit_mode = Exit.FINISH
	can_turn = false
	tags = PackedStringArray(["reeling", "stunned"])
	windows = {&"opening": Vector2(0.0, 1.0)}
	restrict = {&"Locomotion": PackedStringArray(["Idle"])}


func enter(previous: ActorState) -> void:
	super.enter(previous)
	length = CombatTuning.shared().parry_stun
	actor.intent.clear()
	_marker = StunStars.new()
	_marker.position = Vector3.UP * marker_height * actor.size
	actor.add_child(_marker)


func exit(next: ActorState) -> void:
	super.exit(next)
	if is_instance_valid(_marker):
		_marker.queue_free()


## Three little stars circling (billboards, unshaded): the stun's marker.
class StunStars extends Node3D:
	var _stars: Array[MeshInstance3D] = []
	var _t := 0.0

	func _ready() -> void:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_color = Color(1.0, 0.92, 0.4)
		m.no_depth_test = true
		m.render_priority = 2
		var q := PrismMesh.new()  # (a little diamond-ish wedge: one prism each)
		q.size = Vector3(0.2, 0.24, 0.0)
		for i in 3:
			var s := MeshInstance3D.new()
			s.mesh = q
			s.material_override = m
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(s)
			_stars.append(s)

	func _process(delta: float) -> void:
		_t += delta
		for i in _stars.size():
			var a := _t * 5.0 + TAU * i / _stars.size()
			_stars[i].position = Vector3(cos(a) * 0.36, sin(a * 2.0) * 0.04, sin(a) * 0.36)
