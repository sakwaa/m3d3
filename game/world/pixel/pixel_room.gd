@tool
class_name PixelRoom
extends Node3D
## A level drawn as a pixel-art room (LevelData.pixel_mode): LevelRoot adds one (in game and,
## as a live preview, in the editor). Each brush becomes a mesh with pixel_surface.gdshader set
## from its PixelSurface (image or pattern, tint, moss, grass cap; rough faces subdivided and
## pushed by noise, top rims chipped), the level's own meshes are hidden (its collision stays),
## and the room's light is baked (PixelLightBaker: a two-layer height map, the floors' blurred
## sun and ambient occlusion) - once, or again in the background as the sun moves when it
## follows the time of day. Signs (PixelSign) are cut-out cards; painted moss spots go to every
## surface; actors get blurred blobs under them. The room's palette goes on the pixel stage;
## the light map is a global (n64_pixel_room_light / _height / _rect) for actors in it.

const SHADER := preload("res://addons/n64_runtime/shaders/pixel_surface.gdshader")
const GRASS_SHADER := preload("res://addons/n64_runtime/shaders/pixel_grass.gdshader")
const TUFTS := preload("res://game/pixel/grass/tufts.png")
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
## Reflections re-rendered this many times a second (the water's own 12 fps wobble).
const REFLECT_FPS := 12.0
## Height / light map texels per metre.
const CELL := 1.0 / 12.0
## Rough faces: the longest edge before a triangle is split.
const ROUGH_EDGE := 0.3
## The plain look for brushes without a PixelSurface.
const PLAIN := Color(0.62, 0.6, 0.56)
## Following the time of day: rebake when the sun has turned this far (degrees).
var sun_step := 4.0

var root: LevelRoot
var light: Dictionary  # PixelLightBaker's {height, light} (Images)
var rect := Vector4.ZERO
var _height_tex: ImageTexture
var _light_tex: ImageTexture
var _all := PackedVector3Array()  # the room's triangles (the light bake's input)
var _materials: Array[ShaderMaterial] = []
var _sun := Vector3.ZERO  # the sun the light was baked for
var _baking := -1  # WorkerThreadPool task (sun following)
var _bake_result: Dictionary
var _wall_tex: ImageTexture3D
var _grid_min := Vector4.ZERO  # xyz corner, w cell
var _grid_dims := Vector3.ONE
## Bump when the bake's output changes (a stored bake with another version is redone).
const BAKE_VERSION := 2
## The wall grid's cell (metres).
const WALL_CELL := 0.25
static var _variants := {}
var _bake_sun := Vector3.ZERO
var _grass_count := 0
var _clock := 0.0  # (game time for the screen layer's shafts and rain)
var _water: Array = []  # [ShaderMaterial, water y]
var _water_rects: Array[Rect2] = []  # water brushes' footprints (bounds)
var _water_tris := PackedVector2Array()  # water tops, from above (no grass inside)
var _refl_vp: SubViewport
var _refl_next := 0.0  # (_clock time of the next reflection render)
var _reflect_zone := Rect2()  # water footprints grown by how far a reflection can come from
var _refl_cam: Camera3D


static func attach(level: LevelRoot) -> PixelRoom:
	var room := PixelRoom.new()
	room.name = "PixelRoom"
	room.root = level
	level.add_child(room, false, Node.INTERNAL_MODE_BACK)
	room.build()
	return room


## (Re)builds everything from the level's brushes.
func build() -> void:
	for c in get_children():
		c.queue_free()
	_materials.clear()
	_grass_count = 0
	_water.clear()
	_water_rects.clear()
	_water_tris = PackedVector2Array()
	_refl_vp = null
	_refl_cam = null
	_refl_next = 0.0
	var data := root.data
	_hide_level_meshes(true)
	var t0 := Time.get_ticks_msec()
	var shapes: Array = []  # [world triangles (root space), brush, index]
	_all = PackedVector3Array()
	for i in data.brushes.size():
		var b: LevelBrush = data.brushes[i]
		if b == null or b.vertices.is_empty() or b.bake_mode == LevelBrush.BakeMode.COLLISION_ONLY \
				or b.prop != null or b.rope_style != null or root.is_brush_hidden(b):
			continue
		var bt := _brush_triangles(b, false)
		if b.pixel and b.pixel.no_top:
			var hi := -INF
			for v in bt:
				hi = maxf(hi, v.y)
			var kept := PackedVector3Array()
			for t in range(0, bt.size() - 2, 3):
				var n := (bt[t + 1] - bt[t]).cross(bt[t + 2] - bt[t]).normalized()
				if absf(n.y) > 0.9 and absf(bt[t].y - hi) < 0.01:
					continue
				kept.append_array([bt[t], bt[t + 1], bt[t + 2]])
			bt = kept
		if b.shape == BrushShapes.Shape.GRID and b.segments > 8:
			bt = _merge_flat(bt)
		shapes.append([bt, b, i])
	# the water's reach: brushes within it reflect (and keep their undersides for it)
	_reflect_zone = Rect2()
	for sh in shapes:
		var wb: LevelBrush = sh[1]
		if wb.pixel and wb.pixel.water and not (sh[0] as PackedVector3Array).is_empty():
			var tr: PackedVector3Array = sh[0]
			var r := Rect2(Vector2(tr[0].x, tr[0].z), Vector2.ZERO)
			for v in tr:
				r = r.expand(Vector2(v.x, v.z))
			_reflect_zone = r if _reflect_zone.size == Vector2.ZERO else _reflect_zone.merge(r)
	if _reflect_zone.size != Vector2.ZERO:
		_reflect_zone = _reflect_zone.grow(6.0)
	for sh in shapes:
		# (faces pointing down are never seen from above - the camera's pitch - unless the brush
		# can show in the water's reflection)
		if not _near_water(sh[0]):
			sh[0] = _drop_down_faces(sh[0])
	# (faces pressed against another brush's face - where blocks touch - dropped: hidden, and
	# their top-edge light caught through the hairline gap at the join)
	_drop_touching(shapes)
	for sh in shapes:
		var b: LevelBrush = sh[1]
		var rough := b.pixel.rough if b.pixel else 0.0
		if rough > 0.0:
			sh[0] = _roughen(sh[0], rough, b.pixel.chip)
		_all.append_array(sh[0])
	shapes = shapes.filter(func(sh): return not (sh[0] as PackedVector3Array).is_empty())
	if _all.is_empty():
		return
	# the room's maps: the brushes' bounds and a margin
	var box := AABB(_all[0], Vector3.ZERO)
	for v in _all:
		box = box.expand(v)
	box = box.grow(2.0)
	rect = Vector4(box.position.x, box.position.z, box.size.x, box.size.z)
	_sun = _sun_now()
	var key := bake_key(_all, rect, _sun, data)
	var stored: Dictionary = data.get(&"pixel_bake") if data.get(&"pixel_bake") is Dictionary else {}
	if stored.get("key", -1) == key:
		light = stored
	else:
		light = _bake(_all, rect, _sun, data)
		light["key"] = key
		if Engine.is_editor_hint() or OS.get_environment("PIXEL_STORE_BAKE") != "":
			data.set(&"pixel_bake", light)  # (kept with the level: saved by the build)
	_apply_light()
	var cap_img := PixelSurface.load_image(data.pixel_cap_image)
	var moss_img := PixelSurface.load_image(data.pixel_moss_image)
	for sh in shapes:
		var wb: LevelBrush = sh[1]
		if wb.pixel and wb.pixel.water:
			var tr: PackedVector3Array = sh[0]
			var r := Rect2(Vector2(tr[0].x, tr[0].z), Vector2.ZERO)
			for v in tr:
				r = r.expand(Vector2(v.x, v.z))
			_water_rects.append(r.grow(0.1))
			for v in tr:
				_water_tris.append(Vector2(v.x, v.z))
	for sh in shapes:
		var tris: PackedVector3Array = sh[0]
		var b: LevelBrush = sh[1]
		var spec: PixelSurface = b.pixel
		var lo := INF
		var hi := -INF
		for v in tris:
			lo = minf(lo, v.y)
			hi = maxf(hi, v.y)
		if spec and spec.water:
			_add_water(tris, spec, hi, sh[2], cap_img, moss_img, lo)
			continue
		var mat := _material(spec, lo, hi, cap_img, moss_img)
		mat.set_shader_parameter(&"brush_inv", b.transform.basis.orthonormalized().inverse())
		mat.set_shader_parameter(&"brush_origin", b.transform.origin)
		# (surface id by look, not by brush: neighbouring brushes drawn alike - a roof built
		# from several blocks - are one surface to the pixel stage, no outline between them)
		var look_key := [spec.image, spec.color, spec.pattern, spec.cap] if spec else ["plain"]
		var code := float(absi(hash(look_key)) % 7)
		mat.set_shader_parameter(&"brush_id", code)
		mat.shader = shader_variant(_features(spec, tris))
		_add_mesh("Brush%d" % sh[2], tris, mat)
		if data.pixel_grass and spec and (spec.cap or spec.image.begins_with("grass/")):
			_add_grass(tris, spec, code, hi, cap_img, sh[2])
	for i in data.pixel_signs.size():
		_add_sign(data.pixel_signs[i], i)
	if not _water.is_empty():
		var rects: Array[Vector4] = []
		for r in _water_rects:
			if rects.size() < 4:
				rects.append(Vector4(r.position.x + 0.1, r.position.y + 0.1, r.end.x - 0.1, r.end.y - 0.1))
		while rects.size() < 4:
			rects.append(Vector4.ZERO)
		for m in _materials:
			if m.shader == SHADER or _variants.values().has(m.shader):
				m.set_shader_parameter(&"water_line", _water[0][1])
				m.set_shader_parameter(&"water_rects", rects)
				m.set_shader_parameter(&"water_rect_count", mini(_water_rects.size(), 4))
	_publish()
	print("PixelRoom '%s': %d brushes, %d triangles, %d grass tufts, light %dx%d %s, built in %d ms" % [root.name, shapes.size(),
		_all.size() / 3, _grass_count, (light.height as Image).get_width(), (light.height as Image).get_height(),
		"stored" if stored.get("key", -1) == key else "baked", Time.get_ticks_msec() - t0])


## What a bake depends on: a stored bake with the same key is used as it is.
static func bake_key(tris: PackedVector3Array, r: Vector4, sun: Vector3, data: LevelData) -> int:
	return hash([BAKE_VERSION, tris, r, sun.snapped(Vector3.ONE * 0.001), data.pixel_shadow_blur, data.pixel_shadow_expand, data.pixel_ao])


## The floor maps and the upright faces' grid (a dictionary of Images, storable).
func _bake(tris: PackedVector3Array, r: Vector4, sun: Vector3, data: LevelData) -> Dictionary:
	var baker = load("res://game/world/pixel/PixelLightBaker.cs").new()
	var out: Dictionary = baker.Bake(tris, r, CELL, sun, data.pixel_shadow_blur, data.pixel_shadow_expand, 1.6, data.pixel_ao)
	var lo := INF
	var hi := -INF
	for v in tris:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	var gmin := Vector3(r.x, lo - WALL_CELL, r.y)
	var dims := Vector3i(int(ceil(r.z / WALL_CELL)), int(ceil((hi - lo) / WALL_CELL)) + 3, int(ceil(r.w / WALL_CELL)))
	out["wall"] = baker.BakeWallGrid(tris, gmin, WALL_CELL, dims, sun, data.pixel_shadow_blur, data.pixel_shadow_expand)
	out["grid_min"] = Vector4(gmin.x, gmin.y, gmin.z, WALL_CELL)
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
	for m in _materials:
		_set_light(m)


## The shader with these defines (PX_*: the features a brush uses), compiled once.
static func shader_variant(defines: PackedStringArray) -> Shader:
	var key := ",".join(defines)
	if not _variants.has(key):
		var sh := Shader.new()
		var head := "".join(Array(defines).map(func(d): return "#define %s\n" % d))
		sh.code = SHADER.code.replace("shader_type spatial;", "shader_type spatial;\n" + head)
		_variants[key] = sh
	return _variants[key]


## The features a brush's material needs (its look, the water and moss near it).
func _features(spec: PixelSurface, tris: PackedVector3Array) -> PackedStringArray:
	var out := PackedStringArray()
	if spec == null or (spec.image == "" and spec.pattern != PixelSurface.Pattern.NONE):
		out.append("PX_PATTERN")
	if spec and spec.cap:
		out.append("PX_CAP")
	var box := AABB(tris[0], Vector3.ZERO) if not tris.is_empty() else AABB()
	for v in tris:
		box = box.expand(v)
	var moss := spec != null and spec.moss > 0.0
	for sp in root.data.pixel_moss_spots:
		if box.grow(sp.w).has_point(Vector3(sp.x, sp.y, sp.z)):
			moss = true
	if moss:
		out.append("PX_MOSS")
	if not _water_rects.is_empty():
		var r2 := Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))
		for wr in _water_rects:
			if wr.grow(1.2).intersects(r2, true):
				out.append("PX_WATERSIDE")
				break
	if _wall_tex:
		out.append("PX_WALLGRID")
	return out


func _material(spec: PixelSurface, lo: float, hi: float, cap_img: Texture2D, moss_img: Texture2D) -> ShaderMaterial:
	var data := root.data
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	var img := PixelSurface.load_image(spec.image) if spec else null
	mat.set_shader_parameter(&"use_tex", img != null)
	if img:
		mat.set_shader_parameter(&"pix_tex", img)
		mat.set_shader_parameter(&"tint", spec.color)
	mat.set_shader_parameter(&"base", spec.color if spec and not img else PLAIN)
	mat.set_shader_parameter(&"pattern", int(spec.pattern) if spec else 0)
	mat.set_shader_parameter(&"moss", spec.moss if spec else 0.0)
	mat.set_shader_parameter(&"cap", 1.0 if spec and spec.cap else 0.0)
	var lift := data.pixel_cap_lift
	mat.set_shader_parameter(&"cap_top_tint", Vector3(lift * 1.0, lift * 0.98, lift * 0.9))
	if moss_img:
		mat.set_shader_parameter(&"moss_tex", moss_img)
		mat.set_shader_parameter(&"use_moss_tex", true)
	if cap_img:
		mat.set_shader_parameter(&"cap_tex", cap_img)
		mat.set_shader_parameter(&"use_cap_tex", true)
	mat.set_shader_parameter(&"base_y", lo)
	mat.set_shader_parameter(&"top_y", hi)
	var px = _pixel_art()
	mat.set_shader_parameter(&"resolve", float(px.resolve) if px else 2.0)
	mat.set_shader_parameter(&"blur_radius", data.pixel_shadow_blur)
	mat.set_shader_parameter(&"shadow_expand", data.pixel_shadow_expand)
	mat.set_shader_parameter(&"shadow_alpha", data.pixel_shadow_strength)
	mat.set_shader_parameter(&"ao_strength", data.pixel_ao)
	var spots := data.pixel_moss_spots
	var arr: Array[Vector4] = []
	for i in mini(spots.size(), 32):
		arr.append(spots[i])
	while arr.size() < 32:
		arr.append(Vector4.ZERO)
	mat.set_shader_parameter(&"moss_spots", arr)
	mat.set_shader_parameter(&"moss_spot_count", mini(spots.size(), 32))
	_materials.append(mat)
	_set_light(mat)
	return mat


## The room's maps and sun on a material (after each bake).
func _set_light(mat: ShaderMaterial) -> void:
	if _wall_tex:
		mat.set_shader_parameter(&"wall_light", _wall_tex)
		mat.set_shader_parameter(&"wall_grid_min", _grid_min)
		mat.set_shader_parameter(&"wall_grid_dims", _grid_dims)
	mat.set_shader_parameter(&"room_height", _height_tex)
	mat.set_shader_parameter(&"room_light", _light_tex)
	mat.set_shader_parameter(&"room_rect", rect)
	mat.set_shader_parameter(&"sun", _sun)


func _add_mesh(n: String, tris: PackedVector3Array, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for v in tris:
		st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = ROOM_LAYER | (REFLECT_LAYER if _near_water(tris) else 0)
	add_child(mi)
	return mi


## Grass tufts over the brush's grass faces: its upward faces (a grass image: all of them;
## a cap: those of the top) - scattered by area at pixel_grass_density, none where something
## stands on them (the room's height map is higher there). One MultiMesh per brush.
func _add_grass(tris: PackedVector3Array, spec: PixelSurface, code: float, top: float, cap_img: Texture2D, index: int) -> void:
	var data := root.data
	var img: Texture2D = cap_img if spec.cap else PixelSurface.load_image(spec.image)
	if img == null:
		return
	var hm: Image = light.height
	var w := hm.get_width()
	var h := hm.get_height()
	var rng := RandomNumberGenerator.new()
	rng.seed = index * 7919 + 17
	var roots: Array[Vector3] = []
	var lifted: Array[bool] = []
	var normals: Array[Vector3] = []
	var kinds: Array[int] = []  # 0 open lawn (sprigs), 1 against something (blades), 2 a rim (leafy clumps)
	for t in range(0, tris.size() - 2, 3):
		var a := tris[t]
		var b := tris[t + 1]
		var c := tris[t + 2]
		var n := (b - a).cross(c - a)
		var area := n.length() * 0.5
		if area < 1e-6:
			continue
		n = n.normalized()
		if absf(n.y) < 0.55:
			continue  # (sides: no grass)
		var on_top := absf(maxf(a.y, maxf(b.y, c.y)) - top) < 0.05
		if spec.cap and not spec.image.begins_with("grass/") and not on_top:
			continue
		# (placed by context below: the area's candidates, most dropped on the open lawn)
		var count := int(area * data.pixel_grass_density * 4.0 + rng.randf())
		for k in count:
			var u := rng.randf()
			var v := rng.randf()
			if u + v > 1.0:
				u = 1.0 - u
				v = 1.0 - v
			var p := a + (b - a) * u + (c - a) * v
			var cx := int((p.x - rect.x) / CELL)
			var cz := int((p.z - rect.y) / CELL)
			if cx < 0 or cz < 0 or cx >= w or cz >= h:
				continue
			var m := hm.get_pixel(cx, cz)
			if m.r > p.y + 0.05 and absf(m.g - p.y) > 0.05:
				continue  # (covered: a wall, a block stands here)
			# where grass gathers: against something standing (a wall, a rock, a step up) or
			# along a drop-off (a rim) - within ~0.6 m; the open lawn keeps the odd sprig
			if _in_water(p) or _on_shore(p):
				continue
			if _near_drop(hm, cx, cz, p.y, 2):
				continue  # (a front rim: the rows pulled into the ground would hang over the face)
			var aff := _grass_affinity(hm, cx, cz, p.y)
			if rng.randf() > aff.x:
				continue
			# (mostly blades; a leafy clump now and then where a rim leaves it room - one at the
			# very edge hung over it and floated)
			var kind := int(aff.y)
			if kind == 2 and (aff.z < 0.4 or rng.randf() > 0.25):
				kind = 1
			roots.append(p)
			kinds.append(kind)
			normals.append(n if n.y > 0.0 else -n)
			lifted.append(spec.cap and on_top)
	if roots.is_empty():
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	quad.center_offset = Vector3(0, 0.5, 0)
	# (a 1 x 1 card, 0..1 UVs; the shader sizes and turns it per blade)
	var arr := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for vtx in [[Vector2(0, 0), Vector3(0, 0, 0)], [Vector2(1, 0), Vector3(1, 0, 0)], [Vector2(1, 1), Vector3(1, 1, 0)],
			[Vector2(0, 0), Vector3(0, 0, 0)], [Vector2(1, 1), Vector3(1, 1, 0)], [Vector2(0, 1), Vector3(0, 1, 0)]]:
		st.set_uv(vtx[0])
		st.add_vertex(vtx[1])
	arr = st.commit()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = arr
	mm.instance_count = roots.size()
	for i in roots.size():
		# (the terrain normal as the instance's up: the tuft is lit as the ground it grows on)
		var up := normals[i]
		var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
		mm.set_instance_transform(i, Transform3D(Basis(side, up, side.cross(up)), roots[i]))
		# (cells: 0-3 blades, 4-7 leafy clumps, 8-11 sprigs in their own colour)
		var cell := (rng.randi_range(0, 3) + (8 if kinds[i] == 0 else (4 if kinds[i] == 2 else 0)))
		mm.set_instance_custom_data(i, Color(0.0, 1.0 if kinds[i] == 0 else 0.0, 1.0 if lifted[i] else 0.0, float(cell)))
	var mat := ShaderMaterial.new()
	mat.shader = GRASS_SHADER
	mat.set_shader_parameter(&"ground_tex", img)
	mat.set_shader_parameter(&"ground_tint", spec.color if not spec.cap else Color.WHITE)
	var lift := data.pixel_cap_lift
	mat.set_shader_parameter(&"top_tint", Vector3(lift, lift * 0.98, lift * 0.9))
	mat.set_shader_parameter(&"brush_id", code)
	mat.set_shader_parameter(&"tuft_sheet", TUFTS)
	mat.set_shader_parameter(&"wind", Vector4(0.7, 0.4, 0.35, data.pixel_grass_sway))
	_materials.append(mat)
	_set_light(mat)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Grass%d" % index
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.layers = GRASS_LAYER
	add_child(mmi)
	_grass_count += roots.size()


## Ground just above the water near a pond (the mud / dirt band): no grass.
func _on_shore(p: Vector3) -> bool:
	if _water.is_empty():
		return false
	var wy: float = _water[0][1]
	if p.y > wy + 0.07:
		return false
	var q := Vector2(p.x, p.z)
	for r in _water_rects:
		if r.grow(1.0).has_point(q):
			return true
	return false


func _in_water(p: Vector3) -> bool:
	var q := Vector2(p.x, p.z)
	for r in _water_rects:
		if r.has_point(q):
			for i in range(0, _water_tris.size() - 2, 3):
				if Geometry2D.point_is_inside_triangle(q, _water_tris[i], _water_tris[i + 1], _water_tris[i + 2]):
					return true
	return false


## A water brush: its top faces the water surface (pixel_water.gdshader, on WATER_LAYER), its
## sides drawn as banks; the reflection camera set up for the water's height.
func _add_water(tris: PackedVector3Array, spec: PixelSurface, top: float, index: int, cap_img: Texture2D, moss_img: Texture2D, lo: float) -> void:
	var surf := PackedVector3Array()
	var sides := PackedVector3Array()
	for t in range(0, tris.size() - 2, 3):
		var n := (tris[t + 1] - tris[t]).cross(tris[t + 2] - tris[t])
		var is_top := absf(n.normalized().y) > 0.9 and absf(tris[t].y - top) < 0.005 \
			and absf(tris[t + 1].y - top) < 0.005 and absf(tris[t + 2].y - top) < 0.005
		if is_top:
			surf.append_array([tris[t], tris[t + 1], tris[t + 2]])
		elif absf(n.normalized().y) < 0.9:
			sides.append_array([tris[t], tris[t + 1], tris[t + 2]])  # (the bottom: never seen)
	if OS.get_environment("WATER_INFO") != "":
		var ys := {}
		for v in tris:
			ys[snappedf(v.y, 0.001)] = true
		print("WATER brush %d: %d tris, top %.4f, surface %d, sides %d, ys %s" % [index, tris.size() / 3, top, surf.size() / 3, sides.size() / 3, ys.keys()])
	if not sides.is_empty():
		var bank := PixelSurface.new()
		bank.image = "rock/stone_blocks_granite"
		var bm := _material(bank, lo, top, cap_img, moss_img)
		bm.set_shader_parameter(&"brush_id", 5.0)
		_add_mesh("Bank%d" % index, sides, bm)
	if surf.is_empty():
		return
	var mat := ShaderMaterial.new()
	mat.shader = WATER_SHADER
	if spec.color != Color.WHITE:
		mat.set_shader_parameter(&"water_color", spec.color)
	mat.set_shader_parameter(&"water_y", top)
	if OS.get_environment("WATER_DEBUG") != "":
		mat.set_shader_parameter(&"reflect_strength", 1.0)
		mat.set_shader_parameter(&"wobble", 0.0)
		mat.set_shader_parameter(&"glints", 0.0)
		mat.set_shader_parameter(&"reflect_tint", Color.WHITE)
	var px = _pixel_art()
	mat.set_shader_parameter(&"resolve", float(px.resolve) if px else 2.0)
	_materials.append(mat)
	_set_light(mat)
	var mi := _add_mesh("Water%d" % index, surf, mat)
	mi.layers = WATER_LAYER
	_water.append([mat, top])


## The mirrored camera for the first water height: a SubViewport at the game's resolution
## sharing the world, its camera the main one reflected across the water plane, clipped to
## what stands above it, water layer left out. Updated every frame (_process).
func _update_reflection() -> void:
	if _water.is_empty() or Engine.is_editor_hint():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var h: float = _water[0][1] + root.global_position.y
	if _refl_vp == null:
		_refl_vp = SubViewport.new()
		_refl_vp.name = "Reflection"
		_refl_vp.transparent_bg = true
		_refl_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_refl_vp.msaa_3d = Viewport.MSAA_DISABLED
		_refl_cam = Camera3D.new()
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
	var xf := cam.global_transform
	var m := func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, v.z)
	var o: Vector3 = xf.origin
	o.y = 2.0 * h - o.y
	var z: Vector3 = m.call(xf.basis.z)
	var y: Vector3 = m.call(xf.basis.y)
	var x := y.cross(z)
	_refl_cam.global_transform = Transform3D(Basis(x, y, z).orthonormalized(), o)
	_refl_cam.projection = cam.projection
	_refl_cam.size = cam.size
	_refl_cam.near = cam.near
	_refl_cam.far = cam.far
	_refl_cam.keep_aspect = cam.keep_aspect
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
		mat.set_shader_parameter(&"has_reflection", true)


## Within reach of the water (its reflection can show it).
func _near_water(tris: PackedVector3Array) -> bool:
	if _reflect_zone.size == Vector2.ZERO or tris.is_empty():
		return false
	var r := Rect2(Vector2(tris[0].x, tris[0].z), Vector2.ZERO)
	for v in tris:
		r = r.expand(Vector2(v.x, v.z))
	return _reflect_zone.intersects(r, true)


## Faces at the brush's lowest level lying flat (its underside): dropped.
static func _drop_down_faces(tris: PackedVector3Array) -> PackedVector3Array:
	var lo := INF
	for v in tris:
		lo = minf(lo, v.y)
	var out := PackedVector3Array()
	for t in range(0, tris.size() - 2, 3):
		var n := (tris[t + 1] - tris[t]).cross(tris[t + 2] - tris[t])
		if n.length_squared() > 1e-12 and absf(n.normalized().y) > 0.9 \
				and absf(tris[t].y - lo) < 0.01 and absf(tris[t + 1].y - lo) < 0.01 and absf(tris[t + 2].y - lo) < 0.01:
			continue
		out.append_array([tris[t], tris[t + 1], tris[t + 2]])
	return out


## A sculptable grid's flat cells merged: axis-aligned cells (two triangles) lying flat at one
## height join their flat neighbours at that height in greedy rectangles; sloped cells stay.
static func _merge_flat(tris: PackedVector3Array) -> PackedVector3Array:
	var size := INF
	var origin := Vector2(INF, INF)
	for t in range(0, tris.size() - 2, 3):
		var mn := Vector2(minf(tris[t].x, minf(tris[t + 1].x, tris[t + 2].x)), minf(tris[t].z, minf(tris[t + 1].z, tris[t + 2].z)))
		var mx := Vector2(maxf(tris[t].x, maxf(tris[t + 1].x, tris[t + 2].x)), maxf(tris[t].z, maxf(tris[t + 1].z, tris[t + 2].z)))
		size = minf(size, maxf(mx.x - mn.x, mx.y - mn.y))
		origin = Vector2(minf(origin.x, mn.x), minf(origin.y, mn.y))
	if size == INF or size < 1e-4:
		return tris
	var cells := {}  # cell -> [y (NAN: not flat), triangle starts]
	for t in range(0, tris.size() - 2, 3):
		var c := (Vector2(tris[t].x + tris[t + 1].x + tris[t + 2].x, tris[t].z + tris[t + 1].z + tris[t + 2].z) / 3.0 - origin) / size
		var k := Vector2i(int(floor(c.x)), int(floor(c.y)))
		var flat := absf(tris[t].y - tris[t + 1].y) < 1e-4 and absf(tris[t].y - tris[t + 2].y) < 1e-4
		if not cells.has(k):
			cells[k] = [tris[t].y if flat else NAN, [t]]
		else:
			var e: Array = cells[k]
			if not flat or is_nan(e[0]) or absf(e[0] - tris[t].y) > 1e-4:
				e[0] = NAN
			e[1].append(t)
	var keep := PackedVector3Array()
	var flat_cells := {}
	for k in cells:
		var e: Array = cells[k]
		if is_nan(e[0]) or e[1].size() != 2:
			for t in e[1]:
				keep.append_array([tris[t], tris[t + 1], tris[t + 2]])
		else:
			flat_cells[k] = e[0]
	# (the grid's own winding, for the merged quads)
	var sample: Array = cells.values()[0][1]
	var t0: int = sample[0]
	var up_n := (tris[t0 + 1] - tris[t0]).cross(tris[t0 + 2] - tris[t0]).y
	var used := {}
	var ks: Array = flat_cells.keys()
	ks.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	for kk in ks:
		var k: Vector2i = kk
		if used.has(k):
			continue
		var y: float = flat_cells[k]
		var w := 1
		while flat_cells.has(k + Vector2i(w, 0)) and not used.has(k + Vector2i(w, 0)) and absf(flat_cells[k + Vector2i(w, 0)] - y) < 1e-4:
			w += 1
		var h := 1
		var grow := true
		while grow:
			for i in w:
				var q: Vector2i = k + Vector2i(i, h)
				if not flat_cells.has(q) or used.has(q) or absf(flat_cells[q] - y) > 1e-4:
					grow = false
					break
			if grow:
				h += 1
		for j in h:
			for i in w:
				used[k + Vector2i(i, j)] = true
		var x0 := origin.x + k.x * size
		var z0 := origin.y + k.y * size
		var a := Vector3(x0, y, z0)
		var b := Vector3(x0 + w * size, y, z0)
		var c2 := Vector3(x0 + w * size, y, z0 + h * size)
		var d := Vector3(x0, y, z0 + h * size)
		# (a-b-c's normal y is negative; match the grid's own winding)
		if up_n > 0.0:
			keep.append_array([a, c2, b, a, d, c2])
		else:
			keep.append_array([a, b, c2, a, c2, d])
	return keep


## A drop within `r` cells (no surface at height y there, or a different level).
static func _near_drop(hm: Image, cx: int, cz: int, y: float, r: int) -> bool:
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := cx + dx
			var z := cz + dz
			if x < 0 or z < 0 or x >= hm.get_width() or z >= hm.get_height():
				return true
			var m := hm.get_pixel(x, z)
			if absf(m.g - y) > 0.12 and absf(m.r - y) > 0.12:
				return true
	return false


## Where grass gathers, at a cell of the height map at floor height y: (chance, kind). Near
## something standing higher (a wall, a block, a rock, a step up) - blades (kind 1); near a
## drop-off (a rim with nothing under it at this height, the room's edge) - leafy clumps
## (kind 2); within ~0.6 m, falling off further out. The open lawn: the odd sprig (kind 0).
static func _grass_affinity(hm: Image, cx: int, cz: int, y: float) -> Vector3:
	var w := hm.get_width()
	var h := hm.get_height()
	var best := 99.0
	var kind := 0
	const R := 8  # (cells: 8 / 12 m)
	for dz in range(-R, R + 1, 2):
		for dx in range(-R, R + 1, 2):
			var x := cx + dx
			var z := cz + dz
			var d := sqrt(float(dx * dx + dz * dz))
			if d > R or d >= best:
				continue
			if x < 0 or z < 0 or x >= w or z >= h:
				best = d  # (the room's own edge)
				kind = 2
				continue
			var m := hm.get_pixel(x, z)
			var top := m.r if m.r < y + 0.05 or absf(m.g - y) > 0.05 else m.g
			if m.r < -9.0 or top < y - 0.3:
				best = d
				kind = 2
			elif m.r > y + 0.3 and absf(m.g - y) > 0.05:
				best = d
				kind = 1
	if best > R:
		return Vector3(0.03, 0.0, 99.0)
	# (z: the distance in metres to whatever it gathers against)
	return Vector3(lerpf(1.0, 0.15, best / R), float(kind), best * CELL)


## A sign: a card the image's size (texel_size per pixel), a hair off the wall, the image
## placed once from its bottom-left corner.
func _add_sign(sign: PixelSign, i: int) -> void:
	if sign == null or sign.image == null:
		return
	var w := sign.image.get_width() * sign.texel_size
	var h := sign.image.get_height() * sign.texel_size
	var xf := sign.transform
	xf.origin += xf.basis.z.normalized() * 0.01
	var a := xf * Vector3(-w * 0.5, 0, 0)
	var b := xf * Vector3(w * 0.5, 0, 0)
	var c := xf * Vector3(w * 0.5, h, 0)
	var d := xf * Vector3(-w * 0.5, h, 0)
	var spec := PixelSurface.new()
	var mat := _material(spec, a.y, c.y, null, null)
	mat.shader = shader_variant(PackedStringArray(["PX_SIGN"] + (["PX_WALLGRID"] if _wall_tex else [])))
	mat.set_shader_parameter(&"pix_tex", sign.image)
	mat.set_shader_parameter(&"sign_card", true)
	mat.set_shader_parameter(&"texel", sign.texel_size)
	mat.set_shader_parameter(&"soft", 0.0)
	mat.set_shader_parameter(&"edge_light", 0.0)
	mat.set_shader_parameter(&"moss_spot_count", 0)
	# (the shader's wall projection: u along (-n.z, 0, n.x), v up; the card's corner a in it)
	var n := xf.basis.z.normalized()
	var t := Vector3(-n.z, 0.0, n.x).normalized()
	var u0 := minf(a.dot(t), b.dot(t))
	mat.set_shader_parameter(&"tex_origin", Vector2(floor(u0 / sign.texel_size + 0.013), floor(a.y / sign.texel_size + 0.013)))
	mat.set_shader_parameter(&"brush_id", 6.0)
	_add_mesh("Sign%d" % i, PackedVector3Array([a, c, b, a, d, c]), mat)


func _hide_level_meshes(hide: bool) -> void:
	for mi in root.get("_baked_meshes"):
		(mi as MeshInstance3D).visible = not hide
	for n in root.get("_grass_nodes"):
		(n as Node3D).visible = not hide
	var decals = root.get("_decal_node")
	if decals:
		(decals as Node3D).visible = not hide
	if Engine.is_editor_hint():
		# (the editor's per-brush meshes: the room's preview draws instead)
		for mi in (root.get("_instances") as Dictionary).values():
			if is_instance_valid(mi):
				(mi as Node3D).visible = not hide


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		_exit_shafts()
	if root and is_instance_valid(root):
		_hide_level_meshes(false)
	if _baking >= 0:
		WorkerThreadPool.wait_for_task_completion(_baking)
		_baking = -1


func _process(delta: float) -> void:
	if root == null or root.data == null:
		return
	_clock += delta
	if not Engine.is_editor_hint():
		_update_casters()
		_update_shafts()
		_update_reflection()
	if root.data.pixel_sun_follows_time and not _all.is_empty():
		_follow_sun()


## Light shafts on the screen layer: along the sun's direction on screen.
func _update_shafts() -> void:
	var rs := get_tree().root.get_node_or_null(^"RenderScale")
	var cam := get_viewport().get_camera_3d()
	if rs == null or cam == null:
		return
	var v := cam.global_basis.inverse() * (-_sun if _sun != Vector3.ZERO else -root.data.pixel_sun)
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
	# (no sun shafts through rain cloud)
	rs.set(&"screen_shafts", Vector4(root.data.pixel_light_shafts * (1.0 - clampf(rain * 1.5, 0.0, 1.0)), ang, t, 1.0))
	rs.set(&"screen_rain", Vector4(rain, -0.18 - wind * 0.2, t, 0.0))
	for w in _water:
		(w[0] as ShaderMaterial).set_shader_parameter(&"rain", rain)


func _exit_shafts() -> void:
	var rs := get_tree().root.get_node_or_null(^"RenderScale") if is_inside_tree() else null
	if rs:
		rs.set(&"screen_shafts", Vector4.ZERO)
		rs.set(&"screen_rain", Vector4.ZERO)


## Up to 4 actors nearest the camera: blobs on the floors (n64_pixel_caster0..3).
func _update_casters() -> void:
	var on := root.data.pixel_actor_shadows
	var cam := get_viewport().get_camera_3d()
	var list: Array = []
	if on and cam:
		for a in get_tree().get_nodes_in_group(&"actors"):
			var n := a as Node3D
			if n and n.is_visible_in_tree():
				list.append(n)
		list.sort_custom(func(x, y): return x.global_position.distance_squared_to(cam.global_position) < y.global_position.distance_squared_to(cam.global_position))
	for i in 4:
		var v := Vector4.ZERO
		if i < list.size():
			var p: Vector3 = (list[i] as Node3D).global_position
			v = Vector4(p.x, p.y, p.z, 0.35)
		_set_global(StringName("n64_pixel_caster%d" % i), RenderingServer.GLOBAL_VAR_TYPE_VEC4, v)


## The sun to bake for. Following the time of day: LevelData.pixel_sun's direction swung
## round over the day (±70 degrees from 6:00 to 18:00), lower in the morning and evening
## (never under 20 degrees) - the scene's own sun stays at noon in pixel art (the stage tints
## the hour), so it can't be read back. Fixed: pixel_sun.
func _sun_now() -> Vector3:
	var base := root.data.pixel_sun.normalized()
	if not root.data.pixel_sun_follows_time:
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
	var tris := _all
	var r := rect
	var data := root.data
	_baking = WorkerThreadPool.add_task(func(): _bake_result = _bake(tris, r, s, data))


## The brush's triangles in the LevelRoot's space, front faces Godot's way round; rough
## brushes subdivided and displaced.
func _brush_triangles(b: LevelBrush, roughen := true) -> PackedVector3Array:
	var src := b.get_triangle_positions()
	var out := PackedVector3Array()
	for t in range(0, src.size() - 2, 3):
		# (the brush's winding is the other way round from Godot's front faces; corners on a
		# 1/1024 m grid - exact in floats - so edges two brushes share are bit-identical and
		# rasterise without hairline cracks between them)
		for k in [0, 2, 1]:
			out.append(((b.transform * src[t + k]) * 1024.0).round() / 1024.0)
	var rough := b.pixel.rough if b.pixel else 0.0
	return _roughen(out, rough, b.pixel.chip) if roughen and rough > 0.0 else out


## Drops every triangle wholly pressed against another brush's triangle facing the other
## way (two blocks touching: both faces hidden). Faces bucketed by plane, so only faces on
## the same plane (opposite normals) are compared.
static func _drop_touching(shapes: Array) -> void:
	var faces: Array = []  # [shape index, a, b, c, normal]
	var buckets := {}  # plane key -> [face indices]
	for si in shapes.size():
		var t: PackedVector3Array = shapes[si][0]
		for i in range(0, t.size() - 2, 3):
			var n := (t[i + 1] - t[i]).cross(t[i + 2] - t[i])
			if n.length_squared() > 1e-12:
				n = n.normalized()
				var fi := faces.size()
				faces.append([si, t[i], t[i + 1], t[i + 2], n])
				var key := _plane_key(n, n.dot(t[i]))
				if not buckets.has(key):
					buckets[key] = []
				buckets[key].append(fi)
	var keep := {}
	for f in faces:
		var c: Vector3 = (f[1] + f[2] + f[3]) / 3.0
		var n: Vector3 = f[4]
		var hidden := false
		for gi in buckets.get(_plane_key(-n, -n.dot(f[1])), []):
			var g: Array = faces[gi]
			if g[0] == f[0] or n.dot(g[4]) > -0.999 or absf((c - g[1]).dot(g[4])) > 0.01:
				continue
			# (all of it covered: corners and centre inside the other face)
			if _in_triangle(c, g[1], g[2], g[3], g[4]) and _in_triangle(f[1], g[1], g[2], g[3], g[4]) \
					and _in_triangle(f[2], g[1], g[2], g[3], g[4]) and _in_triangle(f[3], g[1], g[2], g[3], g[4]):
				hidden = true
				break
		if not hidden:
			# (packed arrays are values: take it out, add, put it back)
			var arr: PackedVector3Array = keep.get(f[0], PackedVector3Array())
			arr.append_array([f[1], f[2], f[3]])
			keep[f[0]] = arr
	for si in shapes.size():
		shapes[si][0] = keep.get(si, PackedVector3Array())


static func _plane_key(n: Vector3, d: float) -> Vector4i:
	return Vector4i(roundi(n.x * 50.0), roundi(n.y * 50.0), roundi(n.z * 50.0), roundi(d * 50.0))


static func _in_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> bool:
	const E := -1e-4
	return (b - a).cross(p - a).dot(n) >= E and (c - b).cross(p - b).dot(n) >= E and (a - c).cross(p - c).dot(n) >= E


## Triangles split 1 -> 4 (at their edge midpoints) the same number of times across the
## brush until its longest edge is under ROUGH_EDGE - neighbours split their shared edge at
## the same points, so no cracks - then every vertex pushed by 3D noise of its position
## (shared vertices move alike); the base and the top only move sideways (their heights
## stay: flat tops with ragged edges, nothing pokes through what sits on them). `chip`: the
## top's rim (top vertices also on a side face) pushed down by noise - broken edges.
static func _roughen(tris: PackedVector3Array, amount: float, chip := 0.0) -> PackedVector3Array:
	var lo := INF
	var hi := -INF
	var longest := 0.0
	for t in range(0, tris.size() - 2, 3):
		longest = maxf(longest, maxf(tris[t].distance_to(tris[t + 1]), maxf(tris[t + 1].distance_to(tris[t + 2]), tris[t + 2].distance_to(tris[t]))))
	for v in tris:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	# (how fine: real roughness (>= 5 cm) down to ROUGH_EDGE within ~16k triangles a brush;
	# a hint of it (chipped rims on a plain wall) 3 halvings at most)
	var needed := int(ceil(log(maxf(longest / ROUGH_EDGE, 1.0)) / log(2.0)))
	var budget := int(floor(log(3000.0 / maxf(tris.size() / 3.0, 1.0)) / log(4.0)))
	var levels := clampi(mini(needed, budget if amount >= 0.05 else 3), 0, 6)
	var cur := tris
	for l in levels:
		var nxt := PackedVector3Array()
		for t in range(0, cur.size() - 2, 3):
			var a := cur[t]
			var b := cur[t + 1]
			var c := cur[t + 2]
			var ab := (a + b) * 0.5
			var bc := (b + c) * 0.5
			var ca := (c + a) * 0.5
			nxt.append_array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca])
		cur = nxt
	# the top's rim: top-height vertices of side (not facing up) triangles
	var rim := {}
	if chip > 0.0:
		for t in range(0, cur.size() - 2, 3):
			var nrm := (cur[t + 1] - cur[t]).cross(cur[t + 2] - cur[t]).normalized()
			if absf(nrm.y) < 0.7:  # (either winding: side faces only)
				for k in 3:
					if absf(cur[t + k].y - hi) < 0.001:
						rim[cur[t + k]] = true
	var noise := FastNoiseLite.new()
	noise.frequency = 1.6
	var chips := FastNoiseLite.new()
	chips.frequency = 2.3
	chips.seed = 7
	for i in cur.size():
		var p := cur[i]
		var d := Vector3(noise.get_noise_3dv(p), noise.get_noise_3dv(p + Vector3(31, 7, 13)), noise.get_noise_3dv(p + Vector3(5, 41, 23)))
		var q := p
		if absf(p.y - lo) < 0.001 or absf(p.y - hi) < 0.001:
			d.y = 0.0  # (base and top keep their heights: flat tops, ragged edges)
		q += d * amount * 2.0
		if rim.has(p):
			q.y -= maxf(chips.get_noise_3dv(p) * 1.6 + 0.35, 0.0) * chip  # (broken rim: chips down)
		cur[i] = q
	return cur


## The room's light for others (actors): global shader parameters.
func _publish() -> void:
	_set_global(&"n64_pixel_room_light", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, _light_tex)
	_set_global(&"n64_pixel_room_height", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, _height_tex)
	var xf := root.global_transform
	_set_global(&"n64_pixel_room_rect", RenderingServer.GLOBAL_VAR_TYPE_VEC4,
		Vector4(rect.x + xf.origin.x, rect.y + xf.origin.z, rect.z, rect.w))
	var pal := root.data.pixel_palette
	var px = _pixel_art()
	if px:
		# (the look this room is made for: no lightness bands over its tones, its own outline
		# strength, no face relight over its own light)
		px.bands = 0
		px.outline = root.data.pixel_outline
		px.facet = 0.0
		if pal:
			ProjectSettings.set_setting("n64/pixel_art/use_palette", true)
			px.palette = pal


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
