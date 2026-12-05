shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;
// A dust-bank puff (WildFx): a camera-facing disc drawn as a lit ball of dust - its own sphere
// normal from the disc, lit by the room's sun in three bands (lit, mid, the shadowed side),
// a dithered soft rim; breathing and drifting a little. A static object in the pixel stage
// (code 126: its own colours, an object's outline - soft billows cut against the sand).
#define N64_OBJECT_CODE 126.0
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

global uniform float n64_pixel_metres;
global uniform float n64_time;
global uniform vec4 n64_wind;
global uniform vec3 n64_pixel_sun;
global uniform vec4 n64_pixel_night;
uniform vec3 lit : source_color = vec3(0.96, 0.9, 0.74);
uniform vec3 mid : source_color = vec3(0.86, 0.76, 0.6);
uniform vec3 dark : source_color = vec3(0.66, 0.56, 0.46);

varying vec2 v_uv;
varying float v_r;
varying vec3 v_right;
varying vec3 v_up;
varying vec3 v_fwd;

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(floor(p), 4.0));
	int i = q.x + q.y * 4;
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

void vertex() {
	vec4 sd = INSTANCE_CUSTOM;
	float t = n64_time;
	float breathe = 1.0 + 0.05 * sin(t * 0.6 + sd.y * 40.0);
	v_r = sd.x * breathe;
	vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	centre.xz += n64_wind.xy * 0.15 * sin(t * 0.25 + sd.z * 30.0);
	// (facing the camera: its right and up)
	v_right = INV_VIEW_MATRIX[0].xyz;
	v_up = INV_VIEW_MATRIX[1].xyz;
	v_fwd = INV_VIEW_MATRIX[2].xyz;
	v_uv = VERTEX.xy;  // (the quad: -1..1)
	vec3 w = centre + (v_right * VERTEX.x + v_up * VERTEX.y) * v_r;
	// (pulled toward the camera by its radius: the disc stands where the ball's front is)
	w += v_fwd * v_r * 0.5;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(v_fwd, 0.0)).xyz;
}

void fragment() {
	float d = length(v_uv);
	float px = n64_pixel_metres > 0.0 ? n64_pixel_metres : 0.04;
	// (a soft rim: the last few pixels dithered away)
	float rim = clamp((1.0 - d) * v_r / (px * 3.0), 0.0, 1.0);
	if (d > 1.0 || rim < bayer4(VERTEX.xy / px)) {
		discard;
	}
	vec3 n = normalize(v_right * v_uv.x + v_up * v_uv.y + v_fwd * sqrt(max(1.0 - d * d, 0.0)));
	float ndl = dot(n, normalize(n64_pixel_sun));
	vec3 c = ndl > 0.45 ? lit : (ndl > 0.0 ? mid : dark);
	ALBEDO = c * mix(0.5, 1.0, n64_pixel_night.y);
	N64_COVERAGE_OBJECT;
}
