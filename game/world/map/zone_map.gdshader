// ZoneMap's mesh as MapView draws it: vertex colours (flat shading baked by ZoneMapBuilder),
// shown where the reveal grid (R explored, G charted) says - explored in colour, charted only as
// a faint drawn map (paper and ink) - with an ordered-dither edge as the grid fades in.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform sampler2D reveal : filter_linear, repeat_disable;
uniform vec4 grid = vec4(0.0, 0.0, 0.01, 0.01);  // origin x, z; 1 / grid width, depth (metres)
uniform vec3 paper = vec3(0.5, 0.45, 0.36);
uniform vec3 ink = vec3(0.2, 0.17, 0.14);
uniform float charted_alpha = 1.0;
uniform float cut_y = 100000.0;  // nothing drawn above this (the map screen's floor slice)
uniform float pixel = 1.0;  // dither cell in screen pixels

varying vec3 wpos;

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(floor(p / pixel), 4.0));
	int i = q.x + q.y * 4;
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i]) + 0.5) / 16.0;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (wpos.y > cut_y) discard;
	vec2 uv = (wpos.xz - grid.xy) * grid.zw;
	vec2 r = texture(reveal, uv).rg;
	float t = bayer4(FRAGCOORD.xy);
	// Soften the grid's square cells into a rounded, dithered edge.
	float e = smoothstep(0.15, 0.85, r.r);
	float c = smoothstep(0.15, 0.85, r.g) * charted_alpha;
	if (max(e, c) <= t) discard;
	vec3 col = COLOR.rgb;
	if (e <= t) {
		float l = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(ink, paper, smoothstep(0.12, 0.6, l));
	}
	ALBEDO = pow(col, vec3(2.2));
}
