class_name StreakBurst
extends MeshInstance3D
## A sword landing, TUNIC's way: thin white streaks shoot out from the hit in every direction
## across the view, thinning and fading over LIFE (12-15 frames in TUNIC). Additive, over
## everything, one thin diamond a streak (built each frame, facing the camera); drawn as light
## (n64_fx_glow: solid, kept as drawn in pixel art, dithered as it fades).

const LIFE := 14.0 / 60.0

var _dirs: Array[Vector2] = []
var _lens: Array[float] = []
var _t := 0.0
var _size := 1.0
var _im := ImmediateMesh.new()
var _mat: ShaderMaterial
const FX_GLOW := preload("res://addons/n64_runtime/shaders/n64_fx_glow.gdshader")


static func spawn(at: Vector3, size := 1.0, count := 9, tint := Color(1, 1, 1)) -> StreakBurst:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return null
	var b := StreakBurst.new()
	b._size = size
	var a0 := randf() * TAU
	for i in count:
		var a := a0 + TAU * i / count + randf_range(-0.25, 0.25)
		b._dirs.append(Vector2(cos(a), sin(a)))
		b._lens.append(randf_range(0.55, 1.0))
	b._mat = ShaderMaterial.new()
	b._mat.shader = FX_GLOW
	b._mat.set_shader_parameter(&"on_top", true)
	b._mat.set_shader_parameter(&"tint", tint)
	b.mesh = b._im
	b.material_override = b._mat
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tree.current_scene.add_child(b)
	b.global_position = at
	return b


func _process(delta: float) -> void:
	_t += delta
	var u := clampf(_t / LIFE, 0.0, 1.0)
	_im.clear_surfaces()
	if u >= 1.0:
		queue_free()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var right := cam.global_basis.x
	var up := cam.global_basis.y
	# (shoots out fast and ends, the inner end chasing the outer: a streak, not a spoke)
	var out := 1.0 - pow(1.0 - u, 3.0)
	var inner := 0.15 + 0.75 * u * u
	var w := 0.06 * _size * (1.0 - 0.5 * u)
	var c := Color(1, 1, 1, 1.0 - u * u)
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _dirs.size():
		var d := (right * _dirs[i].x + up * _dirs[i].y)
		var side := (right * -_dirs[i].y + up * _dirs[i].x) * w
		var r0 := _size * _lens[i] * inner * out
		var r1 := _size * _lens[i] * (0.3 + out)
		var a := global_position + d * r0
		var b := global_position + d * r1
		var mid := global_position + d * lerpf(r0, r1, 0.35)
		# (a thin diamond: pointed at both ends)
		for v in [a, mid + side, b, a, b, mid - side]:
			_im.surface_set_color(c)
			_im.surface_add_vertex(v - global_position)
	_im.surface_end()
