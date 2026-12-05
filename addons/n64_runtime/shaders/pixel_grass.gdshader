shader_type spatial;
render_mode specular_disabled, cull_disabled, depth_prepass_alpha, depth_draw_opaque;
// Pixel-art grass (PixelRoom): tuft sprites (tuft_sheet: `frames` cells side by side - blades,
// leafy clumps, sprigs; alpha the shape, grey the brightness against the ground, 0.5 = 1.0;
// sprigs (INSTANCE_CUSTOM.g) their own colour) multimeshed over a room's
// grass. Each quad is billboarded in the camera's plane at exactly one sprite texel per game
// pixel (n64_pixel_metres), its root snapped to the pixel grid - the sprite lands pixel for
// pixel. Shaded per quad, not per fragment: the ground's colour and light at the root (the
// grass image's texel there, the floor's baked sun and occlusion, the terrain normal kept in
// the instance basis). Sway: whole-pixel row shifts that step ~3 times a second, gusts from
// a noise field scrolling across the room. Same surface code as the ground: no outlines.
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"
#include "res://addons/n64_runtime/shaders/n64_pixel_snap.gdshaderinc"

global uniform float n64_water_clip;

uniform sampler2D tuft_sheet : filter_nearest, repeat_disable;
uniform int frames = 12;
uniform sampler2D ground_tex : source_color, filter_nearest, repeat_enable;
uniform vec3 ground_tint : source_color = vec3(1.0);
uniform vec3 top_tint = vec3(1.12, 1.1, 1.0);
uniform float texel = 0.0416667;
uniform vec4 wind = vec4(0.7, 0.4, 0.35, 2.0);  // x, z direction, gust scroll (m/s), sway (pixels at the top)
uniform float sway_fps = 12.0;
uniform float sink_px = 2.0;
// Where sprite texel columns fall against the game pixels (fractions of a pixel): half a
// pixel across puts each texel column on one block of the resolve - on the block lines, a
// 1-texel blade covered half of two blocks, lost both ties to the sky behind and broke into
// floating dots.
uniform vec2 snap_phase = vec2(0.5, 0.0);
uniform sampler2D room_light : filter_nearest, repeat_disable;
uniform sampler2D room_height : filter_nearest, repeat_disable;
uniform vec4 room_rect = vec4(0.0);
uniform vec3 sun = vec3(-0.5, 0.95, 0.42);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.94, 0.8);
uniform vec3 sky_tint : source_color = vec3(0.78, 0.86, 1.0);
uniform float sun_strength = 1.15;
uniform float ambient = 0.36;
global uniform sampler2D n64_mover_depth : filter_nearest, repeat_disable;
global uniform mat4 n64_mover_view;
global uniform vec4 n64_mover_info;
global uniform vec4 n64_pixel_night;  // (the night's dimming: sky x, direct y - PixelRoomView)
uniform float top_sky = 1.35;
uniform float brush_id = 7.0;
// The zone look (as pixel_surface: LevelData pixel_haze / pixel_harmony) - tufts past the play
// space fade into the haze with the ground they stand on.
uniform vec4 haze = vec4(0.0);
uniform vec3 haze_dir = vec3(0.0, 0.0, 1.0);
uniform vec3 haze_color = vec3(0.72, 0.8, 0.84);
uniform vec2 harmony = vec2(0.0, 1.0);
uniform vec3 harmony_shadow = vec3(1.0);
uniform vec3 harmony_light = vec3(1.0);
global uniform float n64_time;
global uniform float n64_pixel_flash;
global uniform float n64_pixel_metres;
global uniform vec4 n64_pixel_caster0;
global uniform vec4 n64_pixel_caster1;
global uniform vec4 n64_pixel_caster2;
global uniform vec4 n64_pixel_caster3;

varying flat vec3 root;
varying flat vec3 ground_n;
varying flat float frame;
varying flat float lift;
varying flat float own;      // 1: the sprite's own colour (sprigs, flowers), 0: the ground's
varying flat float sway_px;   // the top row's shift (pixels; rows below shift less)
varying flat float push;      // an actor's push (pixels, signed along the screen's x)
varying vec2 tex;             // sprite texel coords (x across, y up from the root)
varying flat vec3 right_w;    // the screen's right, in the world (metres per sprite texel)

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	ground_n = normalize(mat3(MODEL_MATRIX) * vec3(0.0, 1.0, 0.0));
	frame = INSTANCE_CUSTOM.a;
	lift = INSTANCE_CUSTOM.b;
	own = INSTANCE_CUSTOM.g;
	ivec2 sz = textureSize(tuft_sheet, 0);
	vec2 spr = vec2(float(sz.x) / float(frames), float(sz.y));
	float px = max(n64_pixel_metres, 0.01);
	// billboard: the root in view space, snapped to the pixel grid; the quad in the camera's
	// plane, one sprite texel per game pixel
	vec3 rv = n64_bend(VIEW_MATRIX * vec4(root, 1.0), VIEW_MATRIX, PROJECTION_MATRIX).xyz;
	rv.xy = (round(rv.xy / px - snap_phase) + snap_phase) * px;
	tex = vec2((UV.x - 0.5) * spr.x, UV.y * spr.y);
	// (pulled into the ground sink_px pixels: the sprite drawn that far down the screen, so
	// its bottom rows fall below the root - behind the nearer ground in front of it, or a
	// rim's top and side face - and the blades meet the surface with no flat base showing)
	vec3 v = rv + vec3(tex.x * px, (tex.y - sink_px) * px, 0.0);
	right_w = normalize(INV_VIEW_MATRIX[0].xyz) * px;
	// the quad's vertices straight into view space (MODELVIEW bypassed)
	POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
	// sway: stepped at sway_fps, gusts from scrolling noise, a little phase per tuft
	float t = floor(n64_time * sway_fps) / sway_fps;
	vec2 dir = normalize(wind.xy);
	float gust = vnoise(root.xz * 0.35 - dir * t * wind.z);
	float wave = sin(t * 2.1 + hash(root.xz) * 6.28);
	vec3 sdir = (VIEW_MATRIX * vec4(dir.x, 0.0, dir.y, 0.0)).xyz;
	sway_px = (gust * 1.2 + wave * 0.35) * wind.w * sign(sdir.x + 1e-4);
	push = 0.0;
	vec4 cs[4] = vec4[](n64_pixel_caster0, n64_pixel_caster1, n64_pixel_caster2, n64_pixel_caster3);
	for (int i = 0; i < 4; i++) {
		vec3 o = root - cs[i].xyz;
		float d = length(o.xz);
		if (cs[i].w > 0.0 && d < 0.7 && abs(o.y) < 0.6) {
			push += (VIEW_MATRIX * vec4(o.x, 0.0, o.z, 0.0)).x / max(d, 1e-3) * (0.7 - d) / 0.7 * 4.0;
		}
	}
}

// Underground's dissolve (LevelData.pixel_underground; set by PixelRoomView): x the cut height
// (level y), y how far gone (0..1) - above the cut a 4 x 4 ordered dither of game pixels drops
// that share.
uniform vec2 layer_cut = vec2(0.0);

bool layer_cut_gone(vec3 p, vec2 block) {
	if (layer_cut.y <= 0.0 || p.y <= layer_cut.x) {
		return false;
	}
	ivec2 q = ivec2(mod(block, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[q.x + q.y * 4]) + 0.5) / 16.0 < layer_cut.y;
}

void fragment() {
	if (INV_VIEW_MATRIX[1].y < 0.0 && root.y < n64_water_clip) {
		discard;
	}
	if (layer_cut_gone(root, floor(FRAGCOORD.xy / 2.0))) {
		discard;
	}
	ivec2 sz = textureSize(tuft_sheet, 0);
	int fw = sz.x / frames;
	float rowf = clamp(tex.y / float(sz.y), 0.0, 1.0);
	// rows shift by whole pixels: more towards the top
	float shift = round((sway_px + push) * rowf * rowf);
	int x = int(floor(tex.x + float(fw) * 0.5 - shift));
	int y = sz.y - 1 - int(floor(tex.y));
	if (x < 0 || x >= fw || y < 0 || y >= sz.y) {
		discard;
	}
	vec4 s = texelFetch(tuft_sheet, ivec2(int(frame) * fw + x, y), 0);
	if (s.a < 0.5) {
		discard;
	}
	// contained in the surface: this column's base (where it stands, across the screen from
	// the root) must be on the same surface - past the geometry's left / right edge, no grass
	if (room_rect.z > 0.0) {
		vec3 base = root + right_w * (floor(tex.x) + 0.5);
		vec2 buv = (base.xz - room_rect.xy) / room_rect.zw;
		vec4 bh = texture(room_height, buv);
		if (buv.x < 0.0 || buv.y < 0.0 || buv.x > 1.0 || buv.y > 1.0
				|| (abs(bh.g - root.y) > 0.12 && abs(bh.r - root.y) > 0.12)) {
			discard;
		}
	}
	// per quad: the ground at the root
	vec2 tx = floor(root.xz / texel + 0.013);
	ivec2 gs = textureSize(ground_tex, 0);
	vec3 col = texelFetch(ground_tex, ivec2(int(mod(tx.x, float(gs.x))), int(mod(-tx.y - 1.0, float(gs.y)))), 0).rgb * ground_tint;
	col *= mix(vec3(1.0), top_tint, lift);
	col *= s.r * 2.0;
	if (own > 0.5) {
		col = pow(s.rgb, vec3(2.2));  // (sprigs: their own pale colours, sRGB in the sheet)
	}
	float sh = 1.0;
	float ao = 1.0;
	if (room_rect.z > 0.0) {
		vec2 ruv = (root.xz - room_rect.xy) / room_rect.zw;
		if (ruv.x >= 0.0 && ruv.y >= 0.0 && ruv.x <= 1.0 && ruv.y <= 1.0) {
			// (the level the root stands on: the floor, or the top over an overhang - a roof)
			vec4 lm = texture(room_light, ruv);
			vec4 hm = texture(room_height, ruv);
			vec2 l = abs(hm.g - root.y) <= abs(hm.r - root.y) ? lm.rg : lm.ba;
			sh = l.r;
			ao = mix(l.g, 1.0, 0.35);
		}
	}
	vec3 sd = normalize(sun);
	vec4 cs[4] = vec4[](n64_pixel_caster0, n64_pixel_caster1, n64_pixel_caster2, n64_pixel_caster3);
	vec2 away = -sd.xz / max(sd.y, 0.3);
	for (int i = 0; i < 4; i++) {
		if (cs[i].w <= 0.0 || abs(root.y - cs[i].y) > 0.6) {
			continue;
		}
		vec2 o = root.xz - (cs[i].xz + away * cs[i].w * 0.35);
		sh = min(sh, mix(0.12, 1.0, smoothstep(0.72, 0.95, length(o / vec2(cs[i].w * 1.15, cs[i].w)))));
	}
	float ndl = max(dot(ground_n, sd), 0.0);
	float sky = ambient * (ground_n.y > 0.7 ? top_sky : 1.0) * ao + n64_pixel_flash * 0.55;
	vec3 direct = sun_tint * sun_strength * (1.0 - ambient) * ndl * sh * mix(1.0, ao, 0.35);
	if (n64_mover_info.z > 0.5) {
		// (a moving thing's shadow (MoverShadow), as the ground under the tuft takes it - read at
		// the root, so a blade is in it or out of it whole)
		vec3 mv = (n64_mover_view * vec4(root + vec3(0.0, 0.05, 0.0), 1.0)).xyz;
		vec2 muv = mv.xy / n64_mover_info.x + 0.5;
		muv.y = 1.0 - muv.y;
		if (all(greaterThan(muv, vec2(0.0))) && all(lessThan(muv, vec2(1.0))) && texture(n64_mover_depth, muv).r < -mv.z - n64_mover_info.w) {
			direct = vec3(0.0);
		}
	}
	sky *= n64_pixel_night.x;  // (the night, as the room's surfaces)
	direct *= n64_pixel_night.y;
	ALBEDO = vec3(0.0);
	if (own > 0.5) {
		// (a sprite's own colours - straw, flowers - in shadow: deeper and more saturated, not
		// greyed by the blue sky - pale straw times sky light came out a cold grey patch)
		vec3 lit = col * (sky * mix(sky_tint, vec3(1.0), 0.7) + direct);
		float shade = 1.0 - clamp(direct.g / max(sun_strength * (1.0 - ambient), 1e-3), 0.0, 1.0);
		float y = dot(lit, vec3(0.2126, 0.7152, 0.0722));
		EMISSION = max(mix(vec3(y), lit, 1.0 + 0.8 * shade), vec3(0.0));
	} else {
		EMISSION = col * (sky * sky_tint + direct);
	}
	vec3 c = EMISSION;
	if (harmony.x > 0.0) {
		float lum = dot(c, vec3(0.299, 0.587, 0.114));
		vec3 fam = mix(harmony_shadow, harmony_light, smoothstep(0.08, 0.6, lum));
		c = mix(c, c * fam, harmony.x);
		c = mix(vec3(lum), c, harmony.y);
	}
	if (haze.z > 0.0) {
		float past = dot(root, haze_dir) - haze.w;
		float f = clamp((past - haze.x) / max(haze.y - haze.x, 0.01), 0.0, 1.0) * haze.z;
		float lum2 = dot(c, vec3(0.299, 0.587, 0.114));
		vec3 air = haze_color * (sky_tint * 0.6 + sun_tint * 0.4) * n64_pixel_night.x;  // (as the ground's haze: darker at night)
		c = mix(mix(c, vec3(lum2), f * 0.5), air, f);
	}
	EMISSION = c;
#if defined(M3D3_COVERAGE) && CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	N64_TAG(N64_TRI, 1.0, 56.0);  // (GRASS_CODE in the pixel stage: no edges)
#endif
}
