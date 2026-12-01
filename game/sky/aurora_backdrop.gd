extends Node3D
## The snow ruins' sky: an aurora's streaked curtain, seen where the ground bends away past the
## horizon (Zone.horizon_bend). Replaces the zone sky's material (DynamicSky keeps setting its
## own material's parameters, unseen) with a screen-space one: deep blue at the top, streaks of
## pale cyan drifting slowly, dark at the horizon - the same from any camera angle, as the
## orthographic pixel camera sees one sky direction only.

const SHADER := """
shader_type sky;
uniform vec3 deep : source_color = vec3(0.02, 0.05, 0.16);
uniform vec3 mid : source_color = vec3(0.06, 0.24, 0.55);
uniform vec3 bright : source_color = vec3(0.45, 0.8, 1.0);
uniform float streaks = 46.0;
uniform float horizon = 0.3;  // (UV y of the bent horizon)
float h(float x) { return fract(sin(x * 127.1) * 43758.5453); }
float n(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(h(i), h(i + 1.0), f); }
void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = mid * 0.6;  // (the radiance: a plain cold blue)
	} else {
		float t = TIME * 0.03;
		float x = SCREEN_UV.x * streaks;
		float s = n(x + t * 7.0) * 0.6 + n(x * 2.3 - t * 11.0) * 0.4;
		s = pow(s, 2.2);
		float up = clamp((horizon - SCREEN_UV.y) / max(horizon, 0.04), 0.0, 1.0);  // (0 at the horizon, 1 at the top)
		float curtain = s * smoothstep(0.05, 0.6, up) * (0.55 + 0.45 * n(SCREEN_UV.x * 5.0 + t * 3.0));
		vec3 c = mix(mid, deep, smoothstep(0.0, 1.0, up));
		c = mix(c, bright, curtain * 0.75);
		COLOR = c;
	}
}
"""


var _mat: ShaderMaterial


func _process(_delta: float) -> void:
	if _mat:
		_mat.set_shader_parameter(&"horizon", CameraDirector.horizon_uv)


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_apply.call_deferred()  # (after the WorldEnvironment's DynamicSky set up its sky)


func _apply() -> void:
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_mat = mat
	var zone := get_parent()
	for we in zone.find_children("*", "WorldEnvironment", true, false):
		var env := (we as WorldEnvironment).environment
		if env == null:
			continue
		if env.sky == null:
			env.sky = Sky.new()
		env.sky.sky_material = mat
		env.background_mode = Environment.BG_SKY
