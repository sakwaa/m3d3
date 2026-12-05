class_name TexelCuts
## Where a pixel room's face edges cut through its texel grid (pixel_surface's pattern / image
## texels - one game pixel each, PixelArt.pixel_size): an edge that runs along the grid but off
## its lines leaves a part-texel strip (a sliver of the pattern at the edge, a brick or plank
## that starts mid-way); a slanted edge at a slope that isn't a clean pixel-art step (1:1, 1:2,
## 1:3...) leaves ragged stairs. Edges are a face's outline (shared edges of coplanar triangles
## dropped), in the frame pixel_surface samples in (the brush's own, turned back; walls along
## their run and up, the rest across x/z).
##
## pixel_shot.gd TEXEL_CUTS=1 saves px_<n>_cuts.png (the shot, the visible cuts drawn over:
## magenta part-texel strips, yellow ragged slants) and prints a summary per brush kind.

const STRIP := 0  ## along the grid, off its lines
const RAGGED := 1  ## slanted, not a clean pixel step
const ON_LINE := 0.06  ## texels off a line still counted on it (pixel_surface's +0.013 nudge)
const MIN_LEN := 0.5  ## texels: shorter edges ignored


## Every cut edge of the pixel-room faces under `root`: {a, b (world), kind, off (texels off
## the line, or the slope), n (face normal), wall}.
static func find(root: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).material_override as ShaderMaterial
		if m == null or m.get_shader_parameter(&"texel") == null or m.get_shader_parameter(&"brush_origin") == null:
			continue
		if not (mi as MeshInstance3D).is_visible_in_tree() or (mi as MeshInstance3D).mesh == null or String(mi.name).begins_with("Leaves"):
			continue
		var texel: float = m.get_shader_parameter(&"texel")
		var vf: bool = m.get_shader_parameter(&"vertex_frame") == true
		var binv0: Basis = m.get_shader_parameter(&"brush_inv") if m.get_shader_parameter(&"brush_inv") != null else Basis.IDENTITY
		var borg0: Vector3 = m.get_shader_parameter(&"brush_origin")
		var xf := (mi as MeshInstance3D).global_transform
		var mesh := (mi as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var arr := mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var c0 := PackedFloat32Array()
			if vf and arr[Mesh.ARRAY_CUSTOM0] != null:
				c0 = arr[Mesh.ARRAY_CUSTOM0] if arr[Mesh.ARRAY_CUSTOM0] is PackedFloat32Array else (arr[Mesh.ARRAY_CUSTOM0] as PackedByteArray).to_float32_array()
			var n_tri := (idx.size() if not idx.is_empty() else vs.size()) / 3
			# edge key -> [count, a, b, normal, vertex index of a] (a face's outline: edges seen once
			# among triangles facing the same way)
			var edges := {}
			for t in n_tri:
				var ii := [t * 3, t * 3 + 1, t * 3 + 2]
				if not idx.is_empty():
					ii = [idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]]
				var p := [xf * vs[ii[0]], xf * vs[ii[1]], xf * vs[ii[2]]]
				var nrm: Vector3 = (p[1] - p[0]).cross(p[2] - p[0])
				if nrm.length_squared() < 1e-10:
					continue
				nrm = -nrm.normalized()  # (Godot's front faces wind clockwise)
				var nk := Vector3i((nrm * 100.0).round())
				for e in 3:
					var a: Vector3 = p[e]
					var b: Vector3 = p[(e + 1) % 3]
					var ka := Vector3i((a * 1000.0).round())
					var kb := Vector3i((b * 1000.0).round())
					var key := [ka, kb, nk] if str(ka) < str(kb) else [kb, ka, nk]
					if edges.has(key):
						edges[key][0] += 1
					else:
						edges[key] = [1, a, b, nrm, ii[e]]
			for key in edges:
				var e: Array = edges[key]
				if e[0] != 1:
					continue
				var binv := binv0
				var borg := borg0
				if vf and c0.size() >= (e[4] + 1) * 4:
					var o: int = e[4] * 4
					var ca := cos(c0[o + 3])
					var sa := sin(c0[o + 3])
					binv = Basis(Vector3(ca, 0.0, -sa), Vector3(0.0, 1.0, 0.0), Vector3(sa, 0.0, ca))
					borg = Vector3(c0[o], c0[o + 1], c0[o + 2])
				var cut := _classify(e[1], e[2], e[3], binv, borg, texel)
				if not cut.is_empty():
					cut.a = e[1]
					cut.b = e[2]
					cut.n = e[3]
					cut.mesh = String((mi as MeshInstance3D).name)
					out.append(cut)
	return out


## pixel_surface's sampling frame for a point on a face (texel units).
static func _uv(wp: Vector3, wn: Vector3, binv: Basis, borg: Vector3, texel: float) -> Vector2:
	var lp := binv * (wp - borg) + borg
	var ln := (binv * wn).normalized()
	var uv := Vector2(lp.dot(Vector3(-ln.z, 0.0, ln.x).normalized()), lp.y) if absf(wn.y) <= 0.7 else Vector2(lp.x, lp.z)
	return uv / texel + Vector2(0.013, 0.013)


static func _classify(a: Vector3, b: Vector3, n: Vector3, binv: Basis, borg: Vector3, texel: float) -> Dictionary:
	var ua := _uv(a, n, binv, borg, texel)
	var ub := _uv(b, n, binv, borg, texel)
	var d := ub - ua
	if d.length() < MIN_LEN:
		return {}
	var wall := absf(n.y) <= 0.7
	if absf(d.x) < 0.02 or absf(d.y) < 0.02:
		var c := ua.x if absf(d.x) < 0.02 else ua.y
		var off := absf(c - roundf(c))
		# (grid: the line's place in metres is on the half-metre build grid)
		var m := (c - 0.013) * texel
		var grid := absf(m * 2.0 - roundf(m * 2.0)) < 0.01
		return {kind = STRIP, off = off, wall = wall, grid = grid} if off > ON_LINE else {}
	var r := maxf(absf(d.x), absf(d.y)) / minf(absf(d.x), absf(d.y))
	if absf(r - roundf(r)) < 0.05 and roundf(r) <= 4.0:
		return {}
	return {kind = RAGGED, off = r, wall = wall}


## Whether the edge's middle is seen from the camera: not buried in a collider (just off the
## face) and nothing in front of it.
static func _seen(cut: Dictionary, cam: Camera3D, space: PhysicsDirectSpaceState3D) -> bool:
	var mid: Vector3 = (cut.a + cut.b) * 0.5 + (cut.n as Vector3) * 0.03
	var pq := PhysicsPointQueryParameters3D.new()
	pq.position = mid
	if not space.intersect_point(pq, 1).is_empty():
		return false
	var toward := cam.global_basis.z
	if cam.projection != Camera3D.PROJECTION_ORTHOGONAL:
		toward = (cam.global_position - mid).normalized()
	if toward.dot(cut.n) <= 0.0:
		return false
	var rq := PhysicsRayQueryParameters3D.create(mid + toward * 0.02, mid + toward * 300.0)
	return space.intersect_ray(rq).is_empty()


## The shot with the visible cuts drawn over it; `counts` filled with the summary.
static func overlay(vp: Viewport, root: Node, counts: Dictionary) -> Image:
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	var cam := vp.get_camera_3d()
	var space := cam.get_world_3d().direct_space_state
	var k := Vector2(img.get_size()) / vp.get_visible_rect().size
	var cuts := find(root)
	var seen := 0
	for c in cuts:
		var on := cam.is_position_in_frustum((c.a + c.b) * 0.5) and _seen(c, cam, space)
		if not on:
			continue
		seen += 1
		var col := Color.MAGENTA if c.kind == STRIP else Color.YELLOW
		_line(img, cam.unproject_position(c.a) * k, cam.unproject_position(c.b) * k, col)
		var key := "%s %s" % ["ragged" if c.kind == RAGGED else ("strip on 0.5m grid" if c.grid else "strip off grid"), "wall" if c.wall else "flat"]
		counts[key] = counts.get(key, 0) + 1
	counts["_all"] = cuts.size()
	counts["_seen"] = seen
	return img


static func _line(img: Image, a: Vector2, b: Vector2, col: Color) -> void:
	var n := int(ceilf(maxf(absf(b.x - a.x), absf(b.y - a.y)))) + 1
	var sz := img.get_size()
	for i in n:
		var p := a.lerp(b, float(i) / float(maxi(n - 1, 1))).floor()
		for o in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			var q: Vector2i = Vector2i(p) + o
			if q.x >= 0 and q.y >= 0 and q.x < sz.x and q.y < sz.y:
				img.set_pixelv(q, col)
