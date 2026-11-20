shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// (to the pixel stage: the glow code - its pixels shown as drawn, the sprite's own colours)
#define N64_OBJECT_CODE 58.0
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"
// A paper-doll part: a flat card of a sprite, pinned at its joint (the node's origin: a bone
// attachment) and always facing the camera, turned in the screen's plane so its "down" (the
// image's) follows the bone. flip mirrors it about the joint (the figure facing the other way).

uniform sampler2D tex : source_color, filter_nearest;
uniform vec4 uv_rect = vec4(0.0, 0.0, 1.0, 1.0);  // (the part in the sprite: x, y, w, h - 0..1)
uniform vec2 size = vec2(0.3, 0.3);               // (the card, metres)
uniform vec2 pivot = vec2(0.5, 0.0);              // (the joint in the card, 0..1, y down)
uniform vec3 axis_local = vec3(0.0, -1.0, 0.0);   // (the image's down, in the bone's space)
uniform bool follow = true;                       // (turn with the bone; else upright)
uniform float layer = 0.0;                        // (metres toward the camera: draw order)
instance uniform float flip = 0.0;

void vertex() {
	vec3 p = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 d = vec2(0.0, -1.0);
	if (follow) {
		vec3 a = (MODELVIEW_MATRIX * vec4(axis_local, 0.0)).xyz;
		if (length(a.xy) > 1e-4) {
			d = normalize(a.xy);
		}
	}
	vec2 r = vec2(-d.y, d.x);
	float u = VERTEX.x + 0.5;
	float v = 0.5 - VERTEX.y;
	float xo = (u - pivot.x) * size.x * (flip > 0.5 ? -1.0 : 1.0);
	float yo = (v - pivot.y) * size.y;
	vec3 pos = p + vec3(r * xo + d * yo, layer);
	POSITION = PROJECTION_MATRIX * vec4(pos, 1.0);
	UV = uv_rect.xy + vec2(u, v) * uv_rect.zw;
}

void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb;
	N64_COVERAGE_OBJECT;
}
