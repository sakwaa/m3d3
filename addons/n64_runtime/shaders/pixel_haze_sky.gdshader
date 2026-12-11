shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// The sky past a hazed zone's north edge (PixelRoom, LevelData.pixel_haze; the McQuarrie study):
// a tall card far out along haze_dir - the air colour at the horizon, deepening upwards in a
// few flat bands with long thin cloud streaks, as a gouache sky. No outlines of its own
// (HAZE_CODE); the pixel stage tints it with the hour like the rest.
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

uniform vec3 air = vec3(0.72, 0.8, 0.84);   // the horizon (the haze's own colour, lit)
uniform vec3 zenith = vec3(0.45, 0.58, 0.72);
uniform float base_y = 0.0;      // the horizon's height (world)
uniform float span = 40.0;       // metres up to the deepest band
uniform float bands = 5.0;
global uniform vec4 n64_pixel_night;  // (the night's dimming - PixelRoomView)
global uniform float n64_time;
// The broken moon on the sky (n64_broken_moon.gdshaderinc).
#include "res://addons/n64_runtime/shaders/n64_broken_moon.gdshaderinc"
uniform vec2 moon_at = vec2(0.74, 0.12);  // (screen UV of its middle)
uniform float moon_r = 8.0;               // (radius, game pixels)
uniform float lines = 360.0;              // (game pixels down the screen: n64/render/target_lines)
uniform float fall_every = 140.0;         // (seconds between falling stones, on average)

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	float t = clamp((wp.y - base_y) / span, 0.0, 1.0);
	t = floor(pow(t, 0.8) * bands) / max(bands - 1.0, 1.0);
	vec3 c = mix(air * 1.06, zenith, clamp(t, 0.0, 1.0));
	// long cloud streaks: a few rows, each broken into lengths along the card
	float row = floor((wp.y - base_y) / 2.2);
	if (row > 1.0 && hash(row) > 0.62) {
		float along = wp.x * 0.7 + wp.z * 0.7;
		float seg = floor(along / (14.0 + hash(row + 3.0) * 20.0) + hash(row) * 5.0);
		float within = fract((wp.y - base_y) / 2.2);
		if (hash(seg + row * 31.0) > 0.45 && within > 0.35 && within < 0.35 + 0.25 * hash(seg * 1.7 + row)) {
			c = mix(c, air * 1.15, 0.55);
		}
	}
	c *= mix(1.0, n64_pixel_night.x, 0.8);  // (the sky darkens with the night, a little less than the ground)
	float blk = VIEWPORT_SIZE.y / max(lines, 1.0);
	float night = clamp((1.0 - n64_pixel_night.x) / 0.4, 0.0, 1.0);
	vec4 mo = broken_moon(floor(FRAGCOORD.xy / blk), floor(moon_at * VIEWPORT_SIZE / blk), moon_r, false, n64_time, night, fall_every);
	c = mix(c, mo.rgb * mix(1.0, 1.45, night), mo.a);  // (lifted at night: the stage's night tint dims it with the rest)
	ALBEDO = c;
#if defined(M3D3_COVERAGE) && CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	N64_TAG(N64_TRI, 1.0, 54.0);  // (HAZE_CODE: no edges)
#endif
}
