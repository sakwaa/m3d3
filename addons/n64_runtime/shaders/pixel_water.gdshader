shader_type spatial;
render_mode specular_disabled, cull_disabled;
// Pixel-art water (PixelRoom, PixelSurface.water): the top face of a water brush. Its colour
// under the room's light (shadows fall on it), over a reflection: the room drawn by a
// camera mirrored across the water plane (exact for the orthographic camera - actors, grass,
// anything moving reflect too), each game pixel projecting its own point into that picture.
// The reflection wobbles in whole-pixel row shifts at 24 fps; white dashes glint and drift;
// foam lines ring whatever stands in the water; rain sets ripple rings going.
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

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

void fragment() {
	// this game pixel's centre on the water plane
	vec2 blk = floor(FRAGCOORD.xy / resolve);
	vec2 d = (blk + 0.5) * resolve - FRAGCOORD.xy;
	vec3 vc = VERTEX + dFdx(VERTEX) * d.x + dFdy(VERTEX) * d.y;
	vec3 wp = (INV_VIEW_MATRIX * vec4(vc, 1.0)).xyz;
	vec2 tx = floor(wp.xz / texel + 0.013);
	float t = floor(n64_time * fps) / fps;
	float px = max(n64_pixel_metres, 0.01);

	// light (the floor's baked sun at the water's level)
	float sh = 1.0;
	float near_obj = 0.0;
	float wall_d = 99.0;
	if (room_rect.z > 0.0) {
		vec2 ruv = (wp.xz - room_rect.xy) / room_rect.zw;
		vec4 lm = texture(room_light, ruv);
		vec4 hm = texture(room_height, ruv);
		sh = abs(hm.g - wp.y) <= abs(hm.r - wp.y) ? lm.r : lm.b;
		// (water under a deck or a bridge - something overhead: no foam line, no band)
		if (hm.b > water_y + 0.05 && hm.b < hm.r - 0.01) {
			wall_d = 0.0;
		}
		// how far (texels, up to 6) to anything standing out of the water - a wall, a bank,
		// a post: the foam line, the dark band beside it
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 0.5236;
			for (int k = 1; k <= 6; k++) {
				if (float(k) >= wall_d) {
					break;
				}
				vec2 o = vec2(cos(a), sin(a)) * texel * float(k);
				vec4 h2 = texture(room_height, (wp.xz + o - room_rect.xy) / room_rect.zw);
				// (standing down into the water, not overhead: under a bridge or a deck the map's
				// top is the deck, with open space between it and the water - no foam there)
				bool overhead = h2.b > water_y + 0.05 && h2.g < water_y + 0.05;
				if (h2.r > water_y + 0.12 && !overhead) {
					wall_d = float(k);
				}
			}
		}
	}
	// the shore: the bank rising out of the water within a texel or two
	float shore = 0.0;
	if (room_rect.z > 0.0) {
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.785398;
			for (int k = 1; k <= 2; k++) {
				vec2 o = vec2(cos(a), sin(a)) * texel * float(k);
				vec4 h3 = texture(room_height, (wp.xz + o - room_rect.xy) / room_rect.zw);
				// (no water above that cell: its top is the bank, above the water)
				float bank = abs(h3.r - water_y) > 0.004 && h3.r < water_y + 0.12 && h3.r > water_y - 0.02 ? 1.0 : 0.0;
				shore = max(shore, bank * (k == 1 ? 1.0 : 0.6));
			}
		}
	}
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
	// glints: short white dashes drifting slowly
	vec2 g = vec2(floor((tx.x + floor(t * 0.8)) / 6.0), tx.y);
	float gh = hash(g + floor(t * 0.25) * 13.1);
	float within = mod(tx.x + floor(t * 0.8), 6.0);
	if (glints > 0.0 && gh < 0.035 * glints && within < 2.0 + floor(gh * 120.0)) {
		col = mix(col, vec3(1.0), 0.75 * mix(0.5, 1.0, sh));
	}
	// the shore line: a thin light rim where the water meets the bank
	if (shore > 0.9) {
		col = mix(col, vec3(0.9, 0.95, 0.92) * light, 0.6);
	} else if (shore > 0.5) {
		col = mix(col, water_color * light * 1.15, 0.5);  // (shallows, a touch lighter)
	}
	// where it meets stone: a broken white foam line a texel or two wide (dashes drifting at
	// 24 fps), and the water a shade darker in a band just beyond it
	if (wall_d > 0.5 && wall_d < 99.0) {
		float along = floor(dot(tx, vec2(0.7071, -0.7071)) / 3.0);
		float dash = hash(vec2(along, floor(t * 3.0)));
		float width = 1.0 + floor(hash(vec2(along, 3.0)) * 2.0);
		if (wall_d <= 1.0 && dash > 0.45) {
			col = mix(col, vec3(0.92, 0.97, 1.0) * mix(0.75, 1.0, sh), 0.8);
		} else if (wall_d <= 3.0) {
			col *= 0.78;
		}
	}
	// foam round what stands in it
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
