@tool
class_name FogSea
extends Node3D
## A sea of thick milky fog filling a gorge (the fog gorges ringing the town - user 2026-12-10,
## after The Gorge: zones apart through regions you need gear to breathe in). Three bands:
##  - Above `top`: the fog's lid - a stepped billowing cloud top over each rect (pixel_fog_sea:
##    three layers, the higher ones patchier), hiding everything under it.
##  - Between `top` and `base` (the band): thick fog - the lid gone, the screen washed out in the
##    fog's milk but for a small clear ring round the player; without the breathing gear
##    (GameState flag `gear_flag`) the breath runs out in `breath_time` and the player is put
##    back on the rim (the last spot it stood above the fog), a heart down.
##  - Under `base`: clear air - the exploration's under here, hidden by the lid from above. The
##    level's underground cut (LevelData.pixel_underground at the base) dissolves the rims and
##    the lid away over the player; the backdrop shows the fog's ceiling colour.
## Built by tests/pixel/setup_market_tactics.gd from a plan's "fog" (the fog_* maps).

## The fog's extent: rects in the world's x / z (x0, z0, x1, z1) - the gorge's open part.
@export var rects := PackedVector4Array():
	set(v):
		rects = v
		_rebuild()
## The lid's height (world y): the fog's top.
@export var top := 0.0:
	set(v):
		top = v
		_rebuild()
## Where it clears (world y).
@export var base := -5.0
## The milk: lit tops / the shade in the billows' folds.
@export var color := Color(0.97, 0.97, 0.94)
@export var shade := Color(0.62, 0.68, 0.76)
## The lid's billows: how far apart (m) and how fast they drift (m/s, world x / z).
@export var billow := 5.0
@export var drift := Vector2(0.25, 0.08)
## Breathing gear: the flag that lets the player breathe in the band; seconds without it.
@export var gear_flag := "fog_mask"
@export var breath_time := 4.0
## The clear ring round the player in the band (m), and how thick the wash gets (0..1).
@export var clear_radius := 2.2
@export var wash := 0.94

## The Long Rain hasn't quite stopped (references/story/the_long_rain.md): now and then a stone
## falls into the gorge - a white-blue streak out of the sky, a splash in the fog's lid, and on the
## floor under the fog a fresh shard that glows and cools. Seconds between falls (random in range).
@export var fall_between := Vector2(150.0, 330.0)

const LAYERS := 6
const FALL_TIME := 1.5
const TRAIL_LIFE := 0.22  # (s: ~8 m of streak at the stone's speed)
const LAYER_STEP := 0.3
const FADE := 0.35
const SHADER := preload("res://addons/n64_runtime/shaders/pixel_fog_sea.gdshader")
const WASH_SHADER := preload("res://addons/n64_runtime/shaders/fog_wash.gdshader")

var _mats: Array[ShaderMaterial] = []
var _gone := 0.0
var _band := 0.0
var _breath := 0.0
var _safe := Vector3.INF
var _wash: ColorRect
var _layer: CanvasLayer

## Where the player is: 0 above the lid, 1 in the band, 2 under it.
var where := 0

var _fall_rng := RandomNumberGenerator.new()
var _fall_next := 0.0
var _fall_clock := 0.0
var _fall_t := -1.0
var _fall_from := Vector3.ZERO
var _fall_to := Vector3.ZERO
var _fall_floor := 0.0
var _splashed := false
var _stone: MeshInstance3D
var _trail: Trail3D
var _puffs: Array = []  # [mesh, age, velocity]
var _shards: Array = []  # [mesh, age, material]
var _player_at := Vector3.INF


func _ready() -> void:
	_rebuild()
	if Engine.is_editor_hint():
		return
	_set_globals(true)
	_layer = CanvasLayer.new()
	_layer.layer = 2  # (over the picture, under the HUD's own layers)
	add_child(_layer)
	_wash = ColorRect.new()
	_wash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wm := ShaderMaterial.new()
	wm.shader = WASH_SHADER
	_wash.material = wm
	_wash.visible = false
	_layer.add_child(_wash)
	_fall_rng.randomize()
	_fall_next = _fall_rng.randf_range(fall_between.x * 0.3, fall_between.y * 0.6)
	if OS.has_feature("editor") and OS.get_environment("FALL_EVERY") != "":
		# (renders: a stone every FALL_EVERY seconds, the first a second in)
		fall_between = Vector2.ONE * float(OS.get_environment("FALL_EVERY"))
		_fall_next = 1.0


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for c in get_children():
		if c is MeshInstance3D:
			c.queue_free()
	_mats.clear()
	for k in LAYERS:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter(&"layer", float(k))
		m.set_shader_parameter(&"layers", float(LAYERS))
		m.set_shader_parameter(&"resolve", _resolve())
		_mats.append(m)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var y := top + LAYER_STEP * k
		for r in rects:
			# (a little past the rect: tucked into the walls)
			var a := Vector3(r.x - 0.3, y, r.y - 0.3)
			var b := Vector3(r.z + 0.3, y, r.w + 0.3)
			var p := [a, Vector3(b.x, y, a.z), b, Vector3(a.x, y, b.z)]
			for i in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.UP)
				st.add_vertex(p[i])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 1 << 15  # (the room's layer: not in the rain puddles' mirror or the mover shadow's sun view)
		mi.name = "Lid%d" % k
		add_child(mi)
	_apply()


## Render pixels per pixel-art pixel (the lid dithers on those).
func _resolve() -> float:
	var rs := get_tree().root.get_node_or_null(^"RenderScale") if is_inside_tree() else null
	var vo = rs.call(&"video_out") if rs else null
	var px = vo.get(&"pixel_art") if vo else null
	return float(px.resolve) if px else 2.0


## All the rects' bounds (x0, z0, x1, z1): where the lid thins against the walls.
func _extent() -> Vector4:
	if rects.is_empty():
		return Vector4(-1e6, -1e6, 1e6, 1e6)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for r in rects:
		lo = lo.min(Vector2(r.x, r.y))
		hi = hi.max(Vector2(r.z, r.w))
	return Vector4(lo.x, lo.y, hi.x, hi.y)


func _apply() -> void:
	for m in _mats:
		m.set_shader_parameter(&"milk", color)
		m.set_shader_parameter(&"shade", shade)
		m.set_shader_parameter(&"billow", billow)
		m.set_shader_parameter(&"drift", drift)
		m.set_shader_parameter(&"gone", _gone)
		m.set_shader_parameter(&"extent", _extent())


## How far over the top the walls wisp into the milk, and under the clearing they pale into
## its ceiling (m) - pixel_surface's n64_fog_sea.
@export var wisp := 2.5
@export var ceiling := 2.5  # (half the old 5 m: floor-level things under the fog kept their colour)


func _set_globals(on: bool) -> void:
	if rects.is_empty() or not on:
		RenderingServer.global_shader_parameter_set(&"n64_fog_sea", Vector4.ZERO)
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for r in rects:
		lo = lo.min(Vector2(r.x, r.y))
		hi = hi.max(Vector2(r.z, r.w))
	RenderingServer.global_shader_parameter_set(&"n64_fog_sea", Vector4(top, base, wisp, ceiling))
	# (a metre past the rects: the walls standing on their edges)
	RenderingServer.global_shader_parameter_set(&"n64_fog_sea_rect", Vector4(lo.x - 1.0, lo.y - 1.0, hi.x + 1.0, hi.y + 1.0))
	RenderingServer.global_shader_parameter_set(&"n64_fog_sea_color", color)


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		_set_globals(false)


func inside(p: Vector3) -> bool:
	for r in rects:
		if p.x >= r.x and p.x <= r.z and p.z >= r.y and p.z <= r.w:
			return true
	return false


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var zm := get_tree().root.get_node_or_null(^"ZoneManager")
	var player := zm.get(&"player") as Node3D if zm else null
	if player == null:
		return
	var p := player.get_global_transform_interpolated().origin
	_player_at = p
	var head := p.y + 0.9
	var over := inside(p)
	where = 0
	if over and head < top:
		where = 2 if head < base else 1
	# (standing above the fog: the spot to put the player back on)
	if where == 0 and player.has_method(&"is_on_floor") and player.call(&"is_on_floor"):
		_safe = player.global_position
	# the lid: gone while the player's in or under the fog (it'd hide them)
	_gone = move_toward(_gone, 1.0 if where > 0 else 0.0, delta / FADE)
	for m in _mats:
		m.set_shader_parameter(&"gone", _gone)
	# the band's wash: thickest through its middle, thinning to the top and the base
	var want := 0.0
	if where == 1:
		var t := clampf((top - head) / maxf(top - base, 0.1), 0.0, 1.0)
		want = wash * clampf(minf(t, 1.0 - t) * 6.0, 0.0, 1.0)
	_band = move_toward(_band, want, delta / FADE)
	_update_wash(player)
	_update_breath(player, delta)
	_update_fall(delta)


func _update_wash(player: Node3D) -> void:
	if _wash == null:
		return
	_wash.visible = _band > 0.01
	if not _wash.visible:
		return
	var cam := get_viewport().get_camera_3d()
	var vs := get_viewport().get_visible_rect().size
	var sp := cam.unproject_position(player.get_global_transform_interpolated().origin + Vector3.UP * 0.9) if cam else vs * 0.5
	# (window pixels per metre: the camera's view height over the window's)
	var ppm := vs.y / maxf(cam.size, 0.01) if cam and cam.projection == Camera3D.PROJECTION_ORTHOGONAL else vs.y / 20.0
	var lines := float(ProjectSettings.get_setting("n64/render/target_lines", 360))
	var m := _wash.material as ShaderMaterial
	m.set_shader_parameter(&"milk", color)
	m.set_shader_parameter(&"amount", _band)
	m.set_shader_parameter(&"centre", sp)
	m.set_shader_parameter(&"radius", clear_radius * ppm)
	m.set_shader_parameter(&"block", maxf(vs.y / maxf(lines, 1.0), 1.0))
	m.set_shader_parameter(&"breath", clampf(_breath / maxf(breath_time, 0.1), 0.0, 1.0))


func _update_breath(player: Node3D, delta: float) -> void:
	var geared := bool(GameState.get_flag(gear_flag, false)) if gear_flag != "" else true
	if where == 1 and not geared:
		_breath += delta
		if _breath >= breath_time:
			_breath = 0.0
			if _safe != Vector3.INF and player.has_method(&"set_safe_position"):
				player.call(&"set_safe_position", _safe)
			if player.has_method(&"_void_out"):
				player.call(&"_void_out")
	else:
		_breath = maxf(_breath - delta * 2.0, 0.0)


## A glowing ball for the falling stone, its trail and the dust: the FX glow shader (light, the
## pixel stage keeps its colour) with its own tint.
func _glow_mesh(radius: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 6
	sm.rings = 3
	mi.mesh = sm
	# (plain unshaded colour: the FX glow shader multiplies by vertex colour, which these meshes
	# don't have - they drew nothing)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	if col.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	add_child(mi)
	return mi


func _update_fall(delta: float) -> void:
	_fall_clock += delta
	if _fall_t < 0.0 and _fall_clock >= _fall_next and not rects.is_empty():
		# a new stone: a landing spot in the gorge, from high up behind the view's far side
		var r: Vector4 = rects[_fall_rng.randi_range(0, rects.size() - 1)]
		_fall_to = Vector3(_fall_rng.randf_range(r.x + 1.0, r.z - 1.0), top, _fall_rng.randf_range(r.y + 1.0, r.w - 1.0))
		if OS.has_feature("editor") and OS.get_environment("FALL_NEAR") != "" and _player_at != Vector3.INF:
			# (renders: in view - the gorge in front of the player)
			_fall_to.x = clampf(_player_at.x + _fall_rng.randf_range(-5.0, 5.0), r.x + 1.0, r.z - 1.0)
			_fall_to.z = clampf(_player_at.z - 8.0 * signf(_player_at.z), r.y + 1.0, r.w - 1.0)
		_fall_from = _fall_to + Vector3(_fall_rng.randf_range(-14.0, 14.0), 48.0, 24.0)  # (from the far side: north on screen is +z)
		_fall_floor = base - 4.0
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(_fall_to.x, base, _fall_to.z), Vector3(_fall_to.x, base - 30.0, _fall_to.z)))
		if not hit.is_empty():
			_fall_floor = hit.position.y
		_fall_t = 0.0
		_splashed = false
		if OS.get_environment("FALL_EVERY") != "":
			print("FALL from ", _fall_from, " to ", _fall_to, " floor ", _fall_floor, " player ", _player_at)
		if _stone == null:
			_stone = _glow_mesh(0.3, Color(1.0, 0.97, 0.88))
			# (one continuous streak behind it, tapering, dithered out toward the tail)
			_trail = FxTrail.make(Color(0.78, 0.88, 1.0), 0.48, TRAIL_LIFE, 2.0, 0.9)
			var wc := Curve.new()
			wc.add_point(Vector2(0.0, 1.0))
			wc.add_point(Vector2(1.0, 0.35))
			_trail.width_curve = wc
			_trail.top_level = true  # (its own node: the stone hides in the milk, the streak ages out)
			_trail.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (moved per frame)
			_trail.emitting = false
			add_child(_trail)
			_trail.global_basis = Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD)  # (its up across the fall: Trail3D's width)
	if _fall_t >= 0.0:
		_fall_t += delta
		var k := clampf(_fall_t / FALL_TIME, 0.0, 1.0)
		var p := _fall_from.lerp(Vector3(_fall_to.x, _fall_floor, _fall_to.z), k)
		var under := where == 2
		# (from above, it's gone into the milk once through the lid; from under, it's seen all the way)
		var shown := under or p.y > top
		_stone.visible = shown
		_stone.global_position = p
		# (into the milk: the streak stops there, what's above it ages out)
		_trail.global_position = p
		if _trail.emitting != shown:
			_trail.emitting = shown
		if not _splashed and p.y <= top + 0.2:
			_splashed = true
			_puff(Vector3(p.x, top + 0.3, p.z), 10, Color(0.97, 0.97, 0.94), 3.0)
		if k >= 1.0:
			_fall_t = -1.0
			_stone.visible = false
			_trail.emitting = false
			var land := Vector3(_fall_to.x, _fall_floor, _fall_to.z)
			_puff(land + Vector3.UP * 0.4, 8, Color(0.66, 0.66, 0.7), 2.0)
			_new_shard(land)
			_fall_clock = 0.0
			_fall_next = _fall_rng.randf_range(fall_between.x, fall_between.y)
	# the puffs: rising, spreading, gone in a second or two
	for i in range(_puffs.size() - 1, -1, -1):
		var pf: Array = _puffs[i]
		pf[1] += delta
		var mi: MeshInstance3D = pf[0]
		mi.global_position += (pf[2] as Vector3) * delta
		pf[2] = (pf[2] as Vector3) * (1.0 - delta * 1.8)
		mi.scale = Vector3.ONE * (1.0 + pf[1] * 1.6)
		if pf[1] > 1.4:
			mi.queue_free()
			_puffs.remove_at(i)
	# the fresh shards: white-hot on landing, cooling over a minute to a faint blue glow
	for sh in _shards:
		sh[1] += delta
		var heat := clampf(1.0 - sh[1] / 60.0, 0.0, 1.0)
		(sh[2] as StandardMaterial3D).albedo_color = Color(0.72, 0.86, 1.0).lerp(Color(1.0, 0.95, 0.82), heat) * (0.55 + heat * 0.6)


func _puff(at: Vector3, n: int, col: Color, speed: float) -> void:
	for i in n:
		var a := TAU * i / n + _fall_rng.randf_range(-0.3, 0.3)
		var mi := _glow_mesh(_fall_rng.randf_range(0.25, 0.45), col)
		mi.global_position = at
		_puffs.append([mi, 0.0, Vector3(cos(a) * speed, _fall_rng.randf_range(0.6, 1.6), sin(a) * speed)])


func _new_shard(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.35, 0.8, 0.3)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.95, 0.82)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	add_child(mi)
	mi.global_transform = Transform3D(Basis(Vector3.UP, _fall_rng.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, _fall_rng.randf_range(-0.5, 0.5)), at + Vector3.UP * 0.25)
	_shards.append([mi, 0.0, m])
	if _shards.size() > 6:
		(_shards[0][0] as Node).queue_free()
		_shards.remove_at(0)
