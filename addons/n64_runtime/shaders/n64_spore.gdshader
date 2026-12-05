shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;
// Spores in the air (SporeAir): each instance a mote a game pixel or so across, placed in the
// vertex shader - its seed's spot in a box round `centre`, drifting up and swaying on the wind,
// wrapped so the motes stay put in the world while the box follows the camera. Drawn as light
// (FX code 55: the pixel stage keeps its colour - no palette, tone bands or outline), solid;
// fainter ones dropped by a 4x4 dither in whole game pixels. Brighter as the lamps come on.
#define N64_OBJECT_CODE 55.0
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

global uniform float n64_pixel_metres;
global uniform float n64_time;
global uniform vec4 n64_wind;
// The box's centre (the player), its size (m), how many are shown (0..1), how lit (0 day .. 1 night).
uniform vec3 centre = vec3(0.0);
uniform vec3 extent = vec3(34.0, 9.0, 34.0);
uniform float amount = 1.0;
uniform float night = 0.0;
uniform vec3 col0 : source_color = vec3(0.7, 0.82, 1.0);
uniform vec3 col1 : source_color = vec3(0.76, 0.64, 0.98);
uniform vec3 col2 : source_color = vec3(0.98, 0.7, 0.84);

varying flat vec4 v_seed;
varying float v_alpha;

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(floor(p), 4.0));
	int i = q.x + q.y * 4;
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

void vertex() {
	vec4 sd = INSTANCE_CUSTOM;
	v_seed = sd;
	float t = n64_time;
	// (rising slowly, each at its own pace; swaying across on the wind, a loose spiral)
	vec3 drift = vec3(0.0, (0.05 + 0.08 * sd.w) * t, 0.0);
	vec2 wind = n64_wind.xy * (0.12 + 0.1 * sd.z) * t;
	drift.xz += wind + vec2(sin(t * 0.4 + sd.x * 40.0), cos(t * 0.33 + sd.y * 40.0)) * 0.6;
	vec3 home = sd.xyz * extent + drift;
	// (wrapped into the box round the centre: world-fixed while the box follows)
	vec3 lo = centre - extent * vec3(0.5, 0.25, 0.5);
	vec3 p = lo + mod(home - lo, extent);
	float px = n64_pixel_metres > 0.0 ? n64_pixel_metres : 0.04;
	vec3 local = VERTEX * px * 1.05;
	VERTEX = (VIEW_MATRIX * vec4(p + local, 1.0)).xyz;
	// (thinner at the box's edges, so the wrap doesn't pop; fewer by day)
	vec3 q = abs((p - lo) / extent - 0.5) * 2.0;
	float edge = 1.0 - smoothstep(0.75, 1.0, max(q.x, q.z));
	float twinkle = 0.75 + 0.25 * sin(t * (1.5 + 2.0 * sd.y) + sd.x * 60.0);
	v_alpha = step(sd.w, amount) * edge * twinkle * mix(0.55, 1.0, night);
}

void fragment() {
	float px = n64_pixel_metres > 0.0 ? n64_pixel_metres : 0.04;
	if (v_alpha < bayer4(VERTEX.xy / px)) {
		discard;
	}
	vec3 c = v_seed.z < 0.6 ? col0 : (v_seed.z < 0.85 ? col1 : col2);
	// (by day a pale fleck in the light; at night their own glow)
	ALBEDO = c * mix(0.9, 1.1, night);
	N64_COVERAGE_OBJECT;
}
