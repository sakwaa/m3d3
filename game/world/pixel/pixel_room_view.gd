class_name PixelRoomView
extends Node3D
## A pixel-art room's runtime (shipped): the meshes PixelRoom built (its children), the room's
## baked light on them, and what moves each frame - actor shadows, light shafts and rain on
## the screen layer, the water's reflection camera, the sun following the time of day
## (rebaking in the background). Its state is stored (export_storage) so an exported level
## carries it as a plain node; in the editor and editor runs PixelRoom (the builder,
## editor-only) extends it. `cfg`: the room's settings (sun, follows, shafts, actor_shadows,
## palette, outline, blur, expand, ao).

## The room's settings, copied from its LevelData by the builder.
@export_storage var cfg := {}
const SHADER := preload("res://addons/n64_runtime/shaders/pixel_surface.gdshader")
const WATER_SHADER := preload("res://addons/n64_runtime/shaders/pixel_water.gdshader")
## Water surfaces' render layer: left out of the reflection camera (no water in the water).
const WATER_LAYER := 1 << 18
## Grass tufts' layer: left out of reflections too (seen from below, a block's top tufts show
## through its open bottom).
const GRASS_LAYER := 1 << 17
## The room's meshes, and those of them that can reflect in its water (near it): the
## reflection camera draws only the second (plus actors and anything not the room's).
const ROOM_LAYER := 1 << 15
const REFLECT_LAYER := 1 << 16
## Reflections re-rendered this many times a second (as the water's 24 fps wobble and the characters).
const REFLECT_FPS := 24.0
## Height / light map texels per metre.
const CELL := 1.0 / 12.0
## Following the time of day: rebake when the sun has turned this far (degrees).
var sun_step := 4.0

@export_storage var light: Dictionary  # PixelLightBaker's {height, light} (Images)
@export_storage var rect := Vector4.ZERO
var _height_tex: ImageTexture
var _light_tex: ImageTexture
@export_storage var _all := PackedVector3Array()  # the room's triangles (the light bake's input)
## What the light bakes against: _all and the undersides it doesn't draw (overhangs).
@export_storage var _light_tris := PackedVector3Array()
var _materials: Array[ShaderMaterial] = []
var _cloud_drift := Vector2.ZERO  # (cloud shadows' drift, in cloud-field units)
@export_storage var _sun := Vector3.ZERO  # the sun the light was baked for
var _baking := -1  # WorkerThreadPool task (sun following)
var _bake_result: Dictionary
var _wall_tex: ImageTexture3D
var _grid_min := Vector4.ZERO  # xyz corner, w cell
var _grid_dims := Vector3.ONE
## The wall grid's cell (metres).
const WALL_CELL := 0.25


## The light maps' cells for a room `r` (x, z, width, depth): CELL, coarser for a big room
## (the height map at most 1024 cells a side - a 140 m town at 1/7 m; the blur hides it).
static func cell_for(r: Vector4) -> float:
	return maxf(CELL, maxf(r.z, r.w) / 1024.0)


## The wall grid's cells: WALL_CELL, coarser for a big room (at most 320 a side).
static func wall_cell_for(r: Vector4) -> float:
	return maxf(WALL_CELL, maxf(r.z, r.w) / 320.0)
static var _variants := {}
var _bake_sun := Vector3.ZERO
var _paint_tex: ImageTexture
var _wall_ao_tex: ImageTexture3D  # (BakeWallAo: the upright faces' occlusion, four facings)
var _clock := 0.0  # (game time for the screen layer's shafts and rain)
var _water: Array = []  # [ShaderMaterial, water y]
@export_storage var _water_rects: Array[Rect2] = []  # water brushes' footprints (bounds)
var _refl_vp: SubViewport
var _refl_next := 0.0  # (_clock time of the next reflection render)
var _refl_cam: Camera3D
## Rain's puddles mirror the people round them (_update_wet) - off: a setting, a perf probe.
static var wet_reflections := true
var _wet_vp: SubViewport  # (rain's puddles: the mirrored actors - _update_wet)
var _wet_cam: Camera3D
var _wet_next := 0.0


## The floor maps and the upright faces' grid (a dictionary of Images, storable).
func _bake(tris: PackedVector3Array, r: Vector4, sun: Vector3) -> Dictionary:
	var baker = load("res://game/world/pixel/PixelLightBaker.cs").new()
	var out: Dictionary = baker.Bake(tris, r, cell_for(r), sun, float(cfg.blur), float(cfg.expand), 1.6, float(cfg.ao))
	var lo := INF
	var hi := -INF
	for v in tris:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	var wc := wall_cell_for(r)
	var gmin := Vector3(r.x, lo - wc, r.y)
	var dims := Vector3i(int(ceil(r.z / wc)), int(ceil((hi - lo) / wc)) + 3, int(ceil(r.w / wc)))
	out["wall"] = baker.BakeWallGrid(tris, gmin, wc, dims, sun, float(cfg.blur), float(cfg.expand))
	out["wall_ao"] = baker.BakeWallAo(tris, gmin, wc, dims, 1.6, float(cfg.ao))
	out["grid_min"] = Vector4(gmin.x, gmin.y, gmin.z, wc)
	out["grid_dims"] = Vector3(dims.x, dims.y, dims.z)
	return out


## The bake's images on the GPU and on every material.
func _apply_light() -> void:
	_height_tex = ImageTexture.create_from_image(light.height)
	_light_tex = ImageTexture.create_from_image(light.light)
	var layers: Array[Image] = []
	layers.assign(light.get("wall", []))
	if not layers.is_empty():
		_wall_tex = ImageTexture3D.new()
		_wall_tex.create(Image.FORMAT_RF, layers[0].get_width(), layers[0].get_height(), layers.size(), false, layers)
		_grid_min = light.grid_min
		_grid_dims = light.grid_dims
	# (the upright faces' occlusion, baked - BakeWallAo; a bake from before it: worked out live)
	var ao_layers: Array[Image] = []
	ao_layers.assign(light.get("wall_ao", []))
	_wall_ao_tex = null
	if not ao_layers.is_empty():
		_wall_ao_tex = ImageTexture3D.new()
		_wall_ao_tex.create(Image.FORMAT_RGBAF, ao_layers[0].get_width(), ao_layers[0].get_height(), ao_layers.size(), false, ao_layers)
	_paint_tex = ImageTexture.create_from_image(cfg.paint) if cfg.get("paint") is Image else null
	_spawn_lamps()
	_spawn_mover_shadow()
	for m in _materials:
		_set_light(m)


## The lamps as the engine's own lights (pixel_surface engine_lamps): an OmniLight3D each, no
## shadow, lighting the room's surfaces only (actors keep their own lamp light). The engine's
## clustered list picks the ones near each pixel - no MAX_LAMPS cap. Off (engine_lamps
## false): the shader's lamps[] loop, the first MAX_LAMPS.
static var engine_lamps := true
## Moving things' shadows (actors, animals, the rotor's sails...): MoverShadow, a sun-view depth
## map of only them that the room's surfaces read (pixel_surface). Replaces the round blobs under
## actors and ProjectedShadow. Off: the blobs.
static var mover_shadows := true
## A visual layer for moving room parts (the rotor's sails): in the mover sun's shadow map.
const MOVER_LAYER := 1 << 14
## As pixel_surface's: the night dims the sky's light this much, the direct light this share of it.
const NIGHT_DIM := 0.6
const NIGHT_DIRECT := 0.3
const LAMP_LIGHTS := &"LampLights"
## As pixel_surface's LAMP_BOOST / LAMP_WARM (props take the lamps alike).
const LAMP_BOOST := 2.2
const LAMP_WARM := Vector3(1.0, 0.8, 0.5)
## Lamps published for props (n64_pixel_lamps: row 0 position + range, row 1 colour x strength).
const PROP_LAMPS := 64
var _lamp_n := 0


func _spawn_mover_shadow() -> void:
	var old := get_node_or_null(^"MoverShadow")
	if old:
		old.free()
	if not mover_shadows or Engine.is_editor_hint() or _sun.length() < 0.01:
		return
	var ms := preload("res://game/world/pixel/mover_shadow.gd").new()
	ms.name = "MoverShadow"
	ms.sun = _sun
	add_child(ms, false, Node.INTERNAL_MODE_BACK)


func _publish_prop_lamps() -> void:
	var lamps: PackedVector4Array = cfg.get("lamps", PackedVector4Array())
	var cols: PackedColorArray = cfg.get("lamp_colors", PackedColorArray())
	var img := Image.create_empty(PROP_LAMPS, 2, false, Image.FORMAT_RGBAF)
	var at := global_position if is_inside_tree() else position
	_lamp_n = 0
	for i in lamps.size():
		var l := lamps[i]
		if l.w <= 0.0 or _lamp_n >= PROP_LAMPS:
			continue
		var c := cols[i] if i < cols.size() else Color(1, 1, 1, 1)
		img.set_pixel(_lamp_n, 0, Color(l.x + at.x, l.y + at.y, l.z + at.z, l.w))
		img.set_pixel(_lamp_n, 1, Color(c.r * c.a, c.g * c.a, c.b * c.a, 1.0))
		_lamp_n += 1
	_set_global(&"n64_pixel_lamps", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, ImageTexture.create_from_image(img))


func _spawn_lamps() -> void:
	_publish_prop_lamps()
	var old := get_node_or_null(NodePath(LAMP_LIGHTS))
	if old:
		old.free()
	if not engine_lamps:
		return
	var lamps: PackedVector4Array = cfg.get("lamps", PackedVector4Array())
	var cols: PackedColorArray = cfg.get("lamp_colors", PackedColorArray())
	if lamps.is_empty():
		return
	var holder := Node3D.new()
	holder.name = LAMP_LIGHTS
	holder.top_level = true  # (lamps[] are the room's offset, not turned with it - as _set_light)
	var at := global_position if is_inside_tree() else position
	for i in lamps.size():
		var l := lamps[i]
		if l.w <= 0.0:
			continue
		var c := cols[i] if i < cols.size() else Color(1, 1, 1, 1)
		var o := OmniLight3D.new()
		o.position = Vector3(l.x, l.y, l.z) + at
		o.omni_range = l.w
		o.omni_attenuation = 0.0  # (decay 0: the shader turns the engine's curve back into ours)
		o.light_color = Color(c.r, c.g, c.b).linear_to_srgb()  # (the engine reads it as sRGB: back to these values in the shader)
		o.light_energy = c.a
		o.light_specular = 0.0
		o.shadow_enabled = false
		o.light_bake_mode = Light3D.BAKE_DISABLED
		o.light_cull_mask = ROOM_LAYER
		holder.add_child(o)
	add_child(holder, false, Node.INTERNAL_MODE_BACK)


## The shader with these defines (PX_*: the features a brush uses), compiled once.
static func shader_variant(defines: PackedStringArray) -> Shader:
	var key := ",".join(defines)
	if not _variants.has(key):
		var sh := Shader.new()
		var head := "".join(Array(defines).map(func(d): return "#define %s\n" % d))
		sh.code = SHADER.code.replace("shader_type spatial;", "shader_type spatial;\n" + head)
		_variants[key] = sh
	return _variants[key]


## The underground's lamps a surface takes (pixel_surface.gdshader's lamps[]).
const MAX_LAMPS := 24


## The room's maps and sun on a material (after each bake).
func _set_light(mat: ShaderMaterial) -> void:
	# (the underground's lamps - only its own surfaces take them: under_layer in the shader;
	# here, as every material is set up - a runtime build makes them after _apply_light)
	var lamps: PackedVector4Array = cfg.get("lamps", PackedVector4Array())
	var cols: PackedColorArray = cfg.get("lamp_colors", PackedColorArray())
	var lp := PackedVector4Array()
	var lc := PackedVector4Array()
	for i in MAX_LAMPS:
		var v := lamps[i] if i < lamps.size() else Vector4.ZERO
		var c := cols[i] if i < cols.size() else Color(0, 0, 0, 0)
		lp.append(Vector4(v.x + global_position.x, v.y + global_position.y, v.z + global_position.z, v.w))
		lc.append(Vector4(c.r, c.g, c.b, c.a))
	mat.set_shader_parameter(&"lamps", lp)
	mat.set_shader_parameter(&"engine_lamps", engine_lamps and lamps.size() > 0)
	mat.set_shader_parameter(&"lamp_cols", lc)
	if _wall_tex:
		mat.set_shader_parameter(&"wall_light", _wall_tex)
		mat.set_shader_parameter(&"wall_ao", _wall_ao_tex)
		mat.set_shader_parameter(&"wall_ao_on", _wall_ao_tex != null)
		mat.set_shader_parameter(&"wall_grid_min", _grid_min)
		mat.set_shader_parameter(&"wall_grid_dims", _grid_dims)
	mat.set_shader_parameter(&"room_height", _height_tex)
	mat.set_shader_parameter(&"room_light", _light_tex)
	mat.set_shader_parameter(&"room_rect", rect)
	mat.set_shader_parameter(&"sun", _sun)
	if _paint_tex:
		# the ground's painted layers (PX_PAINT): the top-down map and each layer's look
		mat.set_shader_parameter(&"paint_map", _paint_tex)
		var layers: Array = cfg.get("paint_layers", [])
		var modes := Vector4(-1, -1, -1, -1)
		for l in mini(layers.size(), 4):
			var L: Array = layers[l]
			if L[0]:
				mat.set_shader_parameter(StringName("paint_tex%d" % l), L[0])
			mat.set_shader_parameter(StringName("paint_col%d" % l), L[1])
			modes[l] = -1.0 if not L[3] else (float(L[2]) + (2.0 if L[0] else 0.0))
		mat.set_shader_parameter(&"paint_modes", modes)


## The mirrored camera for the first water height: a SubViewport at the game's resolution
## sharing the world, its camera the main one reflected across the water plane, clipped to
## what stands above it, water layer left out. Updated every frame (_process).
func _update_reflection() -> void:
	if _water.is_empty() or Engine.is_editor_hint():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var h: float = _water[0][1] + global_position.y
	if _refl_vp == null:
		_refl_vp = SubViewport.new()
		_refl_vp.name = "Reflection"
		_refl_vp.transparent_bg = true
		_refl_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_refl_vp.msaa_3d = Viewport.MSAA_DISABLED
		_refl_cam = Camera3D.new()
		# (placed exactly where its matrix says: interpolated between physics ticks, the picture
		# it rendered and the matrix the water reads it with disagreed while the camera moved -
		# the reflection slid along with the player)
		_refl_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_refl_vp.add_child(_refl_cam)
		add_child(_refl_vp)
	# (re-rendered at REFLECT_FPS: the camera and the shaders' matrix move only with it, so
	# the picture and its projection always match)
	if _clock < _refl_next:
		return
	_refl_next = _clock + 1.0 / REFLECT_FPS
	_refl_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var px = _pixel_art()
	var res := float(px.resolve) if px else 2.0
	var vs := Vector2(get_window().size) * get_viewport().scaling_3d_scale / res
	var want := Vector2i(maxi(int(vs.x), 16), maxi(int(vs.y), 16))
	if _refl_vp.size != want:
		_refl_vp.size = want
	# the main camera mirrored across y = h (kept right-handed: x flipped too - the shader
	# projects through this camera, so the picture's handedness doesn't matter)
	# (the camera where it's drawn: the pixel camera is placed on the grid each frame)
	_mirror(_refl_cam, cam, h, vs)
	_refl_cam.cull_mask = (cam.cull_mask & ~WATER_LAYER & ~GRASS_LAYER & ~ROOM_LAYER) | REFLECT_LAYER
	# (what lies below the water is dropped by the surface shaders themselves when the camera
	# is mirrored - the engine's oblique clip plane is for perspective cameras)
	_set_global(&"n64_water_clip", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, h - 0.005)
	_refl_cam.current = true
	var vp: Projection = _refl_cam.get_camera_projection() * Projection(_refl_cam.global_transform.affine_inverse())
	if OS.get_environment("REFL_CHECK") != "" and Engine.get_process_frames() % 60 == 59:
		var P := Vector3(5.9, 1.0, 4.0)
		var Pm := Vector3(P.x, 2.0 * h - P.y, P.z)
		# the main camera's ray through Pm's screen point, hit with the water plane
		var sp := cam.unproject_position(Pm)
		var o2 := cam.project_ray_origin(sp)
		var d2 := cam.project_ray_normal(sp)
		var W := o2 + d2 * ((h - o2.y) / d2.y)
		var a4: Vector4 = vp * Vector4(W.x, W.y, W.z, 1.0)
		var b4: Vector4 = vp * Vector4(P.x, P.y, P.z, 1.0)
		print("REFL W ", W, " uvW ", Vector2(a4.x, a4.y) / a4.w, " uvP ", Vector2(b4.x, b4.y) / b4.w,
			" refl cam unproject P ", _refl_cam.unproject_position(P), " size ", _refl_vp.size, " cam size ", cam.size, " vis ", get_viewport().get_visible_rect().size)
	if OS.get_environment("REFL_DUMP") != "" and Engine.get_process_frames() > 60:
		_refl_vp.get_texture().get_image().save_png(OS.get_environment("REFL_DUMP"))
	for w in _water:
		var mat: ShaderMaterial = w[0]
		mat.set_shader_parameter(&"reflection", _refl_vp.get_texture())
		mat.set_shader_parameter(&"refl_view_proj", vp)
		# (mirrored at the first water's height: water at other heights - a stream on an upper
		# tier - would show it misplaced)
		mat.set_shader_parameter(&"has_reflection", absf(float(w[1]) - float(_water[0][1])) < 0.01)


## Places `rc` as `cam` mirrored across the plane y = `h` (kept right-handed: x flipped too -
## the shaders project through this camera, so the picture's handedness doesn't matter), on the
## game-pixel grid along its own right / up as the main camera is (from anywhere in between,
## each water pixel read the picture at a slightly different place every frame - reflections
## shimmered as the camera moved). `vs`: the mirror picture's size in game pixels.
static func _mirror(rc: Camera3D, cam: Camera3D, h: float, vs: Vector2) -> void:
	var xf := cam.global_transform
	var o: Vector3 = xf.origin
	o.y = 2.0 * h - o.y
	var z := Vector3(xf.basis.z.x, -xf.basis.z.y, xf.basis.z.z)
	var y := Vector3(xf.basis.y.x, -xf.basis.y.y, xf.basis.y.z)
	var x := y.cross(z)
	var rb := Basis(x, y, z).orthonormalized()
	var gpx := cam.size / maxf(vs.y, 1.0) if cam.projection == Camera3D.PROJECTION_ORTHOGONAL else 0.0
	if gpx > 0.0:
		var ox := o.dot(rb.x)
		var oy := o.dot(rb.y)
		o += rb.x * (roundf(ox / gpx) * gpx - ox) + rb.y * (roundf(oy / gpx) * gpx - oy)
	rc.global_transform = Transform3D(rb, o)
	rc.projection = cam.projection
	rc.size = cam.size
	rc.near = cam.near
	rc.far = cam.far
	rc.keep_aspect = cam.keep_aspect


## Rain's puddles mirror the people standing round them (pr1 reference): a second mirrored
## camera, while it rains, across the floor the player stands on - actors and props only (no
## room, water or grass: the puddle is already the ground's own colour). Puddle pixels on that
## floor read it (pixel_surface wet_reflection); off it (another tier), none.
func _update_wet(rain: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var on := wet_reflections and rain > 0.15 and cam != null and _cut < 0.5
	if not on:
		if _wet_vp:
			for mat in _materials:
				mat.set_shader_parameter(&"wet_plane", Vector2(0.0, 0.0))
			_wet_vp.queue_free()
			_wet_vp = null
		return
	if _wet_vp == null:
		_wet_vp = SubViewport.new()
		_wet_vp.name = "WetReflection"
		_wet_vp.transparent_bg = true
		_wet_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_wet_vp.msaa_3d = Viewport.MSAA_DISABLED
		_wet_cam = Camera3D.new()
		_wet_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		# (its own environment: a clear background - the zone's sky filled the whole mirror, so
		# every puddle on the player's floor took the sky and haze, and the puddles brightened
		# or dimmed as the player stepped up onto a bridge and down again)
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		_wet_cam.environment = env
		_wet_vp.add_child(_wet_cam)
		add_child(_wet_vp)
	if _clock < _wet_next:
		return
	_wet_next = _clock + 1.0 / REFLECT_FPS
	_wet_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var px = _pixel_art()
	var res := float(px.resolve) if px else 2.0
	var vs := Vector2(get_window().size) * get_viewport().scaling_3d_scale / res
	var want := Vector2i(maxi(int(vs.x), 16), maxi(int(vs.y), 16))
	if _wet_vp.size != want:
		_wet_vp.size = want
	var h := RenderScale.splash_floor
	_mirror(_wet_cam, cam, h, vs)
	_wet_cam.cull_mask = cam.cull_mask & ~WATER_LAYER & ~GRASS_LAYER & ~ROOM_LAYER & ~REFLECT_LAYER
	_wet_cam.current = true
	var vp: Projection = _wet_cam.get_camera_projection() * Projection(_wet_cam.global_transform.affine_inverse())
	for mat in _materials:
		mat.set_shader_parameter(&"wet_reflection", _wet_vp.get_texture())
		mat.set_shader_parameter(&"wet_view_proj", vp)
		mat.set_shader_parameter(&"wet_plane", Vector2(h, 1.0))


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		_exit_shafts()
	if _baking >= 0:
		WorkerThreadPool.wait_for_task_completion(_baking)
		_baking = -1


func _process(delta: float) -> void:
	if cfg.is_empty():
		return
	_clock += delta
	if not Engine.is_editor_hint():
		_advance_animations(delta)
		_update_casters()
		_update_anchors()
		_update_cut(delta)
		_update_shafts()
		_update_reflection()
	if cfg.get("follows", false) and not _all.is_empty():
		_follow_sun()


## Underground (LevelData.pixel_underground: cut height, switch height; pixel_underground_boxes:
## where): the player in an underground box (or, with none, below the switch height) - down a
## shaft's ladder - and everything over the cut dissolves away
## (layer_cut on the room's materials, UNDER_FADE seconds), the underground under it showing;
## back over it, it dissolves back. A little either side of the switch height before it turns
## (no flicker on the rung there). Other actors and ladders over the cut hide at the halfway point; the
## rain fades with it.
const UNDER_FADE := 0.5
const UNDER_HYSTERESIS := 0.3
var _cut := 0.0
var _cut_want := 0.0
var _cut_hidden: Array[Node3D] = []


func _update_cut(delta: float) -> void:
	var ug: Vector2 = cfg.get("underground", Vector2.ZERO)
	var p := get_tree().root.get_node_or_null(^"ZoneManager")
	var player = p.get(&"player") if p else null
	if ug == Vector2.ZERO:
		# (no underground: the lamps nearest the player still light characters at night)
		_cut = 0.0
		_update_actor_light(player)
		return
	var oy := global_position.y
	var boxes: Array = cfg.get("underground_boxes", [])
	if player is Node3D:
		var pp: Vector3 = (player as Node3D).global_position - global_position
		if boxes.is_empty():
			if pp.y < ug.y - UNDER_HYSTERESIS:
				_cut_want = 1.0
			elif pp.y > ug.y + UNDER_HYSTERESIS:
				_cut_want = 0.0
		else:
			# (in a box: underground; out of every box grown by the hysteresis: above)
			var inside := false
			var near := false
			for bx: AABB in boxes:
				inside = inside or bx.grow(-UNDER_HYSTERESIS).has_point(pp)
				near = near or bx.grow(UNDER_HYSTERESIS).has_point(pp)
			if inside:
				_cut_want = 1.0
			elif not near:
				_cut_want = 0.0
	_cut = move_toward(_cut, _cut_want, delta / UNDER_FADE)
	var lc := Vector2(ug.x + oy, _cut)
	for m in _materials:
		m.set_shader_parameter(&"layer_cut", lc)
	RenderScale.under_amount = _cut
	_under_backdrop(_cut > 0.5)
	_update_actor_light(player)
	# (other actors over the cut: hidden from halfway)
	var hide := _cut >= 0.5
	for n in _cut_hidden:
		if is_instance_valid(n):
			n.visible = true
	_cut_hidden.clear()
	if hide:
		for a in get_tree().get_nodes_in_group(&"actors"):
			var n := a as Node3D
			if n and n != player and n.visible and n.global_position.y > lc.x:
				n.visible = false
				_cut_hidden.append(n)
		# (animals living over the cut - Fauna groups by where they live)
		for f in get_tree().get_nodes_in_group(&"fauna"):
			var n := f as Node3D
			if n and n.visible and n.global_position.y > lc.x:
				n.visible = false
				_cut_hidden.append(n)
		# (ladders standing wholly over the cut - the one down the shaft reaches below it)
		for l in Ladder.all(get_tree()):
			var n := l as Node3D
			if n and n.visible and n.global_position.y > lc.x:
				n.visible = false
				_cut_hidden.append(n)


## Every mesh under an actor - its body, eyes, held sword - snapped from one point, the actor's
## origin (instance n64_snap_anchor on actor materials): each from its own origin,
## parts at a different depth stepped a pixel off the rest now and then (eyes showing past the
## hood, a sword gliding while the body stepped). The meshes are found again every second.
var _anchor_meshes := {}  # actor -> [GeometryInstance3D]
var _anchor_t := 0.0


func _update_anchors() -> void:
	_anchor_t -= get_process_delta_time()
	var actors := get_tree().get_nodes_in_group(&"actors")
	if _anchor_t <= 0.0:
		_anchor_t = 1.0
		_anchor_meshes.clear()
		for a in actors:
			var list: Array = []
			for g in (a as Node).find_children("*", "GeometryInstance3D", true, false):
				if _anchored_material(g as GeometryInstance3D):
					list.append(g)
			_anchor_meshes[a] = list
	for a in actors:
		var n := a as Node3D
		if n == null or not _anchor_meshes.has(a):
			continue
		var p := n.get_global_transform_interpolated().origin
		var v := Vector4(p.x, p.y, p.z, 1.0)
		for g in _anchor_meshes[a]:
			if is_instance_valid(g):
				(g as GeometryInstance3D).set_instance_shader_parameter(&"n64_snap_anchor", v)


static func _anchored_material(g: GeometryInstance3D) -> bool:
	var mats: Array = [g.material_override]
	if g is MeshInstance3D and (g as MeshInstance3D).mesh:
		for i in (g as MeshInstance3D).mesh.get_surface_count():
			mats.append((g as MeshInstance3D).get_active_material(i))
	for m in mats:
		if m is ShaderMaterial and (m as ShaderMaterial).shader and (m as ShaderMaterial).shader.code.contains("n64_snap_anchor"):
			return true
	return false


## Characters underground lit as the underground is: n64_actor_under (the dissolve's amount:
## no sun, the cave's fill) and the 4 lamps nearest the player (LevelData.pixel_lamps) - which
## light them outdoors at night too (their colour's strength x lamps_on).
func _update_actor_light(player) -> void:
	RenderingServer.global_shader_parameter_set(&"n64_actor_under", _cut)
	var lamps: PackedVector4Array = cfg.get("lamps", PackedVector4Array())
	var cols: PackedColorArray = cfg.get("lamp_colors", PackedColorArray())
	var at := (player as Node3D).global_position if player is Node3D else global_position
	var order: Array = []
	for i in lamps.size():
		var l := lamps[i]
		order.append([Vector3(l.x, l.y, l.z) + global_position, i])
	order.sort_custom(func(a, b): return (a[0] as Vector3).distance_squared_to(at) < (b[0] as Vector3).distance_squared_to(at))
	for k in 4:
		var v := Vector4.ZERO
		var c := Vector4.ZERO
		if k < order.size():
			var i: int = order[k][1]
			var p: Vector3 = order[k][0]
			v = Vector4(p.x, p.y, p.z, lamps[i].w)
			var cc := cols[i] if i < cols.size() else Color(1, 1, 1, 1)
			# (strength: full underground, outdoors as far as the lamps are lit tonight - the
			# actor shader lights characters with them outdoors too, by this strength)
			c = Vector4(cc.r, cc.g, cc.b, cc.a * maxf(lamps_on(), _cut))
		RenderingServer.global_shader_parameter_set(StringName("n64_actor_lamp%d" % k), v)
		RenderingServer.global_shader_parameter_set(StringName("n64_actor_lamp_col%d" % k), c)


## Characters' animations stepped at the project's n64/pixel_art/anim_fps - hand-drawn frames,
## their AnimationPlayers on manual, advanced here in whole frames. OFF (0) since 2026-11-30: 24
## fps steps held unevenly on the display (the player vibrated / doubled) - see game/smooth_settings.gd.
var _stepped: Array[AnimationPlayer] = []
var _anim_acc := 0.0


func _step_animation(actor: Node) -> void:
	var fps := float(ProjectSettings.get_setting("n64/pixel_art/anim_fps", 0.0))
	if fps <= 0.0:
		return
	for ap in actor.find_children("*", "AnimationPlayer", true, false):
		var p := ap as AnimationPlayer
		if not p in _stepped:
			p.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			_stepped.append(p)


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE:
		# (the actors back on the engine's own animation clock: a player walking on into a
		# zone that isn't a pixel room would stand frozen)
		for p in _stepped:
			if is_instance_valid(p):
				p.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		_stepped.clear()


func _advance_animations(delta: float) -> void:
	if _stepped.is_empty():
		return
	var step := 1.0 / maxf(float(ProjectSettings.get_setting("n64/pixel_art/anim_fps", 0.0)), 1.0)
	_anim_acc += delta
	if _anim_acc < step:
		return
	var n := floorf(_anim_acc / step)
	_anim_acc -= n * step
	for i in range(_stepped.size() - 1, -1, -1):
		var p := _stepped[i]
		if not is_instance_valid(p):
			_stepped.remove_at(i)
			continue
		p.advance(n * step)


## Light shafts on the screen layer: along the sun's direction on screen.
func _update_shafts() -> void:
	var rs := get_tree().root.get_node_or_null(^"RenderScale")
	var cam := get_viewport().get_camera_3d()
	if rs == null or cam == null:
		return
	var v := cam.global_basis.inverse() * (-_sun if _sun != Vector3.ZERO else -(cfg.get("sun", Vector3(-0.5, 0.95, 0.42)) as Vector3))
	# (light travels away from the sun: on screen, x right, y down)
	var ang := atan2(-v.y, v.x)
	var gs := get_tree().root.get_node_or_null(^"GameState")
	var t: float = _clock
	var rain := 0.0
	var wind := 0.0
	if gs:
		var w: Dictionary = gs.get(&"weather_now")
		rain = float(w.get("rain", 0.0))
		wind = float(w.get("wind", 0.0))
	# (the weather's sun shafts and dust - WeatherPreset.light_shafts: a sunny day's, none in
	# rain, mist or cloud; none underground)
	var shafts_w := float(gs.get(&"weather_now").get("light_shafts", 1.0)) if gs else 1.0
	# (sunlight: none once the lamps are on - the shafts showed at night)
	rs.set(&"screen_shafts", Vector4(float(cfg.get("shafts", 0.0)) * shafts_w * (1.0 - _cut) * (1.0 - lamps_on()), ang, t, 1.0))
	rs.set(&"screen_rain", Vector4(rain * (1.0 - _cut), -0.18 - wind * 0.2, t, 0.0))  # (none underground)
	# (the lamps nearest the camera, for the rain to catch their light)
	var rcam := get_viewport().get_camera_3d()
	var lamps: PackedVector4Array = cfg.get("lamps", PackedVector4Array())
	var near: Array = []
	for l in lamps:
		var wl := Vector4(l.x + global_position.x, l.y + global_position.y, l.z + global_position.z, l.w * 0.6)
		near.append(wl)
	# (every lamp on screen, with a margin for its glow - the nearest 8 popped lamps in and out
	# as the camera moved; nearest first if there are more than the pass takes)
	if rcam:
		var cp := rcam.global_position
		var rb := rcam.global_basis
		var hh := rcam.size * 0.5 + 4.0
		var hw := rcam.size * 0.5 * float(get_viewport().get_visible_rect().size.aspect()) + 4.0
		near = near.filter(func(l): var o := Vector3(l.x, l.y, l.z) - cp; return absf(o.dot(rb.x)) < hw and absf(o.dot(rb.y)) < hh)
		near.sort_custom(func(a, b): return Vector2(a.x - cp.x, a.z - cp.z).length_squared() < Vector2(b.x - cp.x, b.z - cp.z).length_squared())
	var rl := PackedVector4Array()
	for i in mini(24, near.size()):
		rl.append(near[i])
	rs.set(&"rain_lamps", rl)
	rs.set(&"rain_lamp_on", lamps_on() * (1.0 - _cut))
	for w in _water:
		(w[0] as ShaderMaterial).set_shader_parameter(&"rain", rain)
	# (cloud shadows drifting over the room on a cloudy day: the weather's cover, past half -
	# clear and fair skies have none; the field drifts with the wind)
	var cover := float(gs.get(&"weather_now").get("cloud_cover", 0.0)) if gs else 0.0
	var cs := clampf((cover - 0.45) / 0.45, 0.0, 1.0) * (1.0 - _cut)
	_cloud_drift += Vector2(1.0, 0.35) * (0.012 + wind * 0.02) * get_process_delta_time()
	for m in _materials:
		m.set_shader_parameter(&"cloud_shadow", Vector4(0.42 + cs * 0.25 if cs > 0.0 else 0.0, 0.55 * cs, _cloud_drift.x, _cloud_drift.y))
	var zm := get_tree().root.get_node_or_null(^"ZoneManager")
	var pl: Node3D = zm.get(&"player") if zm else null
	if pl:
		RenderScale.splash_floor = pl.global_position.y
	var sh := Vector4(RenderScale.splash_floor, RenderScale.splash_ground_lift, RenderScale.splash_rise.x, RenderScale.splash_rise.y)
	var lg := _lamp_gain()
	for m in _materials:
		m.set_shader_parameter(&"splash_lift", RenderScale.splash_lift)
		m.set_shader_parameter(&"splash_height", sh)
		m.set_shader_parameter(&"lamp_gain", lg)
	_set_global(&"n64_pixel_rain", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, rain)  # (splashes on the ground)
	# (the night's dimming for what isn't a room surface - props, grass, the haze: pixel_surface's
	# night_dim, sky x / direct y; z the lamps on. Underground: none)
	var nd := 1.0 - NIGHT_DIM * lg.w if _cut < 0.5 else 1.0
	_set_global(&"n64_pixel_night", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(nd, lerpf(1.0, nd, NIGHT_DIRECT), lg.w, 0.0))
	# (the lamps on props too - n64_textured: the lamps' tint and boost as pixel_surface's lamp_k,
	# and how many there are in n64_pixel_lamps)
	var lk := Vector3(lg.x, lg.y, lg.z) * lg.w * LAMP_BOOST * LAMP_WARM if _cut < 0.5 else Vector3.ZERO
	_set_global(&"n64_pixel_lamp_k", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(lk.x, lk.y, lk.z, float(_lamp_n)))
	_update_wet(rain)


## The street lamps' light above ground (pixel_surface lamp_gain): on as the hour darkens (the
## pixel stage's time tint), its colour pre-divided by what that stage will multiply it by -
## so a lamp's pool shows warm and full against the cooled, darkened night (pr1 reference).
## How far the lamps are on (0 by day, 1 at night): from the pixel stage's hour tint.
static func lamps_on() -> float:
	var t := PixelArt.time_tint.srgb_to_linear()
	var tl := clampf(t.r * 0.2126 + t.g * 0.7152 + t.b * 0.0722, 0.03, 1.0)
	return clampf((0.9 - tl) / 0.45, 0.0, 1.0)


func _lamp_gain() -> Vector4:
	var t := PixelArt.time_tint.srgb_to_linear()
	var tl := clampf(t.r * 0.2126 + t.g * 0.7152 + t.b * 0.0722, 0.03, 1.0)
	var on := lamps_on()
	if on <= 0.0:
		return Vector4(1, 1, 1, 0)
	var px = _pixel_art()
	var floor_v: float = float(px.get(&"night_floor")) if px else 0.55
	var m := maxf(maxf(t.r, t.g), maxf(t.b, 1e-3))
	var hue := Vector3(t.r, t.g, t.b) / m
	var gain := Vector3.ONE.lerp(hue, 0.6) * lerpf(floor_v, 1.0, tl)
	return Vector4(1.0 / maxf(gain.x, 0.05), 1.0 / maxf(gain.y, 0.05), 1.0 / maxf(gain.z, 0.05), on)


func _exit_shafts() -> void:
	var rs := get_tree().root.get_node_or_null(^"RenderScale") if is_inside_tree() else null
	if rs:
		rs.set(&"screen_shafts", Vector4.ZERO)
		rs.set(&"screen_rain", Vector4.ZERO)


## Up to 4 actors nearest the camera: blobs on the floors (n64_pixel_caster0..3).
func _update_casters() -> void:
	var on: bool = cfg.get("actor_shadows", true)
	var cam := get_viewport().get_camera_3d()
	var list: Array = []
	if on and cam:
		for a in get_tree().get_nodes_in_group(&"actors"):
			var n := a as Node3D
			if n and n.is_visible_in_tree():
				list.append(n)
		list.sort_custom(func(x, y): return x.global_position.distance_squared_to(cam.global_position) < y.global_position.distance_squared_to(cam.global_position))
	for a in list:
		if not (a as Node).has_meta(&"pixel_face"):
			(a as Node).set_meta(&"pixel_face", true)
			_add_face(a)
			_step_animation(a)
	for i in 4:
		var v := Vector4.ZERO
		if i < list.size():
			var p: Vector3 = (list[i] as Node3D).global_position
			# (MoverShadow casts their real shapes from the sun: then no blob at all - the
			# user 2026-12-10: the projected shadow alone, not a contact ellipse under it too)
			if not mover_shadows:
				v = Vector4(p.x, p.y, p.z, 0.35)
		_set_global(StringName("n64_pixel_caster%d" % i), RenderingServer.GLOBAL_VAR_TYPE_VEC4, v)


## The sun to bake for. Following the time of day: LevelData.pixel_sun's direction swung
## round over the day (±70 degrees from 6:00 to 18:00), lower in the morning and evening
## (never under 20 degrees) - the scene's own sun stays at noon in pixel art (the stage tints
## the hour), so it can't be read back. Fixed: pixel_sun.
func _sun_now() -> Vector3:
	var base := (cfg.get("sun", Vector3(-0.5, 0.95, 0.42)) as Vector3).normalized()
	if not cfg.get("follows", false):
		return base
	var gs := get_tree().root.get_node_or_null(^"GameState") if is_inside_tree() else null
	var hour: float = gs.get(&"time_of_day") if gs else 12.0
	var f := clampf((hour - 12.0) / 6.0, -1.0, 1.0)
	var elev := maxf(asin(base.y) * (1.0 - 0.45 * f * f), deg_to_rad(20.0))
	var az := atan2(base.z, base.x) + f * deg_to_rad(70.0)
	return Vector3(cos(elev) * cos(az), sin(elev), cos(elev) * sin(az))


## Rebakes in the background when the sun has moved sun_step degrees; swaps the maps in once
## done (the room keeps its last light meanwhile).
func _follow_sun() -> void:
	if _baking >= 0:
		if WorkerThreadPool.is_task_completed(_baking):
			WorkerThreadPool.wait_for_task_completion(_baking)
			_baking = -1
			if not _bake_result.is_empty():
				light = _bake_result
				_sun = _bake_sun
				_apply_light()
				_publish()
		return
	var s := _sun_now()
	if rad_to_deg(s.angle_to(_sun)) < sun_step:
		return
	_bake_sun = s
	_bake_result = {}
	var tris := _light_tris if not _light_tris.is_empty() else _all
	var r := rect
	_baking = WorkerThreadPool.add_task(func(): _bake_result = _bake(tris, r, s))


## The room's light for others (actors): global shader parameters.
func _publish() -> void:
	_set_global(&"n64_pixel_room_light", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, _light_tex)
	_set_global(&"n64_pixel_sun", RenderingServer.GLOBAL_VAR_TYPE_VEC3, _sun.normalized())
	_set_global(&"n64_pixel_room_height", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, _height_tex)
	var xf := global_transform if is_inside_tree() else transform
	_set_global(&"n64_pixel_room_rect", RenderingServer.GLOBAL_VAR_TYPE_VEC4,
		Vector4(rect.x + xf.origin.x, rect.y + xf.origin.z, rect.z, rect.w))
	var pal: Texture2D = cfg.get("palette")
	var px = _pixel_art()
	if px:
		# (the look this room is made for: no lightness bands over its tones, its own outline
		# strength, no face relight over its own light)
		px.bands = 0
		px.outline = float(cfg.get("outline", 0.3))
		px.facet = 0.0
		PixelArt.room_grade = cfg.get("grade", Vector3(-1.0, -1.0, 0.0))
		px.bevel = float(cfg.get("bevel", 0.0))
		PixelArt.room_fx = cfg.get("fx", Vector2.ZERO)
		if pal:
			ProjectSettings.set_setting("n64/pixel_art/use_palette", true)
			px.palette = pal
	_apply_backdrop()


## The room's backdrop (LevelData.pixel_backdrop): the view's background a flat colour
## instead of the sky (the environment copied, so the zone's own stays as it is).
func _apply_backdrop() -> void:
	var bd: Color = cfg.get("backdrop", Color(0, 0, 0, 0))
	if bd.a <= 0.0 or Engine.is_editor_hint() or not is_inside_tree():
		return
	# (the ground bending away to a horizon: the sky shows past it, not the flat backdrop)
	# (its own zone, up the tree - current_scene isn't it yet while an arrival loads)
	var zone: Node = get_parent()
	while zone and not zone.has_method(&"bend"):
		zone = zone.get_parent()
	if zone and float(zone.call(&"bend")) != 0.0:
		return
	for we in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var e := (we as WorldEnvironment).environment
		if e and e.background_mode != Environment.BG_COLOR:
			e.background_mode = Environment.BG_COLOR
			e.background_color = Color(bd.r, bd.g, bd.b)


var _bd_under := false


## Underground in a bent zone (whose sky shows past the horizon): the flat backdrop instead while
## the player is down there - no sky beside the cut-away caves - the sky back on the way up
## (Zone.backdrop).
func _under_backdrop(under: bool) -> void:
	if under == _bd_under or Engine.is_editor_hint():
		return
	_bd_under = under
	var bd: Color = cfg.get("backdrop", Color(0, 0, 0, 0))
	var zone: Node = get_parent()
	while zone and not zone.has_method(&"backdrop"):
		zone = zone.get_parent()
	if zone:
		zone.call(&"backdrop", &"underground", Color(bd.r, bd.g, bd.b) if under and bd.a > 0.0 else null)


static var _globals := {}


static func _set_global(name: StringName, type: int, value: Variant) -> void:
	# (listing the globals is editor-only: remember the ones added here)
	if ProjectSettings.has_setting("shader_globals/" + name) or _globals.has(name):
		RenderingServer.global_shader_parameter_set(name, value)
	else:
		RenderingServer.global_shader_parameter_add(name, type, value)
		_globals[name] = true


## The pixel stage's settings (RenderScale's video output), if running.
func _pixel_art() -> Resource:
	var rs := get_tree().root.get_node_or_null(^"RenderScale") if is_inside_tree() else null
	var vo = rs.call(&"video_out") if rs else null
	return vo.get(&"pixel_art") if vo else null



## Exported (no builder): the stored state back on the GPU and the materials.
func _ready() -> void:
	if cfg.is_empty() or light.is_empty():
		return
	_restore()


## Materials and water gathered from the children (as the builder left them), the light
## re-applied, the room published.
func _restore() -> void:
	_materials.clear()
	_water.clear()
	for n in find_children("*", "GeometryInstance3D", true, false):
		var m = (n as GeometryInstance3D).material_override
		if m is ShaderMaterial:
			_materials.append(m)
			if n.has_meta(&"water_y"):
				_water.append([m, float(n.get_meta(&"water_y"))])
	_apply_light()
	_publish()



## Eyes: glowing pixels (the pixel stage's GLOW_CODE - unlit, never toned or darkened by the
## hour, so they stay bright at night): the actor's meta "pixel_eye" (a Color), else this.
const EYE_COLOR := Color(0.95, 0.92, 0.82)
## Hair (a cap over the top and back of the head): the actor's meta "pixel_hair" (a Color;
## alpha 0 none), else this.
const HAIR_COLOR := Color(0.33, 0.2, 0.12)
## Pixel-room proportions for a humanoid without its own (meta "pixel_proportions"): model
## scale, head scale, limb thickness.
const PROPORTIONS := Vector3(1.15, 1.2, 1.25)
## The build a humanoid takes without its own (meta "pixel_build" / "pixel_proportions"):
## height, head, limbs, torso width, legs, torso depth, feet, limb depth, posture - slender,
## long-legged, a body side-on, leaning a little into its stride (the player's).
const BUILD := [1.18, 1.0, 0.85, 0.82, 1.06, 1.4, 1.3, 1.3, 0.25]
## The colours a humanoid on the stock model takes without its own (meta "pixel_colors"):
## the belt into the trousers, the shoes near-black (the player's).
const COLORS := {"6b4426": "2a2421", "7f5b33": "5e7089"}


## Eyes for a humanoid actor (a "head" bone): two small dark blocks on the face, a game pixel
## each, so the head reads its direction. Placed from the skinned mesh's rest shape: the
## front of the head (models face -Z) a third of the way down from its top.
func _add_face(actor: Node) -> void:
	for sk in actor.find_children("*", "Skeleton3D", true, false):
		var skel := sk as Skeleton3D
		var hb := skel.find_bone("head")
		if hb < 0:
			continue
		_apply_proportions(actor, skel)
		var head := skel.get_bone_global_rest(hb)
		var top := -INF
		var front := INF
		var verts := PackedVector3Array()
		for mi in skel.find_children("*", "MeshInstance3D", false, false):
			var m := (mi as MeshInstance3D).mesh
			if m and m.get_surface_count() > 0:
				verts.append_array(m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
		for v in verts:
			if v.y > head.origin.y:
				top = maxf(top, v.y)
		if top == -INF:
			return
		var eye_y := head.origin.y + (top - head.origin.y) * 0.55
		for v in verts:
			if v.y > head.origin.y + 0.02:  # (the head's own vertices: its front, -Z)
				front = minf(front, v.z)
		if front == INF:
			return
		# (one object id for the body and the eyes: one surface to the pixel stage - else the
		# eyes are another object and get their own outline, a dark blob)
		# (the actor's own coverage ID when it has one - Actor.object_id: what the video output
		# counts and the no-outline player code use)
		var aid = actor.get(&"object_id")
		var oid: int = aid if aid is int and aid > 0 else 1 + absi(actor.get_instance_id()) % 62
		for g in actor.find_children("*", "GeometryInstance3D", true, false):
			var gm = (g as GeometryInstance3D).material_override
			if gm == null and g is MeshInstance3D and (g as MeshInstance3D).mesh and (g as MeshInstance3D).mesh.get_surface_count() > 0:
				gm = (g as MeshInstance3D).mesh.surface_get_material(0)
			if gm is ShaderMaterial and (gm as ShaderMaterial).shader and (gm as ShaderMaterial).shader.resource_path.ends_with("n64_actor.gdshader"):
				(g as GeometryInstance3D).set_instance_shader_parameter(&"object_id", oid)
		# the head's extent (its vertices above the bone)
		var hmin := Vector3(INF, INF, INF)
		var hmax := Vector3(-INF, -INF, -INF)
		for v in verts:
			if v.y > head.origin.y + 0.02:
				hmin = hmin.min(v)
				hmax = hmax.max(v)
		var att := BoneAttachment3D.new()
		att.bone_name = "head"
		att.name = "PixelFace"
		skel.add_child(att)
		var mat := ShaderMaterial.new()
		mat.shader = load("res://addons/n64_runtime/shaders/n64_actor.gdshader")
		var eye_col: Color = actor.get_meta(&"pixel_eye", EYE_COLOR)
		if OS.has_feature("editor") and OS.get_environment("PX_EYE") != "":
			eye_col = Color(OS.get_environment("PX_EYE"))  # (renders: try a colour)
		mat.set_shader_parameter(&"albedo_color", eye_col)
		mat.set_shader_parameter(&"glow_part", true)
		mat.set_shader_parameter(&"untextured", true)
		# The eyes: one mesh for the pair, set at the face's middle between them (bone space:
		# the rest pose's offset from the head bone) - n64_actor places each on screen from
		# that one middle, a pixel each side, so the two always share a row (each eye working
		# its own middle out, the pair juggled up and down a row as the head bobbed in a run)
		var half := head.basis.inverse() * Vector3(0.045, 0.0, 0.0)
		var box := BoxMesh.new()
		box.size = Vector3(0.03, 0.035, 0.004)  # (a dot: in pixel rooms drawn as exactly one game pixel on the grid)
		var st := SurfaceTool.new()
		for sx in [-1.0, 1.0]:
			st.append_from(box, 0, Transform3D(head.basis.inverse(), half * sx))
		var eyes := MeshInstance3D.new()
		eyes.name = "Eyes"
		eyes.visible = skel.get_node_or_null(^"WandererEyes") == null  # (its own already: char_styles' _wanderer_eyes)
		eyes.mesh = st.commit()
		eyes.material_override = mat
		eyes.set_instance_shader_parameter(&"object_id", oid)
		eyes.set_instance_shader_parameter(&"eye_half", half)
		eyes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eyes.position = head.basis.inverse() * (Vector3(0.0, eye_y, front - 0.008) - head.origin)
		att.add_child(eyes)
		var hair_col: Color = actor.get_meta(&"pixel_hair", HAIR_COLOR)
		if hair_col.a > 0.0:
			var hmat := ShaderMaterial.new()
			hmat.shader = mat.shader
			hmat.set_shader_parameter(&"albedo_color", hair_col)
			hmat.set_shader_parameter(&"untextured", true)
			var size := hmax - hmin
			var pad := 0.006
			# fitted to the head: a thin crown, the back of the head, and short sides down to
			# the temples (a fringe strip read as a hat band)
			var cx := (hmin.x + hmax.x) * 0.5
			var cz := (hmin.z + hmax.z) * 0.5
			var parts := [
				[Vector3(size.x + pad * 2.0, 0.04, size.z + pad * 2.0), Vector3(cx, hmax.y + 0.0, cz)],
				[Vector3(size.x + pad * 2.0, size.y * 0.7, 0.04), Vector3(cx, hmax.y - size.y * 0.33, hmax.z + 0.004)],
				[Vector3(0.035, size.y * 0.42, size.z * 0.8), Vector3(hmin.x - 0.004, hmax.y - size.y * 0.2, cz + size.z * 0.1)],
				[Vector3(0.035, size.y * 0.42, size.z * 0.8), Vector3(hmax.x + 0.004, hmax.y - size.y * 0.2, cz + size.z * 0.1)],
			]
			for part in parts:
				var hb2 := BoxMesh.new()
				hb2.size = part[0]
				var hm := MeshInstance3D.new()
				hm.mesh = hb2
				hm.material_override = hmat
				hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				hm.position = head.basis.inverse() * (part[1] - head.origin)
				hm.set_instance_shader_parameter(&"object_id", oid)
				att.add_child(hm)
		return



const LIMB_BONES := ["upper_arm_L", "upper_arm_R", "forearm_L", "forearm_R", "thigh_L", "thigh_R", "shin_L", "shin_R"]


## The actor's pixel-art look over its model: meta "pixel_colors" (a Dictionary, vertex
## colour "rrggbb" -> new "rrggbb") recolours the mesh (a copy), and meta "pixel_tones" (2 or
## 3) is its shading's light steps (2: lit and shade, no rim - flat colour blocks).
func _restyle(actor: Node, skel: Skeleton3D) -> void:
	var remap: Dictionary = actor.get_meta(&"pixel_colors", COLORS)
	var tones := float(actor.get_meta(&"pixel_tones", 3.0))
	for mi in skel.find_children("*", "MeshInstance3D", false, false):
		var m := mi as MeshInstance3D
		m.set_instance_shader_parameter(&"pixel_tones", tones)
		if remap.is_empty() or m.mesh == null or m.has_meta(&"pixel_recoloured"):
			continue
		var am := ArrayMesh.new()
		for si in m.mesh.get_surface_count():
			var arrays: Array = m.mesh.surface_get_arrays(si)
			var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] else PackedColorArray()
			for i in cols.size():
				var key := cols[i].to_html(false)
				if remap.has(key):
					var a := cols[i].a
					cols[i] = Color(String(remap[key]))
					cols[i].a = a
			arrays[Mesh.ARRAY_COLOR] = cols
			var fmt: int = (m.mesh as ArrayMesh).surface_get_format(si) if m.mesh is ArrayMesh else 0
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, fmt)
			am.surface_set_material(si, m.mesh.surface_get_material(si))
		m.mesh = am
		m.set_meta(&"pixel_recoloured", true)


## The actor's pixel-art proportions (meta "pixel_proportions": overall scale, head scale,
## limb thickness): the model scaled from its feet, the head bone scaled, the limb bones
## thickened across (their length kept) - shapes that read at this pixel size.
func _apply_proportions(actor: Node, skel: Skeleton3D) -> void:
	# (anyone with a head bone: the actor's own meta "pixel_proportions", else the default -
	# townspeople read as thin as the plain model otherwise, beside a player built up)
	var pr: Vector3 = actor.get_meta(&"pixel_proportions", PROPORTIONS)
	# (meta "pixel_build": [height, head, limbs, torso, legs] - the fuller set: torso width and
	# leg length too; it wins over pixel_proportions)
	var build: Array = actor.get_meta(&"pixel_build", [] if actor.has_meta(&"pixel_proportions") else BUILD)
	var torso := 1.0
	var legs := 1.0
	var depth := -1.0  # (the torso's depth, front to back: its width when not given)
	var feet := 1.0
	if build.size() >= 5:
		pr = Vector3(build[0], build[1], build[2])
		torso = build[3]
		legs = build[4]
	if build.size() >= 6:
		depth = build[5]
	if build.size() >= 7:
		feet = build[6]
	var limb_depth := 1.0  # (limbs' front-to-back thickness over their width: legs side-on)
	if build.size() >= 8:
		limb_depth = build[7]
	var posture := 0.0  # (PixelPosture's strength: the standing S-curve over the animation)
	if build.size() >= 9:
		posture = build[8]
	var pm := skel.get_node_or_null(^"PixelPosture") as PixelPosture
	if pm == null:
		pm = PixelPosture.new()
		pm.name = "PixelPosture"
		skel.add_child(pm)
	pm.strength = posture
	pm.arm_tuck = float(actor.get_meta(&"pixel_arm_tuck", 16.0))
	# (skids and turns over the run: MotionPose, after the posture)
	if actor is Actor and skel.get_node_or_null(^"MotionPose") == null:
		skel.add_child(MotionPose.new(actor as Actor))
	_restyle(actor, skel)
	if depth < 0.0:
		depth = torso
	var model := skel.get_parent() as Node3D
	# (times the actor's own size - Actor.size: a smaller player stays smaller)
	var k := float(actor.get(&"size")) if actor.get(&"size") != null else 1.0
	if model:
		model.scale = Vector3.ONE * pr.x * k
	# the body's capsule as tall as the model is drawn (else a head and a hand's width of it
	# went through ceilings and overhangs); the radius as it was (spacing from walls unchanged)
	for c in actor.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is CapsuleShape3D:
			var cs := c as CollisionShape3D
			if not cs.has_meta(&"pixel_height"):
				cs.shape = cs.shape.duplicate()
				cs.set_meta(&"pixel_height", (cs.shape as CapsuleShape3D).height)
			var cap := cs.shape as CapsuleShape3D
			# (and what longer legs add: the hips' height times the gain)
			var hb := skel.find_bone("hips")
			var gain := skel.get_bone_rest(hb).origin.y * (legs - 1.0) * pr.x * k if hb >= 0 else 0.0
			cap.height = float(cs.get_meta(&"pixel_height")) * pr.x + gain
			cs.position.y = cap.height * 0.5
	# The torso narrowed at the hips (the belt and pelvis with it) - everything under them
	# inherits that, so the head and limbs are scaled back by it to keep their own widths.
	var inv := 1.0 / maxf(torso, 0.01)
	var inv_d := 1.0 / maxf(depth, 0.01)
	var hips := skel.find_bone("hips")
	if hips >= 0:
		skel.set_bone_pose_scale(hips, Vector3(torso, 1.0, depth))
		# (legs longer: the hips go up by what the legs gained, so the feet stay on the ground)
		var rest := skel.get_bone_rest(hips)
		skel.set_bone_pose_position(hips, rest.origin + Vector3(0.0, rest.origin.y * (legs - 1.0), 0.0))
	skel.set_bone_pose_scale(skel.find_bone("head"), Vector3(pr.y * inv, pr.y, pr.y * inv_d))
	for bn in LIMB_BONES:
		var bi := skel.find_bone(bn)
		if bi < 0:
			continue
		var top: bool = bn.begins_with("upper_arm") or bn.begins_with("thigh")
		var wx := pr.z * (inv if top else 1.0)
		var wz := pr.z * limb_depth * (inv_d if top else 1.0)
		# (legs longer: thighs scaled along their length - the shins follow)
		skel.set_bone_pose_scale(bi, Vector3(wx, legs if bn.begins_with("thigh") else 1.0, wz))
	for bn in ["foot_L", "foot_R"]:
		var bi := skel.find_bone(bn)
		if bi >= 0:
			skel.set_bone_pose_scale(bi, Vector3(1.0, feet, feet))
	_min_leg_width(skel, model.scale.x if model else 1.0)


## Legs no thinner than a game pixel (view height / target lines, plus a margin) across and
## front to back, whatever the build made of them: under it, a shin's two sides round to one
## grid line (n64_actor) and it vanishes as the figure walks. Each thigh and shin bone widened
## where the narrowest cross-section of its skinned mesh (past the tips), at the bone's built
## scale, comes out under that - by its skin scale, so nothing below it widens too.
const MIN_LIMB_PIXELS := 1.12
const MIN_LIMB_BONES := ["thigh_L", "thigh_R", "shin_L", "shin_R"]


func _min_leg_width(skel: Skeleton3D, model_scale: float) -> void:
	var px := PixelArt.pixel_size(get_tree()) if is_inside_tree() else 0.0
	if px <= 0.0:
		return
	var need := px * MIN_LIMB_PIXELS
	var rest := _limb_rest_widths(skel)
	for bn in MIN_LIMB_BONES:
		var bi := skel.find_bone(bn)
		if bi < 0 or not rest.has(bn):
			continue
		skel.force_update_all_bone_transforms()
		var w: Vector2 = rest[bn]  # (rest width across x, front to back z, bone space)
		var gs := skel.get_bone_global_pose(bi).basis.get_scale() * model_scale
		var fx := need / maxf(w.x * gs.x, 1e-4)
		var fz := need / maxf(w.y * gs.z, 1e-4)
		# (skin scale, Godot 4.8: widens only this bone's skin - the shin, foot and the
		# pose's own scale are left alone, nothing compounds down the leg)
		skel.set_bone_skin_scale(bi, Vector3(maxf(fx, 1.0), 1.0, maxf(fz, 1.0)))
		if OS.get_environment("PX_LIMB_DEBUG") != "":
			print("LIMB %s %s built %.3f x %.3f m, need %.3f, widened x%.2f / z%.2f" % [skel.owner.name if skel.owner else skel.name, bn, w.x * gs.x, w.y * gs.z, need, maxf(fx, 1.0), maxf(fz, 1.0)])


## Each limb bone's narrowest cross-section (x across, z front to back, bone space) over the
## skinned mesh's vertices it mostly carries, the end fifths left out (the blunt tips).
func _limb_rest_widths(skel: Skeleton3D) -> Dictionary:
	var pts := {}
	for mi in skel.find_children("*", "MeshInstance3D", false, false):
		var m := mi as MeshInstance3D
		if m.skin == null or m.mesh == null:
			continue
		var binds := {}
		for b in m.skin.get_bind_count():
			var bone := m.skin.get_bind_bone(b)
			var nm := skel.get_bone_name(bone) if bone >= 0 else String(m.skin.get_bind_name(b))
			if nm in MIN_LIMB_BONES:
				binds[b] = [nm, m.skin.get_bind_pose(b)]
		if binds.is_empty():
			continue
		for si in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bs = arr[Mesh.ARRAY_BONES]
			var ws = arr[Mesh.ARRAY_WEIGHTS]
			if bs == null or ws == null or vs.is_empty():
				continue
			var per := (bs as Array).size() / vs.size() if bs is Array else (bs as PackedInt32Array).size() / vs.size()
			for i in vs.size():
				var best := -1
				var bw := 0.0
				for j in per:
					if float(ws[i * per + j]) > bw:
						bw = float(ws[i * per + j])
						best = int(bs[i * per + j])
				if not binds.has(best):
					continue
				var nm: String = binds[best][0]
				if not pts.has(nm):
					pts[nm] = []
				(pts[nm] as Array).append((binds[best][1] as Transform3D) * vs[i])
	var out := {}
	for nm in pts:
		var a: Array = pts[nm]
		var y0 := INF
		var y1 := -INF
		for q: Vector3 in a:
			y0 = minf(y0, q.y)
			y1 = maxf(y1, q.y)
		var span := y1 - y0
		if span <= 0.0:
			continue
		var slices := {}
		for q: Vector3 in a:
			var t := (q.y - y0) / span
			if t < 0.2 or t > 0.8:
				continue
			var k := int(t * 10.0)
			if not slices.has(k):
				slices[k] = [INF, -INF, INF, -INF]
			var sl: Array = slices[k]
			sl[0] = minf(float(sl[0]), q.x)
			sl[1] = maxf(float(sl[1]), q.x)
			sl[2] = minf(float(sl[2]), q.z)
			sl[3] = maxf(float(sl[3]), q.z)
		var wx := INF
		var wz := INF
		for k in slices:
			var sl: Array = slices[k]
			wx = minf(wx, float(sl[1]) - float(sl[0]))
			wz = minf(wz, float(sl[3]) - float(sl[2]))
		if wx < INF:
			out[nm] = Vector2(wx, wz)
	return out
