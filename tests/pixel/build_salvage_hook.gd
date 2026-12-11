extends SceneTree
## Builds Aspect's salvage hook (references/story/scavenger.md, "The salvage hook"):
## characters/props/salvage_hook.tscn. A ragpicker's hook grown to blade length - a straight
## blade honed along its front edge (+X: the bright bevel, the edge that cuts), a hook curling
## back off the spine at the tip (-X: pulls shields, plucks, rakes), a mismatched scrap guard,
## a copper repair plate riveted across the blade, a rag-wrapped grip and a cord loop.
## Held like the practice sword: grip at the origin, the blade along +Y, edge on +X, flat on Z.
##   tools/godot_run.sh --headless --path . -s tests/pixel/build_salvage_hook.gd

const OUT := "res://characters/props/salvage_hook.tscn"

const STEEL := Color(0.6, 0.61, 0.6)     # the blade's flats: dull, worked steel
const HONED := Color(0.97, 0.97, 0.92)     # the sharpened bevel
const SPINE := Color(0.42, 0.34, 0.28)     # the unground back, rust-dark
const IRON := Color(0.34, 0.31, 0.29)      # hook, guard: old black iron
const COPPER := Color(0.72, 0.44, 0.24)    # the repair plate
const RIVET := Color(0.85, 0.7, 0.42)
const RAG := Color(0.62, 0.5, 0.36)        # grip wrap: faded cloth
const CORD := Color(0.3, 0.2, 0.13)        # binding bands, the loop

var _metal := {v = PackedVector3Array(), n = PackedVector3Array(), c = PackedColorArray()}
var _cloth := {v = PackedVector3Array(), n = PackedVector3Array(), c = PackedColorArray()}


func _init() -> void:
	_blade()
	_hook()
	_guard()
	_plate()
	_grip()
	var tris: int = (_metal.v.size() + _cloth.v.size()) / 3
	var root := Node3D.new()
	root.name = "SalvageHook"
	# (two meshes: "Blade" - the metal, which the player's swing glint re-materials - and
	# "Grip", the wrap and cord)
	for part in [["Blade", _metal, _mat(0.35, 0.55)], ["Grip", _cloth, _mat(0.0, 1.0)]]:
		var mesh := ArrayMesh.new()
		_surface(mesh, part[1], part[2])
		var mi := MeshInstance3D.new()
		mi.name = part[0]
		mi.mesh = mesh
		root.add_child(mi)
		mi.owner = root
	var trig := BladeTrigger.new()
	trig.name = "Trigger"
	trig.position = Vector3(0, 0.43, 0)
	trig.reach = 0.16
	trig.radius = 0.045
	trig.power = 1
	root.add_child(trig)
	trig.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	var err := ResourceSaver.save(ps, OUT)
	print("salvage hook: %d tris -> %s (%s)" % [tris, OUT, error_string(err)])
	root.free()
	quit(0 if err == OK else 1)


func _mat(metallic: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.metallic = metallic
	m.roughness = rough
	return m


func _surface(mesh: ArrayMesh, s: Dictionary, m: Material) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = s.v
	arr[Mesh.ARRAY_NORMAL] = s.n
	arr[Mesh.ARRAY_COLOR] = s.c
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, m)


## A flat-shaded quad facing away from `inside` (Godot's front faces: clockwise from outside).
func _quad(s: Dictionary, q: Array, inside: Vector3, col: Color) -> void:
	var nor: Vector3 = ((q[1] - q[0]) as Vector3).cross(q[3] - q[0])
	var mid: Vector3 = (q[0] + q[1] + q[2] + q[3]) * 0.25
	if nor.dot(mid - inside) < 0.0:
		q = [q[0], q[3], q[2], q[1]]
		nor = -nor
	nor = nor.normalized()
	for k in [0, 2, 1, 0, 3, 2]:
		s.v.append(q[k])
		s.n.append(nor)
		s.c.append(col)


func _tri(s: Dictionary, a: Vector3, b: Vector3, c: Vector3, inside: Vector3, col: Color) -> void:
	var nor := (b - a).cross(c - a)
	if nor.dot((a + b + c) / 3.0 - inside) < 0.0:
		var t := b
		b = c
		c = t
		nor = -nor
	nor = nor.normalized()
	for p in [a, c, b]:
		s.v.append(p)
		s.n.append(nor)
		s.c.append(col)


## A box (centre, half size), faces out.
func _box(s: Dictionary, ctr: Vector3, h: Vector3, col: Color) -> void:
	var p := []
	for i in 8:
		p.append(ctr + Vector3(h.x * (1 if i & 1 else -1), h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1)))
	for f in [[0, 2, 6, 4], [1, 3, 7, 5], [0, 1, 5, 4], [2, 3, 7, 6], [0, 1, 3, 2], [4, 5, 7, 6]]:
		_quad(s, [p[f[0]], p[f[1]], p[f[2]], p[f[3]]], ctr, col)


## The blade: stations up its length, each a wedge section - spine (-X, full thickness),
## the flat to where the bevel starts, the bevel narrowing to the edge (+X, no thickness).
## The bevel is wide on purpose: at ~16 px/m it is what says "sharpened".
func _blade() -> void:
	# [y, spine x, bevel x, edge x, half thickness]
	var st := [
		[0.075, -0.028, 0.008, 0.03, 0.0065],
		[0.22, -0.029, 0.01, 0.034, 0.0062],
		[0.38, -0.03, 0.012, 0.039, 0.0058],
		[0.5, -0.03, 0.013, 0.042, 0.0055],
		[0.575, -0.027, 0.008, 0.034, 0.005],
		[0.625, -0.021, -0.002, 0.018, 0.0042],
	]
	var tip := Vector3(-0.009, 0.665, 0.0)
	var ctr_of := func(r: Array) -> Vector3: return Vector3((r[1] + r[3]) * 0.5, r[0], 0.0)
	var ring := func(r: Array) -> Array:
		# spine front, bevel front, edge, bevel back, spine back
		return [Vector3(r[1], r[0], r[4]), Vector3(r[2], r[0], r[4]), Vector3(r[3], r[0], 0.0),
			Vector3(r[2], r[0], -r[4]), Vector3(r[1], r[0], -r[4])]
	for i in st.size() - 1:
		var a: Array = ring.call(st[i])
		var b: Array = ring.call(st[i + 1])
		var inside: Vector3 = (ctr_of.call(st[i]) + ctr_of.call(st[i + 1])) * 0.5
		_quad(_metal, [a[0], a[1], b[1], b[0]], inside + Vector3(0, 0, -1), STEEL)   # front flat
		_quad(_metal, [a[1], a[2], b[2], b[1]], inside + Vector3(-1, 0, -1), HONED)  # front bevel
		_quad(_metal, [a[2], a[3], b[3], b[2]], inside + Vector3(-1, 0, 1), HONED)   # back bevel
		_quad(_metal, [a[3], a[4], b[4], b[3]], inside + Vector3(0, 0, 1), STEEL)    # back flat
		_quad(_metal, [a[4], a[0], b[0], b[4]], inside + Vector3(1, 0, 0), SPINE)    # spine
	# the point
	var last: Array = ring.call(st[-1])
	var lc: Vector3 = (ctr_of.call(st[-1]) + tip) * 0.5
	var cols := [STEEL, HONED, HONED, STEEL, SPINE]
	var push := [Vector3(0, 0, -1), Vector3(-1, 0, -1), Vector3(-1, 0, 1), Vector3(0, 0, 1), Vector3(1, 0, 0)]
	for k in 5:
		_tri(_metal, last[k], last[(k + 1) % 5], tip, lc + push[k] * 0.01, cols[k])
	# the base, under the guard
	var first: Array = ring.call(st[0])
	var fc: Vector3 = ctr_of.call(st[0]) + Vector3(0, 0.01, 0)
	_tri(_metal, first[0], first[1], first[4], fc, STEEL)
	_tri(_metal, first[1], first[3], first[4], fc, STEEL)
	_tri(_metal, first[1], first[2], first[3], fc, STEEL)


## The hook: a tapering bar off the spine near the tip, out and back toward the grip - the
## ragpicker's crochet. Its inner curve (the throat) is honed too: a pull cuts.
func _hook() -> void:
	# centreline (x, y) and width across it; thickness tapers with the width
	var path := [
		[Vector2(-0.02, 0.53), 0.05],
		[Vector2(-0.045, 0.58), 0.04],
		[Vector2(-0.078, 0.592), 0.034],
		[Vector2(-0.103, 0.568), 0.028],
		[Vector2(-0.108, 0.532), 0.02],
		[Vector2(-0.098, 0.5), 0.0],
	]
	var curl := Vector2(-0.072, 0.545)  # roughly the curl's middle: the throat faces it
	var rings := []
	for i in path.size():
		var p: Vector2 = path[i][0]
		var d: Vector2 = ((path[mini(i + 1, path.size() - 1)][0] as Vector2) - (path[maxi(i - 1, 0)][0] as Vector2)).normalized()
		var nrm := Vector2(-d.y, d.x)
		if nrm.dot(curl - p) < 0.0:
			nrm = -nrm  # nrm points into the throat
		var hw: float = path[i][1] * 0.5
		var t := lerpf(0.006, 0.0025, float(i) / (path.size() - 1))
		var inn := p + nrm * hw
		var out := p - nrm * hw
		# throat edge (sharp, no thickness), inner flat front, outer front, outer back, inner flat back
		rings.append([Vector3(inn.x, inn.y, 0.0), Vector3(p.x, p.y, t), Vector3(out.x, out.y, t),
			Vector3(out.x, out.y, -t), Vector3(p.x, p.y, -t)])
	for i in rings.size() - 1:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		var mid: Vector2 = ((path[i][0] as Vector2) + (path[i + 1][0] as Vector2)) * 0.5
		var c3 := Vector3(mid.x, mid.y, 0.0)
		var last := i == rings.size() - 2
		_quad(_metal, [a[0], a[1], b[1], b[0]], c3 + Vector3(0, 0, -0.01), HONED)
		_quad(_metal, [a[1], a[2], b[2], b[1]], c3 + Vector3(0, 0, -0.01), IRON)
		_quad(_metal, [a[2], a[3], b[3], b[2]], c3 + Vector3((curl.x - mid.x), (curl.y - mid.y), 0.0) * 0.3, IRON)
		_quad(_metal, [a[3], a[4], b[4], b[3]], c3 + Vector3(0, 0, 0.01), IRON)
		_quad(_metal, [a[4], a[0], b[0], b[4]], c3 + Vector3(0, 0, 0.01), HONED)
		if last:
			pass  # (the last ring has no width: the point)


## A scrap guard: a bent strap, longer on the spine side (catches a blade sliding down the hook).
func _guard() -> void:
	_box(_metal, Vector3(-0.004, 0.064, 0.0), Vector3(0.044, 0.011, 0.014), IRON)
	_box(_metal, Vector3(-0.046, 0.075, 0.0), Vector3(0.007, 0.018, 0.012), IRON)  # the bent-up end


## The mend: a copper plate riveted across the blade where it once cracked.
func _plate() -> void:
	_box(_metal, Vector3(-0.007, 0.3, 0.0), Vector3(0.02, 0.026, 0.0078), COPPER)
	for y in [0.284, 0.316]:
		_box(_metal, Vector3(-0.014, y, 0.0), Vector3(0.0035, 0.0035, 0.0095), RIVET)


## The grip: an 8-sided tube of rag wrap with cord bands, a cord loop under it.
func _grip() -> void:
	var sides := 8
	# [y, radius, colour of the span above]
	var st := [[-0.068, 0.014, CORD], [-0.055, 0.016, RAG], [-0.012, 0.017, CORD], [0.0, 0.017, RAG],
		[0.04, 0.016, CORD], [0.053, 0.015, CORD]]
	var r_off := PI / sides
	for i in st.size() - 1:
		var y0: float = st[i][0]
		var y1: float = st[i + 1][0]
		var ctr := Vector3(0, (y0 + y1) * 0.5, 0)
		for k in sides:
			var a0 := TAU * k / sides + r_off
			var a1 := TAU * (k + 1) / sides + r_off
			var q := [Vector3(cos(a0) * st[i][1], y0, sin(a0) * st[i][1]), Vector3(cos(a1) * st[i][1], y0, sin(a1) * st[i][1]),
				Vector3(cos(a1) * st[i + 1][1], y1, sin(a1) * st[i + 1][1]), Vector3(cos(a0) * st[i + 1][1], y1, sin(a0) * st[i + 1][1])]
			_quad(_cloth, q, ctr, st[i][2])
	# end cap
	var y_end: float = st[0][0]
	var r_end: float = st[0][1]
	for k in sides:
		var a0 := TAU * k / sides + r_off
		var a1 := TAU * (k + 1) / sides + r_off
		_tri(_cloth, Vector3(0, y_end, 0), Vector3(cos(a0) * r_end, y_end, sin(a0) * r_end),
			Vector3(cos(a1) * r_end, y_end, sin(a1) * r_end), Vector3(0, y_end + 0.01, 0), CORD)
	# cord loop: two strands and a bottom
	_box(_cloth, Vector3(-0.009, -0.082, 0.0), Vector3(0.003, 0.014, 0.003), CORD)
	_box(_cloth, Vector3(0.009, -0.082, 0.0), Vector3(0.003, 0.014, 0.003), CORD)
	_box(_cloth, Vector3(0.0, -0.097, 0.0), Vector3(0.012, 0.003, 0.003), CORD)
