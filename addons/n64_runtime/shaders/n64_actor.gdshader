shader_type spatial;
render_mode diffuse_lambert, specular_disabled, vertex_lighting;
// Characters / actors: lit by the scene's lights, flat colour (x optional texture), N64
// per-vertex fog. Writes stencil 1 so ProjectedShadow never darkens the actor itself.
stencil_mode write, compare_always, 1;
#include "res://addons/n64_runtime/shaders/n64_pixel_snap.gdshaderinc"
#include "res://addons/n64_runtime/shaders/n64_sampling.gdshaderinc"
#include "res://addons/n64_runtime/shaders/n64_shine.gdshaderinc"
// Coverage code: object_id (stable ID: counted / outlined by N64VideoOut), 127 while faded.
// `glow_part`: a glowing part (pixel-art eyes) - unlit, the pixel stage's GLOW_CODE (58).
// `detail_part`: a detail decal drawn at the full render size in pixel art (N64_DETAIL_CODE 125).
#define N64_OBJECT_CODE (glow_part ? 58.0 : (detail_part && fade >= 0.999 ? 125.0 : n64_object_code_id(MODEL_MATRIX, object_id, fade)))
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform bool glow_part = false;
// (a detail decal - the wanderer's back emblem: kept at the full render size by the pixel stage,
// its samples toned as the block they sit in, instead of averaged into one pixel-art block)
uniform bool detail_part = false;
// (a decal: the texture's clear texels cut out - the wanderer's back emblem)
uniform bool alpha_cut = false;
instance uniform vec4 n64_snap_anchor = vec4(0.0);
// Flat albedo_color, no texture lookup (generated parts: pixel eyes, hair).
uniform bool untextured = false;
uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
// Modelled characters: vertex colour tints (rgb); an overlay texture shows through the
// painted mask (colour alpha).
uniform bool use_vertex_color = false;
uniform sampler2D overlay_texture : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform bool has_overlay = false;
// Texture tile wrap per axis (the RDP's): 0 wrap, 1 mirror, 2 clamp.
uniform int wrap_s : hint_enum("Wrap", "Mirror", "Clamp") = 0;
uniform int wrap_t : hint_enum("Wrap", "Mirror", "Clamp") = 0;
// Palette texture (N64PaletteTexture): albedo_texture holds the indices, palette_lut the
// palettes; each instance picks its row (palette swaps).
uniform bool use_palette = false;
uniform sampler2D palette_lut : source_color, filter_nearest, repeat_disable, hint_default_white;
instance uniform int palette_row = 0;
// Lens of Truth (LensOfTruth sets these per instance): lens = screen centre (0..1),
// radius (share of screen height), strength (0 off). lens_mode 1: hidden, shown only inside
// the lens; 2: false (a fake wall), gone inside it. Faded by the RDP's dither: no sorting.
instance uniform vec4 lens = vec4(0.5, 0.5, 0.0, 0.0);
instance uniform int lens_mode = 0;
// Threshold dissolve (the RDP's alpha compare against a moving threshold, G_AC_THRESHOLD):
// `dissolve` 0 whole .. 1 gone, pixels dropped where the noise texture is under it, a glowing
// rim (dissolve_color) just ahead of the cut. Per instance (Actor.dissolve).
instance uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve_scale = 3.0;
uniform vec4 dissolve_color : source_color = vec4(1.0, 0.55, 0.15, 1.0);
uniform float dissolve_rim = 0.06;
// Fog by primitive (G_RM_FOG_PRIM_A): one fog amount for the whole object (0..1; < 0 = the
// usual per-vertex fog) - silhouettes, things fading into the distance in a cutscene.
instance uniform float prim_fog = -1.0;
// Dithered fade (G_AC_DITHER): 1 solid .. 0 gone, pixels dropped by the magic square (or
// per-frame noise), per instance (Actor.fade). No sorting, keeps depth and coverage.
// Stable object ID for the video output (1..62; 0 = hashed from position).
instance uniform int object_id = 0;
// (pixel-art eyes: one mesh for the pair, its origin the face's middle between them; this is
// the right eye's offset from it, in the mesh's own space - PixelRoomView._add_face. Zero: not
// placed on screen)
instance uniform vec3 eye_half = vec3(0.0);
instance uniform float fade : hint_range(0.0, 1.0) = 1.0;
// Pixel-art rooms: the light's steps (3: light, mid, shade and a rim; 2: lit and shade, no
// rim - flat colour blocks).
instance uniform float pixel_tones = 3.0;
// In a pixel-art room: how far the light's direction is the sprite artist's fixed key (key_dir,
// in view space - from the screen's upper left) rather than the room's sun. 0 = the sun.
uniform float key_view = 0.0;
uniform vec3 key_dir = vec3(-0.55, 0.55, 0.6);
uniform bool fade_noise = false;
varying N64_SHADE vec2 n64_fogv;
varying N64_SHADE vec3 n64_fog_tintv;

// Readability (DynamicSky sets both by the sun's height): `lift` = a share of the actor's own
// colour added back (rgb tint, a amount), so it never sinks below the baked level round it at
// night; `rim` = a sky-coloured edge on the silhouette (rgb, a strength), tinted by the
// actor's colour so it reads as light, not a glow.
global uniform vec4 n64_actor_lift;
global uniform vec4 n64_actor_rim;
// Pixel-art rooms (PixelRoom): the room's baked floor light (r: sun 1 lit .. 0 shadowed)
// over n64_pixel_room_rect (world x, z, width, depth; width 0 = none) - an actor standing
// in a shadow darkens with it (no engine shadow reaches pixel-room floors).
global uniform sampler2D n64_pixel_room_light : filter_linear, repeat_disable;
global uniform sampler2D n64_pixel_room_height : filter_nearest, repeat_disable;
global uniform vec4 n64_pixel_room_rect;
global uniform vec3 n64_pixel_sun;
// Underground (PixelRoomView): how far the room over the cut has dissolved - the sun and sky
// fade to the cave's dim fill - and the 4 lamps nearest the player (xyz, w radius; colour rgb,
// a strength), as the underground's surfaces are lit.
global uniform float n64_actor_under;
global uniform vec4 n64_actor_lamp0;
global uniform vec4 n64_actor_lamp1;
global uniform vec4 n64_actor_lamp2;
global uniform vec4 n64_actor_lamp3;
global uniform vec4 n64_actor_lamp_col0;
global uniform vec4 n64_actor_lamp_col1;
global uniform vec4 n64_actor_lamp_col2;
global uniform vec4 n64_actor_lamp_col3;
global uniform float n64_pixel_flash;
// The pixel-art camera's game pixel (metres; CameraDirector, 0 when it's off).
global uniform float n64_pixel_metres;

// (the mover shadow's sun view - MoverShadow: the figure this much fatter (m), so thin legs
// still cast a shadow wide enough to keep a pixel on the ground)
const float SHADOW_GROW = 0.025;
global uniform mat4 n64_mover_view;

void vertex() {
	VERTEX = n64_reflect_flatten(VERTEX, MODEL_MATRIX, CAMERA_POSITION_WORLD);
	n64_fogv = n64_fog_vertex((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	n64_fog_tintv = n64_fog_tint_vertex((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	n64_shine_v = n64_shine_vertex((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz, (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, VIEW_MATRIX);
	N64_SNAP_MODEL;
	// (the mover shadow's sun camera: its view is n64_mover_view)
	bool sun_view = n64_pixel_room_rect.z > 0.0 && all(lessThan(abs(VIEW_MATRIX[3].xyz - n64_mover_view[3].xyz), vec3(1e-3)));
	if (sun_view && !glow_part) {
		VERTEX += NORMAL * SHADOW_GROW;
	}
	// (not in the mover sun's shadow pass: the snap and the bend are the game camera's)
	if (n64_pixel_room_rect.z > 0.0 && n64_pixel_metres > 0.0 && PROJECTION_MATRIX[3][3] == 1.0 && !IN_SHADOW_PASS && !sun_view) {
		// In a pixel-art room (orthographic): every vertex on the game-pixel grid across the
		// view - the figure moves and breathes in whole pixels, as a sprite does, instead of
		// its edges crossing pixels by fractions (edge pixels flickering on and off). The camera
		// sits on the same grid. (Not the eye dots: smaller than a pixel, they'd collapse - they
		// take the figure's whole-pixel step only, a little toward the camera so the hood's
		// rounded rim can't cover them.)
		// Rigid: each vertex rounded from the actor's anchor (its interpolated origin, this
		// frame), the anchor rounded once - the figure keeps its shape and steps whole as one,
		// not edge by edge as its place crosses pixels by fractions (a wobbling silhouette).
		vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		vec3 av3 = n64_anchor_view(n64_snap_anchor, MODEL_MATRIX[3].xyz, VIEW_MATRIX);
		// (the horizon bend: the whole figure moved by the bend at its anchor - rigid)
		vec3 bshift = n64_bend(vec4(av3, 1.0), VIEW_MATRIX, PROJECTION_MATRIX).xyz - av3;
		vp.xyz += bshift;
		vec2 av = av3.xy + bshift.xy;
		vec2 step_whole = round(av / n64_pixel_metres) * n64_pixel_metres;
		// (rounded vertex by vertex, a part under a pixel wide has both sides on one grid line
		// and vanishes - characters are built no thinner than a game pixel, view height /
		// target lines: char_styles' wanderer legs)
		if (glow_part) {
			vp.xy += step_whole - av;
			vp.z += 0.06;
			if (eye_half != vec3(0.0)) {
				// The eyes placed on screen, sprite-style: each exactly one game pixel on the grid,
				// one pixel each side of the face's middle (a pixel's gap between them) - never
				// merged into one as the head turns and bobs. Turned side-on (the pair under
				// most of a pixel apart across the view) only the nearer eye, at the middle.
				vec2 sh = bshift.xy + step_whole - av;
				// (which eye this vertex is: its side of the middle along the pair's axis)
				vec3 side_off = eye_half * sign(dot(VERTEX, eye_half) + 1e-6);
				vec3 e = (MODELVIEW_MATRIX * vec4(side_off, 1.0)).xyz + vec3(sh, 0.0);
				vec3 m = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz + vec3(sh, 0.0);
				float pm = n64_pixel_metres;
				vec2 mc = round(m.xy / pm) * pm;
				float across = abs(e.x - m.x) * 2.0;
				vec2 at = vec2(mc.x + sign(e.x - m.x) * pm, mc.y);
				if (across < pm * 0.75) {
					at = mc;
					if (e.z < m.z) {
						at = vec2(1e6);  // (the far eye, side-on: hidden)
					}
				}
				vp.xy = at + sign(vp.xy - e.xy + 1e-6) * pm * 0.5;
			}
		} else {
			vp.xy = round((vp.xy - av) / n64_pixel_metres) * n64_pixel_metres + step_whole;
		}
		POSITION = PROJECTION_MATRIX * vp;
	}
}

void fragment() {
	float dis_glow = 0.0;
	if (dissolve > 0.0) {
		float nz = n64_value_noise(UV * dissolve_scale * 4.0) * 0.65 + n64_value_noise(UV * dissolve_scale * 11.0) * 0.35;
		if (nz < dissolve * 1.02) {
			discard;
		}
		dis_glow = 1.0 - smoothstep(dissolve, dissolve + dissolve_rim, nz);
	}
	if (lens_mode > 0) {
		vec2 sp = (FRAGCOORD.xy / VIEWPORT_SIZE - lens.xy) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
		float inside = (1.0 - smoothstep(lens.z * 0.85, lens.z, length(sp))) * lens.w;
		float show = lens_mode == 1 ? inside : 1.0 - inside;
		if (!n64_alpha_dither(show, FRAGCOORD.xy, false, n64_time)) {
			discard;
		}
	}
	if (!n64_alpha_dither(fade, FRAGCOORD.xy, fade_noise, n64_time)) {
		discard;
	}
	ivec2 wrap = ivec2(wrap_s, wrap_t);
	vec3 albedo = albedo_color.rgb * (use_palette ? n64_texture_ci(albedo_texture, palette_lut, UV, palette_row, wrap)
		: n64_texture_wrap(albedo_texture, UV, wrap)).rgb;
	if (has_overlay) {
		albedo = mix(albedo, n64_texture_wrap(overlay_texture, UV, wrap).rgb, COLOR.a);
	}
	if (alpha_cut) {
		// (a decal at pixel-art size: the full-size image, unfiltered - the filtered mips
		// averaged its pale strokes with the clear texels into a dark blot)
		vec4 dt = textureLod(albedo_texture, UV, 0.0);
		if (dt.a < 0.5) {
			discard;
		}
		albedo = albedo_color.rgb * dt.rgb;
	}
	if (untextured) {
		// (no texture to sample: a tiny part - a pixel eye, a hair cap's rim - snapped near-flat
		// at some angles has huge UV derivatives, and the filtered lookup came back black)
		albedo = albedo_color.rgb;
	}
	if (use_vertex_color) {
		albedo *= COLOR.rgb;
	}
	EMISSION = n64_shine(albedo, n64_shine_frag(n64_shine_v, VERTEX, VIEW_MATRIX));
	float edge = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	EMISSION += albedo * (n64_actor_lift.rgb * n64_actor_lift.a + n64_actor_rim.rgb * n64_actor_rim.a * edge * edge * edge);
	ALBEDO = albedo;
	if (n64_pixel_room_rect.z > 0.0) {
		// In a pixel-art room: lit as the room is - its sun (n64_pixel_sun), warm sun / cool
		// sky - in three steps per material (light, mid, shade: hand-pixelled ramps), a light
		// rim on the upward edges in sun, the room's shadow from the floor under each part,
		// darker near the feet. No engine light, no night lift / rim glow (they washed it out).
		vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(normalize(NORMAL), 0.0)).xyz);
		vec2 ruv = (wpos.xz - n64_pixel_room_rect.xy) / n64_pixel_room_rect.zw;
		float lit = 1.0;
		float floor_y = wpos.y - 10.0;
		if (ruv.x > 0.0 && ruv.y > 0.0 && ruv.x < 1.0 && ruv.y < 1.0) {
			// (the level under this part: the floor, or a top over an overhang - a roof)
			vec4 hm = texture(n64_pixel_room_height, ruv);
			vec4 lm = texture(n64_pixel_room_light, ruv);
			bool on_top = abs(hm.r - wpos.y) < abs(hm.g - wpos.y) && wpos.y > hm.b;
			lit = on_top ? lm.b : lm.r;
			floor_y = on_top ? hm.r : hm.g;
		}
		vec3 sd = normalize(mix(normalize(n64_pixel_sun), normalize((INV_VIEW_MATRIX * vec4(key_dir, 0.0)).xyz), key_view));
		float ndl = max(dot(wn, sd), 0.0) * lit;
		float tone = ndl > 0.5 ? 1.0 : (ndl > 0.18 ? 0.62 : 0.34);
		float rim = (wn.y > 0.55 && lit > 0.6) ? 0.14 : 0.0;
		if (pixel_tones < 2.5) {
			tone = ndl > 0.25 ? 1.0 : 0.5;
			rim = 0.0;
		}
		float contact = mix(0.72, 1.0, smoothstep(0.0, 0.28, wpos.y - floor_y));
		// (with the sprite key: less sky fill, more key - its tones spread as a sprite's ramp)
		vec3 light = vec3(0.78, 0.86, 1.0) * (mix(0.36 * 1.15, 0.2, key_view) + n64_pixel_flash * 0.55) + vec3(1.0, 0.94, 0.8) * mix(1.15 * 0.64, 1.0, key_view) * tone;
		{
			// the street lamps at night, outdoors (their colours' strength is how lit they are
			// tonight - PixelRoomView): warm light on the parts facing them, in the sun's three
			// tone steps, so a figure under a lamp lights up as the ground round it does
			vec4 olp[4] = vec4[](n64_actor_lamp0, n64_actor_lamp1, n64_actor_lamp2, n64_actor_lamp3);
			vec4 olc[4] = vec4[](n64_actor_lamp_col0, n64_actor_lamp_col1, n64_actor_lamp_col2, n64_actor_lamp_col3);
			vec3 warm = vec3(0.0);
			for (int i = 0; i < 4; i++) {
				if (olp[i].w <= 0.0 || olc[i].a <= 0.0) {
					continue;
				}
				vec3 to = olp[i].xyz - wpos;
				float d = length(to);
				// (lit as far inside the lamp's pool as the figure stands - the same circle the
				// ground's lit in (n64_rain_pass: ~2 m round the post) - not by distance to the
				// head: in front of the pool the figure stays dark, in it the figure's lit with it)
				float hd = length(to.xz);
				float poolk = 1.0 - smoothstep(0.6, 2.0, hd);
				if (poolk <= 0.0 || to.y < -0.2) {
					continue;
				}
				// (a base warmth all round - it's standing in light - more on what faces the lamp,
				// in the sun's tone steps; a lone lit stripe down a rounded cloak read wrong)
				// (the SAME terms as pixel_surface light() on upright faces - change both together:
				// side-on direction counts most (a lit side, a dark side), faces looking straight at
				// the lamp catch a hot highlight)
				float f = dot(wn, normalize(vec3(to.x, to.y * 0.35, to.z)));
				float lt = f > 0.5 ? 1.0 : (f > 0.15 ? 0.55 : 0.1);
				float hot = f > 0.8 ? 0.7 : 0.0;
				// (right under the head - a post, a figure beneath it - the light scatters onto
				// every side: near full)
				float under = 1.0 - smoothstep(0.5, 0.9, hd);
				lt = max(lt, under);
				hot = max(hot, 0.5 * under);
				warm += olc[i].rgb * olc[i].a * poolk * (lt + hot) * 1.6;
			}
			light += warm * (1.0 - n64_actor_under);
		}
		if (n64_actor_under > 0.0) {
			// underground: no sun, a dim cool fill (the underground's surfaces' sky), and the
			// lamps - each falling off smoothly, the part's facing in the same three steps as
			// the sun's tone, so the figure keeps its sprite ramp under a lamp
			vec3 cave = vec3(0.58, 0.62, 0.76) * 0.36 * 0.75;
			vec4 lp[4] = vec4[](n64_actor_lamp0, n64_actor_lamp1, n64_actor_lamp2, n64_actor_lamp3);
			vec4 lc[4] = vec4[](n64_actor_lamp_col0, n64_actor_lamp_col1, n64_actor_lamp_col2, n64_actor_lamp_col3);
			for (int i = 0; i < 4; i++) {
				if (lp[i].w <= 0.0) {
					continue;
				}
				vec3 to = lp[i].xyz - wpos;
				float d = length(to);
				if (d >= lp[i].w) {
					continue;
				}
				float fall = 1.0 - d / lp[i].w;
				float f = max(dot(wn, to / max(d, 1e-3)), 0.0);
				float lt = f > 0.5 ? 1.0 : (f > 0.18 ? 0.62 : 0.34);
				if (pixel_tones < 2.5) {
					lt = f > 0.25 ? 1.0 : 0.5;
				}
				cave += lc[i].rgb * lc[i].a * fall * fall * lt * 0.8;
			}
			light = mix(light, cave, n64_actor_under);
		}
		ALBEDO = vec3(0.0);
		EMISSION = albedo * light * contact * (1.0 + rim);
	}
	if (glow_part) {
		ALBEDO = vec3(0.0);
		EMISSION = albedo;
	}
	FOG = n64_fog_out(n64_fogv, n64_fog_tintv, VERTEX, INV_VIEW_MATRIX);
	if (prim_fog >= 0.0) {
		FOG = vec4(n64_fog_color.rgb, clamp(prim_fog, 0.0, 1.0));
	}
	if (n64_pixel_room_rect.z > 0.0) {
		// (pixel rooms: no distance fog, as the room's own surfaces (pixel_surface) - the ortho
		// camera stands back by the view height, so at 22.5 m everyone sat deep in the fog: the
		// wanderer's red cloak came out lavender)
		FOG.a = 0.0;
	}
	EMISSION += dissolve_color.rgb * dis_glow * 2.0;
	N64_FOG_GAMMA;
	N64_COVERAGE_OBJECT;
}
