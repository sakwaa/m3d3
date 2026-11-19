shader_type spatial;
render_mode specular_disabled, cull_disabled;
// Pixel-art grass (PixelRoom): tuft cards scattered over a room's grass (a few hundred a
// room), each turned to face the camera round its own upright axis and cut into a clump of
// tapered blades of varied height (INSTANCE_CUSTOM.a: blades in the tuft). A blade is coloured
// and lit as the ground at its root (the room's grass image there, the up-facing light, the
// floor's baked sun and ambient occlusion), lighter towards the tip - so the grass grows out
// of the ground's own colours instead of sitting on it. Wind sways the tips in whole
// pattern texels (crisp single-pixel steps, no smear). Same surface code as the ground: no
// outlines between blades.
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

uniform sampler2D ground_tex : source_color, filter_nearest, repeat_enable;
uniform vec3 ground_tint : source_color = vec3(1.0);
uniform vec3 top_tint = vec3(1.12, 1.1, 1.0);  // (capped tops' lift: matches pixel_surface)
uniform float texel = 0.0416667;
uniform float tip_light = 0.45;
uniform vec4 wind = vec4(0.7, 0.4, 1.6, 0.12);  // x, z direction, speed, sway (metres at the tip)
uniform sampler2D room_light : filter_nearest, repeat_disable;
uniform vec4 room_rect = vec4(0.0);
uniform vec3 sun = vec3(-0.5, 0.95, 0.42);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.94, 0.8);
uniform vec3 sky_tint : source_color = vec3(0.78, 0.86, 1.0);
uniform float sun_strength = 1.15;
uniform float ambient = 0.36;
uniform float top_sky = 1.35;
uniform float brush_id = 7.0;
global uniform float n64_time;
// Actor shadows (as on the floors) and bending: grass round an actor's feet leans away.
global uniform vec4 n64_pixel_caster0;
global uniform vec4 n64_pixel_caster1;
global uniform vec4 n64_pixel_caster2;
global uniform vec4 n64_pixel_caster3;

varying vec3 root;      // the blade's root (world)
varying float along;    // 0 root .. 1 tip
varying float across;   // -1 .. 1 across the blade
varying float lift;     // 1 on a capped top, else 0 (INSTANCE_CUSTOM.b)
varying float blades;   // blades in the tuft
varying float seed;

void vertex() {
	root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	along = UV.y;
	across = UV.x * 2.0 - 1.0;
	lift = INSTANCE_CUSTOM.b;
	blades = max(INSTANCE_CUSTOM.a, 1.0);
	seed = fract(sin(dot(root.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float h = INSTANCE_CUSTOM.r;   // height (m)
	float w = INSTANCE_CUSTOM.g;   // width (m)
	// face the camera round the upright: the card's x along the camera's right (flattened)
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 p = root + right * (across * w * 0.5) + vec3(0.0, along * h, 0.0);
	// wind: a slow travelling wave; actors push blades away from their feet; the tip's
	// offset snapped to whole texels
	float ph = dot(root.xz, vec2(0.9, 0.6)) * 1.3 - n64_time * wind.z;
	vec2 sway = normalize(wind.xy) * (sin(ph) * 0.6 + sin(ph * 2.3 + 1.7) * 0.4) * wind.w;
	vec4 cs[4] = vec4[](n64_pixel_caster0, n64_pixel_caster1, n64_pixel_caster2, n64_pixel_caster3);
	for (int i = 0; i < 4; i++) {
		vec2 o = root.xz - cs[i].xz;
		float d = length(o);
		if (cs[i].w > 0.0 && d < 0.6 && abs(root.y - cs[i].y) < 0.6) {
			sway += o / max(d, 1e-3) * (0.6 - d) * 0.35;
		}
	}
	sway = round(sway * along * along / texel) * texel;
	p.xz += sway;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
	NORMAL = (inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	// the tuft: `blades` tapered blades side by side, each its own height (the outer ones
	// shorter), leaning a little outward
	float u = (across * 0.5 + 0.5) * blades;
	float bi = floor(u);
	float r = fract(sin((bi + 1.0) * 91.3 + seed * 47.0) * 4375.85);
	float centre = 1.0 - abs(bi + 0.5 - blades * 0.5) / (blades * 0.5);
	float bh = mix(0.55, 1.0, r) * mix(0.7, 1.0, centre);
	if (along > bh) {
		discard;
	}
	float lean = (bi + 0.5 - blades * 0.5) / blades * 0.6 * (along / bh);
	float x = fract(u) - 0.5 - lean;
	if (abs(x) > 0.5 * (1.0 - along / bh)) {
		discard;
	}
	// the ground's colour at the root (the same texel the floor shows there)
	vec2 tx = floor(root.xz / texel + 0.013);
	ivec2 sz = textureSize(ground_tex, 0);
	vec3 col = texelFetch(ground_tex, ivec2(int(mod(tx.x, float(sz.x))), int(mod(-tx.y - 1.0, float(sz.y)))), 0).rgb * ground_tint;
	col *= mix(vec3(1.0), top_tint, lift);
	col *= 1.0 + tip_light * along * along * (0.6 + 0.8 * r);
	// the floor's light at the root (baked), as the floor itself is lit
	float sh = 1.0;
	float ao = 1.0;
	if (room_rect.z > 0.0) {
		vec2 ruv = (root.xz - room_rect.xy) / room_rect.zw;
		if (ruv.x >= 0.0 && ruv.y >= 0.0 && ruv.x <= 1.0 && ruv.y <= 1.0) {
			vec2 l = texture(room_light, ruv).rg;
			sh = l.r;
			ao = mix(l.g, 1.0, along * 0.6);  // (tips stand out of the occlusion)
		}
	}
	vec4 cs[4] = vec4[](n64_pixel_caster0, n64_pixel_caster1, n64_pixel_caster2, n64_pixel_caster3);
	vec3 sd = normalize(sun);
	vec2 away = -sd.xz / max(sd.y, 0.3);
	for (int i = 0; i < 4; i++) {
		if (cs[i].w <= 0.0 || abs(root.y - cs[i].y) > 0.6) {
			continue;
		}
		vec2 o = root.xz - (cs[i].xz + away * cs[i].w * 0.6);
		sh = min(sh, mix(0.15, 1.0, smoothstep(0.55, 1.0, length(o / vec2(cs[i].w * 1.15, cs[i].w)))));
	}
	float sky = ambient * top_sky * ao;
	vec3 direct = sun_tint * sun_strength * (1.0 - ambient) * max(sd.y, 0.0) * sh * mix(1.0, ao, 0.35);
	ALBEDO = vec3(0.0);
	EMISSION = col * (sky * sky_tint + direct);
	N64_COVERAGE_BRUSH(brush_id);
}
