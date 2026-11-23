class_name SpringArmChain
extends MeshInstance3D
## The spring arm drawn between the hand and the claw: a coiled spring (a zigzag of thin bars,
## its coils stretching as it reaches out) and a small claw head. Rebuilt every frame by
## LocoSpringArm (set_ends); top level, in world space.

const COILS_PER_M := 5.0
const COIL_R := 0.045
const BAR := 0.022

var _mat: ShaderMaterial
var _claw_mat: ShaderMaterial


func _init() -> void:
	name = "SpringArmChain"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = ImmediateMesh.new()
	_mat = N64Materials.actor(Color(0.74, 0.74, 0.8))
	_claw_mat = N64Materials.actor(Color(0.86, 0.7, 0.32))


## The arm from `a` (the hand) to `b` (the claw), `open` 0..1 how far the claw's prongs splay.
## `coil` 0..1: how far the spring's coils stand out (low: drawn taut - reeling, holding).
func set_ends(a: Vector3, b: Vector3, open := 1.0, coil := 1.0) -> void:
	var im := mesh as ImmediateMesh
	im.clear_surfaces()
	var d := b - a
	var L := d.length()
	if L < 0.02:
		return
	var f := d / L
	var side := f.cross(Vector3.UP)
	if side.length() < 0.1:
		side = f.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := side.cross(f).normalized()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	# the spring: points round a helix, joined by bars
	var n := maxi(int(L * COILS_PER_M * 4.0), 4)
	var prev := a
	for i in range(1, n + 1):
		var t := float(i) / n
		var ang := t * L * COILS_PER_M * TAU
		var r := COIL_R * coil * (1.0 if i < n else 0.0)
		var p := a + d * t + (side * cos(ang) + up * sin(ang)) * r
		_bar(im, prev, p, BAR)
		prev = p
	im.surface_end()
	# the claw: a block and three prongs
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _claw_mat)
	_bar(im, b - f * 0.08, b, 0.07)
	for k in 3:
		var ang := TAU * k / 3.0
		var out: Vector3 = side * cos(ang) + up * sin(ang)
		_bar(im, b, b + f * 0.07 + out * 0.06 * (0.4 + open), 0.025)
	im.surface_end()


## A square bar from p to q, `w` across.
static func _bar(im: ImmediateMesh, p: Vector3, q: Vector3, w: float) -> void:
	var d := q - p
	if d.length() < 1e-4:
		return
	var f := d.normalized()
	var s := f.cross(Vector3.UP)
	if s.length() < 0.1:
		s = f.cross(Vector3.RIGHT)
	s = s.normalized() * w * 0.5
	var u := s.cross(f).normalized() * w * 0.5
	var c: Array[Vector3] = [p + s + u, p - s + u, p - s - u, p + s - u]
	var e: Array[Vector3] = [q + s + u, q - s + u, q - s - u, q + s - u]
	for k in 4:
		var k2 := (k + 1) % 4
		var nrm: Vector3 = ((c[k] + c[k2]) * 0.5 - p).normalized()
		for v in [c[k], e[k], e[k2], c[k], e[k2], c[k2]]:
			im.surface_set_normal(nrm)
			im.surface_add_vertex(v)
