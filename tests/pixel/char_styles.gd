@tool
extends RefCounted
## Test character redesigns built on the stock humanoid rig (any 3D animation still plays):
## the skinned mesh swapped for one made of rigid parts, each riding one bone.
##   voxel   - the model re-made from cubes (a cell grid over its rest shape)
##   puppet  - one block per bone, big head and hands, hair cap, eyes (FF7 field-model style)
## apply(actor, "voxel:0.07") / apply(actor, "puppet").


static func apply(actor: Node, style: String) -> void:
	var parts := style.split(":")
	if OS.get_environment("STYLE_LIST") != "":
		for g in actor.find_children("*", "GeometryInstance3D", true, false):
			print("STYLE geo ", actor.get_path_to(g), " ", (g as GeometryInstance3D).visible, " ", g.get_class())
	if parts[0] == "paper":
		_paper(actor)
		return
	for sk in actor.find_children("*", "Skeleton3D", true, false):
		style_skeleton(sk as Skeleton3D, style)


## One skeleton's skinned meshes re-made in `style` (the actor editor's preview calls this
## directly: its skeleton is an internal child, which find_children doesn't see).
static func style_skeleton(skel: Skeleton3D, style: String) -> void:
	var parts := style.split(":")
	if true:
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
				"hero":
					mesh = _hero(m.skin, skel)
				"sculpt":
					mesh = _sculpt(m.skin, skel)
				"wanderer":
					mesh = _wanderer(m.skin, skel)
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
			var mat := m.get_active_material(0)
			if parts[0] == "wanderer" and mat is ShaderMaterial:
				m.set_surface_override_material(0, null)
				# (lit from the screen's upper left, as a sprite is drawn - the sun's often
				# overhead, leaving a cloak's upright sides all one tone)
				mat = mat.duplicate()
				(mat as ShaderMaterial).set_shader_parameter(&"key_view", float(OS.get_environment("KEY_VIEW")) if OS.get_environment("KEY_VIEW") != "" else 1.0)
				# (from the left and above, little towards the viewer: lit left, shaded right)
				var kd := OS.get_environment("KEY_DIR").split_floats(",") if OS.get_environment("KEY_DIR") != "" else PackedFloat64Array([-0.8, 0.5, 0.3])
				(mat as ShaderMaterial).set_shader_parameter(&"key_dir", Vector3(kd[0], kd[1], kd[2]))
			mesh.surface_set_material(0, mat)
			m.mesh = mesh
			m.set_meta(&"pixel_recoloured", true)
		# (the stock face's eye blocks: the puppet draws its own)
		if parts[0] == "puppet" or parts[0] == "cloak" or parts[0] == "hero" or parts[0] == "sculpt" or parts[0] == "wanderer":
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
	## When set, a vertex's binds come from weigh(position) -> [4 bind indices, 4 weights]
	## (cloth spread over several bones) instead of the one `bind`.
	var weigh := Callable()
	## How far a smooth loft's normals tip with its taper (0: upright, the sides banded by the
	## sun alone; 1: true to the shape - a bell then all faces the high sun).
	var smooth_tilt := 1.0

	func quad(p: Array, nor: Vector3, col: Color, bind: int) -> void:
		for k in [0, 2, 1, 0, 3, 2]:  # (Godot's front faces: clockwise seen from outside)
			v.append(p[k])
			n.append(nor)
			c.append(col)
			uv.append(Vector2.ZERO)
			if weigh.is_valid():
				var bw: Array = weigh.call(p[k])
				b.append_array(bw[0])
				w.append_array(bw[1])
			else:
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

	## A lofted tube: rings along `dir` from `o` (rings: [t (metres along), rx, rz]), each an
	## ellipse across the axis, `sides` points round (from angle a0 to a1: a part ring - open
	## shapes, an open vest - is drawn both sides), capped at the ends when whole. Flat faces.
	func loft(o: Vector3, dir: Vector3, rings: Array, col: Color, bind: int, sides := 8, a0 := 0.0, a1 := TAU, caps := true, smooth := false) -> void:
		var start := v.size()
		_loft(o, dir, rings, col, bind, sides, a0, a1, caps)
		if smooth:
			# (round, not faceted: each vertex's normal out from the axis, tipped by the taper -
			# the pixel stage then shades it in bands, not crease lines)
			var y := dir.normalized()
			for i in range(start, v.size()):
				var rel := v[i] - o
				var radial := rel - y * rel.dot(y)
				if radial.length() < 0.02:
					n[i] = y if n[i].dot(y) > 0.0 else -y
					continue
				var along := rel.dot(y)
				var slope := 0.0
				for r in rings.size() - 1:
					var t0: float = rings[r][0]
					var t1: float = rings[r + 1][0]
					if (along - t0) * (along - t1) <= 1e-6 and absf(t1 - t0) > 1e-5:
						slope = -((float(rings[r + 1][1]) - float(rings[r][1])) / (t1 - t0))
						break
				var nn := (radial.normalized() + y * slope * smooth_tilt).normalized()
				n[i] = nn if n[i].dot(nn) >= 0.0 else -nn

	func _loft(o: Vector3, dir: Vector3, rings: Array, col: Color, bind: int, sides := 8, a0 := 0.0, a1 := TAU, caps := true) -> void:
		var y := dir.normalized()
		var x := (Vector3.RIGHT - y * y.x)
		if x.length() < 0.1:
			x = (Vector3.BACK - y * y.z)
		x = x.normalized()
		var z := x.cross(y)
		var whole := is_equal_approx(a1 - a0, TAU)
		var pts := []
		for r in rings:
			var ring := []
			var c: Vector3 = o + y * float(r[0])
			var n := sides if whole else sides + 1
			for k in n:
				var a := a0 + (a1 - a0) * float(k) / float(sides)
				ring.append(c + x * cos(a) * float(r[1]) + z * sin(a) * float(r[2]))
			pts.append(ring)
		for i in pts.size() - 1:
			var ra: Array = pts[i]
			var rb: Array = pts[i + 1]
			var c := o + y * (float(rings[i][0]) + float(rings[i + 1][0])) * 0.5
			for k in sides:
				var k2 := (k + 1) % ra.size() if whole else k + 1
				_face([ra[k], ra[k2], rb[k2], rb[k]], c, col, bind, not whole)
		if caps and whole:
			for e in [0, pts.size() - 1]:
				var ring: Array = pts[e]
				var cc: Vector3 = o + y * float(rings[e][0])
				var inner := cc - y * (1.0 if e == 0 else -1.0)
				for k in sides:
					_face([cc, ring[k], ring[(k + 1) % sides], cc], inner, col, bind, false)

	## A quad facing away from `inside` (and its back too when `both`).
	func _face(q: Array, inside: Vector3, col: Color, bind: int, both: bool) -> void:
		var nrm: Vector3 = ((q[1] - q[0]) as Vector3).cross(q[3] - q[0])
		if nrm.length() < 1e-10:
			nrm = ((q[2] - q[1]) as Vector3).cross(q[0] - q[1])
		nrm = nrm.normalized()
		var mid: Vector3 = (q[0] + q[1] + q[2] + q[3]) * 0.25
		if nrm.dot(mid - inside) < 0.0:
			q = [q[0], q[3], q[2], q[1]]
			nrm = -nrm
		quad(q, nrm, col, bind)
		if both:
			quad([q[0], q[3], q[2], q[1]], -nrm, col, bind)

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


# ---- hero (from a pixel-art reference: ~2.8 heads, spiky hair, vest, gloves, boots) --------
# Built in the rig's rest space, part by part; pair with a short-legged build
# (BUILD="1.05,1.0,1.0,1.0,0.72,1.0,1.0,1.0,0.1").

const HERO := {
	# (darker and richer than the reference's own pixels: the pixel stage lights the tops a
	# step up - the slate hair came out pale grey from above)
	hair = Color("161822"), hair_hi = Color("2a3043"), skin = Color("d3966c"), eye = Color("15141c"),
	shirt = Color("d6cdbb"), vest = Color("43281c"), belt = Color("2a1a14"),
	glove = Color("5a3523"), pants = Color("5f6b32"), boot = Color("4e2e1f"),
}


static func _hero(skin: Skin, skel: Skeleton3D) -> ArrayMesh:
	var bind := {}  # bone name -> [bind index, rest transform (mesh space)]
	for bi in skin.get_bind_count():
		var bone := skin.get_bind_bone(bi)
		var nm := skel.get_bone_name(bone) if bone >= 0 else String(skin.get_bind_name(bi))
		bind[nm] = [bi, skin.get_bind_pose(bi).affine_inverse()]
	var b := Builder.new()
	var C := HERO
	var aab := func(bone: String, lo: Vector3, hi: Vector3, col: Color) -> void:
		b.box(Transform3D.IDENTITY, (lo + hi) * 0.5, (hi - lo) * 0.5, col, bind[bone][0])
	# a limb segment: from t0 to t1 (0..1) of the way from this bone to the next, w x d thick
	var seg := func(bone: String, child: String, t0: float, t1: float, w: float, d: float, col: Color, extend := 0.0) -> void:
		var o: Vector3 = (bind[bone][1] as Transform3D).origin
		var e: Vector3 = (bind[child][1] as Transform3D).origin if child != "" else o
		var dir := (e - o).normalized() if child != "" else Vector3.DOWN
		var length := o.distance_to(e) if child != "" else extend
		var y := dir
		var x := (Vector3.RIGHT - y * y.x).normalized()
		var z := x.cross(y)
		var mid := o + dir * length * (t0 + t1) * 0.5
		b.box(Transform3D(Basis(x, y, z), mid), Vector3.ZERO, Vector3(w * 0.5, length * (t1 - t0) * 0.5, d * 0.5), col, bind[bone][0])

	# head: a big block, the face low on it; hair a mass over the crown and back, a fringe
	var head_start := b.v.size()
	aab.call("head", Vector3(-0.17, 1.31, -0.16), Vector3(0.17, 1.66, 0.16), C.skin)
	aab.call("head", Vector3(-0.19, 1.57, -0.13), Vector3(0.19, 1.76, 0.19), C.hair)      # crown
	aab.call("head", Vector3(-0.185, 1.37, 0.05), Vector3(0.185, 1.6, 0.195), C.hair)     # back
	for sx in [-1.0, 1.0]:
		aab.call("head", Vector3(minf(sx * 0.165, sx * 0.195), 1.43, -0.07), Vector3(maxf(sx * 0.165, sx * 0.195), 1.62, 0.17), C.hair)  # sides
		aab.call("head", Vector3(minf(sx * 0.17, sx * 0.19), 1.45, -0.03), Vector3(maxf(sx * 0.17, sx * 0.19), 1.52, 0.03), C.skin)    # ears
	aab.call("head", Vector3(-0.18, 1.58, -0.185), Vector3(0.12, 1.66, -0.15), C.hair)    # fringe
	aab.call("head", Vector3(-0.18, 1.5, -0.185), Vector3(-0.09, 1.6, -0.15), C.hair)     # a lock down the brow
	aab.call("head", Vector3(-0.1, 1.72, -0.12), Vector3(0.05, 1.77, 0.12), C.hair_hi)    # crown highlight
	# spikes: tapered blocks fanning up and back from the crown
	# spikes: chunky tapered tufts sweeping up and back from the crown (+x euler tilts back:
	# models face -Z), a couple flicking out at the sides
	var spikes := [
		[Vector3(-0.1, 1.72, -0.02), Vector3(0.55, 0.0, 0.35), 0.17, 0.085],
		[Vector3(0.03, 1.74, 0.0), Vector3(0.7, 0.0, -0.1), 0.2, 0.09],
		[Vector3(0.13, 1.71, 0.02), Vector3(0.6, 0.0, -0.55), 0.15, 0.08],
		[Vector3(-0.08, 1.68, 0.14), Vector3(1.2, 0.0, 0.25), 0.16, 0.085],
		[Vector3(0.09, 1.68, 0.14), Vector3(1.15, 0.0, -0.3), 0.15, 0.08],
		[Vector3(0.0, 1.58, 0.19), Vector3(1.6, 0.0, 0.0), 0.13, 0.08],
		[Vector3(-0.19, 1.64, 0.02), Vector3(0.4, 0.0, 1.15), 0.1, 0.06],
		[Vector3(0.19, 1.64, 0.04), Vector3(0.4, 0.0, -1.15), 0.1, 0.06],
	]
	for sp in spikes:
		var xf := Transform3D(Basis.from_euler(sp[1]), sp[0])
		var h: float = sp[2] * 0.5
		var w: float = sp[3]
		b.frustum(xf, Vector3(0, h, 0), h, Vector2(w * 0.5, w * 0.5), Vector2(0.01, 0.01), C.hair, bind["head"][0])
	for sx in [-1.0, 1.0]:
		aab.call("head", Vector3(sx * 0.07 - 0.022, 1.45, -0.172), Vector3(sx * 0.07 + 0.022, 1.52, -0.158), C.eye)  # eyes
	# (the head turned up to the camera, as pixel artists draw it: the overhead view shows the
	# face, not just the crown) - about the neck
	var tilt := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(18.0)), Vector3.ZERO)
	var pivot := Vector3(0.0, 1.36, 0.0)
	for i in range(head_start, b.v.size()):
		b.v[i] = pivot + tilt * (b.v[i] - pivot)
		b.n[i] = tilt.basis * b.n[i]
	aab.call("neck", Vector3(-0.05, 1.29, -0.05), Vector3(0.05, 1.34, 0.05), C.skin)
	# torso: shirt, the open vest over it (front panels apart, back, sides), belt, trousers
	aab.call("chest", Vector3(-0.15, 1.05, -0.09), Vector3(0.15, 1.33, 0.09), C.shirt)
	aab.call("chest", Vector3(-0.158, 1.04, 0.06), Vector3(0.158, 1.32, 0.1), C.vest)
	for sx in [-1.0, 1.0]:
		aab.call("chest", Vector3(minf(sx * 0.04, sx * 0.158), 1.0, -0.1), Vector3(maxf(sx * 0.04, sx * 0.158), 1.3, -0.07), C.vest)
		aab.call("chest", Vector3(minf(sx * 0.13, sx * 0.16), 1.02, -0.09), Vector3(maxf(sx * 0.13, sx * 0.16), 1.31, 0.09), C.vest)
	aab.call("spine", Vector3(-0.14, 0.91, -0.085), Vector3(0.14, 1.06, 0.085), C.shirt)
	aab.call("hips", Vector3(-0.148, 0.86, -0.095), Vector3(0.148, 0.92, 0.095), C.belt)
	aab.call("hips", Vector3(-0.14, 0.76, -0.088), Vector3(0.14, 0.87, 0.088), C.pants)
	# arms: sleeves, brown cuffs, big gloves
	for sd in ["L", "R"]:
		seg.call("upper_arm_" + sd, "forearm_" + sd, -0.05, 1.0, 0.105, 0.105, C.shirt)
		seg.call("forearm_" + sd, "hand_" + sd, 0.0, 0.5, 0.1, 0.1, C.shirt)
		seg.call("forearm_" + sd, "hand_" + sd, 0.5, 1.0, 0.125, 0.125, C.glove)
		var ho: Vector3 = (bind["hand_" + sd][1] as Transform3D).origin
		var fo: Vector3 = (bind["forearm_" + sd][1] as Transform3D).origin
		var hd := (ho - fo).normalized()
		var hy := hd
		var hx := (Vector3.RIGHT - hy * hy.x).normalized()
		b.box(Transform3D(Basis(hx, hy, hx.cross(hy)), ho + hd * 0.06), Vector3.ZERO, Vector3(0.07, 0.07, 0.06), C.glove, bind["hand_" + sd][0])
		# legs: trousers, tall boots
		seg.call("thigh_" + sd, "shin_" + sd, 0.0, 1.0, 0.135, 0.14, C.pants)
		seg.call("shin_" + sd, "foot_" + sd, 0.0, 0.45, 0.125, 0.13, C.pants)
		seg.call("shin_" + sd, "foot_" + sd, 0.42, 1.0, 0.14, 0.15, C.boot)
		var fx: float = (bind["foot_" + sd][1] as Transform3D).origin.x
		aab.call("foot_" + sd, Vector3(fx - 0.075, -0.005, -0.17), Vector3(fx + 0.075, 0.11, 0.08), C.boot)
	return b.mesh()


# ---- sculpt: the reference's body shape in lofted segments -----------------------------------
# Measured off the reference (in its pixels): legs 160, torso 95, head 135 (chin to crown), face
# 104 wide, hair 170 with its spikes, legs ~55 each and splayed, big fists and boots. At the
# rig's scale (legs 0.85 m) that's a 2.2 m chibi - pair with BUILD height 0.8:
# BUILD="0.8,1.0,1.0,1.0,1.0,1.0,1.0,1.0,0.1".

static func _sculpt(skin: Skin, skel: Skeleton3D) -> ArrayMesh:
	var bind := {}
	for bi in skin.get_bind_count():
		var bone := skin.get_bind_bone(bi)
		var nm := skel.get_bone_name(bone) if bone >= 0 else String(skin.get_bind_name(bi))
		bind[nm] = [bi, skin.get_bind_pose(bi).affine_inverse()]
	var b := Builder.new()
	var C := HERO
	var org := func(bone: String) -> Vector3:
		return (bind[bone][1] as Transform3D).origin
	var bi_of := func(bone: String) -> int:
		return int(bind[bone][0])

	# head (rest space, about the head bone): a rounded block, widest at the cheekbones
	var head_start := b.v.size()
	var hb: int = bi_of.call("head")
	b.loft(Vector3(0, 1.3, 0.0), Vector3.UP, [[0.0, 0.13, 0.12], [0.06, 0.21, 0.19], [0.15, 0.26, 0.23], [0.28, 0.27, 0.24], [0.38, 0.24, 0.22], [0.46, 0.15, 0.15]], C.skin, hb, 10)
	# hair: a cap over the crown and forehead, a mass down the back, spiky tufts, a fringe
	b.loft(Vector3(0, 1.58, 0.02), Vector3.UP, [[0.0, 0.285, 0.265], [0.1, 0.28, 0.26], [0.2, 0.24, 0.23], [0.28, 0.15, 0.15], [0.31, 0.04, 0.04]], C.hair, hb, 10)
	b.loft(Vector3(0, 1.36, 0.1), Vector3.UP, [[0.0, 0.2, 0.13], [0.12, 0.27, 0.17], [0.26, 0.28, 0.18]], C.hair, hb, 10)
	var tufts := [
		# [base, direction, length, base radius]
		[Vector3(-0.1, 1.82, 0.0), Vector3(-0.35, 1.0, 0.45), 0.24, 0.08],
		[Vector3(0.04, 1.85, 0.03), Vector3(0.05, 1.0, 0.7), 0.27, 0.085],
		[Vector3(0.14, 1.8, 0.0), Vector3(0.5, 0.9, 0.5), 0.22, 0.075],
		[Vector3(-0.08, 1.72, 0.2), Vector3(-0.2, 0.55, 1.0), 0.24, 0.08],
		[Vector3(0.1, 1.72, 0.2), Vector3(0.3, 0.5, 1.0), 0.22, 0.075],
		[Vector3(0.0, 1.58, 0.26), Vector3(0.0, 0.1, 1.0), 0.2, 0.075],
		[Vector3(-0.26, 1.7, 0.04), Vector3(-1.0, 0.45, 0.25), 0.16, 0.06],
		[Vector3(0.26, 1.7, 0.06), Vector3(1.0, 0.4, 0.3), 0.15, 0.06],
		[Vector3(-0.2, 1.84, -0.1), Vector3(-0.5, 1.0, -0.2), 0.17, 0.06],
	]
	for t in tufts:
		var l: float = t[2]
		var r: float = t[3]
		b.loft(t[0], t[1], [[0.0, r, r], [l * 0.45, r * 0.7, r * 0.7], [l, 0.008, 0.008]], C.hair, hb, 6)
	# fringe: locks hanging down over the brow, one longer at the side
	for f in [[Vector3(-0.15, 1.7, -0.2), 0.16], [Vector3(-0.04, 1.7, -0.24), 0.11], [Vector3(0.08, 1.7, -0.23), 0.12], [Vector3(0.19, 1.68, -0.17), 0.14]]:
		b.loft(f[0], Vector3(0.0, -1.0, -0.35), [[0.0, 0.055, 0.035], [float(f[1]), 0.008, 0.008]], C.hair, hb, 6)
	# eyes (big, dark, a light glint) and ears
	for sx in [-1.0, 1.0]:
		var ex: float = sx * 0.1
		b.box(Transform3D.IDENTITY, Vector3(ex, 1.49, -0.245), Vector3(0.028, 0.045, 0.012), C.eye, hb)
		b.box(Transform3D.IDENTITY, Vector3(ex + 0.01, 1.515, -0.257), Vector3(0.01, 0.012, 0.004), Color("f4efe6"), hb)
		b.loft(Vector3(sx * 0.26, 1.48, 0.02), Vector3(sx, 0.0, 0.0), [[0.0, 0.05, 0.035], [0.035, 0.035, 0.025]], C.skin, hb, 6)
	# (the head turned up to the camera, about the neck)
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(15.0))
	var pivot := Vector3(0.0, 1.33, 0.0)
	for i in range(head_start, b.v.size()):
		b.v[i] = pivot + tilt * (b.v[i] - pivot)
		b.n[i] = tilt * b.n[i]
	b.loft(Vector3(0, 1.27, 0), Vector3.UP, [[0.0, 0.07, 0.065], [0.08, 0.065, 0.06]], C.skin, bi_of.call("neck"), 8)

	# torso: shirt (waist to shoulders, a little barrel), the open vest over it, belt, seat
	var ch: int = bi_of.call("chest")
	b.loft(Vector3(0, 0.97, 0), Vector3.UP, [[0.0, 0.2, 0.13], [0.12, 0.21, 0.14], [0.25, 0.225, 0.145], [0.33, 0.215, 0.14], [0.37, 0.13, 0.1]], C.shirt, ch, 10)
	b.loft(Vector3(0, 0.96, 0), Vector3.UP, [[0.0, 0.215, 0.145], [0.12, 0.225, 0.155], [0.25, 0.24, 0.16], [0.33, 0.228, 0.152]], C.vest, ch, 12, deg_to_rad(-60.0), deg_to_rad(240.0))
	b.loft(Vector3(0, 0.9, 0), Vector3.UP, [[0.0, 0.205, 0.14], [0.1, 0.2, 0.135]], C.shirt, bi_of.call("spine"), 10)
	var hp: int = bi_of.call("hips")
	b.loft(Vector3(0, 0.84, 0), Vector3.UP, [[0.0, 0.215, 0.148], [0.07, 0.215, 0.148]], C.belt, hp, 10)
	b.loft(Vector3(0, 0.7, 0), Vector3.UP, [[0.0, 0.17, 0.12], [0.06, 0.21, 0.14], [0.15, 0.205, 0.138]], C.pants, hp, 10)

	for sd in ["L", "R"]:
		var sx: float = -1.0 if sd == "L" else 1.0
		# arms: a full sleeve, a sleeve to the cuff, a big cuff, a big gloved fist
		var ua: Vector3 = org.call("upper_arm_" + sd)
		var fa: Vector3 = org.call("forearm_" + sd)
		var ha: Vector3 = org.call("hand_" + sd)
		b.loft(ua + Vector3(sx * 0.02, 0, 0), fa - ua, [[-0.02, 0.07, 0.07], [0.06, 0.085, 0.082], [ua.distance_to(fa) * 0.6, 0.08, 0.078], [ua.distance_to(fa), 0.068, 0.068]], C.shirt, bi_of.call("upper_arm_" + sd), 8)
		var fl := fa.distance_to(ha)
		b.loft(fa, ha - fa, [[0.0, 0.068, 0.068], [fl * 0.45, 0.065, 0.065]], C.shirt, bi_of.call("forearm_" + sd), 8)
		b.loft(fa, ha - fa, [[fl * 0.42, 0.085, 0.085], [fl * 0.55, 0.09, 0.09], [fl, 0.078, 0.078]], C.glove, bi_of.call("forearm_" + sd), 8)
		b.loft(ha - (ha - fa).normalized() * 0.01, ha - fa, [[0.0, 0.08, 0.075], [0.06, 0.1, 0.085], [0.14, 0.09, 0.075], [0.17, 0.05, 0.045]], C.glove, bi_of.call("hand_" + sd), 8)
		# legs: trouser legs set out a little (the stance), calves, tall boots wider at the top
		var th: Vector3 = org.call("thigh_" + sd)
		var sh: Vector3 = org.call("shin_" + sd)
		var ft: Vector3 = org.call("foot_" + sd)
		var out := Vector3(sx * 0.04, 0, 0)
		var tl := th.distance_to(sh)
		b.loft(th + out, sh - th, [[-0.04, 0.12, 0.12], [0.08, 0.125, 0.125], [tl * 0.7, 0.105, 0.11], [tl, 0.095, 0.1]], C.pants, bi_of.call("thigh_" + sd), 8)
		var sl := sh.distance_to(ft)
		b.loft(sh + out, ft - sh, [[0.0, 0.095, 0.1], [sl * 0.3, 0.1, 0.108], [sl * 0.45, 0.095, 0.1]], C.pants, bi_of.call("shin_" + sd), 8)
		b.loft(sh + out, ft - sh, [[sl * 0.42, 0.112, 0.118], [sl * 0.5, 0.115, 0.12], [sl * 0.8, 0.1, 0.105], [sl + 0.02, 0.1, 0.11]], C.boot, bi_of.call("shin_" + sd), 8)
		# the boot's foot: heel to a rounded toe
		b.loft(Vector3(ft.x + out.x, 0.06, 0.08), Vector3.FORWARD, [[0.0, 0.08, 0.06], [0.1, 0.09, 0.065], [0.22, 0.085, 0.055], [0.27, 0.06, 0.04]], C.boot, bi_of.call("foot_" + sd), 8)
	return b.mesh()


# ---- wanderer: a small hooded figure in a long cloak (an isometric pixel-art reference) ------
# The cloak a bell from the shoulders to mid-shin, its cloth weighted chest -> hips -> thighs so
# the hem swings with the stride; a short mantle over the shoulders (the lighter band the top
# light catches); a dark hood, the face a sliver in it; dark legs below. No arms - they're
# inside the cloak.

const WANDERER := {
	cloak = Color("b33a22"), mantle = Color("b33a22"), lining = Color("3e1712"),
	hood = Color("2a2d3a"), face = Color("b08a72"), legs = Color("23252f"), boot = Color("1b1c24"),
}


static func _wanderer(skin: Skin, skel: Skeleton3D) -> ArrayMesh:
	var bind := {}
	for bi in skin.get_bind_count():
		var bone := skin.get_bind_bone(bi)
		var nm := skel.get_bone_name(bone) if bone >= 0 else String(skin.get_bind_name(bi))
		bind[nm] = [bi, skin.get_bind_pose(bi).affine_inverse()]
	var b := Builder.new()
	var C := WANDERER
	b.smooth_tilt = 0.3
	var org := func(bone: String) -> Vector3:
		return (bind[bone][1] as Transform3D).origin
	var bi_of := func(bone: String) -> int:
		return int(bind[bone][0])

	# legs: slim and dark, only the shins really show
	for sd in ["L", "R"]:
		var th: Vector3 = org.call("thigh_" + sd)
		var sh: Vector3 = org.call("shin_" + sd)
		var ft: Vector3 = org.call("foot_" + sd)
		b.loft(th, sh - th, [[-0.02, 0.085, 0.085], [th.distance_to(sh), 0.065, 0.07]], C.legs, bi_of.call("thigh_" + sd), 6)
		var sl := sh.distance_to(ft)
		b.loft(sh, ft - sh, [[0.0, 0.065, 0.07], [sl * 0.6, 0.06, 0.065], [sl + 0.02, 0.07, 0.075]], C.legs, bi_of.call("shin_" + sd), 6)
		b.loft(Vector3(ft.x, 0.05, 0.06), Vector3.FORWARD, [[0.0, 0.065, 0.05], [0.12, 0.07, 0.05], [0.2, 0.05, 0.035]], C.boot, bi_of.call("foot_" + sd), 6)

	# the cloak's cloth: chest at the shoulders, spine, hips, then more and more the nearer
	# thigh towards the hem
	var xl: float = org.call("thigh_L").x
	var xr: float = org.call("thigh_R").x
	var ch: int = bi_of.call("chest")
	var sp: int = bi_of.call("spine")
	var hp: int = bi_of.call("hips")
	var tl: int = bi_of.call("thigh_L")
	var tr: int = bi_of.call("thigh_R")
	b.weigh = func(p: Vector3) -> Array:
		if p.y >= 1.12:
			return [[ch, 0, 0, 0], [1.0, 0.0, 0.0, 0.0]]
		if p.y >= 0.95:
			var a := (p.y - 0.95) / 0.17
			return [[ch, sp, 0, 0], [a, 1.0 - a, 0.0, 0.0]]
		if p.y >= 0.82:
			var a := (p.y - 0.82) / 0.13
			return [[sp, hp, 0, 0], [a, 1.0 - a, 0.0, 0.0]]
		var leg := clampf((0.82 - p.y) / 0.4, 0.0, 1.0) * 0.6
		var t := clampf((p.x - xl) / (xr - xl), 0.0, 1.0)
		return [[hp, tl, tr, 0], [1.0 - leg, leg * (1.0 - t), leg * t, 0.0]]
	# (rings: height, half width, half depth; the lower rings trail back a little)
	var bell := [[1.36, 0.09, 0.08], [1.3, 0.17, 0.14], [1.16, 0.22, 0.17], [0.96, 0.26, 0.2], [0.74, 0.28, 0.215], [0.54, 0.275, 0.21], [0.44, 0.25, 0.19]]
	var rings := []
	for r in bell:
		rings.append([float(r[0]) - 0.44, r[1], r[2]])
	b.loft(Vector3(0, 0.44, 0.02), Vector3.UP, rings, C.cloak, -1, 14, 0.0, TAU, false, true)
	# its inside, darker (seen up under the hem)
	var inner := []
	for r in bell.slice(3):
		inner.append([float(r[0]) - 0.44, float(r[1]) - 0.012, float(r[2]) - 0.012])
	var at := b.v.size()
	b.loft(Vector3(0, 0.44, 0.02), Vector3.UP, inner, C.lining, -1, 12, 0.0, TAU, false)
	for i in range(at, b.v.size(), 3):  # (turned inward)
		var tmp := b.v[i + 1]
		b.v[i + 1] = b.v[i + 2]
		b.v[i + 2] = tmp
		for k in 3:
			b.n[i + k] = -b.n[i + k]
	# the mantle over the shoulders
	b.loft(Vector3(0, 1.08, 0.01), Vector3.UP, [[0.0, 0.265, 0.205], [0.08, 0.25, 0.195], [0.2, 0.2, 0.165], [0.27, 0.12, 0.11], [0.3, 0.095, 0.09]], C.mantle, -1, 14, 0.0, TAU, false, true)
	b.weigh = Callable()

	# the hood: a rounded cowl set back on the head, a soft peak behind; the face a sliver
	var hb: int = bi_of.call("head")
	b.box(Transform3D.IDENTITY, Vector3(0, 1.46, -0.12), Vector3(0.075, 0.06, 0.04), C.face, hb)
	b.loft(Vector3(0, 1.34, 0.03), Vector3.UP, [[0.0, 0.12, 0.12], [0.07, 0.145, 0.15], [0.17, 0.15, 0.16], [0.26, 0.125, 0.14], [0.32, 0.07, 0.09], [0.35, 0.02, 0.03]], C.hood, hb, 10, 0.0, TAU, true, true)
	b.loft(Vector3(0, 1.58, 0.1), Vector3(0, 0.5, 1.0), [[0.0, 0.07, 0.07], [0.09, 0.01, 0.01]], C.hood, hb, 6)
	return b.mesh()


# ---- paper: a 2D paper doll cut from the reference sprite ---------------------------------
# The 3D body hidden; each part of the sprite a flat card pinned to its bone at the joint,
# facing the camera and turning in the screen's plane with the bone (tests/pixel/
# paper_part.gdshader), mirrored when the figure faces left. Sprite tests/pixel/paper_ref.png
# (the reference, background keyed out), 272 x 506; its legs (hip to sole) 145 px.

const PAPER_PARTS := [
	# [bone, rect x0 y0 x1 y1 (sprite px), joint (px), down: "child" / "down", child, layer,
	#  the segment's length in the sprite (joint to the next joint, px; 0: not stretched)]
	["thigh_R", Vector4(92, 330, 150, 405), Vector2(126, 334), "child", "shin_R", 0.0, 70.0],
	["thigh_L", Vector4(150, 330, 210, 405), Vector2(174, 334), "child", "shin_L", 0.0, 70.0],
	["shin_R", Vector4(56, 400, 128, 480), Vector2(108, 404), "child", "foot_R", 0.004, 64.0],
	["shin_L", Vector4(140, 400, 208, 480), Vector2(166, 404), "child", "foot_L", 0.004, 64.0],
	["hips", Vector4(100, 318, 200, 372), Vector2(150, 322), "down", "", 0.01, 0.0],
	["spine", Vector4(110, 214, 192, 322), Vector2(150, 306), "down", "", 0.02, 0.0],
	["upper_arm_R", Vector4(54, 226, 110, 300), Vector2(98, 240), "child", "forearm_R", 0.03, 58.0],
	["upper_arm_L", Vector4(192, 236, 232, 300), Vector2(200, 248), "child", "forearm_L", 0.03, 50.0],
	["forearm_R", Vector4(36, 290, 100, 374), Vector2(86, 298), "child", "hand_R", 0.035, 50.0],
	["forearm_L", Vector4(192, 290, 244, 366), Vector2(206, 298), "child", "hand_L", 0.035, 44.0],
	["head", Vector4(52, 64, 246, 228), Vector2(152, 214), "down", "", 0.06, 0.0],
]


static func _paper(actor: Node) -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://tests/pixel/paper_ref.png"))
	var tex := ImageTexture.create_from_image(img)
	var iw := float(img.get_width())
	var ih := float(img.get_height())
	var shader: Shader = load("res://tests/pixel/paper_part.gdshader")
	for sk in actor.find_children("*", "Skeleton3D", true, false):
		var skel := sk as Skeleton3D
		for mi in skel.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).visible = false
		var mi0: MeshInstance3D = null
		for mi in skel.find_children("*", "MeshInstance3D", false, false):
			if (mi as MeshInstance3D).skin:
				mi0 = mi
		var skin := mi0.skin if mi0 else null
		var rest := {}
		for bi in skel.get_bone_count():
			rest[skel.get_bone_name(bi)] = skel.get_bone_global_rest(bi)
		# metres per sprite pixel: the sprite (410 px, crown to sole) drawn 1.8 m tall; each limb
		# card stretched along its bone to reach the next joint (the rig's lengths, as built)
		var spx := 1.8 / 410.0
		var gscale := skel.global_transform.basis.get_scale().x
		var doll := Node3D.new()
		doll.set_script(load("res://tests/pixel/paper_doll.gd"))
		doll.name = "PaperDoll"
		skel.add_child(doll)
		doll.set("skel", skel)
		var list: Array[GeometryInstance3D] = []
		var scale := skel.global_transform.basis.get_scale().x
		for p in PAPER_PARTS:
			var bone: String = p[0]
			var bi := skel.find_bone(bone)
			if bi < 0:
				continue
			var r: Vector4 = p[1]
			var j: Vector2 = p[2]
			var rb: Transform3D = rest[bone]
			var down := Vector3.DOWN
			if p[3] == "child":
				down = ((rest[p[4]] as Transform3D).origin - rb.origin).normalized()
			var att := BoneAttachment3D.new()
			att.bone_name = bone
			skel.add_child(att)
			var card := MeshInstance3D.new()
			card.mesh = QuadMesh.new()
			card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			card.extra_cull_margin = 4.0
			var m := ShaderMaterial.new()
			m.shader = shader
			m.set_shader_parameter(&"tex", tex)
			m.set_shader_parameter(&"uv_rect", Vector4(r.x / iw, r.y / ih, (r.z - r.x) / iw, (r.w - r.y) / ih))
			var stretch := 1.0
			if float(p[6]) > 0.0 and p[4] != "":
				var blen := skel.get_bone_global_pose(bi).origin.distance_to(skel.get_bone_global_pose(skel.find_bone(p[4])).origin) * gscale
				stretch = clampf(blen / (float(p[6]) * spx), 0.5, 2.5)
			m.set_shader_parameter(&"size", Vector2((r.z - r.x) * spx, (r.w - r.y) * spx * stretch))
			m.set_shader_parameter(&"pivot", Vector2((j.x - r.x) / (r.z - r.x), (j.y - r.y) / (r.w - r.y)))
			m.set_shader_parameter(&"axis_local", rb.basis.inverse() * down)
			m.set_shader_parameter(&"layer", float(p[5]) * scale)
			card.material_override = m
			att.add_child(card)
			list.append(card)
		doll.set("parts", list)
