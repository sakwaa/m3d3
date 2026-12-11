shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Effects drawn as light (sword trails, hit streaks, rings): solid, unlit, their own colour.
// In pixel art they're tagged FX (code 55: n64_video_pixel.glsl) so the stage keeps their
// colour as drawn - no tone bands, palette, tint or outline (an untagged blended effect over
// the floor took the floor's code and came out palette-snapped: a cyan trail turned cream).
// Opaque (coverage tags are opaque-pass only), so see-through = ordered dither in whole game
// pixels: alpha < the 4x4 Bayer threshold drops the pixel - the N64 / pixel-art fade.
// Colour: vertex COLOR x `tint` (rgb as light; alpha = how solid).
#define N64_OBJECT_CODE 55.0
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

// The pixel-art camera's game pixel (metres; CameraDirector, 0 when it's off).
global uniform float n64_pixel_metres;
uniform vec4 tint : source_color = vec4(1.0);
// Dither cell (m) when there's no pixel grid (n64_pixel_metres 0): ~a screen pixel or two.
uniform float cell = 0.02;
// Drawn over everything (hit streaks) or depth-tested (trails, rings).
uniform bool on_top = false;

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(floor(p), 4.0));
	int i = q.x + q.y * 4;
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

// Trail3D (Godot 4.8) mesh: CUSTOM0 = the trail's tangent (xyz) and half width (w); the
// ribbon is widened here, square to the view - along the camera's forward when it's
// orthographic (the pixel camera: Trail3D's own shader turns to the camera's position) -
// and never under `trail_min_px` game pixels across, so it can't thin out of the picture.
uniform bool trail = false;
uniform float trail_min_px = 2.0;

void vertex() {
	if (trail && dot(CUSTOM0.xyz, CUSTOM0.xyz) > 0.0) {
		mat4 inv = inverse(MODELVIEW_MATRIX);
		bool ortho = PROJECTION_MATRIX[3][3] == 1.0;
		vec3 view = ortho ? (inv * vec4(0.0, 0.0, 1.0, 0.0)).xyz : VERTEX - (inv * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		vec3 side = normalize(cross(view, CUSTOM0.xyz));
		// (which edge from UV.y - 0, 0.5 middle, 1 - not w's sign: w is the width Trail3D
		// made from the node's up across the motion, and it's 0 when they're parallel)
		float edge = UV.y * 2.0 - 1.0;
		float half_w = abs(CUSTOM0.w);
		if (ortho && n64_pixel_metres > 0.0) {
			float model_scale = length(MODEL_MATRIX[0].xyz);
			half_w = max(half_w, 0.5 * trail_min_px * n64_pixel_metres / max(model_scale, 1e-4));
		}
		VERTEX += edge * half_w * side;
	}
	if (on_top) {
		// (pulled right up to the camera's near side along its ray: over what's in front)
		vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		POSITION = PROJECTION_MATRIX * v;
		POSITION.z = POSITION.w * 0.999;
	}
}

void fragment() {
	vec4 c = COLOR * tint;
	// (the game pixel only under the pixel camera: a perspective view - aiming, cutscenes, the
	// non-pixel scenes - keeps the global from the last ortho frame, 6 cm cells up close)
	float px = n64_pixel_metres > 0.0 && PROJECTION_MATRIX[3][3] == 1.0 ? n64_pixel_metres : cell;
	if (c.a < bayer4(VERTEX.xy / px)) {
		discard;
	}
	ALBEDO = c.rgb;
	N64_COVERAGE_OBJECT;
}
