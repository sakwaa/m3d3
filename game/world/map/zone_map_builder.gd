class_name ZoneMapBuilder
extends RefCounted
## The zone's map mesh, made from its levels' collision triangles (already the low-poly shape
## of the walkable world): floors and walls, flat-shaded into vertex colours by surface (grass,
## stone, wood...), facing (a north-west light) and height. Ceilings and void-out planes are left
## out. Built when a zone opens - nothing extra is baked or shipped.

## Map colour per Surface.Sound (muted, a drawn-map palette rather than the debug colours).
const COLOURS := [
	Color(0.62, 0.6, 0.55),   # default
	Color(0.42, 0.6, 0.3),    # grass
	Color(0.62, 0.5, 0.34),   # dirt
	Color(0.55, 0.56, 0.6),   # stone
	Color(0.6, 0.43, 0.27),   # wood
	Color(0.8, 0.72, 0.5),    # sand
	Color(0.3, 0.45, 0.7),    # water
	Color(0.5, 0.52, 0.56),   # metal
	Color(0.9, 0.92, 0.95),   # snow
	Color(0.6, 0.32, 0.36),   # carpet
]
const VINE := Color(0.32, 0.5, 0.26)
const HAZARD := Color(0.75, 0.25, 0.18)
const LIGHT := Vector3(-0.45, 0.8, -0.4)  # from the north-west, as maps are drawn
const WALL_NY := 0.55  # |normal.y| below this is a wall
const CEILING_NY := -0.3


## {mesh: ArrayMesh (null when the zone has no level), aabb: AABB, triangles: int}
static func build(zone: Node) -> Dictionary:
	var tris := PackedVector3Array()
	var surf := PackedInt32Array()
	for lr: LevelRoot in zone.find_children("*", "LevelRoot", true, false):
		_gather(lr, tris, surf)
	if tris.is_empty():
		return {mesh = null, aabb = AABB(), triangles = 0}
	var lo := INF
	var hi := -INF
	for v in tris:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	var span := maxf(hi - lo, 1.0)
	var light := LIGHT.normalized()
	# Collision winding may face either way: floors outweigh ceilings, so whichever way most
	# near-flat area faces is "up".
	var up_area := 0.0
	for t in range(0, tris.size(), 3):
		var cr := (tris[t + 1] - tris[t]).cross(tris[t + 2] - tris[t])
		if absf(cr.y) > 0.5 * cr.length():
			up_area += cr.y
	var flip := -1.0 if up_area < 0.0 else 1.0
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var shades := PackedFloat32Array()  # per triangle: brightness (facing, height, wall); < 0 = keep its colour
	var aabb := AABB()
	var first := true
	for t in range(0, tris.size(), 3):
		var a := tris[t]
		var b := tris[t + 1]
		var c := tris[t + 2]
		var n := (b - a).cross(c - a) * flip
		if n.length_squared() < 1e-8:
			continue
		n = n.normalized()
		var s: int = surf[t / 3]
		if n.y < CEILING_NY or s & Surface.VOID:
			continue
		var wall := absf(n.y) < WALL_NY
		var col := _colour(s)
		var shade := 0.55 + 0.45 * absf(n.dot(light))
		var h := ((a.y + b.y + c.y) / 3.0 - lo) / span
		if wall:
			shade = (0.7 + 0.3 * absf(n.dot(light))) * 0.55
		shade *= 0.78 + 0.32 * h
		col = Color(col.r * shade, col.g * shade, col.b * shade)
		col.a = 1.0
		shades.append(-shade if s & (Surface.HAZARDS | Surface.CLIMBABLE) else shade)
		for v in [a, b, c]:
			verts.append(v)
			cols.append(col)
			if first:
				aabb = AABB(v, Vector3.ZERO)
				first = false
			else:
				aabb = aabb.expand(v)
	if verts.is_empty():
		return {mesh = null, aabb = AABB(), triangles = 0}
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {mesh = mesh, aabb = aabb, triangles = verts.size() / 3, shades = shades}


## Recolours the map from a top-down picture of the zone (`img` covering world XZ `rect`): each
## triangle takes the hue of what's above its middle there (grass, water, roof tiles), brought
## to an even brightness, times its own shading - lighting in the picture (night, shadows) drops
## out. Hazards and vines keep their marked colours; empty spots keep the surface colour.
static func recolour(mesh: ArrayMesh, shades: PackedFloat32Array, img: Image, rect: Rect2) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var w := img.get_width()
	var h := img.get_height()
	for t in shades.size():
		if shades[t] < 0.0:
			continue
		var m := (v[t * 3] + v[t * 3 + 1] + v[t * 3 + 2]) / 3.0
		var px := Vector2i(clampi(int((m.x - rect.position.x) / rect.size.x * w), 0, w - 1),
			clampi(int((m.z - rect.position.y) / rect.size.y * h), 0, h - 1))
		var c := img.get_pixelv(px)
		if c.a < 0.5:
			continue
		var lum := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
		if lum < 0.004:
			continue
		var k := 0.62 / lum
		var tint := Color(minf(c.r * k, 1.0), minf(c.g * k, 1.0), minf(c.b * k, 1.0)).lerp(Color(0.62, 0.62, 0.62), 0.2)
		var col := tint * shades[t]
		col.a = 1.0
		cols[t * 3] = col
		cols[t * 3 + 1] = col
		cols[t * 3 + 2] = col
	arrays[Mesh.ARRAY_COLOR] = cols
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


static func _colour(s: int) -> Color:
	if s & Surface.HAZARDS:
		return HAZARD
	if s & Surface.CLIMBABLE:
		return VINE
	var snd := Surface.sound(s)
	return COLOURS[snd] if snd < COLOURS.size() else COLOURS[0]


## The level's collision faces in world space, with each triangle's surface. The bake's shapes
## when it has them, else whatever concave shapes the level built (unbaked Quick Play).
static func _gather(lr: LevelRoot, tris: PackedVector3Array, surf: PackedInt32Array) -> void:
	var xf := lr.global_transform
	var set_ := lr.data.baked_collision_set() if lr.data else [[], PackedInt32Array()]
	var parts: Array = set_[0]
	if not parts.is_empty():
		var surfaces: PackedInt32Array = set_[1]
		for i in parts.size():
			var shape := parts[i] as ConcavePolygonShape3D
			if shape == null:
				continue
			_add(shape.get_faces(), xf, surfaces[i] if i < surfaces.size() else 0, tris, surf)
		return
	for cs in _shapes(lr):
		var shape := cs.shape as ConcavePolygonShape3D
		if shape:
			_add(shape.get_faces(), cs.global_transform, int(cs.get_meta(Surface.META, 0)), tris, surf)


static func _shapes(node: Node) -> Array[CollisionShape3D]:
	var out: Array[CollisionShape3D] = []
	for c in node.get_children(true):
		if c is CollisionShape3D:
			out.append(c)
		out.append_array(_shapes(c))
	return out


static func _add(faces: PackedVector3Array, xf: Transform3D, s: int, tris: PackedVector3Array, surf: PackedInt32Array) -> void:
	for i in range(0, faces.size() - 2, 3):
		tris.append(xf * faces[i])
		tris.append(xf * faces[i + 1])
		tris.append(xf * faces[i + 2])
		surf.append(s)
