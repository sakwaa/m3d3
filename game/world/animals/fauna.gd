@tool
class_name Fauna
extends Node3D
## Ambient animals: a few of one species living round some spots (a prop - PropSpec FAUNA). Every
## one biomechanical (references/story/made_and_living.md): bodies of verdigris and bronze
## plate, wings of thin enamel or glass, a lens eye glowing the graft's green - made things that
## go on living in the wild. Each species a behaviour:
##   FLUTTER  butterflies, moths, fireflies: wander loosely between spots, settle a while
##   DART     dragonflies: hover over a spot, then dart to another nearby
##   SCURRY   lizards, crabs: sit (bask), shuffle; dash off when anyone comes close
##   HOP      frogs, hares: sit, hop now and then; bound away when anyone comes close
##   CRAWL    beetles: walk slowly about, pause; don't care who's near
##   GLIDE    buzzards, gulls, ravens: circle high over the spots, drop down to land now and
##            then, flap off when disturbed
## Built in code (no models): boxes in vertex colour on the actor shader; wings and legs move on
## held frames (pixel art's steps). Spots: local to this node (the builder fills them from the
## map - flower beds, water's edge, rocks, sand, lamps); none - round the origin in `radius`.

enum Move { FLUTTER, DART, SCURRY, HOP, CRAWL, GLIDE }

const BRONZE := Color("8a6e40")
const VERDIGRIS := Color("5e8a74")
const DARK := Color("2e2a24")
const GLOW := Color(0.55, 1.0, 0.7)
const SHADER := preload("res://addons/n64_runtime/shaders/n64_actor.gdshader")

## Species: move, size (metres, the body's length - drawn a little large to read at pixel size),
## colours (body, accent, wings), hours about (from, to), how close anyone gets before it goes,
## speed (m/s), the height it keeps (FLUTTER / DART / GLIDE).
const SPECIES := {
	"butterfly": {move = Move.FLUTTER, size = 0.22, body = BRONZE, accent = Color("c8782e"), wing = Color("d89a40"), hours = Vector2(7.0, 18.5), wary = 1.5, speed = 1.1, height = Vector2(0.3, 1.4)},
	"moth": {move = Move.FLUTTER, size = 0.2, body = DARK, accent = Color("b8b0a0"), wing = Color("cfc6b4"), hours = Vector2(19.5, 5.0), wary = 1.0, speed = 1.3, height = Vector2(1.8, 2.8)},
	"firefly": {move = Move.FLUTTER, size = 0.1, body = DARK, accent = GLOW, wing = Color("6a7a70"), hours = Vector2(19.0, 4.5), wary = 0.8, speed = 0.7, height = Vector2(0.3, 1.6), glow = true},
	"dragonfly": {move = Move.DART, size = 0.32, body = VERDIGRIS, accent = Color("3aa0a0"), wing = Color("b8d4d0"), hours = Vector2(8.0, 18.0), wary = 1.5, speed = 6.0, height = Vector2(0.5, 1.1)},
	"lizard": {move = Move.SCURRY, size = 0.42, body = BRONZE, accent = VERDIGRIS, wing = BRONZE, hours = Vector2(7.5, 18.0), wary = 3.0, speed = 5.0},
	"crab": {move = Move.SCURRY, size = 0.3, body = Color("a85a3a"), accent = Color("d88a5a"), wing = BRONZE, hours = Vector2(0.0, 24.0), wary = 2.5, speed = 3.0, sideways = true},
	"frog": {move = Move.HOP, size = 0.26, body = Color("5e7a4a"), accent = VERDIGRIS, wing = BRONZE, hours = Vector2(0.0, 24.0), wary = 2.5, speed = 3.5},
	"hare": {move = Move.HOP, size = 0.48, body = Color("b8b4a8"), accent = BRONZE, wing = BRONZE, hours = Vector2(6.0, 20.0), wary = 4.5, speed = 6.5, ears = true},
	"beetle": {move = Move.CRAWL, size = 0.2, body = Color("3a4a3e"), accent = VERDIGRIS, wing = BRONZE, hours = Vector2(0.0, 24.0), wary = 0.0, speed = 0.25},
	"scarab": {move = Move.CRAWL, size = 0.24, body = Color("6a5a2a"), accent = Color("d8b070"), wing = BRONZE, hours = Vector2(6.0, 19.0), wary = 0.0, speed = 0.3},
	"buzzard": {move = Move.GLIDE, size = 0.7, body = Color("4a3e32"), accent = BRONZE, wing = Color("3a3028"), hours = Vector2(8.0, 18.0), wary = 4.0, speed = 3.5, height = Vector2(9.0, 13.0)},
	"gull": {move = Move.GLIDE, size = 0.5, body = Color("d8d8d0"), accent = Color("8a9aa0"), wing = Color("b8bcbc"), hours = Vector2(6.0, 19.5), wary = 4.0, speed = 4.0, height = Vector2(5.0, 9.0)},
	"raven": {move = Move.GLIDE, size = 0.5, body = Color("22242a"), accent = VERDIGRIS, wing = Color("2a2c34"), hours = Vector2(6.5, 18.5), wary = 4.0, speed = 3.8, height = Vector2(4.0, 8.0)},
	"sparrow": {move = Move.GLIDE, size = 0.26, body = BRONZE, accent = Color("c8b48a"), wing = Color("6a5034"), hours = Vector2(5.5, 19.5), wary = 3.5, speed = 4.5, height = Vector2(3.0, 5.0)},
	# The wild's own (references/style/nausicaa_study.md): shellbacks - plated, slow, their lenses
	# the only bright thing on them.
	# grazer: a low many-plated dome on short legs, a row of lenses that turn from teal to amber when
	# anyone comes close (it doesn't run - it's the size of a cart); `big`: drawn life size.
	"grazer": {move = Move.CRAWL, size = 2.4, body = Color("5a6e6c"), accent = Color("8aa49c"), wing = BRONZE, hours = Vector2(0.0, 24.0), wary = 0.0, speed = 0.35, big = true, lenses = 5},
	"glass_wing": {move = Move.DART, size = 0.5, body = Color("2e4a4a"), accent = Color("7ad0c8"), wing = Color("d8ece8"), hours = Vector2(7.0, 19.0), wary = 1.5, speed = 5.0, height = Vector2(0.9, 2.4)},
	"spore_mite": {move = Move.HOP, size = 0.14, body = Color("d8dce8"), accent = Color("a8b0d8"), wing = BRONZE, hours = Vector2(0.0, 24.0), wary = 1.5, speed = 2.0, glow = true},
	# burrower: a segmented back that sinks into the ground while it rests and comes up to move
	"burrower": {move = Move.CRAWL, size = 0.9, body = Color("7a6a52"), accent = Color("a08a62"), wing = BRONZE, hours = Vector2(0.0, 24.0), wary = 0.0, speed = 0.5, burrow = true},
}
## The lenses' calm and wary colours (species with `lenses`).
const LENS_CALM := Color(0.42, 0.95, 0.88)
const LENS_WARY := Color(1.0, 0.68, 0.28)

@export var species := "butterfly":
	set(v):
		species = v
		if is_inside_tree():
			_rebuild()
## How many (each a few spots apart).
@export_range(1, 16) var count := 3
## Where they live (local to this node). Empty: anywhere within `radius`.
@export var spots := PackedVector3Array()
@export_range(1.0, 30.0, 0.5, "suffix:m") var radius := 6.0
## Held frames a second for wings and legs (0: every frame).
@export_range(0.0, 30.0, 1.0) var steps := 12.0

class Animal:
	var node: Node3D
	var wings: Array[Node3D] = []
	var legs: Array[Node3D] = []
	var pos := Vector3.ZERO  # (local)
	var goal := Vector3.ZERO
	var home := Vector3.ZERO
	var state := 0  # (0 resting / sat, 1 moving, 2 fleeing, 3 landed - GLIDE)
	var wait := 0.0
	var hop := 0.0  # (0..1 along a hop; -1 not hopping)
	var hop_from := Vector3.ZERO
	var phase := 0.0
	var angle := 0.0  # (GLIDE: round its circle)

var _animals: Array[Animal] = []
var _rng := RandomNumberGenerator.new()
var _spec: Dictionary
var _clock := 0.0
var _player: Node3D
var _lens_mat: ShaderMaterial
var _wary := 0.0


func _ready() -> void:
	add_to_group(&"fauna")  # (PixelRoomView hides those over the cut while the player is underground)
	_rebuild()


func _rebuild() -> void:
	for a in _animals:
		if is_instance_valid(a.node):
			a.node.queue_free()
	_animals.clear()
	_spec = (SPECIES.get(species, SPECIES["butterfly"]) as Dictionary).duplicate()
	_spec.size = float(_spec.size) * drawn_scale(_spec)
	_rng.seed = hash(str(global_position.snapped(Vector3.ONE * 0.1)) + species) if is_inside_tree() else hash(species)
	var meshes := _body_mesh()
	var wing := _wing_mesh()
	var mats := {}
	for col in meshes.keys() + wing.keys():
		mats[col] = _material(false, col)
	var glow_mat := _material(true)
	_lens_mat = null
	if _spec.has("lenses"):
		_lens_mat = _material(true)
		_lens_mat.set_shader_parameter(&"albedo_color", LENS_CALM)
	for i in count:
		var a := Animal.new()
		a.node = Node3D.new()
		for col in meshes:
			var body := MeshInstance3D.new()
			body.mesh = meshes[col]
			body.material_override = mats[col]
			body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			a.node.add_child(body)
		if _lens_mat:
			# (a row of lenses round the front, low under the first plate)
			var n := int(_spec.lenses)
			for k in n:
				var e := MeshInstance3D.new()
				var eb := BoxMesh.new()
				eb.size = Vector3(0.13, 0.11, 0.06) * float(_spec.size) * 0.5
				e.mesh = eb
				e.material_override = _lens_mat
				e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var t := (float(k) / maxf(n - 1, 1) - 0.5) * 1.6
				e.position = Vector3(sin(t) * _s(0.3), _s(0.17), -cos(t) * _s(0.3) - _s(0.2))
				e.rotation.y = -t
				a.node.add_child(e)
		else:
			_add_eye(a.node, glow_mat)
		if _spec.get("glow", false):
			var tail := MeshInstance3D.new()
			var tb := BoxMesh.new()
			tb.size = Vector3(0.045, 0.045, 0.05)
			tail.mesh = tb
			tail.material_override = glow_mat
			tail.position = Vector3(0, 0, _s(0.45))
			a.node.add_child(tail)
		if not wing.is_empty():
			for sd in [-1.0, 1.0]:
				var pivot := Node3D.new()
				pivot.scale.x = sd
				pivot.position = Vector3(0, _s(0.12), _s(-0.05))
				for col in wing:
					var w := MeshInstance3D.new()
					w.mesh = wing[col]
					w.material_override = mats[col]
					w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					pivot.add_child(w)
				a.node.add_child(pivot)
				a.wings.append(pivot)
		a.home = _spot(i)
		a.pos = a.home + _height_off()
		a.goal = a.pos
		a.wait = _rng.randf_range(0.0, 3.0)
		a.phase = _rng.randf_range(0.0, TAU)
		a.angle = _rng.randf_range(0.0, TAU)
		a.hop = -1.0
		a.node.position = a.pos
		a.node.rotation.y = _rng.randf_range(0.0, TAU)
		add_child(a.node, false, Node.INTERNAL_MODE_BACK)
		_animals.append(a)


func _s(v: float) -> float:
	return v * float(_spec.size)


## Drawn bigger than life to read at pixel size: small creatures x1.7, birds and hares x1.3.
static func drawn_scale(spec: Dictionary) -> float:
	if spec.get("big", false):
		return 1.0
	return 1.3 if int(spec.move) == Move.GLIDE or spec.get("ears", false) else 1.7


func _spot(i: int) -> Vector3:
	if not spots.is_empty():
		return spots[(i * 7 + _rng.randi_range(0, spots.size() - 1)) % spots.size()]
	var a := _rng.randf_range(0.0, TAU)
	var r := sqrt(_rng.randf()) * radius
	return Vector3(cos(a) * r, 0.0, sin(a) * r)


## The height above its spot a flyer keeps (none for walkers).
func _height_off() -> Vector3:
	if not _spec.has("height") or int(_spec.move) == Move.GLIDE:
		return Vector3.ZERO
	var h: Vector2 = _spec.height
	return Vector3.UP * _rng.randf_range(h.x, h.y)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var about := _about()
	visible = about
	if not about:
		return
	_clock += delta
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
	var who := to_local(_player.global_position) if _player else Vector3(1e6, 0, 0)
	var frame := floorf(_clock * steps) / steps if steps > 0.0 else _clock
	for a in _animals:
		match int(_spec.move):
			Move.FLUTTER:
				_flutter(a, delta, who)
			Move.DART:
				_dart(a, delta, who)
			Move.SCURRY:
				_scurry(a, delta, who)
			Move.HOP:
				_hop(a, delta, who)
			Move.CRAWL:
				_crawl(a, delta)
			Move.GLIDE:
				_glide(a, delta, who)
		a.node.position = a.pos
		if _spec.get("burrow", false):
			# (sunk while it rests, up while it moves - eased, on held frames)
			a.hop = clampf(a.hop + delta * (1.2 if a.state != 0 else -0.6), 0.0, 1.0) if a.hop >= 0.0 else 0.0
			a.node.position.y -= floorf((1.0 - a.hop) * 4.0) / 4.0 * _s(0.24)
		_animate(a, frame)
	if _lens_mat:
		# (the lenses: amber while anyone is within a few metres of one, easing back to teal)
		var close := false
		for a in _animals:
			if Vector2(a.pos.x - who.x, a.pos.z - who.z).length() < float(_spec.size) * 1.8:
				close = true
				break
		_wary = move_toward(_wary, 1.0 if close else 0.0, delta * (2.0 if close else 0.4))
		_lens_mat.set_shader_parameter(&"albedo_color", LENS_CALM.lerp(LENS_WARY, floorf(_wary * 3.0) / 3.0))


func _about() -> bool:
	var gs := get_node_or_null(^"/root/GameState")
	if gs == null:
		return true
	var h: float = gs.time_of_day
	var w: Vector2 = _spec.hours
	return h >= w.x and h < w.y if w.x <= w.y else (h >= w.x or h < w.y)


func _near(a: Animal, who: Vector3) -> bool:
	var wary := float(_spec.wary)
	return wary > 0.0 and Vector2(a.pos.x - who.x, a.pos.z - who.z).length() < wary


func _face(a: Animal, dir: Vector3, delta: float, rate := 10.0) -> void:
	if Vector2(dir.x, dir.z).length() < 0.001:
		return
	var want := atan2(-dir.x, -dir.z)  # (models face -Z)
	if _spec.get("sideways", false):
		want += PI * 0.5
	a.node.rotation.y = lerp_angle(a.node.rotation.y, want, clampf(rate * delta, 0.0, 1.0))


## (Reused every call: no per-ray allocation.)
var _ray_q := PhysicsRayQueryParameters3D.new()
var _ray_hit := PhysicsIntersectRayResult3D.new()


func _ground(p: Vector3) -> float:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space == null:
		return p.y
	var g := to_global(Vector3(p.x, p.y + 1.5, p.z))
	_ray_q.from = g
	_ray_q.to = g + Vector3.DOWN * 4.0
	return to_local(_ray_hit.position).y if space.intersect_ray_into(_ray_q, _ray_hit) else p.y


# --- Behaviours ------------------------------------------------------------------------------

func _flutter(a: Animal, delta: float, who: Vector3) -> void:
	var speed := float(_spec.speed)
	if _near(a, who):
		a.goal = a.pos + (a.pos - who).normalized() * 2.0 + Vector3.UP * 0.6
		a.state = 1
		a.wait = 0.0
	if a.state == 0:
		a.wait -= delta
		if a.wait <= 0.0:
			a.state = 1
			a.home = _spot(_rng.randi())
			a.goal = a.home + _height_off() + Vector3(_rng.randf_range(-0.6, 0.6), 0, _rng.randf_range(-0.6, 0.6))
		return
	var d := a.goal - a.pos
	if d.length() < 0.08:
		a.state = 0
		a.wait = _rng.randf_range(1.0, 4.0)
		return
	# (a wavering path: the heading wobbles, the height bobs with the wingbeat)
	var wob := Vector3(sin(_clock * 3.1 + a.phase), 0.0, cos(_clock * 2.7 + a.phase)) * 0.6
	var step := (d.normalized() + wob).normalized() * speed * delta
	a.pos += step + Vector3.UP * sin(_clock * 9.0 + a.phase) * 0.25 * delta
	_face(a, step, delta)


func _dart(a: Animal, delta: float, who: Vector3) -> void:
	if a.state == 0:
		a.wait -= delta
		a.pos.y += sin(_clock * 4.0 + a.phase) * 0.05 * delta
		if a.wait <= 0.0 or _near(a, who):
			a.state = 1
			var off := Vector3(_rng.randf_range(-3.0, 3.0), 0.0, _rng.randf_range(-3.0, 3.0))
			a.goal = a.home + off + _height_off()
		return
	var d := a.goal - a.pos
	var step := float(_spec.speed) * delta
	if d.length() <= step:
		a.pos = a.goal
		a.state = 0
		a.wait = _rng.randf_range(0.8, 3.5)
		return
	a.pos += d.normalized() * step
	_face(a, d, delta, 30.0)


func _scurry(a: Animal, delta: float, who: Vector3) -> void:
	if a.state == 2:
		var d := a.goal - a.pos
		var step := float(_spec.speed) * delta
		if Vector2(d.x, d.z).length() <= step:
			a.state = 0
			a.wait = _rng.randf_range(2.0, 6.0)
			a.home = a.pos
			return
		a.pos += Vector3(d.x, 0, d.z).normalized() * step
		a.pos.y = _ground(a.pos)
		_face(a, d, delta, 25.0)
		return
	if _near(a, who):
		var away := Vector3(a.pos.x - who.x, 0.0, a.pos.z - who.z).normalized()
		away = away.rotated(Vector3.UP, _rng.randf_range(-0.6, 0.6))
		a.goal = a.pos + away * _rng.randf_range(2.5, 4.5)
		a.state = 2
		return
	# basking: a shuffle now and then
	a.wait -= delta
	if a.wait <= 0.0:
		a.wait = _rng.randf_range(2.0, 6.0)
		a.goal = a.home + Vector3(_rng.randf_range(-0.6, 0.6), 0.0, _rng.randf_range(-0.6, 0.6))
		a.state = 2


func _hop(a: Animal, delta: float, who: Vector3) -> void:
	if a.hop >= 0.0:
		var span := 0.45 if a.state == 2 else 0.3
		a.hop += delta / span
		var t := minf(a.hop, 1.0)
		var flat := a.hop_from.lerp(a.goal, t)
		a.pos = flat + Vector3.UP * sin(t * PI) * (_s(1.6) if a.state == 2 else _s(0.9))
		if a.hop >= 1.0:
			a.pos = a.goal
			a.pos.y = _ground(a.pos)
			a.hop = -1.0
			if a.state == 2 and _near(a, who):
				_start_hop(a, who, true)
			else:
				a.state = 0
				a.wait = _rng.randf_range(1.5, 5.0)
		return
	if _near(a, who):
		_start_hop(a, who, true)
		return
	a.wait -= delta
	if a.wait <= 0.0:
		_start_hop(a, who, false)


func _start_hop(a: Animal, who: Vector3, flee: bool) -> void:
	var dir: Vector3
	if flee:
		dir = Vector3(a.pos.x - who.x, 0.0, a.pos.z - who.z).normalized().rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5))
	else:
		dir = (a.home - a.pos + Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1))).normalized()
	a.hop_from = a.pos
	a.goal = a.pos + dir * (_s(5.0) if flee else _s(2.2))
	a.goal.y = _ground(a.goal)
	a.hop = 0.0
	a.state = 2 if flee else 1
	a.node.rotation.y = atan2(-dir.x, -dir.z)


func _crawl(a: Animal, delta: float) -> void:
	if a.state == 0:
		a.wait -= delta
		if a.wait <= 0.0:
			a.state = 1
			var reach := 1.2 * maxf(float(_spec.size), 1.0)  # (a big one wanders further)
			a.goal = a.home + Vector3(_rng.randf_range(-reach, reach), 0.0, _rng.randf_range(-reach, reach))
		return
	var d := Vector3(a.goal.x - a.pos.x, 0.0, a.goal.z - a.pos.z)
	var step := float(_spec.speed) * delta
	if d.length() <= step:
		a.state = 0
		a.wait = _rng.randf_range(1.0, 5.0)
		return
	a.pos += d.normalized() * step
	a.pos.y = _ground(a.pos)
	_face(a, d, delta, 4.0)


func _glide(a: Animal, delta: float, who: Vector3) -> void:
	var h: Vector2 = _spec.height
	var speed := float(_spec.speed)
	if a.state == 3:
		# landed: peck about, take off after a while or when disturbed
		a.wait -= delta
		if a.wait <= 0.0 or _near(a, who):
			a.state = 1
		return
	if a.state == 0 or a.state == 1:
		# circling over home
		var r := 4.0 + float(_animals.find(a)) * 1.3
		a.angle += speed / r * delta
		var target := a.home + Vector3(cos(a.angle) * r, lerpf(h.x, h.y, 0.5 + 0.5 * sin(a.angle * 0.5 + a.phase)), sin(a.angle) * r)
		var d := target - a.pos
		a.pos += d * clampf(2.0 * delta, 0.0, 1.0)
		_face(a, Vector3(-sin(a.angle), 0, cos(a.angle)), delta, 6.0)
		a.wait -= delta
		if a.wait <= -12.0 and not _near(a, who):
			# down to a spot to land
			a.state = 2
			a.goal = _spot(_rng.randi())
			a.goal.y = _ground(a.goal)
		return
	# state 2: descending to land
	var d2 := a.goal - a.pos
	if d2.length() < 0.1:
		a.pos = a.goal
		a.state = 3
		a.wait = _rng.randf_range(4.0, 10.0)
		return
	if _near(a, who):
		a.state = 1
		a.wait = 0.0
		return
	a.pos += d2.normalized() * minf(speed * delta, d2.length())
	_face(a, d2, delta, 8.0)


# --- Drawing ---------------------------------------------------------------------------------

func _animate(a: Animal, frame: float) -> void:
	var moving := a.state != 0 and a.state != 3
	var move := int(_spec.move)
	for i in a.wings.size():
		var w := a.wings[i]
		var beat := 0.0
		match move:
			Move.FLUTTER:
				beat = (0.5 + 0.5 * sin(frame * 14.0 + a.phase)) * 1.3 if moving else 0.15 + 0.15 * sin(frame * 1.5 + a.phase)
			Move.DART:
				beat = 0.4 * sin(frame * 40.0 + float(i) * 0.7)
			Move.GLIDE:
				beat = 0.6 * sin(frame * 8.0 + a.phase) if a.state == 2 or a.wait > -3.0 else 0.08 * sin(frame * 2.0)
				if a.state == 3:
					beat = 1.35  # (folded)
		w.rotation.z = beat


func _material(glow := false, col := Color.WHITE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter(&"untextured", true)
	m.set_shader_parameter(&"albedo_color", GLOW if glow else col)
	if glow:
		m.set_shader_parameter(&"glow_part", true)
	return m


func _add_eye(n: Node3D, glow_mat: ShaderMaterial) -> void:
	var e := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3.ONE * clampf(_s(0.14), 0.04, 0.08) * Vector3(1.0, 1.0, 0.6)
	e.mesh = b
	e.material_override = glow_mat
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var move := int(_spec.move)
	var y := _s(0.18) if move in [Move.HOP] else _s(0.1)
	e.position = Vector3(0, maxf(y, 0.03), _s(-0.42))
	n.add_child(e)


## A body of boxes in vertex colour: built per species. Faces -Z; feet at y 0.
func _body_mesh() -> Dictionary:
	var sts := {}
	var body: Color = _spec.body
	var acc: Color = _spec.accent
	var s := float(_spec.size)
	var bx := func(c: Vector3, h: Vector3, col: Color) -> void:
		_add(sts, c * s, h * s, col)
	match species:
		"glass_wing":
			bx.call(Vector3(0, 0.1, 0.14), Vector3(0.035, 0.035, 0.55), body)
			bx.call(Vector3(0, 0.1, -0.38), Vector3(0.09, 0.08, 0.09), acc)
		"butterfly", "moth", "firefly":
			bx.call(Vector3(0, 0.12, 0), Vector3(0.05, 0.05, 0.4), body)
			bx.call(Vector3(0, 0.12, -0.36), Vector3(0.07, 0.07, 0.08), acc)
		"dragonfly":
			bx.call(Vector3(0, 0.1, 0.1), Vector3(0.04, 0.04, 0.5), body)
			bx.call(Vector3(0, 0.1, -0.36), Vector3(0.08, 0.07, 0.08), acc)
		"lizard":
			bx.call(Vector3(0, 0.08, 0), Vector3(0.14, 0.07, 0.28), body)
			bx.call(Vector3(0, 0.15, 0), Vector3(0.09, 0.03, 0.22), acc)  # (the back's plates)
			bx.call(Vector3(0, 0.08, -0.36), Vector3(0.09, 0.06, 0.1), body)
			bx.call(Vector3(0, 0.05, 0.5), Vector3(0.04, 0.03, 0.24), body)
			for lx in [-0.18, 0.18]:
				for lz in [-0.18, 0.18]:
					bx.call(Vector3(lx, 0.03, lz), Vector3(0.06, 0.03, 0.04), acc)
		"crab":
			bx.call(Vector3(0, 0.12, 0), Vector3(0.3, 0.08, 0.22), body)
			bx.call(Vector3(0, 0.2, 0), Vector3(0.22, 0.03, 0.16), acc)
			for cx in [-0.38, 0.38]:
				bx.call(Vector3(cx, 0.12, -0.26), Vector3(0.1, 0.07, 0.1), acc)
			for lx in [-0.32, -0.2, 0.2, 0.32]:
				bx.call(Vector3(lx, 0.05, 0.12), Vector3(0.03, 0.05, 0.03), body)
		"frog":
			bx.call(Vector3(0, 0.15, 0), Vector3(0.24, 0.13, 0.28), body)
			bx.call(Vector3(0, 0.24, -0.24), Vector3(0.2, 0.08, 0.14), acc)
			for lx in [-0.26, 0.26]:
				bx.call(Vector3(lx, 0.06, 0.18), Vector3(0.08, 0.06, 0.16), body)
		"hare":
			bx.call(Vector3(0, 0.22, 0.05), Vector3(0.16, 0.16, 0.3), body)
			bx.call(Vector3(0, 0.32, -0.3), Vector3(0.1, 0.1, 0.1), body)
			for ex in [-0.05, 0.05]:
				bx.call(Vector3(ex, 0.52, -0.26), Vector3(0.025, 0.14, 0.035), acc)
			bx.call(Vector3(0, 0.08, 0.2), Vector3(0.14, 0.08, 0.14), body)
		"grazer":
			# (plates over plates, highest mid-body; a soft dark underside; six pairs of short legs)
			# (a dome: each plate narrower and lower toward the ends, its top stepped in twice so
			# the back reads round, not boxed)
			var hs := [0.1, 0.19, 0.25, 0.27, 0.22, 0.12]
			for k in 6:
				var z := -0.38 + k * 0.155
				var hy: float = hs[k]
				var hx := 0.12 + hy * 1.15
				var col := body if k % 2 == 0 else body.lightened(0.07)
				bx.call(Vector3(0, 0.1 + hy * 0.3, z), Vector3(hx, hy * 0.3 + 0.03, 0.085), col)
				bx.call(Vector3(0, 0.1 + hy * 0.75, z), Vector3(hx * 0.72, hy * 0.18, 0.08), col)
				bx.call(Vector3(0, 0.1 + hy * 0.97, z), Vector3(hx * 0.4, hy * 0.06, 0.075), col.lightened(0.08))
				bx.call(Vector3(0, 0.1 + hy * 0.62, z + 0.08), Vector3(hx * 0.85, 0.018, 0.012), acc)  # (the plate's lip)
			bx.call(Vector3(0, 0.07, 0.0), Vector3(0.36, 0.05, 0.48), DARK)
			bx.call(Vector3(0, 0.11, -0.5), Vector3(0.2, 0.07, 0.06), body.darkened(0.25))
			for lz in [-0.34, -0.2, -0.06, 0.08, 0.22, 0.36]:
				for lx in [-0.4, 0.4]:
					bx.call(Vector3(lx, 0.025, lz), Vector3(0.035, 0.03, 0.025), DARK)
		"spore_mite":
			bx.call(Vector3(0, 0.14, 0), Vector3(0.2, 0.13, 0.24), body)
			bx.call(Vector3(0, 0.26, 0.02), Vector3(0.12, 0.05, 0.14), acc)
			for lx in [-0.22, 0.22]:
				bx.call(Vector3(lx, 0.05, 0.12), Vector3(0.06, 0.05, 0.1), acc)
		"burrower":
			# (a long back of rounded segments, a blunt head, a short spiked tail)
			for k in 5:
				var z := -0.32 + k * 0.17
				var w := 0.2 - absf(k - 1.5) * 0.025
				bx.call(Vector3(0, 0.12, z), Vector3(w, 0.1, 0.075), body if k % 2 == 0 else acc)
			bx.call(Vector3(0, 0.1, -0.45), Vector3(0.14, 0.08, 0.06), body.darkened(0.2))
			bx.call(Vector3(0, 0.1, 0.52), Vector3(0.04, 0.04, 0.1), DARK)
			for lz in [-0.25, -0.05, 0.15, 0.32]:
				for lx in [-0.22, 0.22]:
					bx.call(Vector3(lx, 0.03, lz), Vector3(0.04, 0.03, 0.02), DARK)
		"beetle", "scarab":
			bx.call(Vector3(0, 0.12, 0.05), Vector3(0.22, 0.1, 0.32), body)
			bx.call(Vector3(0, 0.2, 0.05), Vector3(0.02, 0.03, 0.3), acc)  # (the shell's seam)
			bx.call(Vector3(0, 0.1, -0.34), Vector3(0.12, 0.06, 0.08), DARK)
			for lx in [-0.24, 0.24]:
				for lz in [-0.15, 0.05, 0.25]:
					bx.call(Vector3(lx, 0.03, lz), Vector3(0.04, 0.03, 0.02), DARK)
		_:
			# birds: a body, a head, a tail
			bx.call(Vector3(0, 0.12, 0), Vector3(0.12, 0.1, 0.28), body)
			bx.call(Vector3(0, 0.2, -0.3), Vector3(0.08, 0.08, 0.08), body)
			bx.call(Vector3(0, 0.18, -0.4), Vector3(0.03, 0.025, 0.05), acc)
			bx.call(Vector3(0, 0.14, 0.36), Vector3(0.08, 0.02, 0.12), body.darkened(0.2))
	return _commit(sts)


## One wing (the right; the pivot mirrors it for the left), hinged at the body's side.
func _wing_mesh() -> Dictionary:
	var move := int(_spec.move)
	if not move in [Move.FLUTTER, Move.DART, Move.GLIDE]:
		return {}
	var sts := {}
	var s := float(_spec.size)
	var w: Color = _spec.wing
	match species:
		"butterfly", "moth":
			_add(sts, Vector3(0.38, 0, -0.12) * s, Vector3(0.34, 0.01, 0.3) * s, w)
			_add(sts, Vector3(0.3, 0, 0.26) * s, Vector3(0.24, 0.01, 0.2) * s, (_spec.accent as Color))
			_add(sts, Vector3(0.5, 0.012, -0.18) * s, Vector3(0.08, 0.01, 0.08) * s, BRONZE)  # (an eyespot of bronze)
		"firefly":
			_add(sts, Vector3(0.2, 0, 0) * s, Vector3(0.16, 0.01, 0.2) * s, w)
		"dragonfly", "glass_wing":
			_add(sts, Vector3(0.42, 0, -0.12) * s, Vector3(0.38, 0.008, 0.06) * s, w)
			_add(sts, Vector3(0.38, 0, 0.04) * s, Vector3(0.34, 0.008, 0.06) * s, w.darkened(0.1))
		_:
			_add(sts, Vector3(0.5, 0, 0) * s, Vector3(0.42, 0.015, 0.16) * s, w)
			_add(sts, Vector3(0.82, 0, 0.06) * s, Vector3(0.12, 0.015, 0.1) * s, (_spec.accent as Color))
	return _commit(sts)


## Boxes by colour: each colour its own mesh (drawn with its albedo_color - vertex colour came
## out washed near-white in the pixel room).
static func _add(sts: Dictionary, c: Vector3, h: Vector3, col: Color) -> void:
	if not sts.has(col):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts[col] = st
	_box(sts[col], c, h, Color.WHITE)


static func _commit(sts: Dictionary) -> Dictionary:
	var out := {}
	for col in sts:
		var st: SurfaceTool = sts[col]
		st.generate_normals()
		out[col] = st.commit()
	return out


static func _box(st: SurfaceTool, c: Vector3, h: Vector3, col: Color) -> void:
	var p := [c + Vector3(-h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, -h.z), c + Vector3(h.x, h.y, -h.z), c + Vector3(-h.x, h.y, -h.z),
		c + Vector3(-h.x, -h.y, h.z), c + Vector3(h.x, -h.y, h.z), c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z)]
	var faces := [[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4]]
	st.set_color(col)
	# (both windings: thin wings and plates seen from either side)
	for f in faces:
		for q in [[f[0], f[1], f[2], f[3]], [f[0], f[3], f[2], f[1]]]:
			st.add_vertex(p[q[0]])
			st.add_vertex(p[q[1]])
			st.add_vertex(p[q[2]])
			st.add_vertex(p[q[0]])
			st.add_vertex(p[q[2]])
			st.add_vertex(p[q[3]])
