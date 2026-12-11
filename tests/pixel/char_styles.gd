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
	if parts[0] == "townsfolk":
		# (a preset's build: height, head and legs over the wanderer's own)
		var pre: Dictionary = slim(TOWNSFOLK.get(parts[1] if parts.size() > 1 else "", TOWNSFOLK["lanky"]))
		var bd := WANDERER_BUILD.duplicate()
		bd[0] = float(WANDERER_BUILD[0]) * float(pre.get("height", 1.0))
		bd[1] = float(pre.get("head", 1.0))
		bd[4] = float(pre.get("legs", 1.0))
		bd[2] = float(WANDERER_BUILD[2]) * float(pre.get("limbs", 1.0))  # (heavy bodies: thicker limbs)
		actor.set_meta(&"pixel_build", bd)
	if parts[0] == "wanderer":
		# (its own build: the room's default - made for the stock model - deepened the limbs 1.3x
		# front to back and lengthened the thighs 6%: side-on the shins read chunky and stretched)
		actor.set_meta(&"pixel_build", WANDERER_BUILD)
	for sk in actor.find_children("*", "Skeleton3D", true, false):
		style_skeleton(sk as Skeleton3D, style)
		if parts[0] in ["wanderer", "townsfolk"]:
			for rv in actor.get_tree().root.find_children("*", "", true, false):
				if rv.has_method(&"_apply_proportions"):
					rv.call(&"_apply_proportions", actor, sk)
					break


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
					# ("wanderer:bare": the body alone - no poncho, no hood)
					# ("wanderer:down": the hood down, bunched up behind the head, hair showing)
					mesh = _wanderer(m.skin, skel, parts.size() > 1 and parts[1] == "bare", parts.size() > 1 and parts[1] == "down")
				"townsfolk":
					# ("townsfolk:<preset>": the wanderer's bare body reshaped and dressed - TOWNSFOLK)
					mesh = _townsfolk(m.skin, skel, slim(TOWNSFOLK.get(parts[1] if parts.size() > 1 else "", TOWNSFOLK["lanky"])))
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
			if parts[0] in ["wanderer", "townsfolk"] and mat is ShaderMaterial:
				m.set_surface_override_material(0, null)
				# (lit from the screen's upper left, as a sprite is drawn - the sun's often
				# overhead, leaving a cloak's upright sides all one tone)
				mat = mat.duplicate()
				(mat as ShaderMaterial).set_shader_parameter(&"key_view", float(OS.get_environment("KEY_VIEW")) if OS.get_environment("KEY_VIEW") != "" else 1.0)
				# (from the left and above, little towards the viewer: lit left, shaded right)
				var kd := OS.get_environment("KEY_DIR").split_floats(",") if OS.get_environment("KEY_DIR") != "" else PackedFloat64Array([-0.8, 0.5, 0.3])
				(mat as ShaderMaterial).set_shader_parameter(&"key_dir", Vector3(kd[0], kd[1], kd[2]))
			mesh.surface_set_material(0, mat)
			if parts[0] == "wanderer" and mesh.get_surface_count() > 1 and mat is ShaderMaterial:
				# (the back emblem: the cloak's material, the image instead of vertex colours,
				# its clear texels cut out)
				var em := (mat as ShaderMaterial).duplicate() as ShaderMaterial
				em.set_shader_parameter(&"albedo_texture", load("res://characters/textures/wanderer_emblem.png"))
				em.set_shader_parameter(&"albedo_color", Color.WHITE)
				em.set_shader_parameter(&"use_vertex_color", false)
				em.set_shader_parameter(&"untextured", false)
				em.set_shader_parameter(&"alpha_cut", true)
				em.set_shader_parameter(&"detail_part", true)  # (drawn at the full render size in pixel art)
				mesh.surface_set_material(1, em)
			m.mesh = mesh
			m.set_meta(&"pixel_recoloured", true)
		if parts[0] == "wanderer" and not (parts.size() > 1 and parts[1] == "bare"):
			_wanderer_eyes(skel)
		if parts[0] == "townsfolk":
			# (the wanderer's eyes - a dark block, one glowing pixel - each body its own colour)
			var tp: Dictionary = TOWNSFOLK.get(parts[1] if parts.size() > 1 else "", TOWNSFOLK["lanky"])
			# (remade 1+: the right eye a grown lens, glowing the graft's green)
			_wanderer_eyes(skel, tp.get("glow", Color(1.0, 0.85, 0.5)), GRAFT_GLOW if int(tp.get("remade", 0)) >= 1 else Color(0, 0, 0, 0))
			if "lantern" in tp.get("wear", []):
				_gear_glow(skel, "hand_R", Vector3(0.0, -0.26, 0.0), Vector3(0.07, 0.1, 0.07), LANTERN_GLOW)
		# (the stock face's eye blocks: the puppet draws its own)
		if parts[0] in ["puppet", "cloak", "hero", "sculpt", "wanderer", "townsfolk"]:
			for f in skel.find_children("PixelFace", "BoneAttachment3D", true, false):
				f.queue_free()


## A glowing part of a townsperson's gear (a lantern's glass): a box `half` at `offset` below
## the bone's rest position, on that bone, drawn as light.
static func _gear_glow(skel: Skeleton3D, bone_name: String, offset: Vector3, half: Vector3, col: Color) -> void:
	var skin: Skin = null
	for mi in skel.find_children("*", "MeshInstance3D", false, false):
		if (mi as MeshInstance3D).skin:
			skin = (mi as MeshInstance3D).skin
	if skin == null:
		return
	for bi in skin.get_bind_count():
		var bone := skin.get_bind_bone(bi)
		var nm := skel.get_bone_name(bone) if bone >= 0 else String(skin.get_bind_name(bi))
		if nm != bone_name:
			continue
		var bind := skin.get_bind_pose(bi)  # (rest model space -> bone space)
		var att := BoneAttachment3D.new()
		att.name = "GearGlow_" + bone_name
		att.bone_name = bone_name
		skel.add_child(att)
		# (the FX glow, as a street lamp's glass: an area of light - an actor glow part is drawn
		# as one pixel, like the eyes, and a lantern came out a dot)
		var mat := ShaderMaterial.new()
		mat.shader = load("res://addons/n64_runtime/shaders/n64_fx_glow.gdshader")
		mat.set_shader_parameter(&"on_top", true)
		mat.set_shader_parameter(&"tint", Color(col.r, col.g, col.b, 1.0))
		var st := SurfaceTool.new()  # (white vertex colours: the glow multiplies by them)
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		preload("res://game/world/animals/fauna.gd")._box(st, Vector3.ZERO, half, Color.WHITE)
		var mi := MeshInstance3D.new()
		mi.set_script(preload("res://game/world/props/night_glow.gd"))  # (lit with the lamps)
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.transform = Transform3D(Basis.IDENTITY, bind * (bind.affine_inverse().origin + offset))
		att.add_child(mi)
		return


## The wanderer's eyes: a glowing cyan dot on each eye block (unlit - the pixel stage's glow
## code makes each exactly one pixel, never toned or darkened by the hour), on the head bone.
const WANDERER_GLOW := Color(0.55, 1.0, 1.0)


static func _wanderer_eyes(skel: Skeleton3D, glow := WANDERER_GLOW, right := Color(0, 0, 0, 0)) -> void:
	var old := skel.get_node_or_null(^"WandererEyes")
	if old:
		old.free()
	var skin: Skin = null
	for mi in skel.find_children("*", "MeshInstance3D", false, false):
		if (mi as MeshInstance3D).skin:
			skin = (mi as MeshInstance3D).skin
	if skin == null:
		return
	var bind_pose := Transform3D.IDENTITY
	var found := false
	for bi in skin.get_bind_count():
		var bone := skin.get_bind_bone(bi)
		var nm := skel.get_bone_name(bone) if bone >= 0 else String(skin.get_bind_name(bi))
		if nm == "head":
			bind_pose = skin.get_bind_pose(bi)
			found = true
	if not found:
		return
	var att := BoneAttachment3D.new()
	att.name = "WandererEyes"
	att.bone_name = "head"
	skel.add_child(att)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://addons/n64_runtime/shaders/n64_actor.gdshader")
	var col := glow
	if OS.has_feature("editor") and OS.get_environment("EYE_GLOW") != "":
		col = Color(OS.get_environment("EYE_GLOW"))  # (renders: try a colour)
	mat.set_shader_parameter(&"albedo_color", col)
	mat.set_shader_parameter(&"glow_part", true)
	mat.set_shader_parameter(&"untextured", true)
	var box := BoxMesh.new()
	box.size = Vector3(0.03, 0.035, 0.004)  # (over the resolve samples' spacing: always seen)
	var lens_mat: ShaderMaterial = null
	if right.a > 0.0:
		lens_mat = mat.duplicate()
		lens_mat.set_shader_parameter(&"albedo_color", right)
	# One mesh for the pair, set at the middle between them (n64_actor places each eye on screen
	# from that one middle - a game pixel each side, on the same row; two separate dots each
	# worked their own middle out and juggled up and down a row as the head bobbed in a run).
	# A surface per eye, so the lens eye keeps its own colour.
	# (the eye blocks' front, rest model space -> head bone space by the bind pose; just proud
	# of the face's eye blocks - their front -0.135 - and inside the hood's front edge, -0.14
	# at eye height: proud of that, they showed past the hood's outline from behind)
	var mid := bind_pose * Vector3(0.0, 1.51, -0.134)
	var half := bind_pose.basis * Vector3(0.045, 0.0, 0.0)
	var am := ArrayMesh.new()
	for sx in [-1.0, 1.0]:
		var st := SurfaceTool.new()
		st.append_from(box, 0, Transform3D(bind_pose.basis, half * sx))
		st.commit(am)
	var eyes := MeshInstance3D.new()
	eyes.name = "Eyes"
	eyes.mesh = am
	eyes.set_surface_override_material(0, mat)
	eyes.set_surface_override_material(1, lens_mat if lens_mat else mat)
	eyes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eyes.set_instance_shader_parameter(&"eye_half", half)
	eyes.transform = Transform3D(Basis.IDENTITY, mid)
	att.add_child(eyes)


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
	## Bodies drawn round (lathed), not square: a whole 4-sided loft becomes this many sides,
	## its flats at the square's flats (the same width seen front-on or side-on - a square with
	## corners on the diagonals reads its flats at 0.707 of the corner radius; an n-gon turned
	## flat-on at cos(pi / n)). 0: as asked.
	var round_sides := 0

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

	## A quad of cloth with its own vertex normals (smooth), outside `col`, inside `inner` -
	## faced by its normals (the outside is where they point).
	func quad_smooth(q: Array, ns: Array, col: Color, inner: Color) -> void:
		var fn: Vector3 = ((q[1] - q[0]) as Vector3).cross(q[3] - q[0])
		var avg: Vector3 = ns[0] + ns[1] + ns[2] + ns[3]
		var p := q
		var pn := ns
		# (as _face: quad() gives the outside when the cross above points outward)
		if fn.dot(avg) < 0.0:
			p = [q[0], q[3], q[2], q[1]]
			pn = [ns[0], ns[3], ns[2], ns[1]]
		var at := v.size()
		quad(p, Vector3.UP, col, 0)
		for k in 6:
			n[at + k] = pn[[0, 2, 1, 0, 3, 2][k]]
		# the inside: reversed, normals in
		at = v.size()
		quad([p[0], p[3], p[2], p[1]], Vector3.UP, inner, 0)
		for k in 6:
			n[at + k] = -([pn[0], pn[3], pn[2], pn[1]][[0, 2, 1, 0, 3, 2][k]] as Vector3)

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
		if round_sides > 4 and sides == 4 and is_equal_approx(a1 - a0, TAU):
			var k := 0.7071 / cos(PI / round_sides)
			var rr := []
			for r in rings:
				rr.append([r[0], float(r[1]) * k, float(r[2]) * k])
			rings = rr
			sides = round_sides
			a0 = PI / round_sides
			a1 = a0 + TAU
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


# ---- wanderer: a hooded poncho over a dark suit (an isometric pixel-art figure + a poncho
# photo) -------------------------------------------------------------------------------------
# The poncho a draped sheet: from the neck over the shoulders, its sides hanging over the
# upper arms to the elbows (the forearms come out below), front and back longer, to the upper
# thigh; a light stripe and a dark border at the hem. Its cloth is weighted: the middle to the
# chest / spine / hips (the hem a little to the thighs, so it sways with the stride), the
# sides to the upper arms - raise the arms (a T-pose) and the sides lift with them. The hood
# is the same cloth, open at the face. Under it a dark suit: sleeves, gloves... legs, boots.

## The wanderer's build (PixelRoomView._apply_proportions: height, head, limb width, torso
## width, legs, torso depth, feet, limb depth, posture): the room's default but the limbs no
## deeper than wide and the legs their modelled length.
const WANDERER_BUILD := [1.18, 1.0, 0.85, 0.82, 1.0, 1.4, 1.3, 1.0, 0.25]

## How much of the poncho's sides follow the arms (1: wholly - a raised arm flares the side
## out into a sheet that hid the sword arm through a swing).
const PONCHO_ARM_FOLLOW := 0.45

const WANDERER := {
	cloak = Color("b33a22"), border = Color("7c2416"), stripe = Color("d8b98c"), lining = Color("4a1a12"),
	suit = Color("2a2d3a"), boot = Color("1b1c24"), skin = Color("c99572"), hair = Color("1f1a1c"),
	eye = Color("1f7486"),  # (teal round the glowing dot: the glow's falloff)
}


static func _wanderer(skin: Skin, skel: Skeleton3D, bare := false, hood_down := false) -> ArrayMesh:
	var bind := {}
	for bi in skin.get_bind_count():
		var bone := skin.get_bind_bone(bi)
		var nm := skel.get_bone_name(bone) if bone >= 0 else String(skin.get_bind_name(bi))
		bind[nm] = [bi, skin.get_bind_pose(bi).affine_inverse()]
	var b := Builder.new()
	var C := WANDERER
	b.smooth_tilt = 0.3
	b.round_sides = 8
	var org := func(bone: String) -> Vector3:
		return (bind[bone][1] as Transform3D).origin
	var bi_of := func(bone: String) -> int:
		return int(bind[bone][0])

	# -- the suit: torso, arms, gloves, legs, boots ---------------------------------------
	# torso: soft square-section pieces (as the limbs) - broad shoulders tapering to a narrow
	# waist, flaring a little to the hips; each piece on its own bone so the body still bends.
	# (rings give half widths; the square's corners sit on the diagonals, so x 1.414)
	var tq := PI * 0.25
	var sq := func(rings: Array) -> Array:
		var out := []
		for r in rings:
			out.append([r[0], float(r[1]) * 1.414, float(r[2]) * 1.414])
		return out
	# (front to back shallower than across - unseen under the poncho, it let the poncho's side
	# profile come in close)
	b.loft(Vector3(0, 0.71, 0), Vector3.UP, sq.call([[0.0, 0.035, 0.028], [0.05, 0.1, 0.068], [0.12, 0.138, 0.082], [0.2, 0.136, 0.08], [0.26, 0.108, 0.074]]), C.suit, bi_of.call("hips"), 4, tq, tq + TAU, true, true)
	b.loft(Vector3(0, 0.93, 0), Vector3.UP, sq.call([[0.0, 0.108, 0.074], [0.08, 0.104, 0.072], [0.19, 0.128, 0.08]]), C.suit, bi_of.call("spine"), 4, tq, tq + TAU, true, true)
	b.loft(Vector3(0, 1.09, 0), Vector3.UP, sq.call([[0.0, 0.122, 0.08], [0.1, 0.165, 0.092], [0.18, 0.2, 0.095], [0.225, 0.18, 0.08], [0.26, 0.1, 0.06], [0.29, 0.05, 0.042]]), C.suit, bi_of.call("chest"), 4, tq, tq + TAU, true, true)
	b.loft(Vector3(0, 1.3, 0), Vector3.UP, [[0.0, 0.055, 0.05], [0.12, 0.05, 0.05]], C.skin, bi_of.call("neck"), 6)
	for sd in ["L", "R"]:
		var ua: Vector3 = org.call("upper_arm_" + sd)
		var fa: Vector3 = org.call("forearm_" + sd)
		var ha: Vector3 = org.call("hand_" + sd)
		# arms as the legs: soft tapering pyramids, broad at the shoulder, a blunt tip for a
		# hand (its own small piece, so it still turns with the wrist)
		var q1 := PI * 0.25
		var ul := ua.distance_to(fa)
		var fl := fa.distance_to(ha)
		b.loft(ua, fa - ua, [[0.0, 0.045, 0.045], [0.04, 0.066, 0.064], [ul * 0.6, 0.06, 0.058], [ul + 0.02, 0.05, 0.048]], C.suit, bi_of.call("upper_arm_" + sd), 4, q1, q1 + TAU, true, true)
		b.loft(fa, ha - fa, [[-0.02, 0.05, 0.048], [fl * 0.6, 0.043, 0.041], [fl + 0.01, 0.038, 0.036]], C.suit, bi_of.call("forearm_" + sd), 4, q1, q1 + TAU, true, true)
		b.loft(ha, ha - fa, [[-0.01, 0.038, 0.036], [0.05, 0.034, 0.032], [0.08, 0.024, 0.022], [0.095, 0.01, 0.01]], C.suit, bi_of.call("hand_" + sd), 4, q1, q1 + TAU, true, true)
		# legs: each a soft upside-down pyramid - broad at the hip, tapering down the shin
		# to a narrow blunt end; no feet (the thigh and shin pieces meet at the knee)
		var th: Vector3 = org.call("thigh_" + sd)
		var sh: Vector3 = org.call("shin_" + sd)
		var ft: Vector3 = org.call("foot_" + sd)
		var tlen := th.distance_to(sh)
		var sl := sh.distance_to(ft)
		var q0 := PI * 0.25
		# (from the knee down slimmer than the thigh's taper: a lighter, longer-reading leg -
		# but never under a game pixel across or front to back, about 7 cm once built (view
		# height / target lines = 6.25 cm at 22.5 m / 360): thinner, the shins and ankles fell
		# between the pixels and vanished as the player walked, and side-on the legs read as
		# sticks. As deep as wide, the foot end blunt.)
		b.loft(th, sh - th, [[-0.05, 0.075, 0.075], [0.02, 0.11, 0.105], [tlen * 0.55, 0.092, 0.092], [tlen + 0.02, 0.064, 0.064]], C.suit, bi_of.call("thigh_" + sd), 4, q0, q0 + TAU, true, true)
		b.loft(sh, ft - sh, [[-0.02, 0.06, 0.06], [sl * 0.5, 0.052, 0.052], [sl, 0.048, 0.048], [sl + 0.04, 0.047, 0.047], [sl + 0.065, 0.04, 0.04], [sl + 0.08, 0.02, 0.02]], C.suit, bi_of.call("shin_" + sd), 4, q0, q0 + TAU, true, true)

	# -- the head: face, hair at the brow, eyes -----------------------------------------------
	var hb: int = bi_of.call("head")
	b.loft(Vector3(0, 1.4, 0.0), Vector3.UP, [[0.0, 0.07, 0.07], [0.05, 0.11, 0.115], [0.14, 0.125, 0.13], [0.22, 0.12, 0.125], [0.28, 0.08, 0.09], [0.3, 0.03, 0.03]], C.skin, hb, 10, 0.0, TAU, true, true)
	# (no painted eyes: PixelRoomView's glow dots are the eyes, placed on screen a pixel apart -
	# the small teal boxes here, under a pixel and rounded to the grid on their own, popped in
	# a row above or below them as the head bobbed in a run)
	if bare:
		return b.mesh()
	if hood_down:
		# hair: a cap tipped back (the brow above the eyes, lower behind), and the back of
		# the head down to the nape
		b.loft(Vector3(0, 1.56, 0.0), Vector3(0, 1, 0.35), [[-0.03, 0.137, 0.142], [0.04, 0.138, 0.143], [0.1, 0.12, 0.125], [0.14, 0.08, 0.085], [0.165, 0.03, 0.03]], C.hair, hb, 10, 0.0, TAU, true, true)
		b.loft(Vector3(0, 1.43, 0.015), Vector3.UP, [[0.0, 0.1, 0.115], [0.08, 0.128, 0.137], [0.15, 0.132, 0.14]], C.hair, hb, 10, PI * 0.5 - 1.35, PI * 0.5 + 1.35, false, true)
		# the hood down: a loose collar of cloth round the neck, wide open at the front,
		# leaning back and standing up behind the head to a soft peak (on the neck, so it
		# doesn't turn with the head)
		var nb: int = bi_of.call("neck")
		var op := deg_to_rad(62.0)
		b.loft(Vector3(0, 1.36, 0.05), Vector3(0, 1, 0.5), [[0.0, 0.12, 0.12], [0.06, 0.165, 0.15], [0.14, 0.175, 0.14], [0.22, 0.15, 0.11], [0.28, 0.1, 0.07]], C.cloak, nb, 14, -PI * 0.5 + op, PI * 1.5 - op, false, true)
		# the peak: the hood's crown folded up behind the head
		b.loft(Vector3(0, 1.5, 0.17), Vector3(0, 1, 0.3), [[0.0, 0.14, 0.085], [0.06, 0.12, 0.07], [0.11, 0.075, 0.05], [0.14, 0.03, 0.025], [0.15, 0.008, 0.008]], C.cloak, nb, 8, 0.0, TAU, true, true)
	else:
		# the hood: round the head, open at the face (front = -Z: the loft's 3/2 pi), double-sided
		var open := deg_to_rad(52.0)
		b.loft(Vector3(0, 1.37, 0.025), Vector3.UP, [[0.0, 0.15, 0.145], [0.1, 0.17, 0.165], [0.2, 0.175, 0.17], [0.29, 0.155, 0.152], [0.35, 0.1, 0.1], [0.39, 0.03, 0.038]], C.cloak, hb, 14, -PI * 0.5 + open, PI * 1.5 - open, false, true)

	# -- the poncho ---------------------------------------------------------------------------
	var xl: float = org.call("thigh_L").x
	var xr: float = org.call("thigh_R").x
	var ch: int = bi_of.call("chest")
	var sp: int = bi_of.call("spine")
	var hp: int = bi_of.call("hips")
	var tl: int = bi_of.call("thigh_L")
	var tr: int = bi_of.call("thigh_R")
	var al: int = bi_of.call("upper_arm_L")
	var ar: int = bi_of.call("upper_arm_R")
	var fl: int = bi_of.call("forearm_L")
	var fr: int = bi_of.call("forearm_R")
	b.weigh = func(p: Vector3) -> Array:
		# the middle: chest down to hips, the hem partly the thighs
		var mids := []  # [bind, weight]
		if p.y >= 1.1:
			mids = [[ch, 1.0]]
		elif p.y >= 0.95:
			var a := (p.y - 0.95) / 0.15
			mids = [[ch, a], [sp, 1.0 - a]]
		else:
			var leg := clampf((0.95 - p.y) / 0.35, 0.0, 1.0) * 0.35
			var t := clampf((p.x - xl) / (xr - xl), 0.0, 1.0)
			mids = [[sp, 0.3 * (1.0 - leg)], [hp, 0.7 * (1.0 - leg)], [tl, leg * (1.0 - t)], [tr, leg * t]]
		# the sides: over the arm - the upper arm near the shoulder, more and more the forearm
		# towards the side hem (so a bent elbow carries the cloth with it instead of poking
		# through); the outer edge wholly the arm
		# (side-facing cloth only: by its angle round the body - 0 at the side, 90 at the
		# front / back - so the front and back panels stay with the body)
		var ang := rad_to_deg(atan2(absf(p.z - 0.01) / 0.2, absf(p.x) / 0.33))
		var facing := 1.0 - smoothstep(30.0, 62.0, ang)
		var side := clampf((absf(p.x) - 0.15) / 0.13, 0.0, 1.0) * facing
		var fore := clampf((1.2 - p.y) / 0.2, 0.0, 1.0) * 0.8
		var sd_up := al if p.x < 0.0 else ar
		var sd_fo := fl if p.x < 0.0 else fr
		# (the arm carries only part of it - PONCHO_ARM_FOLLOW - the rest stays with the chest: a
		# swing's raised arm lifts the side part way instead of flaring it into a sheet over the
		# blade; hanging arms look the same either way)
		var arm := side * PONCHO_ARM_FOLLOW
		var all := [[sd_up, arm * (1.0 - fore)], [sd_fo, arm * fore], [ch, side - arm]]
		for m in mids:
			all.append([m[0], float(m[1]) * (1.0 - side)])
		all.sort_custom(func(x, y): return float(x[1]) > float(y[1]))
		var bs := [0, 0, 0, 0]
		var ws := [0.0, 0.0, 0.0, 0.0]
		var tot := 0.0
		for k in mini(4, all.size()):
			bs[k] = all[k][0]
			ws[k] = float(all[k][1])
			tot += ws[k]
		for k in 4:
			ws[k] /= maxf(tot, 1e-6)
		return [bs, ws]
	# the sheet as a grid: columns round (angle a: x = cos a, z = sin a; front -Z), rows from
	# the neck down; each column hangs to its own hem height - the sides (over the arms) short
	var cols := 28
	var hem_side := 0.98
	var hem_mid := 0.56
	# (front to back kept close to the body - the chest is 0.14 deep each way: deeper, the side
	# profile read chunky)
	var top := [[1.42, 0.085, 0.072], [1.385, 0.16, 0.108], [1.335, 0.25, 0.128], [1.27, 0.315, 0.132]]
	var fall := [0.0, 0.3, 0.6, 0.82, 0.86, 1.0]  # (down the hang: the stripe 0.82-0.86, then the border)
	var grid := []  # rows of points
	for r in top:
		var row := []
		for j in cols:
			var a := TAU * j / cols
			row.append(Vector3(cos(a) * float(r[1]), float(r[0]), sin(a) * float(r[2]) + 0.01))
		grid.append(row)
	for f in fall:
		var row := []
		for j in cols:
			var a := TAU * j / cols
			# (a V from the side corners down to a point at the front and back middle)
			var yh := hem_mid + (hem_side - hem_mid) * pow(absf(cos(a)), 0.8)
			var y := lerpf(1.22, yh, f)
			var rx := lerpf(0.33, 0.355, f)
			var rz := lerpf(0.13, 0.155, f)
			row.append(Vector3(cos(a) * rx, y, sin(a) * rz + 0.01 + f * 0.005))
		grid.append(row)
	# smooth normals: across the row x down the column (outward)
	var nrm := []
	for i in grid.size():
		var nr := []
		for j in cols:
			var p: Vector3 = grid[i][j]
			var across: Vector3 = grid[i][(j + 1) % cols] - grid[i][(j - 1 + cols) % cols]
			var down: Vector3 = grid[mini(i + 1, grid.size() - 1)][j] - grid[maxi(i - 1, 0)][j]
			var n := across.cross(down).normalized()
			var out := Vector3(p.x, 0.0, p.z - 0.01)
			if n.dot(out) < 0.0:
				n = -n
			# (tipped towards upright, as the other lofts: the sprite light bands the sides)
			n = (n - Vector3.UP * n.y * (1.0 - b.smooth_tilt)).normalized()
			nr.append(n)
		nrm.append(nr)
	var top_rows := top.size()
	for i in grid.size() - 1:
		var col: Color = C.cloak
		if i >= top_rows:
			var f0: float = fall[i - top_rows]
			col = C.stripe if f0 >= 0.82 and f0 < 0.86 else (C.border if f0 >= 0.86 else C.cloak)
		for j in cols:
			var j2 := (j + 1) % cols
			var q := [grid[i][j], grid[i][j2], grid[i + 1][j2], grid[i + 1][j]]
			var qn := [nrm[i][j], nrm[i][j2], nrm[i + 1][j2], nrm[i + 1][j]]
			b.quad_smooth(q, qn, col, C.lining)
	# the emblem on the back (characters/textures/wanderer_emblem.png): the back panel's cells
	# again, a few mm out along their normals, mapped to the image - a second surface,
	# weighted as the cloth is so it moves with it (style_skeleton gives it the decal material)
	var eb := Builder.new()
	eb.weigh = b.weigh
	var ew := 0.46  # (the image's width across the back, m - about a texel per art pixel at 720 lines)
	var eh := ew * 26.0 / 22.0
	var etop := 1.42
	var emap := func(p: Vector3) -> Vector2:
		return Vector2(0.5 - p.x / ew, (etop - p.y) / eh)  # (seen from behind: +x is the image's left)
	for i in grid.size() - 1:
		for j in cols:
			var j2 := (j + 1) % cols
			var q := [grid[i][j], grid[i][j2], grid[i + 1][j2], grid[i + 1][j]]
			var inside := true
			for p: Vector3 in q:
				var t: Vector2 = emap.call(p)
				inside = inside and p.z > 0.05 and t.x > -0.05 and t.x < 1.05 and t.y > -0.05 and t.y < 1.05
			if not inside:
				continue
			var qn := [nrm[i][j], nrm[i][j2], nrm[i + 1][j2], nrm[i + 1][j]]
			var qo := []
			for k in 4:
				qo.append((q[k] as Vector3) + (qn[k] as Vector3) * 0.006)
			var fn: Vector3 = ((qo[1] - qo[0]) as Vector3).cross(qo[3] - qo[0])
			var ord := [0, 1, 2, 3] if fn.dot(qn[0] + qn[2]) > 0.0 else [0, 3, 2, 1]
			var at := eb.v.size()
			eb.quad([qo[ord[0]], qo[ord[1]], qo[ord[2]], qo[ord[3]]], Vector3.UP, Color.WHITE, 0)
			for k in 6:
				var idx: int = ord[[0, 2, 1, 0, 3, 2][k]]
				eb.n[at + k] = qn[idx]
				eb.uv[at + k] = emap.call(q[idx])
	b.weigh = Callable()
	var mesh := b.mesh()
	if eb.v.size() > 0:
		var em := eb.mesh()
		var arr := em.surface_get_arrays(0)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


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


# ---- townsfolk: the wanderer's bare body, reshaped and dressed -----------------------------

## Body types after the user's shape sheet (2026-12-03: circle / triangle / square bodies).
## height, head, legs: the pixel build (times the wanderer's); chest (shoulders), belly (waist,
## and `gut` forward), hips, arms, thighs: the body pieces' widths; hair: none / short / bun /
## long / tuft; top, bottom, skin, hair colours.
## Dressed after the concept-art study's figure principles (references/style/mcquarrie_study.md
## section 6, 2026-12-04): a head silhouette of its own each (hats, wraps, hoods, a salvaged
## dome), humble layered cloth in earth tones with one accent, faces half hidden, and parts
## scavenged from the dead machines (verdigris bronze, lenses) - people living round them.
const TOWNSFOLK := {
	"brute": {limbs = 1.35, height = 1.12, head = 0.82, legs = 1.0, chest = 1.75, belly = 1.5, gut = 1.2, hips = 1.15, arms = 1.7, thighs = 1.3,
		hair = "none", top = Color("5a4636"), bottom = Color("3b3530"), skin = Color("b07a5a"), hair_col = Color("2a2220"),
		wear = ["dome_helm", "mask", "pauldron", "sash"], cloth = Color("5a4636"), stripe = Color("b89a6a"), border = Color("2e241c"), glow = Color(1.0, 0.7, 0.4)},
	"lanky": {height = 1.14, head = 0.95, legs = 1.14, chest = 0.82, belly = 0.72, gut = 0.9, hips = 0.8, arms = 0.78, thighs = 0.8,
		hair = "short", top = Color("646a52"), bottom = Color("3a3d40"), skin = Color("d8a882"), hair_col = Color("4a3020"),
		wear = ["cone_hat", "long_tunic", "mask", "radio_pack"], cloth = Color("646a52"), stripe = Color("c8b88e"), border = Color("2a3026"), glow = Color(0.7, 1.0, 0.6)},
	"round": {limbs = 1.25, height = 0.82, head = 1.15, legs = 1.0, chest = 1.2, belly = 1.75, gut = 1.7, hips = 1.45, arms = 1.1, thighs = 1.25,
		hair = "none", top = Color("7a5a50"), bottom = Color("4a3a36"), skin = Color("e0b090"), hair_col = Color("6a6060"),
		wear = ["wrap", "apron", "scarf", "lantern"], cloth = Color("7a5a50"), stripe = Color("d8c8a0"), border = Color("3e2a26"), glow = Color(1.0, 0.85, 0.6)},
	"curvy": {limbs = 1.05, height = 1.0, head = 1.0, legs = 1.08, chest = 1.0, belly = 0.72, gut = 0.9, hips = 1.5, arms = 0.82, thighs = 1.15,
		hair = "long", top = Color("8e5440"), bottom = Color("3a3a44"), skin = Color("c99572"), hair_col = Color("3a2418"),
		wear = ["wrap", "robe", "lens", "lantern"], cloth = Color("8e5440"), stripe = Color("d8b886"), border = Color("4a2218"), glow = Color(1.0, 0.75, 0.85)},
	"strong": {limbs = 1.15, height = 1.1, head = 0.9, legs = 1.0, chest = 1.6, belly = 0.92, gut = 1.0, hips = 0.85, arms = 1.35, thighs = 1.05,
		hair = "short", top = Color("a8966e"), bottom = Color("4a4038"), skin = Color("a8704e"), hair_col = Color("1f1a1c"),
		wear = ["goggles", "tunic", "belt", "pauldron"], remade = 2, cloth = Color("a8966e"), stripe = Color("7a3a2a"), border = Color("4a3e2c"), glow = Color(1.0, 0.8, 0.45)},
	"hero": {limbs = 1.3, height = 1.24, head = 0.84, legs = 1.02, chest = 1.75, belly = 1.2, gut = 1.05, hips = 1.1, arms = 1.6, thighs = 1.4,
		hair = "none", top = Color("44505e"), bottom = Color("2a2a30"), skin = Color("c08a66"), hair_col = Color("5a3a20"),
		wear = ["robe", "hood_deep", "mask", "pauldron", "sash"], cloth = Color("44505e"), stripe = Color("c8a87c"), border = Color("1e2430"), glow = Color(0.7, 0.85, 1.0)},
	"kid": {height = 0.68, head = 1.35, legs = 1.0, chest = 0.9, belly = 0.95, gut = 1.0, hips = 0.9, arms = 0.85, thighs = 0.9,
		hair = "short", top = Color("b08e48"), bottom = Color("3a4a5a"), skin = Color("e8b898"), hair_col = Color("8a5a30"),
		wear = ["tunic", "hood", "visor"], cloth = Color("b08e48"), stripe = Color("e8d8a8"), border = Color("6a4a1a"), glow = Color(1.0, 0.95, 0.7)},
	"slim": {height = 1.0, head = 1.0, legs = 1.12, chest = 0.9, belly = 0.7, gut = 0.85, hips = 1.15, arms = 0.75, thighs = 0.92,
		hair = "none", top = Color("5e7276"), bottom = Color("4a3a3a"), skin = Color("d0a080"), hair_col = Color("2a1a14"),
		wear = ["robe", "hood_deep", "lens"], remade = 1, cloth = Color("5e7276"), stripe = Color("d0c09a"), border = Color("2a3a40"), glow = Color(1.0, 0.82, 0.62)},
	"sumo": {limbs = 1.5, height = 1.06, head = 0.88, legs = 1.0, chest = 1.55, belly = 2.1, gut = 2.0, hips = 1.65, arms = 1.45, thighs = 1.55,
		hair = "bun", top = Color("6e624c"), bottom = Color("504436"), skin = Color("c89070"), hair_col = Color("1f1a1c"),
		wear = ["cone_hat", "pack", "sash", "apron"], hat = 1.3, cloth = Color("6e624c"), stripe = Color("c0965a"), border = Color("3a3024"), glow = Color(1.0, 0.65, 0.35)},
	# a collector: a townsperson remade (references/story/made_and_living.md) - every one alike:
	# the even, average body, a pale long coat buttoned to a stiff high collar, a flat brim,
	# the graft's tells everywhere (remade 3)
	"collector": {height = 1.06, head = 1.0, legs = 1.06, chest = 1.0, belly = 0.9, gut = 0.95, hips = 0.95, arms = 0.9, thighs = 0.95,
		hair = "none", top = Color("c8c4b0"), bottom = Color("3e4240"), skin = Color("dcc0a8"), hair_col = Color("2a2420"),
		wear = ["robe", "collar", "brim"], remade = 3, cloth = Color("c8c4b0"), stripe = Color("5e8a74"), border = Color("4a4c46"), glow = Color(0.75, 1.0, 0.85)},
}
## The graft (made_and_living.md): grown biomechanical parts, verdigris bronze showing at the
## joints, a lens eye glowing green. `remade` on a preset: 0 none; 1 a lens eye and a bronze
## collar of grafts at the neck; 2 the elbows and knees too, one hand; 3 both hands, a smooth
## patch on the cheek (the collectors). The townsfolk's own bronze (pauldron, pack) is
## scavenged and worn; the graft is IN them.
const GRAFT_GLOW := Color(0.55, 1.0, 0.7)
## Salvage from the dead machines (the sentinel's verdigris bronze), lens glass.
const BRONZE := Color("8a6e40")
const VERDIGRIS := Color("5e8a74")
const LENS := Color("2a4a52")
const STRAW := Color("c8a860")
## The newer layer's things (references/style/retro_futurism.md): ivory capsules, brass trim,
## one big round lens, rods with a ball at the tip.
const IVORY := Color("e2d6b8")
const BRASS := Color("c8a050")
const LANTERN_GLOW := Color(1.0, 0.72, 0.38)


## The townsfolk made slimmer and taller (user 2026-12-04, pr1-pr4 references: slim, long-
## legged figures with small heads read best at a distance) - each preset keeps its own shape,
## its widths pulled toward a slim build: taller, smaller head, longer legs.
const SLIM := {height = 1.1, head = 0.8, legs = 1.1, widths = 0.55, narrow = 0.9}


static func slim(P: Dictionary) -> Dictionary:
	var q := P.duplicate()
	q.height = float(P.get("height", 1.0)) * SLIM.height
	q.head = float(P.get("head", 1.0)) * SLIM.head
	q.legs = float(P.get("legs", 1.0)) * SLIM.legs
	for k in ["chest", "belly", "gut", "hips", "arms", "thighs", "limbs"]:
		if P.has(k):
			q[k] = (1.0 + (float(P[k]) - 1.0) * SLIM.widths) * (SLIM.narrow if k != "limbs" else 1.0)
	return q


## Cloth hanging from the waist (`top_y`, half widths ww / wd) down to `hem_y`, following the
## body under it: in over the waist, out round the hips' widest (y 0.83, hw / hdp: the body's
## half widths), hanging straight past the tops of the thighs, then flaring only below them
## (`flare`: how much wider the hem gets per metre of fall past the thighs). Rings for loft
## (down from top_y). Each a little off the body so it never sinks in.
static func _cloth_fall(top_y: float, hem_y: float, ww: float, wd: float, hw: float, hdp: float, flare: float) -> Array:
	var gap := 1.06
	var hx := maxf(hw, ww) * gap
	var hz := maxf(hdp, wd) * gap
	var out := [[0.0, ww * 1.03, wd * 1.04]]
	var pts := [[0.9, lerpf(ww * 1.03, hx, 0.6), lerpf(wd * 1.04, hz, 0.6)], [0.83, hx, hz], [0.74, hx * 0.99, hz * 0.98], [0.66, hx, hz]]
	for q in pts:
		if float(q[0]) > hem_y:
			out.append([top_y - float(q[0]), q[1], q[2]])
	# (below the thighs: a gentle flare in steps to the hem)
	var y := minf(0.66, top_y) - 0.12
	while y > hem_y + 0.02:
		var below := 0.66 - y
		out.append([top_y - y, hx * (1.0 + flare * below * 2.0), hz * (1.0 + flare * below * 2.0)])
		y -= 0.12
	var below_h := maxf(0.66 - hem_y, 0.0)
	out.append([top_y - hem_y, hx * (1.0 + flare * below_h * 2.0), hz * (1.0 + flare * below_h * 2.0)])
	return out


static func _townsfolk(skin: Skin, skel: Skeleton3D, P: Dictionary) -> ArrayMesh:
	var bind := {}
	for bi in skin.get_bind_count():
		var bone := skin.get_bind_bone(bi)
		var nm := skel.get_bone_name(bone) if bone >= 0 else String(skin.get_bind_name(bi))
		bind[nm] = [bi, skin.get_bind_pose(bi).affine_inverse()]
	var b := Builder.new()
	b.smooth_tilt = 0.3
	b.round_sides = 8
	var org := func(bone: String) -> Vector3:
		return (bind[bone][1] as Transform3D).origin
	var bi_of := func(bone: String) -> int:
		return int(bind[bone][0])
	var top: Color = P.top
	var bottom: Color = P.bottom
	var skin_c: Color = P.skin
	var hair_c: Color = P.hair_col
	# (exaggerated: at this pixel size a 1.5x waist barely read - the shapes pushed further)
	var amp := func(v: float, e: float) -> float:
		return pow(maxf(v, 0.01), e)
	var chest: float = amp.call(float(P.chest), 1.3)
	var belly: float = amp.call(float(P.belly), 1.25)
	var gut: float = amp.call(float(P.gut), 1.3)
	var hips: float = amp.call(float(P.hips), 1.0)
	var arms: float = amp.call(float(P.arms), 1.5)
	var thighs: float = amp.call(float(P.thighs), 1.6)
	var tq := PI * 0.25
	# (rings [t, half width, half depth]: widths x `w`, depths x `d`; square section - x 1.414)
	var sq := func(rings: Array, w: float, d: float) -> Array:
		var out := []
		for r in rings:
			out.append([r[0], float(r[1]) * 1.414 * w, float(r[2]) * 1.414 * d])
		return out
	# torso: the hips (trousers), the waist / belly, the chest and shoulders (the top)
	# Torso pieces that MEET: the hips swell and close to the waist, the belly bulges from the
	# waist to the chest's foot, the chest starts there (each scaled alone, a big belly's lower
	# ring stuck out over narrower hips - a tutu). Rings [t, half width, half depth], x 1.414.
	var hs := 8 if hips > 1.3 else 4
	var bs := 8 if belly > 1.3 else 4
	var waist_w := 0.108 * belly
	var waist_d := 0.074 * gut
	var hd := lerpf(1.0, hips, 0.6)
	b.loft(Vector3(0, 0.71, 0), Vector3.UP, sq.call([[0.0, 0.035 * hips, 0.028 * hd], [0.05, 0.1 * hips, 0.068 * hd], [0.12, 0.138 * hips, 0.082 * hd],
		[0.2, 0.136 * lerpf(hips, belly, 0.35), 0.08 * lerpf(hd, gut, 0.35)], [0.26, waist_w, waist_d]], 1.0, 1.0), bottom, bi_of.call("hips"), hs, tq, tq + TAU, true, true)
	var round := 1.0 + 0.18 * maxf(belly - 1.0, 0.0)  # (a big belly rounds out at its middle)
	var chest_w := 0.122 * chest
	var chest_d := 0.08 * lerpf(1.0, chest, 0.5)
	var bo := Vector3(0, 0.97, -0.02 * (gut - 1.0))
	b.loft(bo, Vector3.UP, sq.call([[0.0, waist_w, waist_d], [0.05, lerpf(waist_w, 0.104 * belly * round, 0.8), lerpf(waist_d, 0.076 * gut * round, 0.8)],
		[0.09, 0.104 * belly * round, 0.076 * gut * round], [0.13, lerpf(0.104 * belly * round, chest_w, 0.5), lerpf(0.076 * gut * round, chest_d, 0.5)],
		[0.15, maxf(chest_w, 0.104 * belly * 0.9), maxf(chest_d, 0.07 * gut * 0.9)]], 1.0, 1.0), top, bi_of.call("spine"), bs, tq, tq + TAU, true, true)
	b.loft(Vector3(0, 1.09, 0), Vector3.UP, sq.call([[0.0, 0.122, 0.08], [0.1, 0.165, 0.092], [0.18, 0.2, 0.095], [0.225, 0.18, 0.08], [0.26, 0.1, 0.06], [0.29, 0.05, 0.042]], chest, lerpf(1.0, chest, 0.5)), top, bi_of.call("chest"), 4, tq, tq + TAU, true, true)
	b.loft(Vector3(0, 1.3, 0), Vector3.UP, [[0.0, 0.055 * lerpf(1.0, chest, 0.4), 0.05 * lerpf(1.0, chest, 0.4)], [0.12, 0.05, 0.05]], skin_c, bi_of.call("neck"), 6)
	var sw := 0.05 * (chest - 1.0)  # (the shoulders out with the chest)
	for sd in ["L", "R"]:
		var sx := -1.0 if sd == "L" else 1.0
		var ua: Vector3 = org.call("upper_arm_" + sd) + Vector3(sx * sw, 0, 0) * (1.0 if org.call("upper_arm_" + sd).x * sx > 0.0 else -1.0)
		var fa: Vector3 = org.call("forearm_" + sd)
		var ha: Vector3 = org.call("hand_" + sd)
		var q1 := PI * 0.25
		var ul := ua.distance_to(fa)
		var fl := fa.distance_to(ha)
		b.loft(ua, fa - ua, [[0.0, 0.045 * arms, 0.045 * arms], [0.04, 0.066 * arms, 0.064 * arms], [ul * 0.6, 0.06 * arms, 0.058 * arms], [ul + 0.02, 0.05 * arms, 0.048 * arms]], top, bi_of.call("upper_arm_" + sd), 4, q1, q1 + TAU, true, true)
		var fa_w := lerpf(1.0, arms, 0.8)
		b.loft(fa, ha - fa, [[-0.02, 0.05 * fa_w, 0.048 * fa_w], [fl * 0.6, 0.043 * fa_w, 0.041 * fa_w], [fl + 0.01, 0.038 * fa_w, 0.036 * fa_w]], skin_c, bi_of.call("forearm_" + sd), 4, q1, q1 + TAU, true, true)
		var hw := lerpf(1.0, arms, 0.6)
		b.loft(ha, ha - fa, [[-0.01, 0.038 * hw, 0.036 * hw], [0.05, 0.034 * hw, 0.032 * hw], [0.08, 0.024 * hw, 0.022 * hw], [0.095, 0.01, 0.01]], skin_c, bi_of.call("hand_" + sd), 4, q1, q1 + TAU, true, true)
		# (the legs set out with the hips, the thigh's top as wide as the hip over it - the hips
		# flow into the legs instead of a flare over two thin stalks)
		var th: Vector3 = org.call("thigh_" + sd) + Vector3(sx * 0.1 * maxf(hips - 1.0, 0.0), 0, 0) * (1.0 if org.call("thigh_" + sd).x * sx > 0.0 else -1.0)
		var sh: Vector3 = org.call("shin_" + sd)
		var ft: Vector3 = org.call("foot_" + sd)
		var tlen := th.distance_to(sh)
		var sl := sh.distance_to(ft)
		var q0 := PI * 0.25
		var t := thighs
		var s := lerpf(1.0, thighs, 0.7)
		var tt := maxf(t, lerpf(1.0, hips, 0.9))  # (the thigh's top: at least the hip's swell)
		b.loft(th, sh - th, [[-0.05, 0.075 * tt, 0.07 * tt], [0.02, 0.11 * tt, 0.1 * tt], [tlen * 0.55, 0.092 * lerpf(t, tt, 0.5), 0.085 * lerpf(t, tt, 0.5)], [tlen + 0.02, 0.062 * s, 0.058 * s]], bottom, bi_of.call("thigh_" + sd), 4, q0, q0 + TAU, true, true)
		b.loft(sh, ft - sh, [[-0.02, 0.058 * s, 0.054 * s], [sl * 0.5, 0.048 * s, 0.045 * s], [sl, 0.04 * s, 0.037 * s], [sl + 0.04, 0.038, 0.035], [sl + 0.065, 0.026, 0.024], [sl + 0.075, 0.01, 0.01]], bottom.darkened(0.15), bi_of.call("shin_" + sd), 4, q0, q0 + TAU, true, true)
	# the head and eyes (dark: townsfolk, not the wanderer's glow)
	var hb: int = bi_of.call("head")
	b.loft(Vector3(0, 1.4, 0.0), Vector3.UP, [[0.0, 0.07, 0.07], [0.05, 0.11, 0.115], [0.14, 0.125, 0.13], [0.22, 0.12, 0.125], [0.28, 0.08, 0.09], [0.3, 0.03, 0.03]], skin_c, hb, 10, 0.0, TAU, true, true)
	for sx in [-1.0, 1.0]:
		b.box(Transform3D.IDENTITY, Vector3(sx * 0.045, 1.51, -0.125), Vector3(0.016, 0.022, 0.01), (P.get("glow", Color(1.0, 0.85, 0.5)) as Color).darkened(0.75), hb)
	var covered: bool = (P.get("wear", []) as Array).any(func(w): return String(w) in ["wrap", "hood_deep", "dome_helm"])
	match String(P.hair) if not covered else "none":
		"short", "bun", "long", "tuft":
			# a cap tipped back over the crown, and the back of the head down to the nape
			b.loft(Vector3(0, 1.56, 0.0), Vector3(0, 1, 0.35), [[-0.03, 0.137, 0.142], [0.04, 0.138, 0.143], [0.1, 0.12, 0.125], [0.14, 0.08, 0.085], [0.165, 0.03, 0.03]], hair_c, hb, 10, 0.0, TAU, true, true)
			b.loft(Vector3(0, 1.43, 0.015), Vector3.UP, [[0.0, 0.1, 0.115], [0.08, 0.128, 0.137], [0.15, 0.132, 0.14]], hair_c, hb, 10, PI * 0.5 - 1.35, PI * 0.5 + 1.35, false, true)
	match String(P.hair):
		"bun":
			b.loft(Vector3(0, 1.69, 0.04), Vector3.UP, [[0.0, 0.03, 0.03], [0.02, 0.06, 0.06], [0.07, 0.065, 0.065], [0.12, 0.035, 0.035], [0.13, 0.01, 0.01]], hair_c, hb, 8, 0.0, TAU, true, true)
		"long":
			# hair falling down the back to the shoulder blades
			b.loft(Vector3(0, 1.5, 0.06), Vector3.DOWN, [[0.0, 0.13, 0.08], [0.12, 0.14, 0.07], [0.26, 0.12, 0.05], [0.3, 0.06, 0.03]], hair_c, hb, 8, PI * 0.5 - 1.4, PI * 0.5 + 1.4, true, true)
		"tuft":
			# a spiky crest over the brow (the kid's)
			for k in 3:
				var o := Vector3((k - 1) * 0.05, 1.66, -0.03 + k * 0.03)
				b.loft(o, Vector3(0.0, 1.0, -0.3), [[0.0, 0.045, 0.045], [0.06, 0.02, 0.02], [0.08, 0.004, 0.004]], hair_c, hb, 5, 0.0, TAU, true, true)
	# -- clothes in the wanderer's cloth: each hem a light stripe, then a dark border ---------
	var wear: Array = P.get("wear", [])
	var cloth: Color = P.get("cloth", top)
	var stripe: Color = P.get("stripe", Color("d8b98c"))
	var border: Color = P.get("border", cloth.darkened(0.45))
	var cb: int = bi_of.call("chest")
	var spb: int = bi_of.call("spine")
	var hpb: int = bi_of.call("hips")
	var nkb: int = bi_of.call("neck")
	# (the cloth's half widths: just over the body's. Rings give a body's flats; drawn round
	# (Builder.round_sides) its widest is the octagon's corner, 1.08 x - the big hips and bellies
	# lofted 8-sided from square rings stand out further, 1.31 x)
	var hip_k := 1.31 if hs == 8 else 1.08
	var bel_k := 1.31 if bs == 8 else 1.08
	var cw := chest_w * 1.08 * 1.1
	var cd := chest_d * 1.08 * 1.12
	var ww := maxf(waist_w, 0.104 * belly * round) * bel_k * 1.1
	var wd := maxf(waist_d, 0.076 * gut * round) * bel_k * 1.12
	var hw := 0.138 * hips * hip_k * 1.1
	var hdp := 0.082 * hd * hip_k * 1.12
	# (a hem: the stripe, then the border, continuing the cloth's last ring down)
	var hem := func(o: Vector3, rx: float, rz: float, flare: float, bone: int, a0: float, a1: float) -> void:
		b.loft(o, Vector3.DOWN, [[0.0, rx, rz], [0.04, rx + flare * 0.3, rz + flare * 0.3]], stripe, bone, 10, a0, a1, false)
		b.loft(o + Vector3.DOWN * 0.04, Vector3.DOWN, [[0.0, rx + flare * 0.3, rz + flare * 0.3], [0.06, rx + flare * 0.7, rz + flare * 0.7]], border, bone, 10, a0, a1, false)
	for w in wear:
		match String(w):
			"tunic", "long_tunic", "robe":
				# chest to the hips (the chest's), then a skirt to mid-thigh, the knee, or the shin
				# (the robe: a monk's length over the trousers)
				var hem_y: float = {"tunic": 0.66, "long_tunic": 0.52, "robe": 0.3}[String(w)]
				b.loft(Vector3(0, 1.3, 0), Vector3.DOWN, [[0.0, cw * 0.55, cd * 0.6], [0.06, cw, cd], [0.22, cw * 0.98, cd], [0.33, maxf(ww, cw * 0.85), maxf(wd, cd * 0.9)]], cloth, cb, 10, 0.0, TAU, false)
				var top_y := 0.97
				var fall := _cloth_fall(top_y, hem_y + 0.05, maxf(ww, cw * 0.85), maxf(wd, cd * 0.9), hw, hdp, 0.1)
				b.loft(Vector3(0, top_y, 0), Vector3.DOWN, fall, cloth, hpb, 12, 0.0, TAU, false, true)
				var last: Array = fall[fall.size() - 1]
				hem.call(Vector3(0, hem_y + 0.05, 0), float(last[1]), float(last[2]), 0.03, hpb, 0.0, TAU)
			"skirt":
				# waist to the shin, flaring
				var fall2 := _cloth_fall(0.98, 0.36, ww, wd, hw, hdp, 0.2)
				b.loft(Vector3(0, 0.98, 0), Vector3.DOWN, fall2, cloth, hpb, 12, 0.0, TAU, false, true)
				var last2: Array = fall2[fall2.size() - 1]
				hem.call(Vector3(0, 0.36, 0), float(last2[1]), float(last2[2]), 0.05, hpb, 0.0, TAU)
			"apron":
				# a front panel, waist to the knee (front = -Z: round the loft's 3/2 pi)
				var fr := PI * 1.5
				b.loft(Vector3(0, 0.98, -0.01), Vector3.DOWN, [[0.0, ww * 1.05, wd * 1.1], [0.2, maxf(hw, ww) * 1.08, maxf(hdp, wd) * 1.15], [0.43, maxf(hw, ww) * 1.12, maxf(hdp, wd) * 1.2]], stripe.lerp(cloth, 0.3), hpb, 8, fr - 0.9, fr + 0.9, false)
				hem.call(Vector3(0, 0.55, -0.01), maxf(hw, ww) * 1.12, maxf(hdp, wd) * 1.2, 0.0, hpb, fr - 0.9, fr + 0.9)
			"shawl":
				# a short poncho: over the shoulders to the elbows (not a cape: it ends there)
				# (draped: close over the shoulders, falling to the elbows - a brim stood out before)
				var sw2 := cw * 1.08 + 0.025 * arms
				b.loft(Vector3(0, 1.42, 0.01), Vector3.DOWN, [[0.0, 0.07, 0.07], [0.05, cw * 0.85, cd * 0.95], [0.1, sw2, cd * 1.1], [0.26, sw2 * 1.03, cd * 1.15]], cloth, cb, 12, 0.0, TAU, false)
				hem.call(Vector3(0, 1.16, 0.01), sw2 * 1.03, cd * 1.15, 0.01, cb, 0.0, TAU)
			"sash":
				# a band round the waist in the stripe, its border edges
				b.loft(Vector3(0, 1.0, 0), Vector3.DOWN, [[0.0, ww * 1.06, wd * 1.08], [0.02, ww * 1.06, wd * 1.08]], border, spb, 10, 0.0, TAU, false)
				b.loft(Vector3(0, 0.98, 0), Vector3.DOWN, [[0.0, ww * 1.08, wd * 1.1], [0.07, ww * 1.08, wd * 1.1]], stripe, spb, 10, 0.0, TAU, false)
				b.loft(Vector3(0, 0.91, 0), Vector3.DOWN, [[0.0, ww * 1.06, wd * 1.08], [0.02, ww * 1.06, wd * 1.08]], border, spb, 10, 0.0, TAU, false)
			"scarf":
				b.loft(Vector3(0, 1.37, 0), Vector3.DOWN, [[0.0, 0.075, 0.075], [0.08, 0.09, 0.09]], cloth, nkb, 8, 0.0, TAU, false)
				# (its end hanging down the front)
				b.box(Transform3D.IDENTITY, Vector3(0.05, 1.2, -cd - 0.01), Vector3(0.035, 0.1, 0.01), cloth, cb)
				b.box(Transform3D.IDENTITY, Vector3(0.05, 1.09, -cd - 0.01), Vector3(0.035, 0.012, 0.011), stripe, cb)
			"hood":
				# the wanderer's hood, small: round the head, open at the face
				var open := deg_to_rad(52.0)
				b.loft(Vector3(0, 1.37, 0.025), Vector3.UP, [[0.0, 0.15, 0.145], [0.1, 0.17, 0.165], [0.2, 0.175, 0.17], [0.29, 0.155, 0.152], [0.35, 0.1, 0.1], [0.39, 0.03, 0.038]], cloth, hb, 14, -PI * 0.5 + open, PI * 1.5 - open, false, true)
			"hood_deep":
				# a deep pointed hood drawn forward: the face in its shadow, the eyes still showing
				var open2 := deg_to_rad(44.0)
				b.loft(Vector3(0, 1.36, 0.03), Vector3(0, 1, 0.12), [[0.0, 0.16, 0.16], [0.1, 0.185, 0.185], [0.22, 0.18, 0.18], [0.32, 0.13, 0.135], [0.42, 0.06, 0.07], [0.5, 0.012, 0.015]], cloth, hb, 14, -PI * 0.5 + open2, PI * 1.5 - open2, false, true)
				b.loft(Vector3(0, 1.36, 0.03), Vector3(0, 1, 0.12), [[0.0, 0.165, 0.165], [0.05, 0.172, 0.172]], border, hb, 14, -PI * 0.5 + open2, PI * 1.5 - open2, false)
			"wrap":
				# a cloth wound round the head above the eyes, its tail hanging down the back
				b.loft(Vector3(0, 1.535, 0.0), Vector3.UP, [[0.0, 0.14, 0.145], [0.05, 0.152, 0.157], [0.12, 0.15, 0.155], [0.18, 0.12, 0.125], [0.22, 0.06, 0.065], [0.23, 0.01, 0.01]], cloth, hb, 10, 0.0, TAU, true, true)
				b.loft(Vector3(0, 1.585, 0.0), Vector3.UP, [[0.0, 0.156, 0.161], [0.025, 0.156, 0.161]], stripe, hb, 10, 0.0, TAU, false)
				b.box(Transform3D.IDENTITY, Vector3(0.0, 1.45, 0.15), Vector3(0.04, 0.11, 0.012), cloth, hb)
			"cone_hat":
				# a wide woven hat, a shallow cone: the outline from above and the front both
				var k := float(P.get("hat", 1.0))
				b.loft(Vector3(0, 1.62, 0.0), Vector3.UP, [[0.0, 0.3 * k, 0.3 * k], [0.025, 0.29 * k, 0.29 * k], [0.12, 0.13 * k, 0.13 * k], [0.17, 0.04 * k, 0.04 * k], [0.18, 0.008, 0.008]], STRAW, hb, 12, 0.0, TAU, true)
				b.loft(Vector3(0, 1.62, 0.0), Vector3.UP, [[0.0, 0.305 * k, 0.305 * k], [0.012, 0.305 * k, 0.305 * k]], STRAW.darkened(0.35), hb, 12, 0.0, TAU, false)
			"dome_helm":
				# a salvaged machine dome worn as a helmet: bronze gone green, a rivet band, a small
				# lens set in its brow
				b.loft(Vector3(0, 1.5, 0.0), Vector3.UP, [[0.0, 0.155, 0.16], [0.06, 0.16, 0.165], [0.13, 0.14, 0.145], [0.19, 0.08, 0.085], [0.215, 0.01, 0.01]], VERDIGRIS, hb, 10, 0.0, TAU, true, true)
				b.loft(Vector3(0, 1.5, 0.0), Vector3.UP, [[0.0, 0.162, 0.167], [0.03, 0.162, 0.167]], BRONZE, hb, 10, 0.0, TAU, false)
				b.box(Transform3D.IDENTITY, Vector3(0.0, 1.61, -0.15), Vector3(0.03, 0.025, 0.012), LENS, hb)
			"goggles":
				# goggles pushed up on the brow: a dark strap, two bronze-rimmed lenses
				b.loft(Vector3(0, 1.58, 0.0), Vector3.UP, [[0.0, 0.14, 0.145], [0.025, 0.14, 0.145]], Color("2a2420"), hb, 10, 0.0, TAU, false)
				for gx in [-0.055, 0.055]:
					b.box(Transform3D.IDENTITY, Vector3(gx, 1.595, -0.14), Vector3(0.038, 0.03, 0.015), BRONZE, hb)
					b.box(Transform3D.IDENTITY, Vector3(gx, 1.595, -0.152), Vector3(0.026, 0.02, 0.006), LENS, hb)
			"mask":
				# a cloth pulled up over the mouth and nose, under the eyes
				b.loft(Vector3(0, 1.38, 0.0), Vector3.UP, [[0.0, 0.1, 0.105], [0.05, 0.13, 0.136], [0.105, 0.132, 0.138]], border.lerp(cloth, 0.4), hb, 10, 0.0, TAU, false)
			"pauldron":
				# one shoulder plate of salvaged bronze (the left), its edge a verdigris band
				var sp2: Vector3 = org.call("upper_arm_L")
				var so := Vector3(sp2.x * 1.08, sp2.y + 0.02, sp2.z)
				b.loft(so + Vector3(0, -0.04, 0), Vector3.UP, [[0.0, 0.1 * maxf(arms, 1.0), 0.09], [0.05, 0.095 * maxf(arms, 1.0), 0.085], [0.1, 0.06, 0.055], [0.12, 0.012, 0.012]], BRONZE, cb, 8, 0.0, TAU, true)
				b.loft(so + Vector3(0, -0.04, 0), Vector3.UP, [[0.0, 0.104 * maxf(arms, 1.0), 0.094], [0.02, 0.104 * maxf(arms, 1.0), 0.094]], VERDIGRIS, cb, 8, 0.0, TAU, false)
			"pack":
				# a carrying frame on the back: two rails, a bundle, a bronze canister
				var bz := cd + 0.08
				for fx in [-0.11, 0.11]:
					b.box(Transform3D.IDENTITY, Vector3(fx, 1.12, bz), Vector3(0.018, 0.26, 0.018), Color("4a3a2a"), cb)
				b.box(Transform3D.IDENTITY, Vector3(0, 1.12, bz + 0.07), Vector3(0.15, 0.13, 0.07), STRAW.darkened(0.2), cb)
				b.loft(Vector3(0, 1.28, bz + 0.07), Vector3.UP, [[0.0, 0.06, 0.06], [0.16, 0.06, 0.06]], BRONZE, cb, 8, 0.0, TAU, true)
				b.loft(Vector3(0, 1.32, bz + 0.07), Vector3.UP, [[0.0, 0.064, 0.064], [0.02, 0.064, 0.064]], VERDIGRIS, cb, 8, 0.0, TAU, false)
			"radio_pack":
				# a set carried on the back (retro-futurist): an ivory capsule in a brass band, a
				# whip aerial rising over the head with a ball at its tip - the figure's outline
				# from far off
				var rz := cd + 0.09
				b.loft(Vector3(0, 0.98, rz), Vector3.UP, [[0.0, 0.05, 0.04], [0.04, 0.11, 0.075], [0.3, 0.11, 0.075], [0.36, 0.05, 0.04]], IVORY, cb, 10, 0.0, TAU, true, true)
				b.loft(Vector3(0, 1.12, rz), Vector3.UP, [[0.0, 0.114, 0.079], [0.03, 0.114, 0.079]], BRASS, cb, 10, 0.0, TAU, false)
				b.box(Transform3D.IDENTITY, Vector3(0.0, 1.2, rz + 0.078), Vector3(0.03, 0.03, 0.006), LENS, cb)
				b.box(Transform3D.IDENTITY, Vector3(0.08, 1.74, rz), Vector3(0.025, 0.4, 0.025), Color("4a4a4e"), cb)
				b.box(Transform3D.IDENTITY, Vector3(0.08, 2.16, rz), Vector3(0.05, 0.05, 0.05), BRASS, cb)
			"visor":
				# a cream band round the brow, one big round lens over the right eye on a hinge
				b.loft(Vector3(0, 1.555, 0.0), Vector3.UP, [[0.0, 0.148, 0.153], [0.04, 0.148, 0.153]], IVORY, hb, 10, 0.0, TAU, false)
				b.box(Transform3D.IDENTITY, Vector3(-0.06, 1.5, -0.158), Vector3(0.07, 0.07, 0.014), BRASS, hb)
				b.box(Transform3D.IDENTITY, Vector3(-0.06, 1.5, -0.173), Vector3(0.05, 0.05, 0.005), LENS, hb)
			"lantern":
				# a capsule lantern carried at the side (right hand): a brass hoop, ivory caps, the
				# glass between them lit (a glow part: _gear_glows)
				var lh: Vector3 = org.call("hand_R")
				var hrb: int = bi_of.call("hand_R")
				var lc := lh + Vector3(0.0, -0.26, 0.0)
				b.box(Transform3D.IDENTITY, lh + Vector3(0, -0.06, 0), Vector3(0.02, 0.07, 0.02), BRASS, hrb)
				b.box(Transform3D.IDENTITY, lc + Vector3(0, 0.13, 0), Vector3(0.08, 0.03, 0.08), IVORY, hrb)
				b.box(Transform3D.IDENTITY, lc + Vector3(0, -0.13, 0), Vector3(0.085, 0.035, 0.085), IVORY, hrb)
			"lens":
				# a lens from a dead machine worn on a cord: bronze rim, dark glass
				b.box(Transform3D.IDENTITY, Vector3(0, 1.2, -cd - 0.02), Vector3(0.035, 0.035, 0.012), BRONZE, cb)
				b.box(Transform3D.IDENTITY, Vector3(0, 1.2, -cd - 0.033), Vector3(0.022, 0.022, 0.004), LENS, cb)
			"belt":
				# a leather belt, a pouch on the hip
				b.loft(Vector3(0, 0.99, 0), Vector3.DOWN, [[0.0, ww * 1.07, wd * 1.09], [0.05, ww * 1.07, wd * 1.09]], Color("3a2a1e"), spb, 10, 0.0, TAU, false)
				b.box(Transform3D.IDENTITY, Vector3(ww * 0.8, 0.9, -wd * 0.5), Vector3(0.05, 0.06, 0.04), Color("5a4028"), hpb)
			"collar":
				# a stiff high collar buttoned to the chin: the collectors' outline
				b.loft(Vector3(0, 1.3, 0.0), Vector3.UP, [[0.0, cw * 0.62, cd * 0.7], [0.1, 0.125, 0.125], [0.16, 0.13, 0.13]], cloth, nkb, 10, 0.0, TAU, false)
				b.loft(Vector3(0, 1.45, 0.0), Vector3.UP, [[0.0, 0.132, 0.132], [0.015, 0.132, 0.132]], stripe, hb, 10, 0.0, TAU, false)
				for by in [1.24, 1.12, 1.0]:
					b.box(Transform3D.IDENTITY, Vector3(0, by, -cd - 0.012), Vector3(0.014, 0.014, 0.006), VERDIGRIS, cb)
			"brim":
				# a flat round hat with a level brim
				b.loft(Vector3(0, 1.6, 0.0), Vector3.UP, [[0.0, 0.24, 0.24], [0.02, 0.24, 0.24]], border, hb, 12, 0.0, TAU, true)
				b.loft(Vector3(0, 1.62, 0.0), Vector3.UP, [[0.0, 0.13, 0.135], [0.09, 0.125, 0.13], [0.1, 0.01, 0.01]], border, hb, 10, 0.0, TAU, true)
				b.loft(Vector3(0, 1.62, 0.0), Vector3.UP, [[0.0, 0.134, 0.139], [0.02, 0.134, 0.139]], stripe, hb, 10, 0.0, TAU, false)
	# -- the graft's tells (remade): verdigris bronze grown in at the joints -----------------
	var remade := int(P.get("remade", 0))
	if remade >= 1:
		# a collar of grafts round the neck, under the jaw
		b.loft(Vector3(0, 1.33, 0), Vector3.UP, [[0.0, 0.062, 0.058], [0.04, 0.064, 0.06]], VERDIGRIS, nkb, 8, 0.0, TAU, false)
		# the lens eye's bronze rim (its glow: _wanderer_eyes)
		b.box(Transform3D.IDENTITY, Vector3(0.045, 1.51, -0.128), Vector3(0.026, 0.03, 0.006), BRONZE, hb)
	if remade >= 2:
		for sd in (["L", "R"] if remade >= 3 else ["R"]):
			var fa: Vector3 = org.call("forearm_" + sd)
			var ha: Vector3 = org.call("hand_" + sd)
			var sh: Vector3 = org.call("shin_" + sd)
			# the elbow and the knee: a bronze ring grown through
			b.loft(fa + (fa - ha).normalized() * 0.02, ha - fa, [[0.0, 0.058, 0.056], [0.05, 0.058, 0.056]], VERDIGRIS, bi_of.call("forearm_" + sd), 8, 0.0, TAU, false)
			b.loft(sh + Vector3(0, 0.03, 0), Vector3.DOWN, [[0.0, 0.07, 0.066], [0.05, 0.07, 0.066]], VERDIGRIS, bi_of.call("shin_" + sd), 8, 0.0, TAU, false)
			# the hand: bronze to the wrist
			b.loft(ha, ha - fa, [[-0.012, 0.04, 0.038], [0.05, 0.036, 0.034], [0.08, 0.026, 0.024], [0.096, 0.011, 0.011]], BRONZE, bi_of.call("hand_" + sd), 4, PI * 0.25, PI * 0.25 + TAU, true, true)
		# a lightly remade one's knee shows on one side only (above); the other stays flesh
	if remade >= 3:
		# a too-smooth patch over the cheekbone, paler than the skin round it
		b.box(Transform3D.IDENTITY, Vector3(-0.07, 1.48, -0.112), Vector3(0.035, 0.03, 0.012), skin_c.lightened(0.25), hb)
	return b.mesh()
