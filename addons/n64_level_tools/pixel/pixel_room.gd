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
## A pixel tree's canopy blob: how far in (share of its surface radius that way) a point must be
## to count as inside it - its faces are flat between vertices (a 12 x 7 sphere's sit up to ~6%
## in) and the noise differs vertex to vertex.
const CANOPY_CHORD := 0.85
## Below this roughness (and chipped: PixelSurface.chip > 0) a look's roughness is its chipped
## top rim only: _chip_rim, not _roughen's split-everything.
const ROUGH_REAL := 0.05
## The plain look for brushes without a PixelSurface.
const PLAIN := Color(0.62, 0.6, 0.56)
var root: LevelRoot
## Bump when the bake's output changes (a stored bake with another version is redone).
const BAKE_VERSION := 4
var _grass_count := 0
var _patch_noise: FastNoiseLite
var _water_tris := PackedVector2Array()  # water tops, from above (no grass inside)
var _water_top := -INF
var _texel := 1.0 / 24.0  # (a texel per game pixel at the zone's view height)
var _fade := Vector2.ZERO  # (the highest water surface: ground above it isn't in the water)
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
	_water_top = -INF
	_refl_vp = null
	_refl_cam = null
	_refl_next = 0.0
	var data := root.data
	_texel = PixelArt.pixel_size(null, _zone())
	cfg = {fx = Vector2(data.pixel_bloom, data.pixel_soften), bevel = data.pixel_bevel, backdrop = data.pixel_backdrop, grade = data.pixel_grade, sun = data.pixel_sun, follows = data.pixel_sun_follows_time, shafts = data.pixel_light_shafts,
		actor_shadows = data.pixel_actor_shadows, palette = data.pixel_palette, outline = data.pixel_outline,
		blur = data.pixel_shadow_blur, expand = data.pixel_shadow_expand, ao = data.pixel_ao,
		underground = data.pixel_underground, underground_boxes = data.pixel_underground_boxes.duplicate(),
		lamps = data.pixel_lamps.duplicate(), lamp_colors = data.pixel_lamp_colors.duplicate()}
	# (town props that give light - street lamps, the kiln - add theirs)
	var lamps: PackedVector4Array = cfg.lamps
	var lamp_cols: PackedColorArray = cfg.lamp_colors
	var ug_boxes: Array = cfg.underground_boxes
	for b in data.brushes:
		if b and b.is_prop() and b.prop.kind == PropSpec.Kind.TOWN_PROP and not root.is_brush_hidden(b):
			for l in TownProp.level_lights(b):
				lamps.append(l[0])
				lamp_cols.append(l[1])
		# (underground boxes placed as props add theirs)
		elif b and b.is_prop() and b.prop.kind == PropSpec.Kind.UNDERGROUND:
			ug_boxes.append(UndergroundZone.level_box(b))
	cfg.underground_boxes = ug_boxes
	cfg.lamps = lamps
	cfg.lamp_colors = lamp_cols
	_hide_level_meshes(true)
	var t0 := Time.get_ticks_msec()
	_build_face_atlas()
	var shapes: Array = []  # [world triangles (root space), brush, index, look?, face paint?]
	_all = PackedVector3Array()
	for i in data.brushes.size():
		var b: LevelBrush = data.brushes[i]
		if b == null or b.vertices.is_empty() or b.bake_mode == LevelBrush.BakeMode.COLLISION_ONLY \
				or b.prop != null or b.rope_style != null or root.is_brush_hidden(b):
			continue
		if b.pixel and b.pixel.terrain:
			# (tile terrain: its faces by kind, each its look; the flooded tiles' water surface)
			var tt: TileTerrain = b.pixel.terrain
			var by_kind := tt.quads()
			for k in by_kind:
				shapes.append([TileTerrain.triangles(by_kind[k], b.transform), b, i, tt.look(k)])
			var wqs := tt.water_quads()
			var wys := wqs.keys()
			wys.sort_custom(func(p, q): return wqs[p].size() > wqs[q].size())  # (the biggest first: it reflects)
			for wy in wys:
				var ws := PixelSurface.new()
				ws.water = true
				if tt.looks.size() > TileTerrain.Kind.WATER and tt.looks[TileTerrain.Kind.WATER]:
					ws.color = tt.looks[TileTerrain.Kind.WATER].color
				shapes.append([TileTerrain.triangles(wqs[wy], b.transform), b, i, ws])
			continue
		if b.pixel and b.pixel.tree:
			var parts := _tree_parts(b, i)
			shapes.append([parts[0], b, i, parts[2]])
			shapes.append([parts[1], b, i, parts[3]])
			continue
		if data.pixel_auto_looks and b.pixel == null:
			# (a converted level: the brush's faces by texture, each its own look)
			for part in _auto_parts(b, i):
				var pt: PackedVector3Array = part[0]
				if b.shape == BrushShapes.Shape.GRID and b.segments > 8 and part[2] == null:
					pt = _merge_flat(pt)
				shapes.append([pt, b, i, part[1], part[2]])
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
		# (the shape's own look: a tile terrain's water comes as a look of its own)
		var wspec: PixelSurface = sh[3] if sh.size() > 3 else wb.pixel
		if wspec and wspec.water and not (sh[0] as PackedVector3Array).is_empty():
			var tr: PackedVector3Array = sh[0]
			var r := Rect2(Vector2(tr[0].x, tr[0].z), Vector2.ZERO)
			for v in tr:
				r = r.expand(Vector2(v.x, v.z))
			_reflect_zone = r if _reflect_zone.size == Vector2.ZERO else _reflect_zone.merge(r)
	if _reflect_zone.size != Vector2.ZERO:
		_reflect_zone = _reflect_zone.grow(6.0)
	# (undersides aren't drawn but the light still needs them: without a roof's or a deck's
	# underside the height map took the eaves for a solid column down to the ground - black
	# walls under every overhang)
	var undersides := PackedVector3Array()
	for sh in shapes:
		# (faces pointing down are never seen from above - the camera's pitch - unless the brush
		# can show in the water's reflection)
		if not _near_water(sh[0]):
			var kept := _drop_down_faces(sh[0])
			if kept.size() != (sh[0] as PackedVector3Array).size():
				undersides.append_array(_down_faces(sh[0]))
			sh[0] = kept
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
	var light_tris := _all.duplicate()
	light_tris.append_array(undersides)
	_light_tris = light_tris
	# the room's maps: the brushes' bounds and a margin
	var box := AABB(_all[0], Vector3.ZERO)
	for v in _all:
		box = box.expand(v)
	# (the base fading into darkness: from its lowest point up pixel_base_fade metres - the
	# room's own, not an underground's under it)
	var low := INF
	for sh in shapes:
		if not _under(sh[1]):
			for v in (sh[0] as PackedVector3Array):
				low = minf(low, v.y)
	if low == INF:
		low = box.position.y
	_fade = Vector2(low, low + data.pixel_base_fade) if data.pixel_base_fade > 0.0 else Vector2.ZERO
	box = box.grow(2.0)
	rect = Vector4(box.position.x, box.position.z, box.size.x, box.size.z)
	_sun = _sun_now()
	var key := bake_key(light_tris, rect, _sun, data)
	var stored: Dictionary = data.get(&"pixel_bake") if data.get(&"pixel_bake") is Dictionary else {}
	if stored.get("key", -1) == key:
		light = stored
	else:
		light = _bake(light_tris, rect, _sun)
		light["key"] = key
		if Engine.is_editor_hint() or OS.get_environment("PIXEL_STORE_BAKE") != "":
			data.set(&"pixel_bake", light)  # (kept with the level: saved by the build)
	# the ground's painted layers (dirt paths, paving) as one top-down map
	var pk := _paint_key()
	cfg.erase("paint")
	if pk != 0:
		if light.get("paint_key", -1) != pk:
			light["paint"] = _bake_paint(rect)
			light["paint_key"] = pk
		cfg.paint = light.paint
		cfg.paint_layers = _paint_layers()
	_apply_light()
	var cap_img := PixelSurface.load_image(data.pixel_cap_image)
	var moss_img := PixelSurface.load_image(data.pixel_moss_image)
	for sh in shapes:
		var wb: LevelBrush = sh[1]
		var wspec2: PixelSurface = sh[3] if sh.size() > 3 else wb.pixel
		if wspec2 and wspec2.water:
			var tr: PackedVector3Array = sh[0]
			var r := Rect2(Vector2(tr[0].x, tr[0].z), Vector2.ZERO)
			for v in tr:
				r = r.expand(Vector2(v.x, v.z))
			_water_rects.append(r.grow(0.1))
			for v in tr:
				_water_tris.append(Vector2(v.x, v.z))
				_water_top = maxf(_water_top, v.y)
	var merged := {}  # [look, moss, features] -> {mat, tris, c0, c1, index}
	# Baked edges (n64/pixel_art/baked_edges): every face's neighbours across its edges, room-wide
	var baked_edges := bool(ProjectSettings.get_setting("n64/pixel_art/baked_edges", false))
	var emap := _edge_map(shapes) if baked_edges else {}
	var ground_area := {}  # look key -> [upward area, look] (the skirt's look)
	# Part snap (n64/pixel_art/part_snap): touching parts snapped as one (their group's centre)
	var groups := _snap_groups(shapes)
	var group_of: Dictionary = groups[0]
	# Parallax layers (n64/pixel_art/layers): each face's anchor - its group's centre, a terrain
	# tile's column, else its brush's middle - in CUSTOM1.zw (x; y and z packed)
	var layered := int(ProjectSettings.get_setting("n64/pixel_art/layers", 0)) > 0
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
		# (surface id by look, not by brush: neighbouring brushes drawn alike - a roof built
		# from several blocks - are one surface to the pixel stage, no outline between them)
		var look_key := [spec.image, spec.color, spec.pattern, spec.cap, spec.converted, spec.cap_wear, spec.grime, spec.cap_depth, spec.contrast, spec.tiling] if spec else ["plain"]
		var code := float(absi(hash(look_key)) % 7)
		if data.pixel_ground_skirt and not (spec and (spec.tree or spec.water)):  # (any brush: a ground slab as well as a grid)
			var ga := 0.0
			for t in range(0, tris.size() - 2, 3):
				var cr := (tris[t + 1] - tris[t]).cross(tris[t + 2] - tris[t])
				if cr.y < 0.0:
					ga += cr.length() * 0.5
			var ge: Array = ground_area.get(look_key, [0.0, spec])
			ge[0] += ga
			ground_area[look_key] = ge
		var feats := _features(spec, tris)
		var edged := baked_edges and not (spec and spec.tree)
		if edged:
			feats.append("PX_EDGES")
		if cfg.has("paint") and _painted(b):
			feats.append("PX_PAINT")
		var fp = sh[4] if sh.size() > 4 else null  # (painted walls: their set and faces)
		var uv2 := PackedVector2Array()
		if fp != null:
			feats.append("PX_FACEPAINT")
			uv2 = _face_uv2(tris, fp)
		var yaw := _yaw_of(b)
		if not (spec and spec.tree) and not is_nan(yaw):
			# merged: every part drawn alike in one mesh, its frame and height range per vertex
			var gk := [look_key, spec.moss if spec else 0.0, feats, fp.set if fp != null else -1, _under(b), _edgeless(b)]
			if not merged.has(gk):
				var gm := _material(spec, lo, hi, cap_img, moss_img)
				if _under(b):
					_under_material(gm)
				if _edgeless(b):
					gm.set_shader_parameter(&"edgeless", true)
				gm.set_shader_parameter(&"brush_id", code)
				gm.set_shader_parameter(&"vertex_frame", true)
				gm.shader = shader_variant(feats)
				if fp != null:
					_set_face_paint(gm, fp.set)
				merged[gk] = {mat = gm, tris = PackedVector3Array(), c0 = PackedColorArray(), c1 = PackedColorArray(), uv2 = PackedVector2Array(), index = sh[2],
					c2 = PackedColorArray(), c3 = PackedColorArray()}
			var g: Dictionary = merged[gk]
			var o := b.transform.origin
			var f0 := Color(o.x, o.y, o.z, -yaw)
			var sg := float(group_of.get(sh, 0))
			var f1 := Color(lo, hi, sg, 0.0)
			var anchors := _layer_anchors(tris, b, (groups[1] as PackedVector4Array)[int(sg) - 1] if sg > 0.0 else null) if layered else PackedVector3Array()
			# (a tile terrain's faces: each its own tile's top for the grass lip - found from the
			# face itself, after the touching faces were dropped)
			var tops := PackedFloat32Array()
			if b.pixel and b.pixel.terrain:
				tops = _tile_tops(tris, b)
			# (packed arrays out of a Dictionary are copies: appended to, then put back)
			var gt: PackedVector3Array = g.tris
			var g0: PackedColorArray = g.c0
			var g1: PackedColorArray = g.c1
			var gu: PackedVector2Array = g.uv2
			gt.append_array(tris)
			gu.append_array(uv2)
			for vi in tris.size():
				g0.append(f0)
				# (a tile terrain's faces: each its own tile's top for the grass lip)
				var c1 := Color(lo, tops[vi], sg, 0.0) if vi < tops.size() else f1
				if layered:
					var an := anchors[vi]
					c1.b = an.x
					c1.a = roundf(clampf(an.y / 0.1 + 1000.0, 0.0, 2000.0)) * 4096.0 + roundf(clampf(an.z / 0.05 + 2000.0, 0.0, 4000.0))
				g1.append(c1)
			g.tris = gt
			g.c0 = g0
			g.c1 = g1
			g.uv2 = gu
			if edged:
				var ed := _edge_data(tris, emap)
				var g2: PackedColorArray = g.c2
				var g3: PackedColorArray = g.c3
				g2.append_array(ed[0])
				g3.append_array(ed[1])
				g.c2 = g2
				g.c3 = g3
		else:
			var mi := _add_shape_mesh(tris, b, spec, sh[2], lo, hi, code, feats, cap_img, moss_img, uv2, _edge_data(tris, emap) if edged else [])
			(mi.material_override as ShaderMaterial).set_shader_parameter(&"snap_group", float(group_of.get(sh, 0)))
			if layered:
				var gi := int(group_of.get(sh, 0))
				(mi.material_override as ShaderMaterial).set_shader_parameter(&"layer_anchor", _layer_anchors(tris, b, (groups[1] as PackedVector4Array)[gi - 1] if gi > 0 else null)[0])
			if fp != null:
				_set_face_paint(mi.material_override, fp.set)
		var grows := spec and not spec.tree and not spec.water and (spec.cap or spec.image.begins_with("grass/") \
			or (data.pixel_grass_mode == 1 and b.shape == BrushShapes.Shape.GRID))
		if data.pixel_grass and grows:
			# (a tile terrain: every tile's top is a top, not only the highest)
			_add_grass(tris, spec, code, -INF if b.pixel and b.pixel.terrain else hi, cap_img, sh[2])
	for gk in merged:
		var g: Dictionary = merged[gk]
		_add_mesh("Surface%d" % g.index, g.tris, g.mat, false, g.c0, g.c1, g.uv2, g.c2, g.c3)
	if data.pixel_ground_skirt and not ground_area.is_empty():
		_add_skirt(ground_area, cap_img, moss_img)
	for i in data.pixel_signs.size():
		_add_sign(data.pixel_signs[i], i)
	for m in _materials:
		if m.shader == SHADER or _variants.values().has(m.shader):
			m.set_shader_parameter(&"snap_centres", groups[1])
	if not _all.is_empty():
		var rb := AABB(_all[0], Vector3.ZERO)
		for v in _all:
			rb = rb.expand(v)
		var rc := rb.get_center()
		RenderingServer.global_shader_parameter_set(&"n64_pixel_layers_centre", Vector4(rc.x, rc.y, rc.z, 0.0))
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
	if data.pixel_n64_filter:
		_n64_filter()
	_publish()
	print("PixelRoom '%s': %d brushes, %d triangles, %d grass tufts, light %dx%d %s, built in %d ms" % [root.name, shapes.size(),
		_all.size() / 3, _grass_count, (light.height as Image).get_width(), (light.height as Image).get_height(),
		"stored" if stored.get("key", -1) == key else "baked", Time.get_ticks_msec() - t0])


## N64 filtering (LevelData.pixel_n64_filter): every surface material samples per screen
## pixel (3-point bilinear, mip blending), its images swapped for copies with mipmaps.
func _n64_filter() -> void:
	var mipped := {}
	for m in _materials:
		if not (m.shader == SHADER or _variants.values().has(m.shader)):
			continue
		m.set_shader_parameter(&"n64_filter", true)
		for u in m.shader.get_shader_uniform_list():
			var t = m.get_shader_parameter(u.name)
			if t is Texture2D and not (t is ImageTexture and (t as ImageTexture).get_image().has_mipmaps()):
				var key: int = (t as Texture2D).get_rid().get_id()
				if not mipped.has(key):
					var img := (t as Texture2D).get_image()
					if img == null:
						continue
					img = img.duplicate()
					if img.is_compressed():
						img.decompress()
					img.generate_mipmaps()
					mipped[key] = ImageTexture.create_from_image(img)
				m.set_shader_parameter(u.name, mipped[key])


## Whether a look is organic ground (grass, moss, earth, mud, gravel, sand): its image's
## repeat is broken up (anti_tile, tone_drift).
## Images whose pattern is meant to repeat in rows and columns (by name): broken up only by
## whole mirrored tiles (Aligned), never offset.
const REGULAR := ["brick", "wood", "plank", "board", "shingle", "roof", "tile", "block", "cobblestone_square", "setts", "cobbles_fan", "wall", "fence", "parquet", "slat"]


## A look's tiling mode (PixelSurface.tiling; Auto resolved): 1 Off, 2 Aligned, 3 Full.
static func _tiling(spec: PixelSurface) -> int:
	if spec.tiling != 0:
		return spec.tiling
	var nm := spec.image if spec.image != "" else (spec.converted.resource_path if spec.converted else "")
	if _organic(spec):
		return 3
	for w in REGULAR:
		if nm.contains(w):
			return 2
	return 3


static func _organic(spec: PixelSurface) -> bool:
	var nm := spec.image if spec.image != "" else (spec.converted.resource_path if spec.converted else "")
	for w in ["grass", "moss", "sand", "gravel", "ground_cover", "mud", "earth", "dirt", "soil"]:
		if nm.contains(w):
			return true
	return spec.image.begins_with("ground/") or spec.image.begins_with("grass/")


## Whether a painted layer covers the ground at `p` (one that lays its own look over it:
## dirt, paving - tufts don't grow there).
func _on_paint(p: Vector3) -> bool:
	var img = cfg.get("paint")
	if not img is Image:
		return false
	var pimg := img as Image
	var x := int((p.x - rect.x) / rect.z * pimg.get_width())
	var z := int((p.z - rect.y) / rect.w * pimg.get_height())
	if x < 0 or z < 0 or x >= pimg.get_width() or z >= pimg.get_height():
		return false
	var c := pimg.get_pixel(x, z)
	var layers: Array = cfg.get("paint_layers", [])
	for l in mini(layers.size(), 4):
		if layers[l][3] and layers[l][2] == 0 and c[l] > 0.5:
			return true
	return false


## Whether the brush has painted ground (masks of the default set on upward faces).
func _painted(b: LevelBrush) -> bool:
	for f in b.masked_faces():
		if b.get_face_layer_set(f) == 0 and (b.transform.basis * b.get_face_normal(f)).normalized().y >= 0.5:
			return true
	return false


## Each triangle corner's tile top (level space) for a tile terrain's faces: the tile just
## inside the face (behind it, for a side).
static func _tile_tops(tris: PackedVector3Array, b: LevelBrush) -> PackedFloat32Array:
	var tt: TileTerrain = b.pixel.terrain
	var inv := b.transform.affine_inverse()
	var out := PackedFloat32Array()
	out.resize(tris.size())
	for t in range(0, tris.size() - 2, 3):
		var cen := inv * ((tris[t] + tris[t + 1] + tris[t + 2]) / 3.0)
		var n := (tris[t + 1] - tris[t]).cross(tris[t + 2] - tris[t])  # (into the solid)
		n = (inv.basis * n).normalized()
		var top: float
		if absf(n.y) > 0.5:
			top = cen.y
		else:
			top = tt.top_y(tt.tile_at(cen + Vector3(n.x, 0, n.z) * tt.tile * 0.25))
		var wy := (b.transform * Vector3(0, top, 0)).y
		out[t] = wy
		out[t + 1] = wy
		out[t + 2] = wy
	return out


## The zone the room is in (its pixel_view_height), or null.
func _zone() -> Node:
	var z: Node = root
	while z and z.get(&"pixel_view_height") == null:
		z = z.get_parent()
	return z


## The painted layers' key: their masks (set 0, the ground's), changed when any is.
func _paint_key() -> int:
	var data := root.data
	if data.layers.is_empty():
		return 0
	var parts := [rect, data.layers.size()]
	for bi in data.brushes.size():
		var b: LevelBrush = data.brushes[bi]
		if b == null or b.prop != null:
			continue
		for f in b.masked_faces():
			if b.get_face_layer_set(f) != 0:
				continue
			for l in mini(data.layers.size(), 4):
				var m := b.get_face_mask(f, l)
				if m:
					parts.append(hash([bi, f, l, m.get_data()]))
	return hash(parts) if parts.size() > 2 else 0


## The ground's painted layers as a top-down map over the room `r` (RGBA: layers 0-3, each
## the most painted of the faces over a cell): the masks of upward faces, read through each
## face's planar frame as the paint atlas does.
func _bake_paint(r: Vector4) -> Image:
	var data := root.data
	var cell := maxf(CELL, maxf(r.z, r.w) / 2048.0)
	var w := maxi(int(ceil(r.z / cell)), 1)
	var h := maxi(int(ceil(r.w / cell)), 1)
	var buf := PackedByteArray()
	buf.resize(w * h * 4)
	var nl := mini(data.layers.size(), 4)
	for b in data.brushes:
		if b == null or b.prop != null or b.rope_style != null or b.masked_faces().is_empty():
			continue
		var src := b.get_triangle_positions()
		var tf := b.get_triangle_faces()
		var by_face := {}
		for t in tf.size():
			if not by_face.has(tf[t]):
				by_face[tf[t]] = []
			by_face[tf[t]].append(t)
		var xf := b.transform
		for f in b.masked_faces():
			if b.get_face_layer_set(f) != 0 or not by_face.has(f):
				continue
			var nloc := b.get_face_normal(f)
			if (xf.basis * nloc).normalized().y < 0.5:
				continue  # (walls: not the ground's map)
			var masks := []
			var any := false
			for l in nl:
				var m := b.get_face_mask(f, l)
				if m and m.get_format() != Image.FORMAT_L8:
					m = m.duplicate()
					m.convert(Image.FORMAT_L8)
				masks.append([m.get_data(), m.get_width(), m.get_height()] if m else null)
				any = any or m != null
			if not any:
				continue
			var fr := b.get_face_planar_rect(f)
			var fsize := fr.size.max(Vector2(0.0001, 0.0001))
			for t in by_face[f]:
				var la: Vector3 = src[t * 3]
				var lb: Vector3 = src[t * 3 + 1]
				var lc: Vector3 = src[t * 3 + 2]
				var A := xf * la
				var B := xf * lb
				var C := xf * lc
				var a2 := Vector2(A.x, A.z)
				var b2 := Vector2(B.x, B.z)
				var c2 := Vector2(C.x, C.z)
				var area := (b2 - a2).cross(c2 - a2)
				if absf(area) < 1e-9:
					continue
				var x0 := clampi(int(floor((minf(a2.x, minf(b2.x, c2.x)) - r.x) / cell)), 0, w - 1)
				var x1 := clampi(int(ceil((maxf(a2.x, maxf(b2.x, c2.x)) - r.x) / cell)), 0, w - 1)
				var z0 := clampi(int(floor((minf(a2.y, minf(b2.y, c2.y)) - r.y) / cell)), 0, h - 1)
				var z1 := clampi(int(ceil((maxf(a2.y, maxf(b2.y, c2.y)) - r.y) / cell)), 0, h - 1)
				for z in range(z0, z1 + 1):
					for x in range(x0, x1 + 1):
						var p := Vector2(r.x + (x + 0.5) * cell, r.y + (z + 0.5) * cell)
						var u := (c2 - b2).cross(p - b2) / area
						var v := (a2 - c2).cross(p - c2) / area
						var ww := 1.0 - u - v
						if u < -0.001 or v < -0.001 or ww < -0.001:
							continue
						var lp := la * u + lb * v + lc * ww
						var tt := (PolyUtil.planar_uv(lp, nloc) - fr.position) / fsize
						var k := (z * w + x) * 4
						for l in nl:
							var m = masks[l]
							if m == null:
								continue
							var mw: int = m[1]
							var mh: int = m[2]
							var px := clampi(int(tt.x * mw), 0, mw - 1)
							var py := clampi(int(tt.y * mh), 0, mh - 1)
							var val: int = (m[0] as PackedByteArray)[py * mw + px]
							if val > buf[k + l]:
								buf[k + l] = val
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, buf)


## A painted-wall material's set: the face atlas and the set's layer looks.
func _set_face_paint(mat: ShaderMaterial, pset: int) -> void:
	var data := root.data
	var layers: Array = data.layers if pset <= 0 else (data.layer_sets[pset - 1].layers if pset - 1 < data.layer_sets.size() and data.layer_sets[pset - 1] else [])
	var masks: Array = _face_atlas.get("textures", [])
	var modes := Vector4(-1, -1, -1, -1)
	var looks := _paint_layers(layers)
	for l in looks.size():
		var L: Array = looks[l]
		if l >= masks.size() or masks[l] == null:
			continue
		mat.set_shader_parameter(StringName("face_mask%d" % l), masks[l])
		if L[0]:
			mat.set_shader_parameter(StringName("face_tex%d" % l), L[0])
		mat.set_shader_parameter(StringName("face_col%d" % l), L[1])
		modes[l] = -1.0 if not L[3] else (float(L[2]) + (2.0 if L[0] else 0.0))
	mat.set_shader_parameter(&"face_modes", modes)


## The painted layers' looks for the shader: [pixel image or null, colour, mode (0 over, 1
## multiply), on] per layer - the texture's pixel image when the library has one, else its
## average colour; a layer without a texture is its shade colour.
func _paint_layers(layers: Array = []) -> Array:
	if layers.is_empty():
		layers = root.data.layers
	var out := []
	for l in mini(layers.size(), 4):
		var pl: PaintLayer = layers[l]
		if pl == null:
			out.append([null, Color.WHITE, 0, false])
			continue
		var id := ""
		var col := pl.tint
		var conv: Texture2D = null
		if pl.texture:
			var tid := _library_id(pl.texture)
			if tid != "" and PixelSurface.load_image(tid) != null:
				id = tid
			else:
				conv = _convert(pl.texture)
				if conv == null:
					col = _average_colour(pl.texture) * pl.tint
		else:
			col = pl.get_shade()
		var mode := 1 if pl.blend == PaintLayer.Blend.MULTIPLY else 0
		out.append([conv if conv else (PixelSurface.load_image(id) if id != "" else null), col, mode, pl.enabled and pl.opacity > 0.0])
	return out


## The ground carried on past the level (LevelData.pixel_ground_skirt): one wide quad in the
## ground's most common look, just under the ground at the height of its border, outside
## the room's light (lit, unshadowed).
func _add_skirt(ground_area: Dictionary, cap_img: Texture2D, moss_img: Texture2D) -> void:
	var best: Array = []
	for k in ground_area:
		if best.is_empty() or ground_area[k][0] > best[0]:
			best = ground_area[k]
	var box := AABB(_all[0], Vector3.ZERO)
	for v in _all:
		box = box.expand(v)
	# (the border's height: the lowest upward ground within 2 m of the level's edge)
	var y := INF
	for t in range(0, _all.size() - 2, 3):
		if (_all[t + 1] - _all[t]).cross(_all[t + 2] - _all[t]).y >= 0.0:
			continue
		for k in 3:
			var v := _all[t + k]
			if v.x < box.position.x + 2.0 or v.z < box.position.z + 2.0 or v.x > box.end.x - 2.0 or v.z > box.end.z - 2.0:
				y = minf(y, v.y)
	if y == INF:
		y = box.position.y
	y -= 0.02
	var r := maxf(box.size.x, box.size.z) * 3.0
	var c := box.get_center()
	var a := Vector3(c.x - r, y, c.z - r)
	var b := Vector3(c.x + r, y, c.z - r)
	var cc := Vector3(c.x + r, y, c.z + r)
	var d := Vector3(c.x - r, y, c.z + r)
	var tris := PackedVector3Array([a, b, cc, a, cc, d])  # (Godot's front faces: clockwise from above)
	var spec: PixelSurface = best[1]
	var mat := _material(spec, y, y, cap_img, moss_img)
	mat.shader = shader_variant(PackedStringArray())
	_add_mesh("GroundSkirt", tris, mat)


## A part with its own mesh and material (trees; brushes tilted off the vertical).
func _add_shape_mesh(tris: PackedVector3Array, b: LevelBrush, spec: PixelSurface, index: int, lo: float, hi: float, code: float,
		feats: PackedStringArray, cap_img: Texture2D, moss_img: Texture2D, uv2 := PackedVector2Array(), edges := []) -> MeshInstance3D:
	var mat := _material(spec, lo, hi, cap_img, moss_img)
	if _under(b):
		_under_material(mat)
	if spec and spec.tree:
		# (leaves: no wall soft factors; their own light steps in the shader)
		mat.set_shader_parameter(&"soft", 0.0)
		mat.set_shader_parameter(&"edge_light", 0.0)
		mat.set_shader_parameter(&"base", Color(0.36, 0.55, 0.22) * spec.color)
		mat.set_shader_parameter(&"use_tex", false)
		var cb := AABB(tris[0], Vector3.ZERO)
		for v in tris:
			cb = cb.expand(v)
		mat.set_shader_parameter(&"canopy_center", cb.get_center() - Vector3(0.0, cb.size.y * 0.15, 0.0))
	mat.set_shader_parameter(&"brush_inv", b.transform.basis.orthonormalized().inverse())
	mat.set_shader_parameter(&"brush_origin", b.transform.origin)
	mat.set_shader_parameter(&"brush_id", code)
	mat.shader = shader_variant(feats)
	return _add_mesh(("Leaves%d" if spec and spec.tree else "Brush%d") % index, tris, mat, spec != null and spec.tree, PackedColorArray(), PackedColorArray(), uv2,
		edges[0] if edges.size() == 2 else PackedColorArray(), edges[1] if edges.size() == 2 else PackedColorArray())


## The brush's turn about the vertical (radians) when that's all its rotation; NAN when it's
## tilted (it keeps a material of its own).
## An underground surface's material: no base fade, never dissolved with the room over the cut,
## no sun, a dim cool sky - the lamps (LevelData.pixel_lamps) light it.
static func _under_material(m: ShaderMaterial) -> void:
	m.set_shader_parameter(&"fade", Vector2.ZERO)
	m.set_shader_parameter(&"under_layer", true)
	m.set_shader_parameter(&"sun_strength", 0.0)
	m.set_shader_parameter(&"sky_tint", Color(0.58, 0.62, 0.76))


## A thin part drawn with no outlines (tag containing "ladder": rails, rungs) - the shader's
## edgeless; its outlines on 2 - 3 pixel parts jumped between snapshots.
static func _edgeless(b: LevelBrush) -> bool:
	return String(b.tag).contains("ladder")


## An underground brush (tag "under..."): kept apart, no base fade (LevelData.pixel_underground).
static func _under(b: LevelBrush) -> bool:
	return String(b.tag).begins_with("under")


static func _yaw_of(b: LevelBrush) -> float:
	var basis := b.transform.basis.orthonormalized()
	var yaw := atan2(basis.x.z * -1.0, basis.x.x)
	if not basis.is_equal_approx(Basis(Vector3.UP, yaw)):
		return NAN
	return yaw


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
	var img: Texture2D = (spec.converted if spec.converted else PixelSurface.load_image(spec.image)) if spec else null
	mat.set_shader_parameter(&"use_tex", img != null)
	if img:
		mat.set_shader_parameter(&"pix_tex", img)
		mat.set_shader_parameter(&"tint", spec.color)
		# (the repeat broken - every image unless its look says Off: natural ones in offset,
		# mirrored cells with ragged borders; regular patterns - brick, planks - by whole tiles
		# mirrored on the grid, so their joints stay lined up; a drifting tone over both)
		var mode := _tiling(spec)
		if mode == 3:
			mat.set_shader_parameter(&"anti_tile", 1.0)
			mat.set_shader_parameter(&"tone_drift", 0.07)
		elif mode == 2:
			mat.set_shader_parameter(&"anti_tile", 2.0)
			mat.set_shader_parameter(&"tone_drift", 0.05)
	mat.set_shader_parameter(&"base", spec.color if spec and not img else PLAIN)
	mat.set_shader_parameter(&"pattern", int(spec.pattern) if spec else 0)
	mat.set_shader_parameter(&"moss", spec.moss if spec else 0.0)
	mat.set_shader_parameter(&"cap", 1.0 if spec and spec.cap else 0.0)
	var lift := data.pixel_cap_lift
	var ct := data.pixel_cap_tint
	mat.set_shader_parameter(&"cap_top_tint", Vector3(lift * ct.r, lift * 0.98 * ct.g, lift * 0.9 * ct.b))
	mat.set_shader_parameter(&"cap_tint", Vector3(ct.r, ct.g, ct.b))
	if moss_img:
		mat.set_shader_parameter(&"moss_tex", moss_img)
		mat.set_shader_parameter(&"use_moss_tex", true)
	if cap_img:
		mat.set_shader_parameter(&"cap_tex", cap_img)
		mat.set_shader_parameter(&"use_cap_tex", true)
	mat.set_shader_parameter(&"base_y", lo)
	mat.set_shader_parameter(&"top_y", hi)
	mat.set_shader_parameter(&"texel", _texel)
	mat.set_shader_parameter(&"wall_shade", data.pixel_wall_shade)
	mat.set_shader_parameter(&"tex_contrast", spec.contrast if spec and spec.contrast >= 0.0 else data.pixel_texture_contrast)
	mat.set_shader_parameter(&"fade", _fade)
	if spec:
		mat.set_shader_parameter(&"cap_depth", spec.cap_depth)
		mat.set_shader_parameter(&"grime", spec.grime)
		if spec.cap_wear > 0.0:
			mat.set_shader_parameter(&"cap_wear", spec.cap_wear)
		if spec.wall_blend > 0.0:
			mat.set_shader_parameter(&"wall_blend", spec.wall_blend)
		if spec.cap_wear > 0.0 or spec.wall_blend > 0.0:
			mat.set_shader_parameter(&"wear_tex", PixelSurface.load_image(data.pixel_wear_image))
	var px = _pixel_art()
	mat.set_shader_parameter(&"resolve", float(px.resolve) if px else 2.0)
	mat.set_shader_parameter(&"edge_crease", float(px.crease_threshold) if px else 0.13)
	if px:
		mat.set_shader_parameter(&"line_light", (px.light_view if px.light_in_view else px.light_dir).normalized())
		mat.set_shader_parameter(&"line_light_in_view", px.light_in_view)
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


func _add_mesh(n: String, tris: PackedVector3Array, mat: Material, smooth := false, c0 := PackedColorArray(),
		c1 := PackedColorArray(), uv2 := PackedVector2Array(), c2 := PackedColorArray(), c3 := PackedColorArray()) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0 if smooth else -1)
	if not c0.is_empty():
		# (merged parts: CUSTOM0 the part's origin and inverse turn, CUSTOM1 its height range)
		st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
		st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var edged := c2.size() == tris.size() and not c2.is_empty()
	if edged:
		# (baked edges: CUSTOM2 the corner's barycentric + which edges are convex, CUSTOM3 the
		# faces across the three edges and the face's own normal - _edge_data)
		st.set_custom_format(2, SurfaceTool.CUSTOM_RGBA_FLOAT)
		st.set_custom_format(3, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for i in tris.size():
		if not c0.is_empty():
			st.set_custom(0, c0[i])
			st.set_custom(1, c1[i])
		if edged:
			st.set_custom(2, c2[i])
			st.set_custom(3, c3[i])
		if i < uv2.size():
			st.set_uv2(uv2[i])
		st.add_vertex(tris[i])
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
	var cell := rect.z / float(w)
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
		var on_top := top == -INF or absf(maxf(a.y, maxf(b.y, c.y)) - top) < 0.05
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
			var cx := int((p.x - rect.x) / cell)
			var cz := int((p.z - rect.y) / cell)
			if cx < 0 or cz < 0 or cx >= w or cz >= h:
				continue
			var m := hm.get_pixel(cx, cz)
			if m.r > p.y + 0.05 and absf(m.g - p.y) > 0.05:
				continue  # (covered: a wall, a block stands here)
			# where grass gathers: against something standing (a wall, a rock, a step up) or
			# along a drop-off (a rim) - within ~0.6 m; the open lawn keeps the odd sprig
			if _in_water(p) or _on_shore(p):
				continue
			if _near_drop(hm, cx, cz, p.y, maxi(roundi(0.17 / cell), 1)):
				continue  # (a front rim: the rows pulled into the ground would hang over the face)
			var paint := _grass_paint(p)
			if paint < 0.0:
				continue  # (painted out)
			if _on_paint(p):
				continue  # (a painted path, paving)
			var aff := _grass_affinity(hm, cx, cz, p.y, cell)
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
		var sprite := (rng.randi_range(0, 3) + (8 if kinds[i] == 0 else (4 if kinds[i] == 2 else 0)))
		var own := kinds[i] == 0 or data.pixel_grass_own_colour
		mm.set_instance_custom_data(i, Color(0.0, 1.0 if own else 0.0, 1.0 if lifted[i] else 0.0, float(sprite)))
	var mat := ShaderMaterial.new()
	mat.shader = GRASS_SHADER
	mat.set_shader_parameter(&"texel", _texel)
	mat.set_shader_parameter(&"ground_tex", img)
	mat.set_shader_parameter(&"ground_tint", spec.color if not spec.cap else data.pixel_cap_tint)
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
	# (only below its surface: ground standing up out of a water body spanning a whole room -
	# a tactics map's river under its tiers - grows grass)
	if p.y > _water_top + 0.02:
		return false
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
	mat.set_shader_parameter(&"texel", _texel)
	mat.set_shader_parameter(&"reflect_strength", root.data.pixel_reflection)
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
		# (facing down: Godot's front faces wind clockwise, so (b - a) x (c - a) points into the
		# solid - up, for a face looking down. Not the sign-blind test: a part that is all flat
		# top - a ground's faces of one texture - lost its whole top as "the bottom")
		if n.length_squared() > 1e-12 and n.normalized().y > 0.9 \
				and absf(tris[t].y - lo) < 0.01 and absf(tris[t + 1].y - lo) < 0.01 and absf(tris[t + 2].y - lo) < 0.01:
			continue
		out.append_array([tris[t], tris[t + 1], tris[t + 2]])
	return out


## The faces _drop_down_faces drops (the underside at the brush's lowest level).
static func _down_faces(tris: PackedVector3Array) -> PackedVector3Array:
	var lo := INF
	for v in tris:
		lo = minf(lo, v.y)
	var out := PackedVector3Array()
	for t in range(0, tris.size() - 2, 3):
		var n := (tris[t + 1] - tris[t]).cross(tris[t + 2] - tris[t])
		if n.length_squared() > 1e-12 and n.normalized().y > 0.9 \
				and absf(tris[t].y - lo) < 0.01 and absf(tris[t + 1].y - lo) < 0.01 and absf(tris[t + 2].y - lo) < 0.01:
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
	if b.pixel.tree_style > 0:
		return _lowpoly_tree(b, index, base, h, wid, lean, rng)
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
	# (a blob's surface along a direction: radius br, pushed in or out by the noise - the same
	# displacement its vertices get)
	var surf := func(bc: Vector3, br: float, u: Vector3) -> float:
		return br * (1.0 + noise.get_noise_3dv(bc + u * br) * 0.35)
	for bi in blobs.size():
		var bc: Vector3 = blobs[bi][0]
		var br: float = blobs[bi][1]
		for t in range(0, si.size() - 2, 3):
			var tri: Array[Vector3] = []
			for k in [0, 1, 2]:
				var u: Vector3 = sv[si[t + k]] * 2.0  # (unit sphere: SphereMesh is radius 0.5)
				var p := bc + u * br
				p += u * noise.get_noise_3dv(p) * br * 0.35
				tri.append(p)
			# (buried: all three corners well inside one other blob - its surface that way, less
			# CANOPY_CHORD for its flat faces between vertices - never seen, dropped)
			var buried := false
			for oi in blobs.size():
				if oi == bi:
					continue
				var oc: Vector3 = blobs[oi][0]
				var orr: float = blobs[oi][1]
				buried = true
				for p in tri:
					var d := p - oc
					if d.length() >= CANOPY_CHORD * surf.call(oc, orr, d.normalized()):
						buried = false
						break
				if buried:
					break
			if not buried:
				canopy.append_array(tri)
	var bark := PixelSurface.new()
	bark.image = "wood/tree_bark"
	bark.color = b.pixel.bark  # (the bark texture alone is a dark purple-grey: near black in shade)
	var leaves := PixelSurface.new()
	leaves.tree = true
	leaves.color = b.pixel.color
	return [trunk, canopy, bark, leaves]


## A low-poly tree (PixelSurface.tree_style > 0): a trunk and a solid faceted crown in the
## look's colour - no leafy edge (its ragged silhouette left floating specks), each facet one
## tone. [trunk, crown, bark look, crown look].
func _lowpoly_tree(b: LevelBrush, index: int, base: Vector3, h: float, wid: float, lean: Vector3, rng: RandomNumberGenerator) -> Array:
	var style := b.pixel.tree_style
	var crown := PackedVector3Array()
	var trunk_h := h * (0.45 if style <= 2 else 0.2)
	var r0 := wid * (0.08 if style <= 2 else 0.06)
	var trunk := _cone_tris(base, r0, trunk_h, 6, r0 * 0.75, rng.randf() * TAU, lean)
	var top := base + lean + Vector3(0, trunk_h, 0)
	match style:
		1:  # Faceted: one big crown, two small
			crown.append_array(_lowpoly_ball(top + Vector3(0, h * 0.25, 0), Vector3(wid * 0.46, h * 0.32, wid * 0.46), 6, 4, rng, 0.12))
			for k in 2:
				var a := rng.randf() * TAU
				crown.append_array(_lowpoly_ball(top + Vector3(cos(a) * wid * 0.32, h * rng.randf_range(0.08, 0.2), sin(a) * wid * 0.32), Vector3.ONE * wid * rng.randf_range(0.2, 0.26), 5, 3, rng, 0.12))
		2:  # Cluster: four or five chunks
			var n := rng.randi_range(4, 5)
			crown.append_array(_lowpoly_ball(top + Vector3(0, h * 0.3, 0), Vector3(wid * 0.3, h * 0.2, wid * 0.3), 5, 3, rng, 0.15))
			for k in n - 1:
				var a := TAU * k / (n - 1) + rng.randf_range(-0.4, 0.4)
				var rr := wid * rng.randf_range(0.2, 0.27)
				crown.append_array(_lowpoly_ball(top + Vector3(cos(a) * wid * 0.3, h * rng.randf_range(0.08, 0.24), sin(a) * wid * 0.3), Vector3(rr, rr * 0.85, rr), 5, 3, rng, 0.15))
		3:  # Spire: one tall narrow cone
			crown.append_array(_cone_tris(top - Vector3(0, h * 0.06, 0), wid * 0.3, h - trunk_h + h * 0.06, 6, 0.0, rng.randf() * TAU))
		4:  # Pine: three stacked cones, each smaller
			var y := trunk_h - h * 0.05
			var ht := (h - trunk_h) * 0.5
			for k in 3:
				var rad := wid * (0.42 - 0.1 * k)
				crown.append_array(_cone_tris(base + lean + Vector3(0, y, 0), rad, ht, 7, 0.0, rng.randf() * TAU))
				y += ht * 0.55
		5:  # Poplar: a tall slim faceted column
			crown.append_array(_lowpoly_ball(top + Vector3(0, (h - trunk_h) * 0.5, 0), Vector3(wid * 0.24, (h - trunk_h) * 0.55, wid * 0.24), 6, 5, rng, 0.08))
	var bark := PixelSurface.new()
	bark.image = "wood/tree_bark"
	bark.color = b.pixel.bark
	var leaves := PixelSurface.new()
	leaves.color = b.pixel.color * Color(0.36, 0.55, 0.22)
	return [trunk, crown, bark, leaves]


## A low-poly ellipsoid (radii `r`): a `seg` x `rings` sphere, each vertex pushed in or out a
## little (`jit` of its radius, shared vertices alike) - facets that aren't all the same.
static func _lowpoly_ball(c: Vector3, r: Vector3, seg: int, rings: int, rng: RandomNumberGenerator, jit: float) -> PackedVector3Array:
	var sm := SphereMesh.new()
	sm.radial_segments = seg
	sm.rings = rings
	var arr := sm.get_mesh_arrays()
	var sv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var si: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var seed := rng.randi()
	var out := PackedVector3Array()
	for t in range(0, si.size() - 2, 3):
		for k in [0, 1, 2]:
			var u: Vector3 = sv[si[t + k]] * 2.0
			var key := Vector3i((u * 1000.0).round())
			var h := float(hash([key, seed]) % 1000) / 1000.0
			out.append(c + u * r * (1.0 + (h - 0.5) * 2.0 * jit))
	return out


## A cone (or a tapered column: `r_top` > 0) of `sides`, outward faces, a base cap.
static func _cone_tris(base: Vector3, r: float, height: float, sides: int, r_top := 0.0, turn := 0.0, lean := Vector3.ZERO) -> PackedVector3Array:
	var out := PackedVector3Array()
	var tip := base + lean + Vector3(0, height, 0)
	for k in sides:
		var a0 := turn + TAU * k / sides
		var a1 := turn + TAU * (k + 1) / sides
		var p0 := base + Vector3(cos(a0), 0, sin(a0)) * r
		var p1 := base + Vector3(cos(a1), 0, sin(a1)) * r
		# (wound as SphereMesh's faces are - the crowns' convention)
		if r_top > 0.0:
			var q0 := tip + Vector3(cos(a0), 0, sin(a0)) * r_top
			var q1 := tip + Vector3(cos(a1), 0, sin(a1)) * r_top
			out.append_array([p0, p1, q1, p0, q1, q0])
			out.append_array([tip, q0, q1])
		else:
			out.append_array([p0, p1, tip])
		out.append_array([base, p1, p0])  # (the underside)
	return out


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
static func _grass_affinity(hm: Image, cx: int, cz: int, y: float, cell: float) -> Vector3:
	var w := hm.get_width()
	var h := hm.get_height()
	var best := 99.0
	var kind := 0
	var R := maxi(roundi(0.67 / cell), 2)  # (cells: about 0.67 m)
	var st := maxi(R / 4, 1)
	for dz in range(-R, R + 1, st):
		for dx in range(-R, R + 1, st):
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
	return Vector3(lerpf(1.0, 0.15, best / R), float(kind), best * cell)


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


## Parallax layers: per vertex of `tris`, its face's anchor (world) - the group's centre when
## it's in one; a terrain face its tile column (the tile's middle at its top: a column's top
## and sides in one slab, so the ground only parts along tile edges); else the brush's middle.
func _layer_anchors(tris: PackedVector3Array, b: LevelBrush, group) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(tris.size())
	var tt: TileTerrain = b.pixel.terrain if b.pixel else null
	var mid := Vector3.ZERO
	if group != null:
		mid = Vector3(group.x, group.y, group.z)
	elif not tris.is_empty():
		var bx := AABB(tris[0], Vector3.ZERO)
		for v in tris:
			bx = bx.expand(v)
		mid = bx.get_center()
	var inv := b.transform.affine_inverse()
	for t in range(0, tris.size() - 2, 3):
		var a := mid
		if tt and group == null:
			var cen := inv * ((tris[t] + tris[t + 1] + tris[t + 2]) / 3.0)
			var n := (inv.basis * (tris[t + 1] - tris[t]).cross(tris[t + 2] - tris[t])).normalized()  # (into the solid)
			var c := tt.tile_at(cen + Vector3(n.x, 0.0, n.z) * tt.tile * 0.25)
			a = b.transform * Vector3((c.x + 0.5) * tt.tile, tt.top_y(c), (c.y + 0.5) * tt.tile)
		out[t] = a
		out[t + 1] = a
		out[t + 2] = a
	return out


## Part snap groups: parts whose boxes touch (2 cm) - a house's walls, posts, roof and plinth -
## are one group, snapped alike by its centre's depth (pixel_surface snap_centres) so they never
## step apart. Not the terrain (it touches everything; its parts keep their own origins), nor
## water. -> [shape -> group (1-based, 0 none), PackedVector4Array of centres (up to 64)].
func _snap_groups(shapes: Array) -> Array:
	var boxes: Array[AABB] = []
	var ok: Array[bool] = []
	for sh in shapes:
		var tris: PackedVector3Array = sh[0]
		var b: LevelBrush = sh[1]
		var spec: PixelSurface = sh[3] if sh.size() > 3 else b.pixel
		var bx := AABB(tris[0], Vector3.ZERO) if not tris.is_empty() else AABB()
		for v in tris:
			bx = bx.expand(v)
		boxes.append(bx.grow(0.02))
		ok.append(not tris.is_empty() and not (spec and spec.water) and not (b.pixel and b.pixel.terrain) and bx.size.x < 16.0 and bx.size.z < 16.0)
	var parent := range(shapes.size())
	var find := func(i: int, f: Callable) -> int:
		return i if parent[i] == i else f.call(parent[i], f)
	for i in shapes.size():
		if not ok[i]:
			continue
		for j in range(i + 1, shapes.size()):
			if ok[j] and boxes[i].intersects(boxes[j]):
				var a: int = find.call(i, find)
				var c: int = find.call(j, find)
				if a != c:
					parent[c] = a
	var root_box := {}
	for i in shapes.size():
		if ok[i]:
			var r: int = find.call(i, find)
			root_box[r] = (root_box[r] as AABB).merge(boxes[i]) if root_box.has(r) else boxes[i]
	var index := {}
	var centres := PackedVector4Array()
	var group_of := {}
	for i in shapes.size():
		if not ok[i]:
			continue
		var r: int = find.call(i, find)
		if not index.has(r):
			if centres.size() >= 64:
				continue
			var c := (root_box[r] as AABB).get_center()
			centres.append(Vector4(c.x, c.y, c.z, 0.0))
			index[r] = centres.size()
		group_of[shapes[i]] = index[r]
	centres.resize(64)
	return [group_of, centres]


## Baked edges: every edge of the room's faces (not water, not leaves) -> the faces on it, as
## [normal, far corner] pairs. Keyed by the edge's two ends (snapped to a millimetre, in order)
## so touching brushes' faces meet across their shared edges too.
func _edge_map(shapes: Array) -> Dictionary:
	var m := {}
	# (every face - water and leaves too - in 1 m cells: an open edge something else touches)
	var cells := {}
	var all := PackedVector3Array()
	for sh in shapes:
		var tris: PackedVector3Array = sh[0]
		for t in range(0, tris.size() - 2, 3):
			var lo := tris[t].min(tris[t + 1]).min(tris[t + 2])
			var hi := tris[t].max(tris[t + 1]).max(tris[t + 2])
			var c0 := Vector3i((lo - Vector3.ONE * 0.05).floor())
			var c1 := Vector3i((hi + Vector3.ONE * 0.05).floor())
			if (c1 - c0).x * (c1 - c0).y * (c1 - c0).z > 512:
				continue  # (a huge face: not a seam's neighbour)
			var at := all.size()
			all.append_array([tris[t], tris[t + 1], tris[t + 2]])
			for z in range(c0.z, c1.z + 1):
				for y in range(c0.y, c1.y + 1):
					for x in range(c0.x, c1.x + 1):
						var k := Vector3i(x, y, z)
						if not cells.has(k):
							cells[k] = PackedInt32Array()
						var l: PackedInt32Array = cells[k]
						l.append(at)
						cells[k] = l
	m[&"_cells"] = cells
	m[&"_all"] = all
	for sh in shapes:
		var b: LevelBrush = sh[1]
		var spec: PixelSurface = sh[3] if sh.size() > 3 else b.pixel
		if spec and (spec.water or spec.tree):
			continue
		var tris: PackedVector3Array = sh[0]
		for t in range(0, tris.size() - 2, 3):
			var n := _face_normal(tris, t)
			if n == Vector3.ZERO:
				continue
			for e in 3:
				var k := _edge_key(tris[t + (e + 1) % 3], tris[t + (e + 2) % 3])
				var l: Array = m.get(k, [])
				l.append([n, tris[t + e]])
				m[k] = l
	return m


## An open edge (no face across) that nothing else touches - within 2 cm of its middle, no
## face but its own: a free edge (the terrain's foot, a sheet's rim) - outlined.
static func _free_edge(a: Vector3, b: Vector3, n: Vector3, emap: Dictionary) -> bool:
	var mid := (a + b) * 0.5
	var all: PackedVector3Array = emap[&"_all"]
	var l = (emap[&"_cells"] as Dictionary).get(Vector3i(mid.floor()))
	if l == null:
		return true
	for at in (l as PackedInt32Array):
		var p0 := all[at]
		var p1 := all[at + 1]
		var p2 := all[at + 2]
		var fn := (p2 - p0).cross(p1 - p0)
		if fn.length_squared() < 1e-12:
			continue
		fn = fn.normalized()
		var has_a := p0.is_equal_approx(a) or p1.is_equal_approx(a) or p2.is_equal_approx(a)
		var has_b := p0.is_equal_approx(b) or p1.is_equal_approx(b) or p2.is_equal_approx(b)
		if has_a and has_b and fn.is_equal_approx(n):
			continue  # (this face itself; a face in its plane past the edge - a T-junction - counts)
		if _tri_distance(mid, p0, p1, p2, fn) < 0.02:
			return false
	return true


static func _tri_distance(p: Vector3, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> float:
	var q := p - n * (p - a).dot(n)
	var inside := (b - a).cross(q - a).dot(n) <= 1e-6 and (c - b).cross(q - b).dot(n) <= 1e-6 and (a - c).cross(q - c).dot(n) <= 1e-6
	var inside2 := (b - a).cross(q - a).dot(n) >= -1e-6 and (c - b).cross(q - b).dot(n) >= -1e-6 and (a - c).cross(q - c).dot(n) >= -1e-6
	if inside or inside2:
		return absf((p - a).dot(n))
	var d := p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b))
	d = minf(d, p.distance_to(Geometry3D.get_closest_point_to_segment(p, b, c)))
	return minf(d, p.distance_to(Geometry3D.get_closest_point_to_segment(p, c, a)))


static func _edge_key(a: Vector3, b: Vector3) -> Array:
	var ia := Vector3i((a * 1000.0).round())
	var ib := Vector3i((b * 1000.0).round())
	return [ia, ib] if ia < ib else [ib, ia]


## A face's outward normal (Godot's clockwise front faces); zero for a sliver.
static func _face_normal(tris: PackedVector3Array, t: int) -> Vector3:
	var n := (tris[t + 2] - tris[t]).cross(tris[t + 1] - tris[t])
	return n.normalized() if n.length_squared() > 1e-12 else Vector3.ZERO


## A normal packed in one float: octahedral, 11 bits each way (exact in a 32-bit float).
static func pack_normal(n: Vector3) -> float:
	var o := n / (absf(n.x) + absf(n.y) + absf(n.z))
	var e := Vector2(o.x, o.y)
	if o.z < 0.0:
		e = Vector2((1.0 - absf(o.y)) * (1.0 if o.x >= 0.0 else -1.0), (1.0 - absf(o.x)) * (1.0 if o.y >= 0.0 else -1.0))
	var u := roundf((e.x * 0.5 + 0.5) * 2047.0)
	var v := roundf((e.y * 0.5 + 0.5) * 2047.0)
	return u * 2048.0 + v


## Per corner of `tris`: CUSTOM2 the barycentric (1 at this corner, so channel i falls to 0 on
## the edge opposite corner i) + w the convex edges (bit i: the edge opposite corner i bends
## away, its other face behind this one's plane); CUSTOM3 xyz the face across each edge (packed
## normal; -1 an open edge something else touches - a seam, a foot on the ground: no line; -2
## a free edge, nothing there: an outline), w this face's own. The surface shader draws the
## one-pixel line - silhouette, lit corner or dark corner - from these (PX_EDGES).
func _edge_data(tris: PackedVector3Array, emap: Dictionary) -> Array:
	var c2 := PackedColorArray()
	var c3 := PackedColorArray()
	c2.resize(tris.size())
	c3.resize(tris.size())
	for t in range(0, tris.size() - 2, 3):
		var n := _face_normal(tris, t)
		var across := [-1.0, -1.0, -1.0]
		var convex := 0
		if n != Vector3.ZERO:
			for e in 3:
				var a := tris[t + (e + 1) % 3]
				var l: Array = emap.get(_edge_key(a, tris[t + (e + 2) % 3]), [])
				var best = null
				for f in l:
					# (not this face itself, nor a copy of it; of several, the most bent)
					if (f[1] as Vector3).is_equal_approx(tris[t + e]) and (f[0] as Vector3).is_equal_approx(n):
						continue
					if (f[0] as Vector3).dot(n) < -0.999:
						continue  # (a back-to-back face: a wall's other side, not a corner)
					if best == null or (f[0] as Vector3).dot(n) < (best[0] as Vector3).dot(n):
						best = f
				if best != null:
					across[e] = pack_normal(best[0])
					if ((best[1] as Vector3) - a).dot(n) < 0.0:
						convex |= 1 << e
				elif _free_edge(a, tris[t + (e + 2) % 3], n, emap):
					across[e] = -2.0  # (nothing there: outlined)
		var own := pack_normal(n) if n != Vector3.ZERO else 0.0
		for c in 3:
			c2[t + c] = Color(1.0 if c == 0 else 0.0, 1.0 if c == 1 else 0.0, 1.0 if c == 2 else 0.0, float(convex))
			c3[t + c] = Color(across[0], across[1], across[2], own)
	return [c2, c3]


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
	var tf := b.get_triangle_faces()
	var out := PackedVector3Array()
	for t in range(0, src.size() - 2, 3):
		if not _face_drawn(b, tf[t / 3] if t / 3 < tf.size() else 0):
			continue
		# (the brush's winding is the other way round from Godot's front faces; corners on a
		# 1/1024 m grid - exact in floats - so edges two brushes share are bit-identical and
		# rasterise without hairline cracks between them)
		for k in [0, 2, 1]:
			out.append(((b.transform * src[t + k]) * 1024.0).round() / 1024.0)
	var rough := b.pixel.rough if b.pixel else 0.0
	return _roughen(out, rough, b.pixel.chip) if roughen and rough > 0.0 else out


## Whether a face is drawn up close: not collision-only, not a far stand-in (a house's
## simplified far shell lies over its near faces).
static func _face_drawn(b: LevelBrush, f: int) -> bool:
	return b.face_visual(f) and not b.get_face_lod(f) in [LevelBrush.LOD_FAR, LevelBrush.LOD_DETAIL_FAR]


## A brush without a PixelSurface in a converted level (LevelData.pixel_auto_looks): its
## drawn faces grouped by texture, each [triangles, look].
func _auto_parts(b: LevelBrush, bi: int) -> Array:
	var src := b.get_triangle_positions()
	var tf := b.get_triangle_faces()
	var groups := {}  # [texture id, paint set (-1 unpainted)] -> [triangles, {triangle -> face}]
	for t in range(0, src.size() - 2, 3):
		var f: int = tf[t / 3] if t / 3 < tf.size() else 0
		if not _face_drawn(b, f):
			continue
		var tex := b.get_face_texture(f)
		var pset := b.get_face_layer_set(f) if _face_atlas.rects.has(Vector2i(bi, f)) else -1
		var gk := [tex, pset]
		if not groups.has(gk):
			groups[gk] = [PackedVector3Array(), {}]
		var g: PackedVector3Array = groups[gk][0]
		var tri := []
		for k in [0, 2, 1]:
			var v := ((b.transform * src[t + k]) * 1024.0).round() / 1024.0
			g.append(v)
			tri.append(v)
		groups[gk][0] = g
		if pset >= 0:
			groups[gk][1][tri] = f
	var out := []
	for gk in groups:
		out.append([groups[gk][0], _auto_look(b, gk[0]), {brush = bi, set = gk[1], faces = groups[gk][1]} if gk[1] >= 0 else null])
	return out


## Painted faces other than the ground's (walls: a house's trim, a plinth's stone): their
## masks packed in one atlas (RGBA: layers 0-3 of the face's set), as the paint atlas packs
## them. {rects: {Vector2i(brush, face): Rect2i}, size, image}.
var _face_atlas := {rects = {}, size = Vector2i.ONE}

func _build_face_atlas() -> void:
	_face_atlas = {rects = {}, size = Vector2i.ONE}
	var data := root.data
	if not data.pixel_auto_looks:
		return
	var items := []
	var area := 16
	for bi in data.brushes.size():
		var b: LevelBrush = data.brushes[bi]
		if b == null or b.pixel != null or b.prop != null:
			continue
		for f in b.masked_faces():
			var up := (b.transform.basis * b.get_face_normal(f)).normalized().y >= 0.5
			if (up and b.get_face_layer_set(f) == 0) or not PaintAtlas.face_painted(b, f):
				continue  # (the ground's own: the top-down paint map)
			var sz := b.get_face_mask_size(f)
			items.append([Vector2i(bi, f), sz])
			area += (sz.x + 4) * (sz.y + 4)
	if items.is_empty():
		return
	items.sort_custom(func(a, b): return a[1].y > b[1].y)
	var width := 64
	while width * width < area * 1.3 and width < 4096:
		width *= 2
	var rects := {}
	var x := 6
	var y := 0
	var row_h := 4
	for it in items:
		var sz: Vector2i = it[1]
		if x + sz.x + 4 > width:
			x = 0
			y += row_h
			row_h = 0
		rects[it[0]] = Rect2i(x + 2, y + 2, sz.x, sz.y)
		x += sz.x + 4
		row_h = maxi(row_h, sz.y + 4)
	var height := 64
	while height < y + row_h:
		height *= 2
	# one greyscale image per layer, the masks copied in natively
	var images: Array = [null, null, null, null]
	for key in rects:
		var b: LevelBrush = data.brushes[key.x]
		var r: Rect2i = rects[key]
		for l in 4:
			var m := b.get_face_mask(key.y, l)
			if m == null:
				continue
			if images[l] == null:
				images[l] = Image.create(width, height, false, Image.FORMAT_L8)
			if m.get_size() != r.size or m.get_format() != Image.FORMAT_L8:
				m = m.duplicate()
				m.convert(Image.FORMAT_L8)
				m.resize(r.size.x, r.size.y, Image.INTERPOLATE_NEAREST)
			(images[l] as Image).blit_rect(m, Rect2i(Vector2i.ZERO, r.size), r.position)
	var textures: Array = []
	for l in 4:
		textures.append(ImageTexture.create_from_image(images[l]) if images[l] else null)
	_face_atlas = {rects = rects, size = Vector2i(width, height), textures = textures}


## The atlas coordinates of a painted part's triangles (corners in order), from each
## triangle's face; a triangle the part no longer knows (merged, split) reads the empty corner.
func _face_uv2(tris: PackedVector3Array, info: Dictionary) -> PackedVector2Array:
	var data := root.data
	var b: LevelBrush = data.brushes[info.brush]
	var inv := b.transform.affine_inverse()
	var size: Vector2i = _face_atlas.size
	var out := PackedVector2Array()
	out.resize(tris.size())
	for t in range(0, tris.size() - 2, 3):
		var f: int = info.faces.get([tris[t], tris[t + 1], tris[t + 2]], -1)
		var chart: Rect2i = _face_atlas.rects.get(Vector2i(info.brush, f), Rect2i())
		for k in 3:
			if f < 0 or chart.size == Vector2i.ZERO:
				out[t + k] = Vector2(1.0, 1.0) / Vector2(size)
				continue
			var lp := inv * tris[t + k]
			out[t + k] = PaintAtlas.chart_uv(chart, size, b.get_face_planar_rect(f), PolyUtil.planar_uv(lp, b.get_face_normal(f)))
	return out


var _auto_cache := {}

## A texture's look: its converted pixel image when the library has one (same folder and
## name as under res://textures), else a flat colour - the texture's average.
func _auto_look(b: LevelBrush, tex: int) -> PixelSurface:
	var t: Texture2D = null
	var data := root.data
	if tex >= 0 and tex < data.textures.size():
		t = data.textures[tex]
	elif b.material is ShaderMaterial:
		t = (b.material as ShaderMaterial).get_shader_parameter(&"albedo_texture") as Texture2D
	elif b.material is BaseMaterial3D:
		t = (b.material as BaseMaterial3D).albedo_texture
	var key: Variant = t if t else &"none"
	if _auto_cache.has(key):
		return _auto_cache[key]
	var spec := PixelSurface.new()
	if t:
		# (a TextureLook: the level's colouring of a base texture - its palette and colour)
		var look := t as TextureLook
		var base: Texture2D = look.texture if look and look.texture else t
		var id := _library_id(base)
		var pix: Texture2D = PixelSurface.load_image(id) if id != "" else null
		if pix == null:
			pix = _convert(base)
		if look and pix and look.palette.size() >= 2:
			spec.converted = _recolour(pix, look.palette)
		elif pix and id != "" and PixelSurface.load_image(id) != null:
			spec.image = id
		else:
			spec.converted = pix
		if look:
			spec.color = look.color
		if spec.converted == null and spec.image == "":
			spec.color = _average_colour(base) * (look.color if look else Color.WHITE)
	_auto_cache[key] = spec
	return spec


## A pixel image recoloured through a look's palette (dark .. light): each texel's
## lightness, stretched over the image's range, picks along the palette's stops.
static func _recolour(tex: Texture2D, palette: PackedColorArray) -> Texture2D:
	var img := tex.get_image()
	if img == null:
		return tex
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var lo := 1.0
	var hi := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var l := img.get_pixel(x, y).get_luminance()
			lo = minf(lo, l)
			hi = maxf(hi, l)
	var span := maxf(hi - lo, 1e-3)
	var n := palette.size() - 1
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var k := clampf((c.get_luminance() - lo) / span, 0.0, 1.0) * n
			var i := mini(int(k), n - 1)
			var out := palette[i].lerp(palette[i + 1], k - i)
			out.a = c.a
			img.set_pixel(x, y, out)
	return ImageTexture.create_from_image(img)


## A texture's id in the pixel library (its folder's name and its own, as the library's
## upkeep files them), or "" for one outside res://textures (embedded in a level).
static func _library_id(t: Texture2D) -> String:
	var path := t.resource_path
	if not path.begins_with("res://textures/") or path.contains("::"):
		return ""
	return path.get_base_dir().get_file().path_join(path.get_file().get_basename())


static var _converter: RefCounted
static var _converted := {}

## A texture with no pixel image in the library (an awning, a door, one embedded in the level)
## converted here as the library's are (PixelTextureConvert), kept for the session.
static func _convert(t: Texture2D) -> Texture2D:
	if _converted.has(t):
		return _converted[t]
	var img := t.get_image()
	var out: Texture2D = null
	if img:
		img = img.duplicate()
		if img.is_compressed():
			img.decompress()
		if _converter == null and ResourceLoader.exists("res://addons/n64_pixel_tools/PixelTextureConvert.cs"):
			_converter = load("res://addons/n64_pixel_tools/PixelTextureConvert.cs").new()
		if _converter:
			var nm := t.resource_path.get_file().get_basename()
			out = ImageTexture.create_from_image(_converter.Convert(img, _converter.KindOf(nm)))
	_converted[t] = out
	return out


static func _average_colour(t: Texture2D) -> Color:
	var img := t.get_image()
	if img == null:
		return Color(0.55, 0.55, 0.52)
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(4, 4, Image.INTERPOLATE_BILINEAR)
	var sum := Color(0, 0, 0, 0)
	for y in 4:
		for x in 4:
			sum += img.get_pixel(x, y)
	var c := sum / 16.0
	c.a = 1.0
	return c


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
	if amount < ROUGH_REAL and chip > 0.0:
		return _chip_rim(tris, chip)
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



## A hint of roughness with chips (a plain wall's broken top): the top faces split as _roughen
## would (up to 3 halvings: the chips dip one step in from the edge, the top stays flat
## inside), each side face only along its top edge - the same points - and fanned from its
## lower corner; the rim's points chipped down with _roughen's noise. _roughen split the sides
## too (64 triangles each) for a wobble under 3 cm. Shared edges split at the same points: no
## cracks.
static func _chip_rim(tris: PackedVector3Array, chip: float) -> PackedVector3Array:
	var hi := -INF
	var longest := 0.0
	for t in range(0, tris.size() - 2, 3):
		longest = maxf(longest, maxf(tris[t].distance_to(tris[t + 1]), maxf(tris[t + 1].distance_to(tris[t + 2]), tris[t + 2].distance_to(tris[t]))))
	for v in tris:
		hi = maxf(hi, v.y)
	var levels := clampi(int(ceil(log(maxf(longest / ROUGH_EDGE, 1.0)) / log(2.0))), 0, 3)
	var n := 1 << levels
	# the rim: side faces' edges with both ends on the top (and their ends)
	var rim := {}
	var rim_v := {}
	for t in range(0, tris.size() - 2, 3):
		var nrm := (tris[t + 1] - tris[t]).cross(tris[t + 2] - tris[t]).normalized()
		if absf(nrm.y) >= 0.7:
			continue
		for k in 3:
			var a := tris[t + k]
			var b := tris[t + (k + 1) % 3]
			if absf(a.y - hi) < 0.001 and absf(b.y - hi) < 0.001:
				rim[_edge_id(a, b)] = true
				rim_v[_vkey(a)] = true
				rim_v[_vkey(b)] = true
	var chips := FastNoiseLite.new()
	chips.frequency = 2.3
	chips.seed = 7
	var chipped := func(p: Vector3) -> Vector3:
		return p - Vector3(0.0, maxf(chips.get_noise_3dv(p) * 1.6 + 0.35, 0.0) * chip, 0.0)
	var out := PackedVector3Array()
	var tops := PackedVector3Array()
	var rim_pts := {}  # (every rim point, chipped: the top faces' split points take them)
	for t in range(0, tris.size() - 2, 3):
		var nrm := (tris[t + 1] - tris[t]).cross(tris[t + 2] - tris[t]).normalized()
		if absf(nrm.y) >= 0.7 and absf(tris[t].y - hi) < 0.001 and absf(tris[t + 1].y - hi) < 0.001 and absf(tris[t + 2].y - hi) < 0.001:
			tops.append_array([tris[t], tris[t + 1], tris[t + 2]])
			continue
		# the face's outline, its rim edges' points in between (from the lower key's end: the
		# same points from both faces sharing the edge)
		var loop: Array[Vector3] = []
		var at := [0, 0, 0]  # (each corner's place in the loop)
		var split := 0
		var apex := 0
		for k in 3:
			var a := tris[t + k]
			var b := tris[t + (k + 1) % 3]
			at[k] = loop.size()
			loop.append(chipped.call(a) if rim_v.has(_vkey(a)) else a)
			if rim.has(_edge_id(a, b)):
				split += 1
				apex = (k + 2) % 3
				var fwd := _vkey(a) < _vkey(b)
				var p0 := a if fwd else b
				var p1 := b if fwd else a
				var pts: Array[Vector3] = []
				for i in range(1, n):
					var q := p0.lerp(p1, float(i) / n)
					var qc: Vector3 = chipped.call(q)
					rim_pts[_vkey(q)] = qc
					pts.append(qc)
				if not fwd:
					pts.reverse()
				loop.append_array(pts)
		if split == 0:
			out.append_array(loop)  # (as it was - its top corners chipped with the rim's)
		elif split == 1:
			# fanned from the corner across from the rim edge
			var s0: int = at[apex]
			for i in range(1, loop.size() - 1):
				out.append_array([loop[s0], loop[(s0 + i) % loop.size()], loop[(s0 + i + 1) % loop.size()]])
		else:
			# (a side face with several top edges - a sliver: fanned from its middle)
			var c := (tris[t] + tris[t + 1] + tris[t + 2]) / 3.0
			for i in loop.size():
				out.append_array([c, loop[i], loop[(i + 1) % loop.size()]])
	# the tops: halved `levels` times, the points on the rim chipped (the sides' own points)
	for l in levels:
		var nxt := PackedVector3Array()
		for t in range(0, tops.size() - 2, 3):
			var a := tops[t]
			var b := tops[t + 1]
			var c := tops[t + 2]
			var ab := (a + b) * 0.5
			var bc := (b + c) * 0.5
			var ca := (c + a) * 0.5
			nxt.append_array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca])
		tops = nxt
	for v in tops:
		var k := _vkey(v)
		out.append(rim_pts[k] if rim_pts.has(k) else (chipped.call(v) if rim_v.has(k) else v))
	return out


static func _vkey(v: Vector3) -> Vector3i:
	return Vector3i((v * 10000.0).round())


static func _edge_id(a: Vector3, b: Vector3) -> Array:
	var ka := _vkey(a)
	var kb := _vkey(b)
	return [ka, kb] if ka < kb else [kb, ka]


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
