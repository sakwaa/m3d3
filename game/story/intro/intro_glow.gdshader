shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The opening shot's lights (MoonDeparture: engine glows, the gathering ring, the jump's flash): a
// round glow, solid at the middle, falling off to the edge in ordered dither in whole game pixels
// (n64_pixel_metres) - the pixel-art fade. `ring` > 0: a band at that radius (0..1) instead of a
// disc. Drawn over what's in front (the sword smear's way) and tagged FX: its own colour.
#define N64_OBJECT_CODE 55.0
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

global uniform float n64_pixel_metres;
uniform vec4 tint : source_color = vec4(1.0);
uniform float ring = 0.0;
uniform float falloff = 1.6;

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(floor(p), 4.0));
	int i = q.x + q.y * 4;
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * v;
	POSITION.z = POSITION.w * 0.999;
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float a = ring > 0.0 ? 1.0 - smoothstep(0.0, 0.18, abs(r - ring)) : pow(clamp(1.0 - r, 0.0, 1.0), falloff);
	a *= tint.a;
	float px = max(n64_pixel_metres, 1e-4);
	if (a < bayer4(VERTEX.xy / px)) {
		discard;
	}
	ALBEDO = tint.rgb;
	N64_COVERAGE_OBJECT;
}
