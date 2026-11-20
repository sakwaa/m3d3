shader_type spatial;
render_mode unshaded, cull_disabled;
// A waterfall in a pixel-art room (Waterfall.pixel_style): an opaque curtain in game-pixel
// texels - columns of deep blue water and lighter falling streaks stepping down at 24 fps, a
// white frothy lip where it leaves the edge and a churned white band where it lands, its sides
// ragged; `foam` = the churned patch at its foot (white froth blobs breathing). Emitted (the
// room lights itself; unshaded), coverage-tagged as water so the stage keeps its blues.
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

uniform vec4 color : source_color = vec4(0.2, 0.38, 0.78, 1.0);
uniform float speed = 1.6;
uniform float seed = 0.0;
uniform float height = 3.0;
uniform float width = 1.0;
uniform bool foam = false;
uniform float fps = 24.0;
global uniform float n64_time;
global uniform float n64_pixel_metres;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float tx = max(n64_pixel_metres, 0.01);
	float t = floor(n64_time * fps) / fps;
	vec3 deep = color.rgb;
	vec3 mid = mix(color.rgb, vec3(0.62, 0.78, 1.0), 0.55);
	vec3 white = vec3(0.95, 0.97, 1.0);
	vec3 c;
	if (foam) {
		vec2 p = UV * 2.0 - 1.0;
		vec2 q = floor(UV * width / tx);
		float r = length(p);
		float blob = hash(floor(q / 3.0) + floor(t * 6.0) * 0.17 + seed);
		if (r > 0.95 - blob * 0.25) {
			discard;
		}
		c = blob > 0.45 ? white : mix(mid, white, 0.5);
	} else {
		// texel grid on the curtain (metres down / across)
		float gx = floor(UV.x * width / tx);
		float gy = floor(UV.y * height / tx);
		// ragged sides
		float side = min(gx, floor(width / tx) - 1.0 - gx);
		if (side < 1.0 && hash(vec2(gx, floor(gy / 2.0) + floor(t * 12.0))) > 0.6) {
			discard;
		}
		float col_speed = speed * (0.8 + hash(vec2(gx, seed)) * 0.5);
		float v = (gy * tx - t * col_speed) / 0.5 + hash(vec2(gx, seed + 3.0)) * 4.0;
		float streak = fract(v);
		c = streak < 0.22 ? mid : (streak < 0.3 ? white : deep);
		if (gy * tx < 0.18 + hash(vec2(gx, 1.0)) * 0.12) {
			c = white;  // (the lip, frothing over the edge)
		}
		float land = height - gy * tx;
		if (land < 0.35 + hash(vec2(gx, floor(t * 12.0))) * 0.25) {
			c = hash(vec2(gx, gy + floor(t * 12.0))) > 0.35 ? white : mid;  // (churned where it lands)
		}
	}
	ALBEDO = c;  // (unshaded: the colour as it is)
#if defined(M3D3_COVERAGE) && CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	COVERAGE = n64_coverage_tag(N64_TRI, 1.0, 57.0);  // (WATER_CODE: the water's palette slots)
#endif
}
