extends RefCounted
## Pixel-art surface prototype (pixel_shot SURFACES=1): the zone's built level meshes hidden,
## each brush drawn instead from its own triangles with pixel_surface.gdshader - a flat
## colour and a pattern, no textures. Patterns per brush below (the overworld test room's
## brush indices; anything unlisted: plain stone).

const SHADER := preload("res://addons/n64_runtime/shaders/pixel_surface.gdshader")
enum P { NONE, BRICK, PLANKS, SHINGLES, COBBLES, SPECKLE, STONE }
const GRASS := [Color(0.42, 0.56, 0.22), P.SPECKLE, 0.0, "grass"]
const BRICK := [Color(0.64, 0.33, 0.23), P.BRICK, 0.5, "brick"]
const STONE := [Color(0.60, 0.58, 0.53), P.STONE, 0.9, "stone"]
const WOOD := [Color(0.56, 0.39, 0.22), P.PLANKS, 0.0, "wood"]
const ROOF := [Color(0.68, 0.31, 0.20), P.SHINGLES, 0.35, "roof"]
const COBBLE := [Color(0.56, 0.53, 0.48), P.COBBLES, 0.7, "cobble"]
const DARK := [Color(0.10, 0.09, 0.09), P.NONE]
const CLIFF := [Color(0.72, 0.64, 0.5), P.STONE, 0.6, "cliff"]
const EARTH := [Color(0.72, 0.64, 0.5), P.STONE, 0.0, "cliff"]
## The prototype's own layer: its sun lights only these meshes (the zone's lights skip them).
const LAYER := 1 << 19
## Towards the sun (about 55 degrees up, from the back left at the start view): shadows
## about 0.7 x the caster's height.
const SUN_DIR := Vector3(-0.5, 0.95, 0.42)
## TEXSET=/abs/dir: converted N64 textures (texconv: <name>__<folder>.png) instead of the
## procedural patterns - which image per look below; MOSS_TEX the moss image.
const IMAGES := {"stone": "brick_3__brick", "cliff": "stone_blocks_granite__rock", "brick": "brick_2__brick", "cobble": "cobblestone_square__rock",
	"wood": "wood_2__wood", "roof": "shingles_2__roof", "grass": "157_green_grass__grass"}
const MOSS_IMAGE := "moss_patch__grass"
## THEME=name: other N64 textures per look (over IMAGES).
const THEMES := {
	"village": {"stone": "stucco_3__concrete", "brick": "brick_old__brick", "wood": "53_old_bricks__brick",
		"cobble": "hex_pavers__tiles", "roof": "red_shingles_1__roof", "grass": "grass_meadow__grass", "cliff": "river_rock_1__rock"},
	"ruins": {"stone": "brick_pale__brick", "brick": "block_2__brick", "wood": "sandstone_1__rock",
		"cobble": "cobbles_round__rock", "roof": "shingles_1__roof", "grass": "157_green_grass__grass", "cliff": "rock_cliff__rock"},
	"desert": {"stone": "sandstone_1__rock", "brick": "block_3__brick", "wood": "wood_1__wood",
		"cobble": "sandstone_2__rock", "roof": "shingles_5__roof", "grass": "rock_cliff__rock", "cliff": "sandstone_2__rock"},
}


static func _theme_images() -> Dictionary:
	var out := IMAGES.duplicate()
	out.merge(THEMES.get(OS.get_environment("THEME"), {}), true)
	return out
const OVERWORLD := {0: GRASS, 1: BRICK, 2: BRICK, 3: COBBLE, 4: WOOD, 5: STONE, 6: STONE, 7: ROOF,
	8: STONE, 9: STONE, 10: STONE, 11: STONE, 12: STONE, 13: STONE, 14: COBBLE, 15: DARK, 16: DARK, 17: DARK}


static func apply(zone: Node) -> void:
	var root: LevelRoot = null
	for n in zone.find_children("*", "Node3D", true, false):
		if n is LevelRoot:
			root = n
			break
	if root == null or root.data == null:
		push_warning("surface_proto: no level")
		return
	for g in root.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).visible = false
	var resolve := 2.0
	var vo := RenderScale.video_out()
	var px = vo.get(&"pixel_art") if vo else null
	if px:
		resolve = float(px.resolve)
	var lit := OS.get_environment("SHADOWS") != ""
	if lit:
		_add_sun(root)
	var shapes: Array = []  # [triangles (root space), look, id, rough]
	for i in root.data.brushes.size():
		var b: LevelBrush = root.data.brushes[i]
		if b == null or b.vertices.is_empty():
			continue
		var look: Array = OVERWORLD.get(i, STONE)
		var tris := b.get_triangle_positions()
		if tris.is_empty():
			continue
		var world := PackedVector3Array()
		for t in range(0, tris.size() - 2, 3):
			# (the brush's winding is the other way round from Godot's front faces)
			for k in [0, 2, 1]:
				world.append(b.transform * tris[t + k])
		shapes.append([world, look, i, false])
	if OS.get_environment("CLIFF") != "":
		# Rough, grass-capped cliff blocks (a two-tier outcrop) and the diorama's earth slab.
		shapes.append([_rough_box(AABB(Vector3(-8.0, 0.0, -6.8), Vector3(2.8, 1.5, 3.3)), 0.09), CLIFF, 18, true])
		shapes.append([_rough_box(AABB(Vector3(-8.0, 1.5, -6.8), Vector3(1.6, 1.0, 1.7)), 0.08), CLIFF, 19, true])
		shapes.append([_rough_box(AABB(Vector3(-8.0, -2.0, -8.0), Vector3(16.0, 1.97, 16.0)), 0.12, true, false), EARTH, 20, true])
	var ao_tex: Texture2D = null
	var ao_rect := Vector4.ZERO
	if OS.get_environment("AO") != "" or OS.get_environment("HF_SHADOW") != "":
		ao_rect = Vector4(-10.0, -10.0, 20.0, 20.0)
		ao_tex = _height_map(shapes, ao_rect, 1.0 / 12.0)
	for sh in shapes:
		var world: PackedVector3Array = sh[0]
		var look: Array = sh[1]
		var i: int = sh[2]
		var rough: bool = sh[3]
		var tris := world
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		for v in world:
			st.add_vertex(v)
		st.generate_normals()
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter(&"base", look[0])
		mat.set_shader_parameter(&"pattern", look[1])
		mat.set_shader_parameter(&"brush_id", float(i % 7))
		mat.set_shader_parameter(&"moss", look[2] if look.size() > 2 else 0.0)
		mat.set_shader_parameter(&"resolve", resolve)
		# (soft look, SOFT=1: gradients, top-edge light, grass caps on stone; TEXEL=metres)
		var top := -INF
		for v in tris:
			top = maxf(top, v.y)
		mat.set_shader_parameter(&"lit", lit)
		if ao_tex and OS.get_environment("HF_SHADOW") != "":
			# (projected shadows from the height map; the engine sun off for these meshes)
			mat.set_shader_parameter(&"lit", false)
			mat.set_shader_parameter(&"hf_shadow", true)
			mat.set_shader_parameter(&"shadow_soft", float(OS.get_environment("HF_SHADOW")))
			if OS.get_environment("SHADOW_ALPHA") != "":
				mat.set_shader_parameter(&"shadow_alpha", float(OS.get_environment("SHADOW_ALPHA")))
			if OS.get_environment("SHADOW_BLUR") != "":
				# SHADOW_BLUR="radius,expand": the whole shadow blurred and grown
				var bv := OS.get_environment("SHADOW_BLUR").split(",")
				mat.set_shader_parameter(&"blur_radius", float(bv[0]))
				if bv.size() > 1:
					mat.set_shader_parameter(&"shadow_expand", float(bv[1]))
			if OS.get_environment("SHADOW_REACH") != "":
				mat.set_shader_parameter(&"shadow_reach", float(OS.get_environment("SHADOW_REACH")))
			mat.set_shader_parameter(&"ambient", 0.36)
		if ao_tex:
			mat.set_shader_parameter(&"ao_map", ao_tex)
			mat.set_shader_parameter(&"ao_rect", ao_rect)
			mat.set_shader_parameter(&"ao_strength", float(OS.get_environment("AO")))
		mat.set_shader_parameter(&"shadow_debug", OS.get_environment("SHADOW_DEBUG") != "")
		mat.set_shader_parameter(&"sun", SUN_DIR)
		if lit:
			mat.set_shader_parameter(&"ambient", 0.36)
		if rough:
			mat.set_shader_parameter(&"cap_top_tol", 0.35)
		mat.set_shader_parameter(&"top_y", top)
		if OS.get_environment("TEXEL") != "":
			mat.set_shader_parameter(&"texel", float(OS.get_environment("TEXEL")))
		if OS.get_environment("SOFT") != "":
			mat.set_shader_parameter(&"soft", 1.0)
			mat.set_shader_parameter(&"edge_light", 0.18)
			if look in [STONE, COBBLE, BRICK, CLIFF] and i != 0 and i != 20:
				mat.set_shader_parameter(&"cap", 1.0)
		var set_dir := OS.get_environment("TEXSET")
		var images := _theme_images()
		if set_dir != "" and look.size() > 3 and images.has(look[3]):
			mat.set_shader_parameter(&"pix_tex", _image(set_dir.path_join(images[look[3]] + ".png")))
			mat.set_shader_parameter(&"use_tex", true)
			mat.set_shader_parameter(&"moss_tex", _image(set_dir.path_join(MOSS_IMAGE + ".png")))
			mat.set_shader_parameter(&"use_moss_tex", true)
			mat.set_shader_parameter(&"cap_tex", _image(set_dir.path_join(images["grass"] + ".png")))
			mat.set_shader_parameter(&"use_cap_tex", true)
		var mi := MeshInstance3D.new()
		mi.name = "Proto%d" % i
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.layers = LAYER if lit else 1
		root.add_child(mi)


static var _images := {}


static func _image(path: String) -> Texture2D:
	if not _images.has(path):
		_images[path] = ImageTexture.create_from_image(Image.load_from_file(path))
	return _images[path]


## A box's faces subdivided (~0.3 m) and every vertex pushed by 3D noise of its position (so
## faces sharing an edge move it alike: no cracks); the bottom stays put unless `free_base`.
static func _rough_box(box: AABB, amount: float, free_base := false, top := true) -> PackedVector3Array:
	var out := PackedVector3Array()
	var lo := box.position
	var hi := box.end
	# each face: origin, u edge, v edge (wound for Godot's front faces, outward)
	var faces := [
		[Vector3(lo.x, lo.y, hi.z), Vector3(box.size.x, 0, 0), Vector3(0, box.size.y, 0)],  # +z
		[Vector3(hi.x, lo.y, lo.z), Vector3(-box.size.x, 0, 0), Vector3(0, box.size.y, 0)],  # -z
		[Vector3(hi.x, lo.y, hi.z), Vector3(0, 0, -box.size.z), Vector3(0, box.size.y, 0)],  # +x
		[Vector3(lo.x, lo.y, lo.z), Vector3(0, 0, box.size.z), Vector3(0, box.size.y, 0)],  # -x
		[Vector3(lo.x, hi.y, hi.z), Vector3(box.size.x, 0, 0), Vector3(0, 0, -box.size.z)],  # +y
	]
	if not top:
		faces.pop_back()
	var noise := FastNoiseLite.new()
	noise.frequency = 1.6
	for f in faces:
		var o: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var nu := maxi(int(ceil(u.length() / 0.3)), 1)
		var nv := maxi(int(ceil(v.length() / 0.3)), 1)
		var grid := []
		for j in nv + 1:
			var row := []
			for i in nu + 1:
				var p := o + u * (float(i) / nu) + v * (float(j) / nv)
				var d := Vector3(noise.get_noise_3dv(p), noise.get_noise_3dv(p + Vector3(31, 7, 13)), noise.get_noise_3dv(p + Vector3(5, 41, 23)))
				if not free_base and absf(p.y - lo.y) < 0.001:
					d = Vector3.ZERO
				var q := p + d * amount * 2.0
				if not top:
					q.y = minf(q.y, hi.y)  # (the slab's rim stays under the ground)
				row.append(q)
			grid.append(row)
		for j in nv:
			for i in nu:
				var a: Vector3 = grid[j][i]
				var b2: Vector3 = grid[j][i + 1]
				var c: Vector3 = grid[j + 1][i + 1]
				var d2: Vector3 = grid[j + 1][i]
				out.append_array([a, c, b2, a, d2, c])
	return out


## The prototype's sun: shadows on, lighting only LAYER (the zone's own lights skip it).
static func _add_sun(root: Node3D) -> void:
	for l in root.get_tree().root.find_children("*", "Light3D", true, false):
		(l as Light3D).light_cull_mask &= ~LAYER
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	# (SHADOW_SOFT=degrees: a sun disc that wide - soft-edged penumbras, widening with distance)
	var soft := float(OS.get_environment("SHADOW_SOFT")) if OS.get_environment("SHADOW_SOFT") != "" else 0.0
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA if soft > 0.0 else RenderingServer.SHADOW_QUALITY_HARD)
	var sun := DirectionalLight3D.new()
	sun.name = "ProtoSun"
	sun.light_cull_mask = LAYER
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 30.0
	sun.shadow_bias = 0.12
	sun.shadow_blur = 0.0
	if soft > 0.0:
		sun.light_angular_distance = soft
		sun.shadow_blur = 1.5
	sun.shadow_normal_bias = 1.5
	sun.light_energy = 1.0
	root.add_child(sun)
	var to_sun := SUN_DIR.normalized()
	sun.look_at_from_position(Vector3.ZERO, -to_sun, Vector3.UP)


## Top-down height map (highest surface per cell, metres; -10 where nothing) of every shape,
## over `rect` (x, z, width, depth) at `cell` metres: triangles rasterised by their bounds.
static func _height_map(shapes: Array, rect: Vector4, cell: float) -> Texture2D:
	var w := int(rect.z / cell)
	var h := int(rect.w / cell)
	var hm := PackedFloat32Array()
	hm.resize(w * h)
	hm.fill(-10.0)
	for sh in shapes:
		var t: PackedVector3Array = sh[0]
		for i in range(0, t.size() - 2, 3):
			var a := t[i]
			var b := t[i + 1]
			var c := t[i + 2]
			var x0 := clampi(int(floor((minf(a.x, minf(b.x, c.x)) - rect.x) / cell)), 0, w - 1)
			var x1 := clampi(int(ceil((maxf(a.x, maxf(b.x, c.x)) - rect.x) / cell)), 0, w - 1)
			var z0 := clampi(int(floor((minf(a.z, minf(b.z, c.z)) - rect.y) / cell)), 0, h - 1)
			var z1 := clampi(int(ceil((maxf(a.z, maxf(b.z, c.z)) - rect.y) / cell)), 0, h - 1)
			var a2 := Vector2(a.x, a.z)
			var b2 := Vector2(b.x, b.z)
			var c2 := Vector2(c.x, c.z)
			var area := (b2 - a2).cross(c2 - a2)
			var top := maxf(a.y, maxf(b.y, c.y))
			# (upright: no area from above - its footprint is the line its corners span)
			var upright := absf(area) < 0.02 * maxf((b2 - a2).length_squared(), maxf((c2 - a2).length_squared(), 1e-4))
			var s0 := a2
			var s1 := b2
			if upright:
				for e in [[a2, b2], [b2, c2], [c2, a2]]:
					if (e[1] - e[0]).length_squared() > (s1 - s0).length_squared():
						s0 = e[0]
						s1 = e[1]
			for z in range(z0, z1 + 1):
				for x in range(x0, x1 + 1):
					var p := Vector2(rect.x + (x + 0.5) * cell, rect.y + (z + 0.5) * cell)
					var y := top
					if upright:
						var seg := s1 - s0
						var tt := clampf((p - s0).dot(seg) / maxf(seg.length_squared(), 1e-8), 0.0, 1.0)
						if p.distance_to(s0 + seg * tt) > cell * 0.75:
							continue
					elif absf(area) > 1e-6:
						var u := (c2 - b2).cross(p - b2) / area
						var v := (a2 - c2).cross(p - c2) / area
						var ww := 1.0 - u - v
						var e := -0.03  # (a sliver of slack: shared edges leave no gaps)
						if u < e or v < e or ww < e:
							continue
						y = a.y * u + b.y * v + c.y * ww
					var k := z * w + x
					if y > hm[k]:
						hm[k] = y
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RF, hm.to_byte_array())
	if OS.get_environment("HM_DUMP") != "":
		# (HM_DUMP=/abs.png: the map as greys, -1 m black .. 4 m white; nothing = red)
		var dbg := Image.create(w, h, false, Image.FORMAT_RGB8)
		for z in h:
			for x in w:
				var y := hm[z * w + x]
				dbg.set_pixel(x, z, Color(1, 0, 0) if y < -5.0 else Color.from_hsv(0, 0, clampf((y + 1.0) / 5.0, 0.0, 1.0)))
		dbg.save_png(OS.get_environment("HM_DUMP"))
	return ImageTexture.create_from_image(img)
