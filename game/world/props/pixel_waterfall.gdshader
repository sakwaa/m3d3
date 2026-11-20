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
		float blob = hash(floor(q / 2.0) + floor(t * 6.0) * 0.17 + seed);
		if (length(p) > 0.55 - blob * 0.15 || blob < 0.55) {
			discard;
		}
		c = mix(white, mid, 0.3);
	} else {
		// (after a calm pixel-art fall: a smooth sheet, a lighter left edge and a darker right
		// one, a few long soft streaks drifting down; a thin highlight where it turns over the
		// lip and a few white splash pixels at its foot - no noise)
		float along = UV.y * height;                 // (metres from the lip's back)
		float down = along - lip;                    // (metres down the face; < 0 on the lip)
		float cols = max(floor(width / tx), 3.0);
		float gx = floor(UV.x * width / tx);
		// (the river's own dark blue; edges and streaks a step either side of it)
		vec3 sheet = color.rgb * 1.08;
		vec3 light = mix(color.rgb, vec3(0.55, 0.72, 1.0), 0.45);
		vec3 dark = color.rgb * 0.72;
		c = sheet;
		// long streaks: a few columns, each a long lighter run sliding down
		float col = floor(gx / 2.0);
		if (hash(vec2(col, seed + 5.0)) < 0.45) {
			float period = 1.6 + hash(vec2(col, seed + 9.0)) * 1.2;
			float v = fract((floor(along / tx) * tx - t * speed * 0.6) / period + hash(vec2(col, seed + 3.0)));
			if (v < 0.55) {
				c = mix(sheet, light, 0.6);
			}
		}
		// edges: light left, dark right
		if (gx < 1.0) {
			c = light;
		} else if (gx > cols - 2.0) {
			c = dark;
		}
		// the lip: a thin highlight where it turns over
		if (down > -tx && down < tx * 2.0) {
			c = light;
		} else if (down <= -tx) {
			c = sheet;
		}
		// the foot: a few white splash pixels
		float land = height - along;
		if (land < tx * 2.0 && hash(vec2(gx, floor(t * 8.0))) > 0.55) {
			c = vec3(0.92, 0.97, 1.0);
		}
	}
	ALBEDO = c;  // (unshaded: the colour as it is)
#if defined(M3D3_COVERAGE) && CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	COVERAGE = n64_coverage_tag(N64_TRI, 1.0, 57.0);  // (WATER_CODE: the water's palette slots)
#endif
}
