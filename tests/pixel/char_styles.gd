extends RefCounted
## Test character redesigns built on the stock humanoid rig (any 3D animation still plays):
## the skinned mesh swapped for one made of rigid parts, each riding one bone.
##   voxel   - the model re-made from cubes (a cell grid over its rest shape)
##   puppet  - one block per bone, big head and hands, hair cap, eyes (FF7 field-model style)
## apply(actor, "voxel:0.07") / apply(actor, "puppet").


static func apply(actor: Node, style: String) -> void:
	var parts := style.split(":")
	for sk in actor.find_children("*", "Skeleton3D", true, false):
		var skel := sk as Skeleton3D
		for mi in skel.find_children("*", "MeshInstance3D", false, false):
			var m := mi as MeshInstance3D
			if m.skin == null or m.mesh == null:
				continue
			var src := _source(m)
			var mesh: ArrayMesh
			match parts[0]:
				"voxel":
					mesh = _voxel(src, float(parts[1]) if parts.size() > 1 else 0.07)
				"puppet":
					mesh = _puppet(src, m.skin, skel)
				"cloak":
					mesh = _puppet(src, m.skin, skel, true)
				"copy":
					var cb := Builder.new()
					var t := 0
					while t < (src.tris as PackedInt32Array).size():
						var i0: int = src.tris[t]
						var i1: int = src.tris[t + 1]
						var i2: int = src.tris[t + 2]
						var vv: PackedVector3Array = src.vs
						var nn := (vv[i1] - vv[i0]).cross(vv[i2] - vv[i0]).normalized()
						cb.quad([vv[i0], vv[i1], vv[i2], vv[i2]], -nn, src.cols[i0], src.main[i0])
						t += 3
					mesh = cb.mesh()
				_:
					return
			mesh.surface_set_material(0, m.mesh.surface_get_material(0))
			m.mesh = mesh
			m.set_meta(&"pixel_recoloured", true)
		# (the stock face's eye blocks: the puppet draws its own)
		if parts[0] == "puppet" or parts[0] == "cloak":
			for f in skel.find_children("PixelFace", "BoneAttachment3D", true, false):
				f.queue_free()


## The mesh's rest triangles, colours and each vertex's main bind.
static func _source(m: MeshInstance3D) -> Dictionary:
	var arr: Array = m.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var bones = arr[Mesh.ARRAY_BONES]
	var wts = arr[Mesh.ARRAY_WEIGHTS]
	var idx = arr[Mesh.ARRAY_INDEX]
	var per: int = bones.size() / vs.size()
	var main := PackedInt32Array()
	main.resize(vs.size())
	for i in vs.size():
		var best := 0
		var bw := -1.0
		for j in per:
			if float(wts[i * per + j]) > bw:
				bw = float(wts[i * per + j])
				best = int(bones[i * per + j])
		main[i] = best
	var tris := PackedInt32Array()
	if idx != null and (idx as PackedInt32Array).size() > 0:
		tris = idx
	else:
		for i in vs.size():
			tris.append(i)
	return {vs = vs, cols = cols, main = main, tris = tris}


# ---- shared: rigid quads -> a skinned ArrayMesh -------------------------------------------

class Builder:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var uv := PackedVector2Array()

	func quad(p: Array, nor: Vector3, col: Color, bind: int) -> void:
		for k in [0, 1, 2, 0, 2, 3]:
			v.append(p[k])
			n.append(nor)
			c.append(col)
			uv.append(Vector2.ZERO)
			b.append_array([bind, 0, 0, 0])
			w.append_array([1.0, 0.0, 0.0, 0.0])

	## A box (local centre/half size) placed by xf, its faces outward.
	func box(xf: Transform3D, centre: Vector3, half: Vector3, col: Color, bind: int) -> void:
		var axes := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
		for a in 3:
			for sgn in [-1.0, 1.0]:
				var nl: Vector3 = axes[a] * sgn
				var u: Vector3 = axes[(a + 1) % 3]
				var t: Vector3 = axes[(a + 2) % 3]
				var fc := centre + nl * half[a]
				var hu := u * half[(a + 1) % 3]
				var ht := t * half[(a + 2) % 3]
				var q := [fc - hu - ht, fc + hu - ht, fc + hu + ht, fc - hu + ht]
				if sgn < 0.0:
					q = [q[0], q[3], q[2], q[1]]
				var pq := []
				for p in q:
					pq.append(xf * p)
				quad(pq, (xf.basis * nl).normalized(), col, bind)

	## A box tapered along local y: half sizes at its bottom (y = -h) and top (y = +h).
	func frustum(xf: Transform3D, centre: Vector3, h: float, bot: Vector2, top: Vector2, col: Color, bind: int) -> void:
		var c := [
			centre + Vector3(-bot.x, -h, -bot.y), centre + Vector3(bot.x, -h, -bot.y),
			centre + Vector3(bot.x, -h, bot.y), centre + Vector3(-bot.x, -h, bot.y),
			centre + Vector3(-top.x, h, -top.y), centre + Vector3(top.x, h, -top.y),
			centre + Vector3(top.x, h, top.y), centre + Vector3(-top.x, h, top.y)]
		var faces := [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7], [3, 2, 1, 0]]
		for f in faces:
			var q := []
			for k in f:
				q.append(xf * (c[k] as Vector3))
			var nrm: Vector3 = ((q[1] - q[0]) as Vector3).cross(q[3] - q[0]).normalized()
			# (outward: away from the box's middle)
			var mid := xf * centre
			if nrm.dot((q[0] + q[2]) * 0.5 - mid) < 0.0:
				q = [q[0], q[3], q[2], q[1]]
				nrm = -nrm
			quad(q, nrm, col, bind)
			quad([q[0], q[3], q[2], q[1]], nrm, col, bind)  # (both windings: a shell seen from either side)

	func mesh() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_BONES] = b
		arr[Mesh.ARRAY_WEIGHTS] = w
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return am


# ---- voxel --------------------------------------------------------------------------------

static func _voxel(src: Dictionary, cell: float) -> ArrayMesh:
	# A cell is solid where its middle is inside one of the model's parts (each part - the
	# triangles of one bone, a closed convex prism on the stock model - tested against its
	# faces' planes, with a little slack so a limb thinner than a cell still gets one).
	var vs: PackedVector3Array = src.vs
	var tris: PackedInt32Array = src.tris
	var main: PackedInt32Array = src.main
	var parts := {}  # bind -> [planes (normal, d)], aabb, colour tally
	for t in range(0, tris.size() - 2, 3):
		var a := vs[tris[t]]
		var b := vs[tris[t + 1]]
		var c := vs[tris[t + 2]]
		var nrm := (b - a).cross(c - a)
		if nrm.length() < 1e-9:
			continue
		nrm = nrm.normalized()
		var bi := main[tris[t]]
		if not parts.has(bi):
			parts[bi] = [[], AABB(a, Vector3.ZERO), {}]
		var pt: Array = parts[bi]
		(pt[0] as Array).append(Plane(nrm, a))
		pt[1] = (pt[1] as AABB).expand(a).expand(b).expand(c)
		var k := (src.cols as PackedColorArray)[tris[t]].to_html(false)
		pt[2][k] = int(pt[2].get(k, 0)) + 1
	var slack := cell * 0.35
	var cells := {}
	for bi in parts:
		var pt: Array = parts[bi]
		var box: AABB = pt[1]
		# (planes point out or in depending on the winding: take the sign the part's centre gets)
		var mid := box.get_center()
		var flip := 1.0
		var outside_mid := 0
		for pl in pt[0]:
			if (pl as Plane).distance_to(mid) > 0.0:
				outside_mid += 1
		if outside_mid > (pt[0] as Array).size() / 2:
			flip = -1.0
		var col := Color.WHITE
		var best := -1
		for k in pt[2]:
			if pt[2][k] > best:
				best = pt[2][k]
				col = Color(k)
		var lo := (box.position - Vector3.ONE * slack) / cell
		var hi := (box.end + Vector3.ONE * slack) / cell
		for x in range(floori(lo.x), ceili(hi.x)):
			for y in range(floori(lo.y), ceili(hi.y)):
				for z in range(floori(lo.z), ceili(hi.z)):
					var p := (Vector3(x, y, z) + Vector3.ONE * 0.5) * cell
					var inside := true
					for pl in pt[0]:
						if (pl as Plane).distance_to(p) * flip > slack:
							inside = false
							break
					if inside:
						# (the colour of the nearest vertex of this part: skin, shirt, hair...)
						var nc := col
						var nd := INF
						for i in vs.size():
							if main[i] == bi:
								var dd := vs[i].distance_squared_to(p)
								if dd < nd:
									nd = dd
									nc = (src.cols as PackedColorArray)[i]
						cells[Vector3i(x, y, z)] = [0.0, nc, bi]
	var bld := Builder.new()
	var dirs := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
	for key in cells:
		var e: Array = cells[key]
		var centre := (Vector3(key) + Vector3.ONE * 0.5) * cell
		for dv in dirs:
			if cells.has(key + dv):
				continue  # (an inner face)
			var nl := Vector3(dv)
			var u := Vector3(dv.y != 0, dv.z != 0, dv.x != 0) * 1.0
			var tt := nl.cross(u)
			var fc := centre + nl * cell * 0.5
			var hu := u * cell * 0.5
			var ht := tt * cell * 0.5
			bld.quad([fc - hu - ht, fc - hu + ht, fc + hu + ht, fc + hu - ht], nl, e[1], e[2])
	return bld.mesh()


static func _closest(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var den := 1.0 / (va + vb + vc)
	return a + ab * (vb * den) + ac * (vc * den)


# ---- puppet -------------------------------------------------------------------------------

static func _puppet(src: Dictionary, skin: Skin, skel: Skeleton3D, cloak := false) -> ArrayMesh:
	var vs: PackedVector3Array = src.vs
	var main: PackedInt32Array = src.main
	var cols: PackedColorArray = src.cols
	var bld := Builder.new()
	var hair := Color("2a2421")
	for bi in skin.get_bind_count():
		var rest := skin.get_bind_pose(bi).affine_inverse()  # (the bone in mesh space at rest)
		var inv := skin.get_bind_pose(bi)
		var bone := skin.get_bind_bone(bi)
		var name := skel.get_bone_name(bone) if bone >= 0 else String(skin.get_bind_name(bi))
		var lo := Vector3(INF, INF, INF)
		var hi := -lo
		var tally := {}
		for i in vs.size():
			if main[i] != bi:
				continue
			var l := inv * vs[i]
			lo = lo.min(l)
			hi = hi.max(l)
			var k := cols[i].to_html(false)
			tally[k] = int(tally.get(k, 0)) + 1
		if lo.x == INF:
			continue
		var col := Color(tally.keys()[0])
		for k in tally:
			if tally[k] > tally[col.to_html(false)]:
				col = Color(k)
		var centre := (lo + hi) * 0.5
		var half := (hi - lo) * 0.5
		if name == "head":
			# a big head: 1.5x, its bottom kept at the neck; a hair cap over the crown and back
			var s := 1.15
			var bottom := lo.y
			half *= s
			centre.y = bottom + half.y
			bld.box(rest, centre, half, col, bi)
			if cloak:
				# a hood: a shell over the crown, back and sides, open at the face, its peak
				# a little forward and up; the face inside it in shadow
				var hood := Color("3d4a5c")
				bld.box(rest, centre + Vector3(0, half.y * 0.62, half.z * 0.05), Vector3(half.x * 1.22, half.y * 0.5, half.z * 1.12), hood, bi)
				bld.box(rest, centre + Vector3(0, -half.y * 0.1, half.z * 0.55), Vector3(half.x * 1.22, half.y * 0.95, half.z * 0.62), hood, bi)
				for sx in [-1.0, 1.0]:
					bld.box(rest, centre + Vector3(sx * half.x * 1.1, -half.y * 0.15, 0.0), Vector3(half.x * 0.14, half.y * 0.85, half.z * 1.1), hood, bi)
			else:
				bld.box(rest, centre + Vector3(0, half.y * 0.55, half.z * 0.12), Vector3(half.x * 1.08, half.y * 0.5, half.z * 0.98), hair, bi)
				bld.box(rest, centre + Vector3(0, -half.y * 0.05, half.z * 0.6), Vector3(half.x * 1.06, half.y * 0.75, half.z * 0.45), hair, bi)
			# eyes: two dark blocks on the face (models face -Z)
			for sx in [-1.0, 1.0]:
				bld.box(rest, centre + Vector3(sx * half.x * 0.38, -half.y * 0.05, -half.z - 0.012), Vector3(half.x * 0.12, half.y * 0.16, 0.014), Color("1a1418"), bi)
			continue
		if cloak and name == "chest":
			# a poncho: from the shoulders, flaring out to below the hips; a scarf at the neck
			var poncho := Color("3d4a5c")
			var top_y := hi.y + 0.02
			var drop := 0.62
			var mid := Vector3(centre.x, top_y - drop * 0.5, centre.z + 0.01)
			bld.frustum(rest, mid, drop * 0.5, Vector2(half.x * 1.9, half.z * 1.75), Vector2(half.x * 1.25, half.z * 1.25), poncho, bi)
			bld.box(rest, Vector3(centre.x, top_y + 0.01, centre.z), Vector3(half.x * 0.9, 0.045, half.z * 1.3), Color("c0392b"), bi)
			bld.box(rest, Vector3(centre.x + half.x * 0.5, top_y - 0.16, centre.z + half.z * 1.35), Vector3(0.035, 0.16, 0.02), Color("c0392b"), bi)
			continue
		if name.begins_with("hand"):
			half *= 1.6
		elif name.begins_with("foot"):
			half *= Vector3(1.3, 1.2, 1.25)
		elif name.begins_with("upper_arm") or name.begins_with("forearm") or name.begins_with("thigh") or name.begins_with("shin"):
			half *= Vector3(1.15, 1.0, 1.15)
		bld.box(rest, centre, half, col, bi)
	return bld.mesh()
