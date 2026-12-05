shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;
// A puffball bursting (WildFx): motes a game pixel across thrown out from the head - fast at
// first, slowing, then drifting up and away on the wind, thinning out by dither to nothing.
// Drawn as light (FX code 55: no palette or tone bands) - the spores' own pale colours.
#define N64_OBJECT_CODE 55.0
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

global uniform float n64_pixel_metres;
global uniform float n64_time;
global uniform vec4 n64_wind;
global uniform vec4 n64_pixel_night;
uniform vec3 origin = vec3(0.0);
uniform float radius = 0.3;
uniform float born = 0.0;
uniform float life = 3.6;

varying float v_alpha;
varying flat vec4 v_seed;

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(floor(p), 4.0));
	int i = q.x + q.y * 4;
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

void vertex() {
	vec4 sd = INSTANCE_CUSTOM;
	v_seed = sd;
	vec3 dir = sd.xyz * 2.0 - 1.0;
	float t = max(n64_time - born, 0.0);
	// (thrown out: the distance eases to a stop; then rising and carried on the wind)
	float reach = radius * 0.8 + (0.6 + sd.w * 0.9) * (1.0 - exp(-t * 3.0));
	vec3 p = origin + dir * reach + vec3(0.0, 0.12 + 0.1 * sd.w, 0.0) * t;
	p.xz += n64_wind.xy * 0.12 * t * t;
	p += vec3(sin(t * 1.7 + sd.w * 30.0), 0.0, cos(t * 1.3 + sd.w * 20.0)) * 0.08 * t;
	float px = n64_pixel_metres > 0.0 ? n64_pixel_metres : 0.04;
	VERTEX = (VIEW_MATRIX * vec4(p + VERTEX * px * (1.05 + 0.6 * step(0.6, sd.w)), 1.0)).xyz;
	v_alpha = clamp(1.25 - t / life, 0.0, 1.0);
}

void fragment() {
	float px = n64_pixel_metres > 0.0 ? n64_pixel_metres : 0.04;
	if (v_alpha < bayer4(VERTEX.xy / px)) {
		discard;
	}
	vec3 c = v_seed.w < 0.5 ? vec3(0.92, 0.94, 1.0) : (v_seed.w < 0.8 ? vec3(0.76, 0.84, 1.0) : vec3(0.86, 0.74, 0.98));
	ALBEDO = c * mix(0.85, 1.15, 1.0 - n64_pixel_night.x);
	N64_COVERAGE_OBJECT;
}
