class_name RingBurst
extends MeshInstance3D
## An expanding ring of light facing the camera (the parry's release, TUNIC's): grows from
## nothing to `radius` over `time`, thinning and fading as it goes. One quad, additive, over
## everything.

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_test_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.55, 1.0, 0.85, 1.0);
uniform float u = 0.0;
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float ring = 0.92 - 0.1 * u;
	float w = mix(0.14, 0.03, u);
	float k = exp(-pow((r - ring) / w, 2.0));
	ALBEDO = (tint.rgb + vec3(0.6) * k) * k * (1.0 - u * u) * 1.6;
}
"""

static var _shader: Shader
var radius := 1.6
var time := 0.2
var _t := 0.0
var _mat: ShaderMaterial


static func spawn(at: Vector3, p_radius := 1.6, p_time := 0.2, tint := Color(0.55, 1.0, 0.85)) -> RingBurst:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return null
	var r := RingBurst.new()
	r.radius = p_radius
	r.time = p_time
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	r._mat = ShaderMaterial.new()
	r._mat.shader = _shader
	r._mat.set_shader_parameter(&"tint", tint)
	r._mat.render_priority = 3
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 2.0
	r.mesh = q
	r.material_override = r._mat
	r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tree.current_scene.add_child(r)
	r.global_position = at
	r.scale = Vector3.ONE * 0.01
	return r


func _process(delta: float) -> void:
	_t += delta
	var u := clampf(_t / maxf(time, 0.01), 0.0, 1.0)
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_basis = cam.global_basis
	scale = Vector3.ONE * maxf(radius * (1.0 - pow(1.0 - u, 3.0)), 0.01)
	_mat.set_shader_parameter(&"u", u)
	if u >= 1.0:
		queue_free()
