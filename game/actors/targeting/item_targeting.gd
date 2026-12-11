class_name ItemTargeting
extends Node3D
## Item targeting for the fixed (isometric) pixel camera - Z-targeting's idea without moving
## the camera, for items only. Hold `hold_action`:
##   - time slows to SLOW (everything at a quarter speed);
##   - a mostly clear geodesic dome rises round the player, the item's reach
##     (AimItem.target_range);
##   - every Targetable inside it gets an arrow (its colour: enemies yellow, NPCs blue, the
##     rest green); the selected one's is bigger and bobs;
##   - the stick / WASD / arrow keys / d-pad move the selection to the nearest target that
##     way on screen (up = up the screen); the player stands still meanwhile.
## Let go: the player turns to the selected target and the item goes off at it (the bow: an
## arrow at its focus). Nothing selected: letting go just closes it.

const SLOW := 0.25
## Stick past this (from inside it) or a d-pad press steps the selection; held, it steps
## again every REPEAT seconds (real time).
const STEP_AT := 0.6
const REPEAT := 0.35
## How far round from the stick's direction a target may lie and still be a step that way.
const STEP_CONE := deg_to_rad(65.0)
## Dome: seconds (real time) to rise, its colour, faces' and lines' opacity.
const RISE := 0.15
const DOME_COLOR := Color(0.55, 0.9, 1.0)
const FACE_ALPHA := 0.05
const LINE_ALPHA := 0.32

@export var hold_action: StringName = &"item_target"

var player: Actor
var item: AimItem = AimItem.bow()
var active := false
## Targets inside the dome (refreshed every frame while active) and the one selected.
var targets: Array[Targetable] = []
var selected: Targetable
var _dome: MeshInstance3D
var _rise := 0.0
var _stepped := false
var _repeat := 0.0
var _marks: ItemTargetMarks
var _time_before := 1.0


func _init(p_player: Actor = null) -> void:
	player = p_player
	name = "ItemTargeting"
	top_level = true
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_dome = MeshInstance3D.new()
	_dome.name = "Dome"
	_dome.mesh = _dome_mesh(1.0)
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dome.visible = false
	add_child(_dome)


## The arrows' layer (the player's HUD adds it).
func marks() -> ItemTargetMarks:
	if _marks == null:
		_marks = ItemTargetMarks.new(self)
	return _marks


## Reach of the dome (metres): the item's, scaled with the player.
func reach() -> float:
	return item.target_range * (player.size if player else 1.0)


func _process(_delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var real := _real_delta()
	var held := Input.is_action_pressed(hold_action) and not player.is_dead() and not player.has_tag(&"climbing")
	# (on the spring arm: only from holding on, with a second arm free)
	var arm = player.get_node_or_null(^"Locomotion/SpringArm")
	if held and not active and arm is LocoSpringArm and player.state_of(&"Locomotion") == arm:
		var cur: AimItem = player.get(&"aim_item") if player.get(&"aim_item") is AimItem else item
		arm.arms = cur.arms
		held = cur.hook and arm.can_chain()
	if held and not active:
		_open()
	elif not held and active:
		_close(true)
	if not active:
		return
	global_position = player.get_global_transform_interpolated().origin
	_rise = minf(_rise + real / RISE, 1.0)
	var e := 1.0 - pow(1.0 - _rise, 3.0)
	_dome.scale = Vector3(1.0, e, 1.0) * reach() * maxf(e, 0.05)
	_refresh()
	_steer(real)
	# (a hook item: the arm already raised at the selected point - clinging on, the free arm,
	# the body staying put on the wall as Link's does lining up the next shot)
	var hold := _on_arm()
	if item.hook and hold:
		if selected and is_instance_valid(selected):
			hold.aim_free(selected.global_position, 0.9)
		else:
			hold.aim_free(Vector3.ZERO, 0.0)
	elif item.hook and selected and is_instance_valid(selected):
		player.set_meta(&"pose_aim", 0.7)
		player.set_meta(&"pose_aim_at", selected.global_position)
		var fl := selected.global_position - player.global_position
		fl.y = 0.0
		if fl.length() > 0.05:
			player.facing = player.facing.slerp(fl.normalized(), clampf(12.0 * real, 0.0, 1.0)).normalized()
	elif item.hook:
		player.set_meta(&"pose_aim", 0.0)


func _open() -> void:
	active = true
	_rise = 0.0
	_dome.visible = true
	_time_before = Engine.time_scale
	Engine.time_scale = SLOW
	if not _on_arm():
		player.set_meta(&"pose_crouch", 0.45)  # (a slight crouch while picking: MotionPose)
	if player.get(&"aim_item") is AimItem:
		item = player.get(&"aim_item")
	_dome.mesh = _dome_mesh(1.0)
	_scan_t = 0.0
	_refresh()
	selected = _first()
	_stepped = true  # (a stick already held when opening doesn't step at once)


## `fire`: let go - the item at the selected target.
func _close(fire: bool) -> void:
	active = false
	var arm := _on_arm()
	if arm:
		arm.aim_free(Vector3.ZERO, 0.0)
	else:
		player.set_meta(&"pose_crouch", 0.0)
	player.set_meta(&"pose_aim", 0.0)
	_dome.visible = false
	Engine.time_scale = _time_before if _time_before > 0.0 else 1.0
	if fire and selected and is_instance_valid(selected) and selected.enabled:
		_use_on(selected)
	selected = null
	targets.clear()
	_clear_scanned()


func _exit_tree() -> void:
	if active:
		Engine.time_scale = _time_before if _time_before > 0.0 else 1.0


## The frame's real seconds (time_scale undone).
func _real_delta() -> float:
	return get_process_delta_time() / maxf(Engine.time_scale, 0.001)


func _refresh() -> void:
	targets.clear()
	var o := player.global_position
	var r := reach()
	if item.hook:
		_scan_t -= _real_delta()
		if _scan_t <= 0.0:
			_scan_t = SCAN_EVERY
			_scan_hooks()
	for n in get_tree().get_nodes_in_group(Targetable.GROUP):
		var t := n as Targetable
		if t == null or not t.enabled or t.lock_disabled or not t.is_inside_tree():
			continue
		# (a hook item picks hook points only; anything else never picks them)
		if (t is HookPoint) != item.hook:
			continue
		var sa = player.get_node_or_null(^"Locomotion/SpringArm")
		if item.hook and sa is LocoSpringArm and player.state_of(&"Locomotion") == sa and t.global_position.distance_to(sa.target) < 0.8:
			continue  # (the one already held)
		var a := t.actor()
		if a == player or (a and a.is_dead()):
			continue
		var p := t.origin()
		if Vector2(p.x - o.x, p.z - o.z).length() <= r and absf(p.y - o.y) <= r:
			targets.append(t)
	if selected and not targets.has(selected):
		selected = _first()


## The one picked on opening: the nearest in front of the player, else the nearest.
func _first() -> Targetable:
	var best: Targetable = null
	var best_s := INF
	var f: Vector3 = player.facing if player.get(&"facing") != null else Vector3.FORWARD
	for t in targets:
		var v := t.origin() - player.global_position
		v.y = 0.0
		var s := v.length() * (1.0 if v.normalized().dot(f) > 0.3 else 1.6)
		if s < best_s:
			best_s = s
			best = t
	return best


## The stick / keys / d-pad: steps the selection that way on screen.
func _steer(real: float) -> void:
	var s := Vector2(Input.get_axis(&"move_left", &"move_right"), Input.get_axis(&"move_forward", &"move_back"))
	var pad := Vector2.ZERO
	for d in [[JOY_BUTTON_DPAD_LEFT, Vector2.LEFT], [JOY_BUTTON_DPAD_RIGHT, Vector2.RIGHT], [JOY_BUTTON_DPAD_UP, Vector2.UP], [JOY_BUTTON_DPAD_DOWN, Vector2.DOWN]]:
		for dev in Input.get_connected_joypads():
			if Input.is_joy_button_pressed(dev, d[0]):
				pad += d[1]
	if pad != Vector2.ZERO:
		s = pad
	if s.length() < STEP_AT * 0.7:
		_stepped = false
		_repeat = 0.0
		return
	if s.length() < STEP_AT:
		return
	if _stepped:
		_repeat += real
		if _repeat < REPEAT:
			return
	_stepped = true
	_repeat = 0.0
	var next := _toward(s.normalized())
	if next:
		selected = next


## The target nearest the selected one in screen direction `d` (y down), within STEP_CONE.
func _toward(d: Vector2) -> Targetable:
	var cam := get_viewport().get_camera_3d()
	if cam == null or targets.is_empty():
		return null
	var from: Vector2 = cam.unproject_position(selected.global_position) if selected else cam.unproject_position(player.global_position)
	var best: Targetable = null
	var best_s := INF
	for t in targets:
		if t == selected:
			continue
		var v := cam.unproject_position(t.global_position) - from
		if v.length() < 1.0:
			continue
		var a := absf(v.angle_to(d))
		if a > STEP_CONE:
			continue
		var s := v.length() * (1.0 + 2.0 * (1.0 - cos(a)))
		if s < best_s:
			best_s = s
			best = t
	return best


## The spring arm state when the player's holding on with it (chaining from there), else null.
func _on_arm() -> LocoSpringArm:
	var arm = player.get_node_or_null(^"Locomotion/SpringArm")
	if arm is LocoSpringArm and player.state_of(&"Locomotion") == arm:
		return arm
	return null


# --- Spring arm: hook points on painted faces --------------------------------------------------

## Seconds (real) between scans for Hookshot faces while open, how many rays round (yaw) and at
## which pitches (degrees), and the nearest two found points may be (m).
const SCAN_EVERY := 0.25
const SCAN_YAW := 32
const SCAN_PITCH := [-25.0, -8.0, 10.0, 28.0, 48.0, 68.0, 84.0]  # (high: ceilings)
const SCAN_SPACING := 1.2
const SCAN_MAX := 24
var _scan_t := 0.0
var _scan_holder: Node3D
var _scan_q := PhysicsRayQueryParameters3D.new()
var _scan_hit := PhysicsIntersectRayResult3D.new()


## Rays out from the chest in a fan round the player, to the item's reach: where one meets a
## face painted Hookshot, a HookPoint (scanned) for the picker - one per SCAN_SPACING.
func _scan_hooks() -> void:
	_clear_scanned()
	var k: float = player.size if player else 1.0
	var o := player.global_position + Vector3.UP * 1.25 * k
	var r := reach()
	var space := player.get_world_3d().direct_space_state
	var found: Array = []
	_scan_q.from = o
	_scan_q.collision_mask = player.collision_mask
	_scan_q.exclude = [player.get_rid()]
	for pd in SCAN_PITCH:
		for yi in SCAN_YAW:
			var yaw := TAU * yi / SCAN_YAW
			var pitch := deg_to_rad(pd)
			var d := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
			_scan_q.to = o + d * r
			if not space.intersect_ray_into(_scan_q, _scan_hit) \
					or not Surface.has(Surface.of_shape(_scan_hit.collider, _scan_hit.collider_shape), Surface.HOOKSHOT):
				continue
			var p := _scan_hit.position
			if found.any(func(f): return (f[0] as Vector3).distance_to(p) < SCAN_SPACING):
				continue
			found.append([p, _scan_hit.normal])
			if found.size() >= SCAN_MAX:
				break
	if found.is_empty():
		return
	if _scan_holder == null or not is_instance_valid(_scan_holder):
		_scan_holder = Node3D.new()
		_scan_holder.name = "ScannedHooks"
		player.get_parent().add_child(_scan_holder)
	for f in found:
		var hp := HookPoint.new()
		hp.scanned = true
		hp.normal = f[1]
		_scan_holder.add_child(hp)
		hp.global_position = (f[0] as Vector3) + (f[1] as Vector3) * 0.02


func _clear_scanned() -> void:
	if _scan_holder and is_instance_valid(_scan_holder):
		for c in _scan_holder.get_children():
			if c != selected:
				c.queue_free()


## The item at `t`: the player turns to it and fires (the bow: an arrow at its focus; the
## spring arm: the user's LocoSpringArm at the hook).
func _use_on(t: Targetable) -> void:
	if item.hook and t is HookPoint:
		var arm = player.get_node_or_null(^"Locomotion/SpringArm")
		if arm is LocoSpringArm:
			var at := t.global_position
			var n := (t as HookPoint).surface_normal()
			if (t as HookPoint).scanned:
				t.queue_free()
			arm.start(at, n, item.speed, item.arms)
		return
	var to := t.global_position
	var flat := Vector3(to.x - player.global_position.x, 0.0, to.z - player.global_position.z)
	if flat.length() > 0.01 and player.get(&"facing") != null:
		player.facing = flat.normalized()
	var k: float = player.size if player else 1.0
	var from := player.global_position + Vector3.UP * 1.3 * k + flat.normalized() * 0.4 * k
	var dir := (to - from).normalized()
	var p := item.make_projectile()
	player.get_parent().add_child(p)
	if p.has_method(&"launch"):
		p.call(&"launch", from, dir, item.speed, player, item)


## A geodesic dome (an icosahedron split twice, its upper half) of radius 1: the faces
## nearly clear, the edges as faint lines.
static func _dome_mesh(r: float) -> ArrayMesh:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var verts: Array[Vector3] = []
	for v in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
			Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		verts.append((v as Vector3).normalized())
	var faces := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6],
		[7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for i in 2:
		var mids := {}
		var nf := []
		var mid := func(a: int, b: int) -> int:
			var k := Vector2i(mini(a, b), maxi(a, b))
			if not mids.has(k):
				verts.append((verts[a] + verts[b]).normalized())
				mids[k] = verts.size() - 1
			return mids[k]
		for f in faces:
			var ab: int = mid.call(f[0], f[1])
			var bc: int = mid.call(f[1], f[2])
			var ca: int = mid.call(f[2], f[0])
			nf.append_array([[f[0], ab, ca], [f[1], bc, ab], [f[2], ca, bc], [ab, bc, ca]])
		faces = nf
	var tris := PackedVector3Array()
	var lines := PackedVector3Array()
	var seen := {}
	for f in faces:
		var a: Vector3 = verts[f[0]]
		var b: Vector3 = verts[f[1]]
		var c: Vector3 = verts[f[2]]
		if minf(a.y, minf(b.y, c.y)) < -0.01:
			continue  # (the upper half: a dome)
		tris.append_array([a * r, b * r, c * r])
		for e in [[f[0], f[1]], [f[1], f[2]], [f[2], f[0]]]:
			var k := Vector2i(mini(e[0], e[1]), maxi(e[0], e[1]))
			if not seen.has(k):
				seen[k] = true
				lines.append_array([verts[e[0]] * r, verts[e[1]] * r])
	var m := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = tris
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, _dome_material(FACE_ALPHA))
	var la := []
	la.resize(Mesh.ARRAY_MAX)
	la[Mesh.ARRAY_VERTEX] = lines
	m.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, la)
	m.surface_set_material(1, _dome_material(LINE_ALPHA))
	return m


static func _dome_material(alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(DOME_COLOR, alpha)
	mat.disable_fog = true
	return mat
