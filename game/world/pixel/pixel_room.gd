class_name PixelRoom
extends Node3D
## A level drawn as a pixel-art room (LevelData.pixel_mode): LevelRoot adds one at runtime.
## Each brush becomes a mesh with pixel_surface.gdshader set from its PixelSurface (image or
## pattern, tint, moss, grass cap; rough faces subdivided and pushed by noise), the level's
## baked visual meshes, grass and decals are hidden (its collision stays), and the room's
## light is baked once (PixelLightBaker: a two-layer height map, the floors' blurred sun and
## ambient occlusion). The room's palette goes on the pixel stage; the light map is a global
## (n64_pixel_room_light / _height / _rect) for actors standing in it.

const SHADER := preload("res://addons/n64_runtime/shaders/pixel_surface.gdshader")
## Height / light map texels per metre.
const CELL := 1.0 / 12.0
## Rough faces: the longest edge before a triangle is split.
const ROUGH_EDGE := 0.3
## The plain look for brushes without a PixelSurface.
const PLAIN := Color(0.62, 0.6, 0.56)

var root: LevelRoot
var light: Dictionary  # PixelLightBaker's {height, light} (Images)
var rect := Vector4.ZERO
var _height_tex: ImageTexture
var _light_tex: ImageTexture


static func attach(level: LevelRoot) -> PixelRoom:
	var room := PixelRoom.new()
	room.name = "PixelRoom"
	room.root = level
	level.add_child(room, false, Node.INTERNAL_MODE_BACK)
	room.build()
	return room


func build() -> void:
	var data := root.data
	for mi in root.get("_baked_meshes"):
		(mi as MeshInstance3D).visible = false
	for n in root.get("_grass_nodes"):
		(n as Node3D).visible = false
	var decals = root.get("_decal_node")
	if decals:
		(decals as Node3D).visible = false
	var t0 := Time.get_ticks_msec()
	var shapes: Array = []  # [world triangles (root space), brush, index]
	var all := PackedVector3Array()
	for i in data.brushes.size():
		var b: LevelBrush = data.brushes[i]
		if b == null or b.vertices.is_empty() or b.bake_mode == LevelBrush.BakeMode.COLLISION_ONLY \
				or b.prop != null or b.rope_style != null or root.is_brush_hidden(b):
			continue
		shapes.append([_brush_triangles(b, false), b, i])
	# (faces pressed against another brush's face - where blocks touch - dropped: hidden, and
	# their top-edge light caught through the hairline gap at the join)
	_drop_touching(shapes)
	for sh in shapes:
		var b: LevelBrush = sh[1]
		var rough := b.pixel.rough if b.pixel else 0.0
		if rough > 0.0:
			sh[0] = _roughen(sh[0], rough)
		all.append_array(sh[0])
	shapes = shapes.filter(func(sh): return not (sh[0] as PackedVector3Array).is_empty())
	if all.is_empty():
		return
	# the room's maps: the brushes' bounds and a margin
	var box := AABB(all[0], Vector3.ZERO)
	for v in all:
		box = box.expand(v)
	box = box.grow(2.0)
	rect = Vector4(box.position.x, box.position.z, box.size.x, box.size.z)
	var baker = load("res://game/world/pixel/PixelLightBaker.cs").new()
	light = baker.Bake(all, rect, CELL, data.pixel_sun, data.pixel_shadow_blur, data.pixel_shadow_expand, 1.6, data.pixel_ao)
	_height_tex = ImageTexture.create_from_image(light.height)
	_light_tex = ImageTexture.create_from_image(light.light)
	var cap_img := PixelSurface.load_image(data.pixel_cap_image)
	var moss_img := PixelSurface.load_image(data.pixel_moss_image)
	var resolve := 2.0
	var px = _pixel_art()
	if px:
		resolve = float(px.resolve)
	for sh in shapes:
		var tris: PackedVector3Array = sh[0]
		var b: LevelBrush = sh[1]
		var spec: PixelSurface = b.pixel
		var lo := INF
		var hi := -INF
		for v in tris:
			lo = minf(lo, v.y)
			hi = maxf(hi, v.y)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		for v in tris:
			st.add_vertex(v)
		st.generate_normals()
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
		# (surface id by look, not by brush: neighbouring brushes drawn alike - a roof built
		# from several blocks - are one surface to the pixel stage, no outline between them)
		var look_key := [spec.image, spec.color, spec.pattern, spec.cap] if spec else ["plain"]
		mat.set_shader_parameter(&"brush_id", float(absi(hash(look_key)) % 7))
		mat.set_shader_parameter(&"resolve", resolve)
		mat.set_shader_parameter(&"room_height", _height_tex)
		mat.set_shader_parameter(&"room_light", _light_tex)
		mat.set_shader_parameter(&"room_rect", rect)
		mat.set_shader_parameter(&"sun", data.pixel_sun)
		mat.set_shader_parameter(&"blur_radius", data.pixel_shadow_blur)
		mat.set_shader_parameter(&"shadow_expand", data.pixel_shadow_expand)
		mat.set_shader_parameter(&"shadow_alpha", data.pixel_shadow_strength)
		mat.set_shader_parameter(&"ao_strength", data.pixel_ao)
		var mi := MeshInstance3D.new()
		mi.name = "Brush%d" % sh[2]
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	_publish()
	print("PixelRoom '%s': %d brushes, %d triangles, light %dx%d baked in %d ms" % [root.name, shapes.size(),
		all.size() / 3, (light.height as Image).get_width(), (light.height as Image).get_height(), Time.get_ticks_msec() - t0])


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
	return _roughen(out, rough) if roughen and rough > 0.0 else out


## Drops every triangle whose centre lies on another brush's triangle facing the other way
## (two blocks touching: both faces hidden).
static func _drop_touching(shapes: Array) -> void:
	var faces: Array = []  # [shape index, a, b, c, normal]
	for si in shapes.size():
		var t: PackedVector3Array = shapes[si][0]
		for i in range(0, t.size() - 2, 3):
			var n := (t[i + 1] - t[i]).cross(t[i + 2] - t[i])
			if n.length_squared() > 1e-12:
				faces.append([si, t[i], t[i + 1], t[i + 2], n.normalized()])
	var keep := {}
	for f in faces:
		var c: Vector3 = (f[1] + f[2] + f[3]) / 3.0
		var n: Vector3 = f[4]
		var hidden := false
		for g in faces:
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


static func _in_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> bool:
	const E := -1e-4
	return (b - a).cross(p - a).dot(n) >= E and (c - b).cross(p - b).dot(n) >= E and (a - c).cross(p - c).dot(n) >= E


## Triangles split 1 -> 4 (at their edge midpoints) the same number of times across the
## brush until its longest edge is under ROUGH_EDGE - neighbours split their shared edge at
## the same points, so no cracks - then every vertex pushed by 3D noise of its position
## (shared vertices move alike); the base and the top only move sideways (their heights
## stay: flat tops with ragged edges, nothing pokes through what sits on them).
static func _roughen(tris: PackedVector3Array, amount: float) -> PackedVector3Array:
	var lo := INF
	var hi := -INF
	var longest := 0.0
	for t in range(0, tris.size() - 2, 3):
		longest = maxf(longest, maxf(tris[t].distance_to(tris[t + 1]), maxf(tris[t + 1].distance_to(tris[t + 2]), tris[t + 2].distance_to(tris[t]))))
	for v in tris:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	var levels := clampi(int(ceil(log(maxf(longest / ROUGH_EDGE, 1.0)) / log(2.0))), 0, 6)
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
	var noise := FastNoiseLite.new()
	noise.frequency = 1.6
	for i in cur.size():
		var p := cur[i]
		var d := Vector3(noise.get_noise_3dv(p), noise.get_noise_3dv(p + Vector3(31, 7, 13)), noise.get_noise_3dv(p + Vector3(5, 41, 23)))
		if absf(p.y - lo) < 0.001 or absf(p.y - hi) < 0.001:
			d.y = 0.0  # (base and top keep their heights: flat tops, ragged edges)
		cur[i] = p + d * amount * 2.0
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
