class_name Sentinel
extends Enemy
## A hovering sentinel - one of the dead kinetic machines woken (our own design, after the
## user's floating-probe reference): a squat verdigris-bronze dome with one big lens and two
## small side lenses (each a dark glass block with one glowing pixel, as the wanderer's eyes, a
## cold violet), a riveted drum under it banded with a pale stripe, three jointed arms hanging
## beneath, each ending in a pincer. It floats a metre and a half up, bobbing; its head scans
## while it watches; its arms trail behind its movement. Fights as the Wolfos does (WolfosBrain:
## notices, circles, strikes, guards) - the strike a lunge with the front arm's pincer, then it
## sinks for a moment, open. Strike points: the big lens weak, the dome and drum armoured, the
## arms open. Built in code (no skeleton): the parts are nodes moved here.

const BODY_HEIGHT := 2.1
const HOVER := 1.05  # (the drum's underside above the ground)
const BRONZE := Color(0.34, 0.46, 0.4)
const BRONZE_DARK := Color(0.2, 0.26, 0.24)
const IRON := Color(0.24, 0.22, 0.21)
const STRIPE := Color(0.82, 0.72, 0.52)
const GLASS := Color(0.06, 0.07, 0.1)
const GLOW := Color(0.85, 0.55, 1.0)

var _model: Node3D
var _head: Node3D
var _arms: Array[Node3D] = []  # shoulders
var _elbows: Array[Node3D] = []
var _pincers: Array[Array] = []  # [left jaw, right jaw] per arm
var _t := 0.0
var _sink := 0.0
var _swing := Vector3.ZERO  # (the arms' trailing lag, body space)
var _reach := 0.0  # (0..1: the front arm's strike)
var _guard := 0.0
var _dead := false
var _fall := 0.0


func build() -> void:
	radius = 0.5
	floor_snap_length = 0.3
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = BODY_HEIGHT
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = BODY_HEIGHT * 0.5
	add_child(shape)
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	_model = Node3D.new()
	_model.name = "Sentinel"
	body.add_child(_model)
	_build_model()
	mass = 0.6
	add_child(ProjectedShadow.new())
	add_machine(WolfosBrain.build())
	add_machine(_locomotion())
	add_machine(_action())
	add_machine(Enemy.make_condition_machine())


func _ready() -> void:
	if profile == null:
		# (its own: the scanning head sees nearly all round; it keeps a little further off)
		profile = EnemyProfile.new()
		profile.sight_angle = 300.0
		profile.sight_range = 11.0
		profile.hear_range = 5.0
		profile.max_health = 6
		profile.circle_distance = 3.4
		profile.attack_range = 1.9
		profile.walk_speed = 1.8
		profile.run_speed = 4.2
	super._ready()
	if targetable:
		targetable.position.y = HOVER + 0.6


# --- The model ---------------------------------------------------------------------------

func _mat(c: Color, glow := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://addons/n64_runtime/shaders/n64_actor.gdshader")
	m.set_shader_parameter(&"albedo_color", c)
	m.set_shader_parameter(&"untextured", true)
	m.set_shader_parameter(&"glow_part", glow)
	return m


func _part(parent: Node3D, mesh: Mesh, c: Color, at: Vector3, rot := Vector3.ZERO, glow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c, glow)
	mi.position = at
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _cyl(r_top: float, r_bottom: float, h: float, sides := 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c


func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


func _ball(r: float, h := -1.0) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0 if h < 0.0 else h
	s.radial_segments = 10
	s.rings = 5
	return s


## A lens: a dark glass disc facing out along `dir` (body space, level), a glowing pixel on it.
func _lens(parent: Node3D, at: Vector3, dir: Vector3, r: float) -> void:
	var yaw := atan2(-dir.x, -dir.z)
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = yaw
	parent.add_child(holder)
	_part(holder, _cyl(r * 1.25, r * 1.25, 0.04, 10), BRONZE_DARK, Vector3(0, 0, -0.01), Vector3(PI * 0.5, 0, 0))
	_part(holder, _cyl(r, r, 0.05, 10), GLASS, Vector3(0, 0, -0.025), Vector3(PI * 0.5, 0, 0))
	_part(holder, _box(Vector3(0.05, 0.05, 0.01)), GLOW, Vector3(r * 0.25, r * 0.2, -0.055), Vector3.ZERO, true)


func _build_model() -> void:
	var y0 := HOVER
	# the drum: a wide riveted ring, narrower underneath, a pale stripe round its middle
	_part(_model, _cyl(0.56, 0.44, 0.38, 12), IRON, Vector3(0, y0 + 0.19, 0))
	_part(_model, _cyl(0.575, 0.565, 0.06, 12), STRIPE, Vector3(0, y0 + 0.22, 0))
	_part(_model, _cyl(0.6, 0.6, 0.05, 12), BRONZE_DARK, Vector3(0, y0 + 0.4, 0))
	_part(_model, _cyl(0.3, 0.36, 0.08, 10), BRONZE_DARK, Vector3(0, y0 - 0.02, 0))
	for k in 6:
		var a := TAU * k / 6.0 + 0.3
		_part(_model, _box(Vector3(0.12, 0.1, 0.06)), BRONZE, Vector3(sin(a) * 0.53, y0 + 0.12, cos(a) * 0.53), Vector3(0, a, 0))
	# the head: a squat dome on a short neck, a lip round its foot, prongs on top
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0, y0 + 0.47, 0)
	_model.add_child(_head)
	_part(_head, _cyl(0.14, 0.16, 0.1, 8), BRONZE_DARK, Vector3(0, 0.03, 0))
	_part(_head, _ball(0.44, 0.6), BRONZE, Vector3(0, 0.32, 0))
	_part(_head, _cyl(0.45, 0.44, 0.05, 12), BRONZE_DARK, Vector3(0, 0.12, 0))
	for sx in [-0.12, 0.14]:
		_part(_head, _box(Vector3(0.025, 0.22, 0.025)), IRON, Vector3(sx, 0.68, 0.05))
	# lenses: one big to the front (-Z), two small at the sides
	_lens(_head, Vector3(0, 0.33, -0.37), Vector3(0, 0, -1), 0.16)
	for sd in [-1.0, 1.0]:
		var d := Vector3(sd * 0.8, 0, -0.6).normalized()
		_lens(_head, Vector3(0, 0.3, 0) + d * 0.4, d, 0.06)
	# three arms hanging from the drum's underside: shoulder, upper arm, elbow, forearm, pincer
	for k in 3:
		var a := TAU * k / 3.0  # (arm 0 to the front, -Z)
		var sh := Node3D.new()
		sh.name = "Arm%d" % k
		sh.position = Vector3(-sin(a) * 0.3, y0, -cos(a) * 0.3)
		sh.rotation.y = a
		_model.add_child(sh)
		# (short enough to dangle clear of the ground - full length they read as stilts - and
		# thick enough to read at play zoom)
		_part(sh, _ball(0.1), BRONZE_DARK, Vector3.ZERO)
		_part(sh, _box(Vector3(0.1, 0.32, 0.1)), BRONZE, Vector3(0, -0.16, 0))
		var el := Node3D.new()
		el.position = Vector3(0, -0.32, 0)
		sh.add_child(el)
		_part(el, _ball(0.08), BRONZE_DARK, Vector3.ZERO)
		_part(el, _box(Vector3(0.08, 0.3, 0.08)), IRON, Vector3(0, -0.15, 0))
		_part(el, _box(Vector3(0.12, 0.05, 0.12)), STRIPE, Vector3(0, -0.22, 0))
		var jaws := []
		for sd in [-1.0, 1.0]:
			var j := Node3D.new()
			j.position = Vector3(0, -0.3, 0)
			el.add_child(j)
			_part(j, _box(Vector3(0.05, 0.2, 0.05)), BRONZE_DARK, Vector3(sd * 0.04, -0.09, 0), Vector3(0, 0, sd * 0.35))
			jaws.append(j)
		_arms.append(sh)
		_elbows.append(el)
		_pincers.append(jaws)
	# where blades land: the big lens soft, the dome and drum hard, the arms open
	_head.add_child(StrikePoint.new(StrikePoint.Kind.OPEN, &"", Vector3(0, 0.33, -0.38), Vector3(0, 0, -1), 0.16, 1.5, "lens"))
	_head.add_child(StrikePoint.new(StrikePoint.Kind.ARMOR, &"", Vector3(0, 0.4, 0), Vector3.ZERO, 0.42, 1.0, "dome"))
	_model.add_child(StrikePoint.new(StrikePoint.Kind.ARMOR, &"", Vector3(0, y0 + 0.2, 0), Vector3.ZERO, 0.55, 1.0, "drum"))
	for k in 3:
		_elbows[k].add_child(StrikePoint.new(StrikePoint.Kind.OPEN, &"", Vector3(0, -0.15, 0), Vector3.ZERO, 0.14, 1.0, "arm%d" % k))


# --- Moving it -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _model == null:
		return
	_t += delta
	var act := state_of(Actor.ACTION)
	var aname := String(act.name) if act else ""
	# the strike: the front arm swings up and forward through the wind-up, snaps at the active
	var want_reach := 0.0
	if aname == "Claw":
		var f := act.time / maxf(act.length, 0.01)
		want_reach = smoothstep(0.0, 0.4, f) if f < 0.6 else 1.0 - smoothstep(0.6, 1.0, f)
	_reach = move_toward(_reach, want_reach, delta * 6.0)
	_guard = move_toward(_guard, 1.0 if aname == "Guard" else 0.0, delta * 5.0)
	_sink = move_toward(_sink, 0.3 if aname == "Rest" else 0.0, delta * 1.5)
	if _dead:
		_fall = minf(_fall + delta * 1.8, 1.0)
	# hover and bob; after death, down to the ground, tipped over
	var bob := sin(_t * 1.7) * 0.06
	_model.position.y = lerpf(bob - _sink, -HOVER + 0.15, _fall * _fall)
	_model.rotation.z = _fall * 0.5
	# the head scans while unaware, looks ahead while fighting
	var fighting := target != null and since_seen < 1.0
	_head.rotation.y = lerpf(_head.rotation.y, 0.0 if fighting else sin(_t * 0.45) * 0.7, clampf(delta * 3.0, 0.0, 1.0))
	# the arms trail its movement (body space), swing gently, the front one strikes
	var v := global_basis.inverse() * velocity
	_swing = _swing.lerp(Vector3(v.x, 0, v.z) * 0.12, clampf(delta * 4.0, 0.0, 1.0))
	for k in _arms.size():
		var sh := _arms[k]
		var a := TAU * k / 3.0
		# (the lag in the arm's own frame: its rotation turns -Z out from the body)
		var lag := _swing.rotated(Vector3.UP, -a)
		var sway := sin(_t * 1.3 + k * 2.1) * 0.08
		var pitch := lag.z + sway
		var roll := -lag.x
		var bend := 0.35 + sin(_t * 1.1 + k) * 0.06
		if k == 0:
			pitch += -1.5 * _reach - 0.6 * _guard  # (up and forward: -X rotation lifts toward -Z)
			bend -= 0.9 * _reach - 0.5 * _guard
		elif _guard > 0.0:
			pitch -= 0.7 * _guard
		if _dead:
			pitch *= 1.0 - _fall
			bend = lerpf(bend, 1.2, _fall)
		sh.rotation = Vector3(pitch, a, roll)
		_elbows[k].rotation.x = -bend
		var open := 0.25 + 0.5 * (_reach if k == 0 else 0.0) + 0.1 * sin(_t * 2.0 + k)
		_pincers[k][0].rotation.z = -open
		_pincers[k][1].rotation.z = open


func _on_died() -> void:
	_dead = true
	super._on_died()


# --- Machines (as the Wolfos's - its brain drives the strike by the name "Claw") -----------------------------------------

func _locomotion() -> StateMachine:
	var m := StateMachine.new()
	m.name = "Locomotion"
	var idle := LocoGround.new()
	idle.name = "Idle"
	idle.idle_state = &""
	idle.move_state = &"Walk"
	idle.speed = 0.0
	var walk := LocoGround.new()
	walk.name = "Walk"
	walk.faster = &"Run"
	walk.speed = profile.walk_speed
	var run := LocoGround.new()
	run.name = "Run"
	run.slower = &"Walk"
	run.speed = profile.run_speed
	for s: LocoGround in [idle, walk, run]:
		s.jump_state = &""
		s.fall_state = &""
		m.add_child(s)
	return m


func _action() -> StateMachine:
	var m := StateMachine.new()
	m.name = Actor.ACTION
	var ready_state := ActionState.new()
	ready_state.name = "Ready"
	ready_state.inputs = {&"attack": &"Claw"}
	ready_state.holds = {&"guard": &"Guard"}
	m.add_child(ready_state)
	# The pincer lash: wind-up (the arm rising), the snap forward, then Rest - sinking, open.
	var lash := AttackState.new()
	lash.name = "Claw"
	lash.length = 1.0
	lash.exit_mode = ActorState.Exit.FINISH
	lash.next_state = &"Rest"
	lash.windows = {&"windup": Vector2(0.0, 0.45), &"active": Vector2(0.45, 0.6), &"opening": Vector2(0.65, 1.0)}
	lash.restrict = {&"Locomotion": PackedStringArray(["Idle"])}
	lash.can_turn = false
	lash.lunge = 4.0
	lash.reach = 1.5
	lash.tags = PackedStringArray(["attacking"])
	m.add_child(lash)
	var rest := ActorState.new()
	rest.name = "Rest"
	rest.length = profile.recover_time
	rest.exit_mode = ActorState.Exit.FINISH
	rest.next_state = &"Ready"
	rest.can_turn = false
	rest.restrict = {&"Locomotion": PackedStringArray(["Idle"])}
	rest.windows = {&"opening": Vector2(0.0, 1.0)}
	rest.tags = PackedStringArray(["recovering"])
	m.add_child(rest)
	var guard := GuardState.new()
	guard.name = "Guard"
	guard.restrict = {&"Locomotion": PackedStringArray(["Idle"])}
	guard.inputs = {&"attack": &"Claw"}
	guard.tags = PackedStringArray(["guarding"])
	m.add_child(guard)
	Actor.add_reaction_states(m, &"Ready")
	(m.get_node(^"Stunned") as StunnedState).marker_height = HOVER + 1.3
	return m
