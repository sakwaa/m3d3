shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Pixel-art surface (prototype, tests/pixel/surface_proto.gd): no texture - a flat colour
// with a pattern (brick, planks, shingles, cobbles, speckle) drawn as whole shade steps.
// The pattern is read at the centre of this fragment's pixel-art pixel (the 2 x 2 render
// block the pixel stage resolves), on this triangle's plane: every sample of a block on one
// face gets the same value, so the resolve keeps it crisp instead of averaging it into
// blotches, and it stays fixed to the surface as the snapped camera moves.
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

uniform vec3 base : source_color = vec3(0.6);
// 0 none, 1 brick, 2 planks, 3 shingles, 4 cobbles, 5 speckle, 6 stone blocks
uniform int pattern = 0;
// One shade step (fraction of the colour) for pattern lines / tiles.
uniform float step_size = 0.2;
// Pattern texel in metres (1/12 m: 2 pixel-art pixels across at the 15 m view).
uniform float texel = 0.0833333;
uniform float brush_id = 7.0;
// Overlay (moss): coverage 0..1 from the mask (prototype: procedural - noise, near the
// ground and on upward faces; the real tool paints it), cut against a 4 x 4 dither at texel
// scale - hard pixel edges, a short dithered fringe. Drawn in its own colour + speckle.
uniform float moss = 0.0;
uniform vec3 moss_color : source_color = vec3(0.30, 0.45, 0.16);
// Height (m above the floor at y 0) up the walls that moss climbs.
uniform float moss_height = 1.2;
// Fringe width (coverage either side of the cut that the dither spreads over).
uniform float moss_fringe = 0.12;
// Image patterns (converted N64 textures, one texel per pattern texel): the face's image
// replaces the colour + pattern; the moss image the moss colour + speckle.
uniform sampler2D pix_tex : source_color, filter_nearest, repeat_enable;
uniform bool use_tex = false;
uniform sampler2D moss_tex : source_color, filter_nearest, repeat_enable;
uniform bool use_moss_tex = false;
// Soft look: the brush's top (world y) for edge light and grass caps; walls darken toward
// their base (soft, 0 off) and catch light along the top edge; a grass cap covers the top
// face and spills a ragged lip down the sides (cap_depth metres, jagged by noise).
uniform float top_y = 1000.0;
uniform float soft = 0.0;
uniform float edge_light = 0.0;
uniform float cap = 0.0;
uniform float cap_depth = 0.3;
uniform sampler2D cap_tex : source_color, filter_nearest, repeat_enable;
uniform vec3 cap_color : source_color = vec3(0.36, 0.52, 0.2);
uniform bool use_cap_tex = false;
// How far under top_y a facing-up face still counts as the top (rough, displaced tops).
uniform float cap_top_tol = 0.05;
// Real light (lit): the sun's share comes from the scene's directional light (with its
// shadow map) in light(), warm; the rest is ambient, cool, and tops get extra sky.
uniform bool lit = false;
uniform vec3 sun_tint : source_color = vec3(1.0, 0.94, 0.8);
uniform vec3 sky_tint : source_color = vec3(0.78, 0.86, 1.0);
uniform float sun_strength = 1.15;
uniform float top_sky = 1.35;
uniform bool shadow_debug = false;
// Ambient occlusion from a top-down height map of the scene (ao_rect: x, z, width, depth in
// metres): from this pixel, 8 directions are marched over the map and the rise of whatever
// stands there (its horizon) darkens the sky light - grass at wall bases, inside openings,
// corners between blocks.
uniform sampler2D ao_map : filter_linear, repeat_disable;
uniform vec4 ao_rect = vec4(0.0);
uniform float ao_strength = 0.0;
uniform float ao_radius = 1.6;
// Projected shadows from the same height map (hf_shadow): from this pixel a ray is marched
// towards the sun over the map; how closely it passes over anything (scaled by distance)
// is the shadow - a penumbra that is sharp where things touch and softens with distance.
// shadow_soft: larger = softer. Lighting then done here (warm sun + cool sky, no light()).
uniform bool hf_shadow = false;
uniform float shadow_soft = 0.12;
uniform float shadow_reach = 1.0;
// Whole-shadow blur (blur_radius > 0, metres): the hard shadow taken at 12 points over a disc
// round this pixel on its own surface plane and averaged - the shadow blurred evenly, core
// to tail - then pushed darker by shadow_expand (partly covered counts as shadow: it grows).
uniform float blur_radius = 0.6;
uniform float shadow_expand = 1.6;
// How strongly shadows darken (1 full, 0.7 = blended at 70%: lighter shadows).
uniform float shadow_alpha = 1.0;
uniform vec3 sun = vec3(-0.45, 0.8, 0.35);
uniform float ambient = 0.5;
// Render pixels per pixel-art pixel (PixelArt.resolve).
uniform float resolve = 2.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Shade steps (-2..+1) of the pattern at texel `t` (integer texel coords on the face).
float pattern_steps(vec2 t) {
	if (pattern == 1 || pattern == 6) {
		// brick: 4 x 2 texels (stone blocks: 6 x 3), half-offset rows, 1-texel dark mortar
		vec2 sz = pattern == 1 ? vec2(6.0, 3.0) : vec2(8.0, 4.0);
		float row = floor(t.y / sz.y);
		float x = t.x + mod(row, 2.0) * floor(sz.x * 0.5);
		vec2 cell = vec2(floor(x / sz.x), row);
		if (mod(t.y, sz.y) == 0.0 || mod(x, sz.x) == 0.0) {
			return -1.0;
		}
		float h = hash(cell);
		return h < 0.12 ? -0.5 : (h > 0.88 ? 0.5 : 0.0);
	}
	if (pattern == 2) {
		// planks: 3-texel boards, dark seams, staggered end joints every 8..12
		float row = floor(t.y / 3.0);
		float len = 8.0 + floor(hash(vec2(row, 3.0)) * 5.0);
		float x = t.x + floor(hash(vec2(row, 7.0)) * len);
		if (mod(t.y, 3.0) == 0.0 || mod(x, len) == 0.0) {
			return -1.0;
		}
		return hash(vec2(floor(x / len), row)) > 0.75 ? 1.0 : 0.0;
	}
	if (pattern == 3) {
		// shingles: 3-texel rows, offset, a dark lower lip, the odd light tile
		float row = floor(t.y / 3.0);
		float x = t.x + mod(row, 2.0) * 1.0;
		vec2 cell = vec2(floor(x / 2.0), row);
		if (mod(t.y, 3.0) == 0.0) {
			return -1.0;
		}
		return hash(cell) > 0.8 ? 1.0 : 0.0;
	}
	if (pattern == 4) {
		// cobbles: 3 x 3 stones, offset rows, dark gaps, varied stones
		float row = floor(t.y / 3.0);
		float x = t.x + mod(row, 2.0) * 1.0;
		vec2 cell = vec2(floor(x / 3.0), row);
		if (mod(t.y, 3.0) == 0.0 || mod(x, 3.0) == 0.0) {
			return -1.0;
		}
		float h = hash(cell);
		return h < 0.2 ? -1.0 : (h > 0.8 ? 1.0 : 0.0);
	}
	if (pattern == 5) {
		// speckle (grass): sparse blades - a light texel with a dark one under it
		if (hash(t) < 0.045) {
			return 1.5;
		}
		if (hash(t + vec2(0.0, 1.0)) < 0.045) {
			return -1.0;
		}
		return 0.0;
	}
	return 0.0;
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

// 4 x 4 ordered dither (0..1) at texel `t`.
float bayer(vec2 t) {
	ivec2 q = ivec2(mod(t, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[q.x + q.y * 4]) + 0.5) / 16.0;
}

// Hard shadow (1 lit, 0 shadowed) at `p0` towards the sun over the height map.
float hard_shadow(vec3 p0, vec3 sd, float jit) {
	float t = 0.05 + 0.05 * jit;
	for (int i = 0; i < 56; i++) {
		vec3 q = p0 + sd * t;
		vec2 uvh = (q.xz - ao_rect.xy) / ao_rect.zw;
		if (uvh.x < 0.0 || uvh.y < 0.0 || uvh.x > 1.0 || uvh.y > 1.0 || q.y > 6.0) {
			return 1.0;
		}
		if (texture(ao_map, uvh).r > q.y) {
			return 0.0;
		}
		t += max(0.05, t * 0.06);
	}
	return 1.0;
}

// An image's texel at pattern texel `t` (wrapping; image rows run down, t.y up).
vec3 image_at(sampler2D img, vec2 t) {
	ivec2 sz = textureSize(img, 0);
	ivec2 q = ivec2(int(mod(t.x, float(sz.x))), int(mod(-t.y - 1.0, float(sz.y))));
	return texelFetch(img, q, 0).rgb;
}

void fragment() {
	// This pixel-art pixel's centre on this triangle's plane (view space; exact for the
	// orthographic camera, where VERTEX is linear across the screen).
	vec2 blk = floor(FRAGCOORD.xy / resolve);
	vec2 d = (blk + 0.5) * resolve - FRAGCOORD.xy;
	vec3 vc = VERTEX + dFdx(VERTEX) * d.x + dFdy(VERTEX) * d.y;
	vec3 wp = (INV_VIEW_MATRIX * vec4(vc, 1.0)).xyz;
	vec3 vn = normalize(NORMAL);  // (the mesh's flat normal)
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(vn, 0.0)).xyz);
	// Face projection: floors on x/z; walls along their horizontal direction and height.
	vec2 uv;
	if (abs(wn.y) > 0.7) {
		uv = wp.xz;
	} else {
		vec3 t = normalize(vec3(-wn.z, 0.0, wn.x));
		uv = vec2(dot(wp, t), wp.y);
	}
	// (a hair off the texel edges: the block centre sits exactly on them for whole numbers)
	vec2 tx = floor(uv / texel + 0.013);
	float s = pattern_steps(tx);
	vec3 col = base;
	if (use_tex) {
		col = image_at(pix_tex, tx);
		s = 0.0;
	}
	if (moss > 0.0) {
		// (sampled at texel centres in metres: the mask moves in whole texels)
		vec2 m = (tx + 0.5) * texel;
		float n = vnoise(m / 0.7) * 0.6 + vnoise(m / 0.23 + 17.0) * 0.4;
		float where = max(clamp(wn.y, 0.0, 1.0) * 0.85, 1.0 - clamp(wp.y / max(moss_height, 0.01), 0.0, 1.0));
		float cov = moss * where * (0.25 + 1.1 * n);
		if (cov + (bayer(tx) - 0.5) * 2.0 * moss_fringe > 0.5) {
			col = moss_color;
			float h = hash(tx + 31.0);
			s = h < 0.12 ? 1.0 : (h < 0.22 ? -1.0 : 0.0);
			if (use_moss_tex) {
				col = image_at(moss_tex, tx);
				s = 0.0;
			}
		}
	}
	vec2 mc = (tx + 0.5) * texel;
	float below = top_y - ((tx.y + 0.5) * texel);  // (walls: metres under the top, on the texel grid)
	bool wall = abs(wn.y) <= 0.7;
	if (cap > 0.0) {
		float jag = (vnoise(vec2(mc.x / 0.35, 3.0)) * 0.7 + hash(vec2(tx.x, 5.0)) * 0.3) * cap_depth * 1.6;
		if ((!wall && wn.y > 0.0 && wp.y > top_y - cap_top_tol) || (wall && below >= 0.0 && below < jag * cap)) {
			col = use_cap_tex ? image_at(cap_tex, tx) : cap_color;
			s = 0.0;
			if (wall && below > jag * cap - texel * 1.5) {
				col *= 0.72;  // (the lip's shaded underside)
			}
		}
	}
	float ao = 1.0;
	if (ao_strength > 0.0 && ao_rect.z > 0.0) {
		vec3 p = (vec3(mc.x, 0.0, mc.y) * 0.0) + wp + wn * 0.08;
		float occ = 0.0;
		float n = 0.0;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.785398;
			vec2 d = vec2(cos(a), sin(a));
			if (wall && dot(d, normalize(wn.xz)) < -0.2) {
				continue;  // (behind a wall: its own body)
			}
			float h = 0.0;
			for (int k = 1; k <= 7; k++) {
				float r = ao_radius * float(k * k) / 49.0 + 0.06;
				vec2 q = (p.xz + d * r - ao_rect.xy) / ao_rect.zw;
				float y = texture(ao_map, q).r;
				h = max(h, (y - p.y) / r);
			}
			occ += h / sqrt(1.0 + h * h);  // (sine of the horizon angle)
			n += 1.0;
		}
		ao = 1.0 - ao_strength * occ / max(n, 1.0);
	}
	float sh = 1.0;
	if (hf_shadow && ao_rect.z > 0.0 && blur_radius > 0.0) {
		vec3 sd = normalize(sun);
		// the disc's plane: the floor's x / z, or the wall's horizontal and up
		vec3 ax = wall ? normalize(vec3(-wn.z, 0.0, wn.x)) : vec3(1.0, 0.0, 0.0);
		vec3 ay = wall ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
		float rot = bayer(tx) * 6.2831853;
		float lit_sum = 0.0;
		for (int i = 0; i < 20; i++) {
			float r = blur_radius * sqrt((float(i) + 0.5) / 20.0);
			float a = float(i) * 2.3999632 + rot;  // (golden-angle spiral, turned per texel)
			vec3 o = ax * (cos(a) * r) + ay * (sin(a) * r);
			lit_sum += hard_shadow(wp + wn * 0.08 + o, sd, fract(bayer(tx) + float(i) * 0.37));
		}
		sh = clamp(1.0 - (1.0 - lit_sum / 20.0) * shadow_expand, 0.0, 1.0);
	} else if (hf_shadow && ao_rect.z > 0.0) {
		vec3 sd = normalize(sun);
		vec3 p0 = wp + wn * 0.08;
		float t = 0.05 + 0.04 * bayer(tx);  // (jittered start per texel: no banding)
		for (int i = 0; i < 80; i++) {
			vec3 q = p0 + sd * t;
			vec2 uvh = (q.xz - ao_rect.xy) / ao_rect.zw;
			if (uvh.x < 0.0 || uvh.y < 0.0 || uvh.x > 1.0 || uvh.y > 1.0 || q.y > 6.0) {
				break;
			}
			float hgt = texture(ao_map, uvh).r;
			// (penumbra widens with distance up to shadow_reach, then holds: the tail stays dark)
			// (centred on the hard edge: half the blur falls inside the shadow, half outside -
			// wider blur keeps the shadow's size and darkness)
			sh = min(sh, clamp(0.5 + 0.5 * (q.y - hgt) / max(shadow_soft * min(t, shadow_reach), 1e-3), 0.0, 1.0));
			if (sh <= 0.0) {
				break;
			}
			t += max(0.035, t * 0.045);
		}
	}
	sh = mix(1.0, sh, shadow_alpha);
	float light = ambient + (1.0 - ambient) * max(dot(wn, normalize(sun)), 0.0) * sh;
	if (soft > 0.0 && wall) {
		// darker toward the ground, and a soft contact band at the base
		float hgt = max((tx.y + 0.5) * texel, 0.0);
		light *= mix(1.0, mix(0.72, 1.0, smoothstep(0.0, 2.5, hgt)) * mix(0.8, 1.0, smoothstep(0.0, 0.35, hgt)), soft);
	}
	if (edge_light > 0.0 && wall && below >= 0.0 && below < texel * 1.01) {
		light *= 1.0 + edge_light;
	}
	vec3 c = col * light * (1.0 + s * step_size);
	if (hf_shadow) {
		// (own lighting: the same warm sun / cool sky split as the lit path, AO on the sky)
		float f = light / max(ambient + (1.0 - ambient) * max(dot(wn, normalize(sun)), 0.0) * sh, 1e-3);
		float sky = ambient * (wn.y > 0.7 ? top_sky : 1.0) * ao;
		vec3 direct = sun_tint * sun_strength * (1.0 - ambient) * max(dot(wn, normalize(sun)), 0.0) * sh * mix(1.0, ao, 0.35);
		c = col * f * (1.0 + s * step_size) * (sky * sky_tint + direct);
	}
	if (lit) {
		// (light = ambient x the soft factors here: the sun part is added in light())
		float f = light / max(ambient + (1.0 - ambient) * max(dot(wn, normalize(sun)), 0.0), 1e-3);
		float sky = ambient * (wn.y > 0.7 ? top_sky : 1.0);
		vec3 a = col * f * (1.0 + s * step_size);
		ALBEDO = a * mix(1.0, ao, 0.35);
		EMISSION = a * sky * sky_tint * ao;
		AO = 0.0;  // (no environment ambient: the sky term above is it)
		AO_LIGHT_AFFECT = 0.0;
	} else {
		ALBEDO = vec3(0.0);
		EMISSION = c;
	}
	if (shadow_debug) {
		ALBEDO = vec3(1.0);
		EMISSION = vec3(0.0);
	}
	N64_COVERAGE_BRUSH(brush_id);
}

void light() {
	if (lit && LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += sun_tint * sun_strength * (1.0 - ambient) * clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
		if (shadow_debug) {
			DIFFUSE_LIGHT = vec3(ATTENUATION);  // (the shadow term alone: white lit, black shadowed)
		}
	}
}
