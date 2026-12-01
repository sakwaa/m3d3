shader_type spatial;
render_mode specular_disabled, cull_disabled;
// Pixel-art water (PixelRoom, PixelSurface.water): the top face of a water brush. Its colour
// under the room's light (shadows fall on it), over a reflection: the room drawn by a
// camera mirrored across the water plane (exact for the orthographic camera - actors, grass,
// anything moving reflect too), each game pixel projecting its own point into that picture.
// The reflection wobbles in whole-pixel row shifts at 24 fps; white dashes glint and drift;
// foam lines ring whatever stands in the water; rain sets ripple rings going.
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"
#include "res://addons/n64_runtime/shaders/n64_pixel_snap.gdshaderinc"

void vertex() {
	// (written on every path: a shader that writes POSITION anywhere draws nothing where it
	// doesn't; the shift is zero without the perspective pixel camera)
	vec4 bent = n64_bend(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), VIEW_MATRIX, PROJECTION_MATRIX);
	POSITION = PROJECTION_MATRIX * (n64_layers_on() ? n64_layer_pos(bent, (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, VIEW_MATRIX)
		: n64_part_snap(bent, (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz));
}

uniform vec3 water_color : source_color = vec3(0.36, 0.68, 0.72);
uniform vec3 deep_color : source_color = vec3(0.2, 0.46, 0.56);
uniform vec3 reflect_tint : source_color = vec3(0.62, 0.8, 0.86);
uniform float reflect_strength = 0.88;
uniform sampler2D reflection : filter_nearest, repeat_disable;
uniform mat4 refl_view_proj = mat4(1.0);
uniform bool has_reflection = false;
uniform float texel = 0.0416667;
uniform float resolve = 2.0;
uniform float water_y = 0.0;
uniform float fps = 24.0;
uniform float wobble = 1.0;      // pixels
uniform float glints = 1.0;
uniform sampler2D room_height : filter_nearest, repeat_disable;
uniform sampler2D room_light : filter_nearest, repeat_disable;
uniform vec4 room_rect = vec4(0.0);
uniform vec3 sun = vec3(-0.5, 0.95, 0.42);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.94, 0.8);
uniform vec3 sky_tint : source_color = vec3(0.78, 0.86, 1.0);
uniform float ambient = 0.36;
uniform float brush_id = 5.0;
global uniform float n64_time;
global uniform float n64_pixel_flash;
uniform float rain = 0.0;      // the weather's rain amount (PixelRoom sets it)
// Probe mode (perspective, the screen layer picking water texel by texel): everything worked
// out at this fragment's world texel's centre - every render pixel of a texel the same colour,
// fixed to the world - and the screen layer shows each window pixel the texel under it.
// (PixelRoomView sets it from RenderScale.osrc_persp.)
uniform bool texel_pick = false;
global uniform float n64_pixel_metres;
// Actors (PixelRoom's casters: feet x, y, z, radius) standing in the water get a foam ring
// round their legs that breathes at 12 fps.
global uniform vec4 n64_pixel_caster0;
global uniform vec4 n64_pixel_caster1;
global uniform vec4 n64_pixel_caster2;
global uniform vec4 n64_pixel_caster3;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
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
	// this game pixel's centre on the water plane
	vec2 blk = floor(FRAGCOORD.xy / resolve);
	vec2 d = (blk + 0.5) * resolve - FRAGCOORD.xy;
	vec3 vc = VERTEX + dFdx(VERTEX) * d.x + dFdy(VERTEX) * d.y;
	vec3 wp = (INV_VIEW_MATRIX * vec4(vc, 1.0)).xyz;
	if (layer_cut_gone(wp, blk)) {
		discard;
	}
	vec2 tx = floor(wp.xz / texel + 0.013);
	if (texel_pick) {
		vec3 wf = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		tx = floor(wf.xz / texel);
		wp = vec3((tx.x + 0.5) * texel, wf.y, (tx.y + 0.5) * texel);
	}
	float t = floor(n64_time * fps) / fps;
	float px = max(n64_pixel_metres, 0.01);

	// light (the floor's baked sun at the water's level)
	float sh = 1.0;
	if (room_rect.z > 0.0) {
		vec2 ruv = (wp.xz - room_rect.xy) / room_rect.zw;
		vec4 lm = texture(room_light, ruv);
		vec4 hm = texture(room_height, ruv);
		sh = abs(hm.g - wp.y) <= abs(hm.r - wp.y) ? lm.r : lm.b;
	}
	// (the foam line where the water meets a wall, a bank or a post is drawn by the pixel
	// stage - n64_video_pixel: found on the picture, so it follows the edge pixel by pixel)
	vec3 sd = normalize(sun);
	vec3 light = ambient * sky_tint * 1.2 + sun_tint * (1.0 - ambient) * sd.y * mix(0.45, 1.0, sh);
	vec3 col = mix(deep_color, water_color, 0.6 + 0.4 * sh) * light;
	col *= 1.0 - rain * 0.25;  // (rain dulls it)
	col *= 1.0 + n64_pixel_flash * 0.5;  // (lightning)

	// the reflection: this point through the mirrored camera, rows shifted by whole pixels
	if (has_reflection) {
		float row = floor(dot(wp.xz, vec2(0.7, 0.7)) / texel);
		float shift = round(sin(row * 0.9 + t * 3.1) * 0.6 + sin(row * 0.37 - t * 1.7) * 0.6) * wobble;
		vec4 c = refl_view_proj * vec4(wp, 1.0);
		vec2 uv = c.xy / c.w * 0.5 + 0.5;
		uv.y = 1.0 - uv.y;
		vec2 rs = vec2(textureSize(reflection, 0));
		uv.x += shift / rs.x;
		vec4 r = texture(reflection, uv);
		if (r.a > 0.5 && uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0) {
			col = mix(col, r.rgb * reflect_tint, reflect_strength);
		}
	}
	// glints: short white dashes drifting slowly - each drawn as the pixel line between its
	// two ends' snapped screen pixels (projected from the world): every frame the same pixels
	// for the same dash, moving whole pixels; sampled by texel they lit 0, 1 or 2 pixels as
	// the water slid a fraction under the perspective camera (flicker)
	if (glints > 0.0 && (PROJECTION_MATRIX[3][3] > 0.5 || texel_pick)) {
		// (orthographic: by texel - the camera's snap keeps them still)
		vec2 g = vec2(floor((tx.x + floor(t * 0.8)) / 6.0), tx.y);
		float gh = hash(g + floor(t * 0.25) * 13.1);
		float within = mod(tx.x + floor(t * 0.8), 6.0);
		if (gh < 0.035 * glints && within < 2.0 + floor(gh * 120.0)) {
			col = mix(col, vec3(1.0), 0.75 * mix(0.5, 1.0, sh));
		}
	} else if (glints > 0.0) {
		float drift = floor(t * 0.8);
		float gx = floor((tx.x + drift) / 6.0);
		bool lit = false;
		for (int j = -1; j <= 1 && !lit; j++) {
			for (int i = -1; i <= 1 && !lit; i++) {
				vec2 g = vec2(gx + float(i), tx.y + float(j));
				float gh = hash(g + floor(t * 0.25) * 13.1);
				if (gh >= 0.035 * glints) {
					continue;
				}
				float len = min(2.0 + floor(gh * 120.0), 6.0);  // (texels; the dash's length)
				vec2 w0 = vec2(g.x * 6.0 - drift, g.y) * texel;
				vec2 w1 = w0 + vec2(len - 1.0, 0.0) * texel;
				vec4 c0 = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(w0.x + texel * 0.5, wp.y, w0.y + texel * 0.5, 1.0));
				vec4 c1 = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(w1.x + texel * 0.5, wp.y, w1.y + texel * 0.5, 1.0));
				vec2 p0 = floor((c0.xy / c0.w * 0.5 + 0.5) * VIEWPORT_SIZE / resolve);
				vec2 p1 = floor((c1.xy / c1.w * 0.5 + 0.5) * VIEWPORT_SIZE / resolve);
				// (Godot's clip space (Vulkan): y already down, as FRAGCOORD)
				vec2 dd = p1 - p0;
				if (abs(dd.x) >= abs(dd.y)) {
					if (blk.x >= min(p0.x, p1.x) && blk.x <= max(p0.x, p1.x)) {
						float y = p0.y + (dd.x == 0.0 ? 0.0 : (blk.x - p0.x) * dd.y / dd.x);
						lit = round(y) == blk.y;
					}
				} else if (blk.y >= min(p0.y, p1.y) && blk.y <= max(p0.y, p1.y)) {
					float x = p0.x + (blk.y - p0.y) * dd.x / dd.y;
					lit = round(x) == blk.x;
				}
			}
		}
		if (lit) {
			col = mix(col, vec3(1.0), 0.75 * mix(0.5, 1.0, sh));
		}
	}
	// foam round what stands in it
	float near_obj = 0.0;
	vec4 cs[4] = vec4[](n64_pixel_caster0, n64_pixel_caster1, n64_pixel_caster2, n64_pixel_caster3);
	for (int i = 0; i < 4; i++) {
		if (cs[i].w <= 0.0 || cs[i].y > water_y || cs[i].y < water_y - 1.2) {
			continue;  // (not standing in this water)
		}
		vec2 o = ((tx + 0.5) * texel - cs[i].xz) * vec2(1.0, 1.15);
		float r0 = 0.27 + 0.035 * sin(t * 3.0 + float(i));
		if (abs(length(o) - r0) < texel * 1.2) {
			near_obj = 1.0;
		}
	}
	if (near_obj > 0.5) {
		col = mix(col, vec3(0.92, 0.97, 0.98), 0.7);
	}
	// rain: ripple rings in 0.8 m cells, each its own phase
	if (rain > 0.01) {
		for (int k = 0; k < 2; k++) {
			vec2 cell = floor(wp.xz / 0.8 + float(k) * 0.5);
			float ph = fract(t * 0.9 + hash(cell + float(k) * 7.0));
			if (hash(cell * 1.7 + floor(t * 0.9 + hash(cell + float(k) * 7.0))) < rain * 0.8) {
				vec2 c0 = (cell + 0.25 + 0.5 * vec2(hash(cell + 3.0), hash(cell + 5.0)) - float(k) * 0.5) * 0.8;
				float r = ph * 0.32;
				vec2 q = (tx + 0.5) * texel - c0;
				float dd = length(q * vec2(1.0, 1.0));
				if (abs(dd - r) < texel * 0.6 && ph < 0.85) {
					col = mix(col, vec3(0.9, 0.96, 1.0), 0.55 * (1.0 - ph));
				}
			}
		}
	}
	ALBEDO = vec3(0.0);
	EMISSION = col;
#if defined(M3D3_COVERAGE) && CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	COVERAGE = n64_coverage_tag(N64_TRI, 1.0, 57.0);  // (WATER_CODE: its own palette slots)
#endif
}
