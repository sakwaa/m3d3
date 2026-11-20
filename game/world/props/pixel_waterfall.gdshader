shader_type spatial;
render_mode unshaded, cull_disabled;
// A waterfall in a pixel-art room (Waterfall.pixel_style): a flat lip running over the edge
// and a straight curtain down the face, drawn in game-pixel texels - columns two texels wide
// of deep blue water with lighter streaks stepping down at 24 fps, the lip and the edge's
// first texels white foam, a churned white band where it lands; clean straight sides.
// `foam` = the churned patch at its foot. Unlit; coverage-tagged as water (the stage keeps its
// blues).
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

uniform vec4 color : source_color = vec4(0.2, 0.38, 0.78, 1.0);
uniform float speed = 1.6;
uniform float seed = 0.0;
uniform float height = 3.0;  // (the strand's length along its UV.y, lip included)
uniform float width = 1.0;
uniform float lip = 0.0;     // (metres of the length lying flat over the edge)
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
	vec3 mid = mix(color.rgb, vec3(0.62, 0.78, 1.0), 0.5);
	vec3 white = vec3(0.95, 0.97, 1.0);
	vec3 c;
	if (foam) {
		vec2 p = UV * 2.0 - 1.0;
		vec2 q = floor(UV * width / tx);
		float blob = hash(floor(q / 3.0) + floor(t * 6.0) * 0.17 + seed);
		if (length(p) > 0.95 - blob * 0.2) {
			discard;
		}
		c = blob > 0.4 ? white : mid;
	} else {
		float along = UV.y * height;                 // (metres from the lip's back)
		float down = along - lip;                    // (metres down the face; < 0 on the lip)
		float gx = floor(UV.x * width / tx);
		float col = floor(gx / 2.0);                 // (streak columns two texels wide)
		float sp = speed * (0.85 + hash(vec2(col, seed)) * 0.3);
		// (long vertical runs: each column its own phase and length)
		float period = 0.7 + hash(vec2(col, seed + 9.0)) * 0.6;
		float v = (floor(along / tx) * tx - t * sp) / period + hash(vec2(col, seed + 3.0)) * 3.0;
		float streak = fract(v);
		c = streak < 0.34 ? mid : (streak < 0.4 ? white : deep);
		// (the edge's outer columns a shade lighter: the sheet's rounded sides)
		float cols = floor(width / tx);
		if (gx < 1.0 || gx > cols - 2.0) {
			c = mix(c, mid, 0.6);
		}
		// the lip and the first texels over the edge: white foam, a little ragged on its lower line
		if (down < tx * (2.0 + floor(hash(vec2(gx, 7.0)) * 2.0))) {
			c = down < 0.0 ? mix(white, mid, step(0.7, hash(vec2(gx, floor(along / tx) + floor(t * 12.0))))) : white;
		}
		// where it lands: a churned band
		float land = height - along;
		if (land < tx * (4.0 + floor(hash(vec2(gx, floor(t * 12.0))) * 3.0))) {
			c = hash(vec2(gx, floor(along / tx) + floor(t * 12.0))) > 0.3 ? white : mid;
		}
	}
	ALBEDO = c;  // (unshaded: the colour as it is)
#if defined(M3D3_COVERAGE) && CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	COVERAGE = n64_coverage_tag(N64_TRI, 1.0, 57.0);  // (WATER_CODE: the water's palette slots)
#endif
}
