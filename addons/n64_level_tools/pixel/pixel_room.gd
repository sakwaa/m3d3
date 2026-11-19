@tool
class_name PixelRoom
extends PixelRoomView
## Builds a level as a pixel-art room (LevelData.pixel_mode; editor-only - it reads the
## level's brushes): LevelRoot adds one (in game from the editor, and in the editor as a
## live preview). Each brush becomes a mesh with pixel_surface.gdshader (a variant for its
## features) set from its PixelSurface (image or pattern, tint, moss, grass cap; rough faces
## subdivided and pushed by noise, top rims chipped), the level's own meshes are hidden (its
## collision stays), and the room's light is baked (PixelLightBaker) or taken from the bake
## the build stored. Signs are cut-out cards; painted moss spots go to every surface; grass
## tufts and water with reflections. Runtime behaviour: PixelRoomView (shipped); the export
## turns a built room into one (to_view()).

const GRASS_SHADER := preload("res://addons/n64_runtime/shaders/pixel_grass.gdshader")
const TUFTS := preload("res://game/pixel/grass/tufts.png")
## Rough faces: the longest edge before a triangle is split.
const ROUGH_EDGE := 0.3
## The plain look for brushes without a PixelSurface.
const PLAIN := Color(0.62, 0.6, 0.56)
var root: LevelRoot
## Bump when the bake's output changes (a stored bake with another version is redone).
const BAKE_VERSION := 4
var _grass_count := 0
var _patch_noise: FastNoiseLite
var _water_tris := PackedVector2Array()  # water tops, from above (no grass inside)
var _reflect_zone := Rect2()  # water footprints grown by how far a reflection can come from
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
	cfg = {sun = data.pixel_sun, follows = data.pixel_sun_follows_time, shafts = data.pixel_light_shafts,
		actor_shadows = data.pixel_actor_shadows, palette = data.pixel_palette, outline = data.pixel_outline,
		blur = data.pixel_shadow_blur, expand = data.pixel_shadow_expand, ao = data.pixel_ao}
	_hide_level_meshes(true)
	var t0 := Time.get_ticks_msec()
	var shapes: Array = []  # [world triangles (root space), brush, index]
	_all = PackedVector3Array()
	for i in data.brushes.size():
		var b: LevelBrush = data.brushes[i]
		if b == null or b.vertices.is_empty() or b.bake_mode == LevelBrush.BakeMode.COLLISION_ONLY \
				or b.prop != null or b.rope_style != null or root.is_brush_hidden(b):
			continue
		if b.pixel and b.pixel.tree:
			var parts := _tree_parts(b, i)
			shapes.append([parts[0], b, i, parts[2]])
			shapes.append([parts[1], b, i, parts[3]])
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
		var rough := b.pixel.rough if b.pixel and sh.size() < 4 else 0.0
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
		light = _bake(_all, rect, _sun)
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
		var spec: PixelSurface = sh[3] if sh.size() > 3 else b.pixel
		var lo := INF
		var hi := -INF
		for v in tris:
			lo = minf(lo, v.y)
			hi = maxf(hi, v.y)
		if spec and spec.water:
			_add_water(tris, spec, hi, sh[2], cap_img, moss_img, lo)
			continue
		var mat := _material(spec, lo, hi, cap_img, moss_img)
		if spec and spec.tree:
			# (leaves: no wall soft factors; their own light steps in the shader)
			mat.set_shader_parameter(&"soft", 0.0)
			mat.set_shader_parameter(&"edge_light", 0.0)
			mat.set_shader_parameter(&"base", Color(0.36, 0.55, 0.22) * spec.color)
			mat.set_shader_parameter(&"use_tex", false)
		mat.set_shader_parameter(&"brush_inv", b.transform.basis.orthonormalized().inverse())
		mat.set_shader_parameter(&"brush_origin", b.transform.origin)
		# (surface id by look, not by brush: neighbouring brushes drawn alike - a roof built
		# from several blocks - are one surface to the pixel stage, no outline between them)
		var look_key := [spec.image, spec.color, spec.pattern, spec.cap] if spec else ["plain"]
		var code := float(absi(hash(look_key)) % 7)
		mat.set_shader_parameter(&"brush_id", code)
		mat.shader = shader_variant(_features(spec, tris))
		_add_mesh(("Leaves%d" if spec and spec.tree else "Brush%d") % sh[2], tris, mat, spec != null and spec.tree)
		var grows := spec and not spec.tree and not spec.water and (spec.cap or spec.image.begins_with("grass/") \
			or (data.pixel_grass_mode == 1 and b.shape == BrushShapes.Shape.GRID))
		if data.pixel_grass and grows:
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


## The features a brush's material needs (its look, the water and moss near it).
func _features(spec: PixelSurface, tris: PackedVector3Array) -> PackedStringArray:
	var out := PackedStringArray()
	if spec == null or (spec.image == "" and spec.pattern != PixelSurface.Pattern.NONE):
		out.append("PX_PATTERN")
	if spec and spec.cap:
		out.append("PX_CAP")
	if spec and spec.tree:
		out.append("PX_LEAVES")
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


func _add_mesh(n: String, tris: PackedVector3Array, mat: Material, smooth := false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0 if smooth else -1)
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
	if _patch_noise == null:
		_patch_noise = FastNoiseLite.new()
		_patch_noise.frequency = 0.12
		_patch_noise.seed = 21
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
			var paint := _grass_paint(p)
			if paint < 0.0:
				continue  # (painted out)
			var aff := _grass_affinity(hm, cx, cz, p.y)
			if data.pixel_grass_mode == 1:
				# patches: big drifts of grass over the open ground, pebbles between
				var pn := _patch_noise.get_noise_2d(p.x, p.z)
				aff = Vector3(0.95, 1.0, 9.0) if pn > 0.05 else (Vector3(0.05, 0.0, 9.0) if pn < -0.1 else Vector3(0.35, 2.0, 9.0))
			if paint > 0.0:
				aff = Vector3(maxf(aff.x, paint), maxf(aff.y, 1.0), aff.z)
			if rng.randf() > aff.x:
				continue
			# (mostly blades; a leafy clump now and then where a rim leaves it room - one at the
			# very edge hung over it and floated)
			var kind := int(aff.y)
			if kind == 2 and data.pixel_grass_mode == 0 and (aff.z < 0.4 or rng.randf() > 0.25):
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
		var own := kinds[i] == 0 or data.pixel_grass_own_colour
		mm.set_instance_custom_data(i, Color(0.0, 1.0 if own else 0.0, 1.0 if lifted[i] else 0.0, float(cell)))
	var mat := ShaderMaterial.new()
	mat.shader = GRASS_SHADER
	mat.set_shader_parameter(&"ground_tex", img)
	mat.set_shader_parameter(&"ground_tint", spec.color if not spec.cap else Color.WHITE)
	var lift := data.pixel_cap_lift
	mat.set_shader_parameter(&"top_tint", Vector3(lift, lift * 0.98, lift * 0.9))
	mat.set_shader_parameter(&"brush_id", code)
	mat.set_shader_parameter(&"tuft_sheet", data.pixel_grass_sheet if data.pixel_grass_sheet else TUFTS)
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
	mi.set_meta(&"water_y", top)
	mi.layers = WATER_LAYER
	_water.append([mat, top])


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


## Painted grass at `p`: > 0 painted in (the chance), < 0 painted out, 0 neither.
func _grass_paint(p: Vector3) -> float:
	var out := 0.0
	for s in root.data.pixel_grass_spots:
		var d := Vector3(s.x, s.y, s.z).distance_to(p)
		if s.w < 0.0 and d < -s.w:
			return -1.0
		if s.w > 0.0 and d < s.w:
			out = maxf(out, 1.0 - smoothstep(s.w * 0.6, s.w, d))
	return out


## A tree from a brush's box: [trunk triangles, canopy triangles, bark look, leaf look]. The
## trunk an 8-sided tapered prism up to 55% of the height (a slight lean by the seed); the
## canopy 7-9 lumpy blobs (spheres pushed by noise) filling the box above, widest a little
## over half way up.
func _tree_parts(b: LevelBrush, index: int) -> Array:
	var box := AABB(b.transform * b.vertices[0], Vector3.ZERO)
	for v in b.vertices:
		box = box.expand(b.transform * v)
	var base := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var h := box.size.y
	var wid := minf(box.size.x, box.size.z)
	var rng := RandomNumberGenerator.new()
	rng.seed = index * 7349 + 11
	# trunk
	var trunk := PackedVector3Array()
	var top_h := h * 0.55
	var r0 := wid * 0.09
	var r1 := r0 * 0.7
	var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * wid * 0.05
	for k in 8:
		var a0 := TAU * k / 8.0
		var a1 := TAU * (k + 1) / 8.0
		var p0 := base + Vector3(cos(a0), 0, sin(a0)) * r0
		var p1 := base + Vector3(cos(a1), 0, sin(a1)) * r0
		var q0 := base + lean + Vector3(cos(a0) * r1, top_h, sin(a0) * r1)
		var q1 := base + lean + Vector3(cos(a1) * r1, top_h, sin(a1) * r1)
		# (Godot's front faces, outward)
		trunk.append_array([p0, q1, p1, p0, q0, q1])
		# (a cap: the trunk's footprint solid in the height map - an open tube left ground
		# inside it, baked fully shadowed and occluded: a dark patch at its foot)
		trunk.append_array([base + lean + Vector3(0, top_h, 0), q1, q0])
	# canopy
	var canopy := PackedVector3Array()
	var c := base + lean + Vector3(0, h * 0.68, 0)
	var noise := FastNoiseLite.new()
	noise.frequency = 1.4
	noise.seed = index
	var blobs := [[c, wid * 0.4]]
	var n := rng.randi_range(8, 11)
	for k in n:
		var a := TAU * k / n + rng.randf_range(-0.3, 0.3)
		var rr := wid * rng.randf_range(0.22, 0.3)
		var off := Vector3(cos(a), rng.randf_range(-0.3, 0.4), sin(a)) * wid * rng.randf_range(0.26, 0.34)
		blobs.append([c + off, rr])
	blobs.append([c + Vector3(0, h * 0.17, 0), wid * 0.3])
	blobs.append([c + Vector3(wid * 0.1, h * 0.24, -wid * 0.08), wid * 0.2])
	var sm := SphereMesh.new()
	sm.radial_segments = 12
	sm.rings = 7
	var arr := sm.get_mesh_arrays()
	var sv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var si: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for bl in blobs:
		var bc: Vector3 = bl[0]
		var br: float = bl[1]
		for t in range(0, si.size() - 2, 3):
			for k in [0, 1, 2]:
				var u: Vector3 = sv[si[t + k]] * 2.0  # (unit sphere: SphereMesh is radius 0.5)
				var p := bc + u * br
				p += u * noise.get_noise_3dv(p) * br * 0.35
				canopy.append(p)
	var bark := PixelSurface.new()
	bark.image = "wood/tree_bark"
	bark.color = b.pixel.bark  # (the bark texture alone is a dark purple-grey: near black in shade)
	var leaves := PixelSurface.new()
	leaves.tree = true
	leaves.color = b.pixel.color
	return [trunk, canopy, bark, leaves]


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



func _exit_tree() -> void:
	super()
	if root and is_instance_valid(root):
		_hide_level_meshes(false)


## Exported (no builder): a plain PixelRoomView with this room's state, its built children
## moved over. The builder itself is freed.
func to_view() -> PixelRoomView:
	var v := PixelRoomView.new()
	v.name = name
	v.transform = transform
	v.cfg = cfg.duplicate()
	v.light = light.duplicate()
	v.rect = rect
	v._all = _all
	v._sun = _sun
	v._water_rects = _water_rects.duplicate()
	for c in get_children():
		if c is SubViewport:
			continue  # (the reflection: made again at run time)
		remove_child(c)
		v.add_child(c)
	return v
