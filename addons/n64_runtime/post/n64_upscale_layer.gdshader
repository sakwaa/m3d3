shader_type canvas_item;
render_mode unshaded, blend_disabled;
// RenderScale's screen layer: N64VideoOut's picture enlarged to the window, drawn straight
// over it (no blending: it covers everything under it, so reading the screen back is waste).
// mode -1: TEXTURE is an already upscaled picture, copied as it is. 0: TEXTURE is the picture
// at render size (sRGB-encoded), enlarged as nearest blocks; 1: edge-aware, done right here in
// one pass at window resolution (n64_video_upscale.glsl's logic: texels as blocks,
// silhouettes redrawn from the coverage).

uniform int mode = -1;
uniform sampler2D info_tex : filter_nearest;  // coverage share, code, depth (render size)
uniform vec2 src_size = vec2(1.0);
uniform float factor = 1.0;
uniform bool show_edges = false;
// Sub-pixel shift (render pixels): the pixel-snapped orthographic camera's remainder.
uniform vec2 pixel_offset = vec2(0.0);
// The held object (the player - CameraDirector, n64/pixel_art/player_layer): its code (-1 none)
// and the offset (render px) its blocks are read at instead of pixel_offset - the world glides
// under it by the camera's remainder while it holds its whole-pixel place on screen.
uniform float held_code = -1.0;
uniform vec2 held_offset = vec2(0.0);
// (where on the layer the held object can be - UV x0, y0, x1, y1, padded: outside it the held
// branch, block_code's loops, is skipped - most of the window. RenderScale sets it.)
uniform vec4 held_rect = vec4(0.0, 0.0, 1.0, 1.0);
// Mode 2: sharp anti-aliased upscale of pixel-art blocks (`block` render pixels each - the
// pixel-art stage's resolve factor): each window pixel the coverage-weighted blend of the
// blocks under it, quadratic window (t3ssel8r's sharp filter) - whole-number scales sharp,
// fractional scales and the snapped camera's sub-pixel shift without uneven pixel widths.
uniform float block = 1.0;
// Screen lines (n64/pixel_art/screen_lines, mode 4): the pixel stage's lines (outline, lit /
// dark corner - each block's in the picture's alpha: type + strength) drawn here along the
// polygons' own edges (from the render-size coverage), one art pixel wide - straight lines
// at window resolution instead of pixel-art steps.
uniform bool screen_lines = false;
// (underground: how far the room over the cut has dissolved - the backdrop goes dark with it)
uniform float under_amount = 0.0;
uniform int debug_code = -1;  // (debug: pixels of this coverage code drawn magenta)
// (the outlines decided here, from the coverage and depth: unbroken, at least an art pixel wide -
// the stage's per-block marks broke into dots on thin parts. Strengths: PixelArt.outline, and
// object_outline for objects - actors, props)
uniform float line_outline = 0.3;
uniform float line_outline_objects = 0.0;
// Light shafts (pixel-art rooms, mode 3): x strength (0 off), y the shafts' screen angle
// (radians, the sun's direction on screen), z time (s), w dust (0..1). Soft diagonal bands of
// warm light and drifting dust over the picture, worked out per game pixel in a few steps.
uniform vec4 shafts = vec4(0.0);
// The pixel camera's place in art pixels (across / up the view): the shafts' world anchor.
uniform vec2 view_px = vec2(0.0);

float shaft_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Rain (pixel-art rooms): drawn after the pixel stage, crisp single-pixel lines in depth - worked
// out once per art pixel by RenderScale's rain pass (n64_rain_pass.gdshader); here one texel
// read: how strongly a drop lifts the colour toward a pale blue-grey (the scene's own colour,
// lightened - the user's rain_ref).
uniform bool rain_streaks = false;
uniform sampler2D rain_tex : filter_nearest;
uniform vec3 lamp_glow_color = vec3(1.0, 0.7, 0.36);
uniform float lamp_pool_gain = 1.25;

vec3 add_rain(vec3 c, vec2 q, vec2 bsz) {
	if (!rain_streaks) {
		return c;
	}
	vec3 rg = texelFetch(rain_tex, ivec2(floor(q)), 0).rgb;
	vec2 ra = rg.xy;
	// (the lamps' glow: b 0..0.5 the air's glow - warm light screened over the picture, lt1-lt3;
	// 0.5..1 a lamp's pool on the ground - the ground's own colour lit, shadows kept dark)
	if (rg.z >= 0.5) {
		c = min(c * (1.0 + lamp_glow_color * (rg.z - 0.5) * 2.0 * lamp_pool_gain), vec3(1.0));
	} else {
		c = 1.0 - (1.0 - c) * (1.0 - lamp_glow_color * rg.z * 2.0);
	}
	float a = ra.x;
	if (a <= 0.0) {
		return c;
	}
	vec3 pale = mix(c, vec3(0.7, 0.76, 0.94), 0.55) + 0.08;
	// (a drop near a lit lamp catches its light: amber, brighter - pr1)
	pale = mix(pale, vec3(1.0, 0.8, 0.45), ra.y);
	return mix(c, pale, min(a * (1.0 + ra.y * 0.8), 1.0));
}

vec3 add_shafts(vec3 c, vec2 q, vec2 bsz) {
	if (shafts.x <= 0.0) {
		return c;
	}
	vec2 dir = vec2(cos(shafts.y), sin(shafts.y));
	vec2 perp = vec2(-dir.y, dir.x);
	// (the bands fixed in the world: this block's place plus the camera's, in art pixels - they
	// slide past as the view moves instead of riding along with it)
	vec2 qw = q + vec2(view_px.x, -view_px.y);
	float across = dot(qw, perp) / bsz.y;   // (screen heights across the bands)
	float along = dot(qw, dir) / bsz.y;
	float t = shafts.z;
	// a few bands of different widths drifting slowly sideways
	float b = 0.0;
	b += smoothstep(0.55, 0.95, sin(across * 9.0 + t * 0.05) * 0.5 + 0.5) * 0.55;
	b += smoothstep(0.6, 0.98, sin(across * 23.0 - t * 0.08 + 1.3) * 0.5 + 0.5) * 0.35;
	b += smoothstep(0.7, 1.0, sin(across * 4.0 + t * 0.03 + 2.1) * 0.5 + 0.5) * 0.45;
	// (stronger near where the light comes in: the beam's first half of the screen)
	vec2 corner = vec2(dir.x > 0.0 ? 0.0 : bsz.x, dir.y > 0.0 ? 0.0 : bsz.y);
	float down = dot(q - corner, dir) / length(bsz);
	b *= clamp(1.15 - down * 0.8, 0.25, 1.0);
	b = floor(b * 4.0 + 0.5) / 4.0;  // (a few steps: pixel-art bands, no smooth gradient)
	vec3 warm = vec3(1.0, 0.95, 0.72);
	// light added (screen-like): it shows on lit grass as well as on the dark backdrop
	c = c + (vec3(1.0) - c) * warm * b * shafts.x * 0.38;
	// dust: sparse single pixels drifting down, only in the brighter bands
	vec2 g = floor(qw + dir * t * 3.0);
	if (shafts.w > 0.0 && b >= 0.5 && shaft_hash(g) < 0.0009 * shafts.w) {
		c = mix(c, vec3(1.0, 0.98, 0.88), 0.6);
	}
	return c;
}

// A lit edge's colour (encoded): the surface's own, lighter - scaled, the hue and saturation
// kept (white added, or a lift in proportion to the brightest channel, washed a green crown's
// creases out to pale lines).
vec3 lit_lift(vec3 e, float k) {
	return min(e * (1.0 + k * 0.9), vec3(1.0));  // (a straight scale: the exact hue, never toward white)
}

vec3 dec(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 enc(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

// Mode 5: CRT (n64/pixel_art/crt): each art line drawn as a beam - a soft horizontal stripe
// whose height grows with its brightness (bright lines bloom into the dark gap, dark ones stay
// thin) - read at the camera's exact sub-pixel slide, so a one-pixel change is a small shift
// of light, never a whole block popping: no shimmer as the picture glides. Then a faint
// aperture-grille mask (window pixels), a brightness lift for the light the gaps take, and an
// optional curve and vignette.
uniform vec4 crt_beam = vec4(0.30, 0.52, 0.55, 1.25);  // beam height dark / bright (lines, sigma), sideways sharpness 0..1, brightness
uniform vec4 crt_mask = vec4(0.12, 0.0, 0.18, 0.0);    // grille strength, curve, vignette, -

// One art line's colour at x (in blocks), linear: the two nearest blocks, blended over a
// window set by the sharpness (1: hard block edges, 0: a linear ramp across the whole block).
vec3 crt_line(sampler2D pic, int row, float x, vec2 bsz) {
	float t = x - 0.5;
	float i = floor(t);
	float f = t - i;
	float hw = mix(0.5, 0.04, clamp(crt_beam.z, 0.0, 1.0));
	float w = smoothstep(0.5 - hw, 0.5 + hw, f);
	ivec2 bmax = ivec2(bsz) - 1;
	int b = int(block);
	ivec2 qa = clamp(ivec2(int(i), row), ivec2(0), bmax);
	ivec2 qb = clamp(ivec2(int(i) + 1, row), ivec2(0), bmax);
	vec3 ca = dec(add_rain(add_shafts(texelFetch(pic, qa * b, 0).rgb, vec2(qa), bsz), vec2(qa), bsz));
	vec3 cb = dec(add_rain(add_shafts(texelFetch(pic, qb * b, 0).rgb, vec2(qb), bsz), vec2(qb), bsz));
	return mix(ca, cb, w);
}

float crt_beam_at(float dy, vec3 c) {
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float sg = mix(crt_beam.x, crt_beam.y, sqrt(clamp(l, 0.0, 1.0)));
	return exp(-0.5 * dy * dy / (sg * sg));
}

ivec2 clampi(ivec2 q) {
	return clamp(q, ivec2(0), ivec2(src_size) - 1);
}

bool same(float a, float b) {
	if (a < 0.0 || b < 0.0) {
		return a == b;
	}
	if (a >= 64.0 || b >= 64.0) {
		return a == b;
	}
	return floor(a / 8.0) == floor(b / 8.0);
}

float share(ivec2 q, float code) {
	vec4 i = texelFetch(info_tex, clampi(q), 0);
	return same(i.y, code) ? i.x : 0.0;
}

// Mode 4 (pixel art + coverage AA): a block's surface - the code holding most of its render
// pixels' coverage.
float block_code(ivec2 q, vec2 bsz) {
	int b = int(block);
	q = clamp(q, ivec2(0), ivec2(bsz) - 1);
	float codes[16];
	float sums[16];
	int n = 0;
	for (int y = 0; y < b && y < 4; y++) {
		for (int x = 0; x < b && x < 4; x++) {
			vec4 i = texelFetch(info_tex, clampi(q * b + ivec2(x, y)), 0);
			float w = i.y < 0.0 ? 1.0 : max(i.x, 0.01);
			bool found = false;
			for (int k = 0; k < n; k++) {
				if (same(codes[k], i.y)) {
					sums[k] += w;
					found = true;
					break;
				}
			}
			if (!found) {
				codes[n] = i.y;
				sums[n] = w;
				n++;
			}
		}
	}
	int best = 0;
	for (int k = 1; k < n; k++) {
		if (sums[k] > sums[best]) {
			best = k;
		}
	}
	return codes[best];
}

vec3 block_col(sampler2D pic, ivec2 q, vec2 bsz) {
	return texelFetch(pic, clamp(q, ivec2(0), ivec2(bsz) - 1) * int(block), 0).rgb;
}

// The colour the pixel-art picture gives surface `code` near block `q`: its own block if that
// block is the surface's, else the neighbouring block of that surface nearest `bp` (block
// units) - found: w 1.
vec4 surface_col(sampler2D pic, float code, ivec2 q, vec2 bp, vec2 bsz) {
	if (same(block_code(q, bsz), code)) {
		return vec4(block_col(pic, q, bsz), 1.0);
	}
	float best = 1e9;
	vec4 r = vec4(block_col(pic, q, bsz), 0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 d = ivec2(x, y);
			if (d == ivec2(0)) {
				continue;
			}
			ivec2 n = q + d;
			float dist = length(vec2(n) + 0.5 - bp);
			if (dist < best && same(block_code(n, bsz), code)) {
				best = dist;
				r = vec4(block_col(pic, n, bsz), 1.0);
			}
		}
	}
	return r;
}

// Phosphor mask (n64/render/phosphor): after any mode, each window pixel shows one phosphor of a
// CRT's RGB triad - stripes `triad / 3` window px wide, R G B across - lit by its own channel of
// the picture. A phosphor's glow grows with its brightness (bright ones fat and tall, dark ones
// thin slivers - the look of a real tube up close); a lit stripe carries its whole triad's light
// (x3) and what it can't hold (over 1) spills into its neighbours as white. Slot mask: the
// stripes broken into slots `slot` px tall, alternate triads staggered half a slot (0: aperture
// grille, unbroken). Physical window pixels: the mask stays put as the picture moves.
uniform vec4 phosphor = vec4(0.0, 6.0, 9.0, 2.3);  // strength (0 off), triad width (window px), slot height (window px, 0 grille), brightness
uniform vec2 phosphor_glow = vec2(0.6, 0.12);       // beam growth with brightness (0 fixed .. 1), halation (light in the dark gaps)

vec3 phosphor_mask(vec3 c, vec2 fc) {
	vec3 lin = dec(c) * phosphor.w;
	float sw = max(phosphor.y / 3.0, 1.0);
	float sx = fc.x / sw;
	float k = mod(floor(sx), 3.0);
	vec3 m = vec3(float(k == 0.0), float(k == 1.0), float(k == 2.0));
	float v = dot(lin, m);
	float s = sqrt(clamp(v, 0.0, 1.0));
	float g = clamp(phosphor_glow.x, 0.0, 1.0);
	float u = abs(fract(sx) - 0.5) * sw;
	float hw = sw * mix(0.4, mix(0.15, 0.55, s), g);
	float shape = clamp(hw - u + 0.5, 0.0, 1.0);
	if (phosphor.z > 0.0) {
		float h = phosphor.z;
		float triad = floor(fc.x / (sw * 3.0));
		float y = fc.y + mod(triad, 2.0) * h * 0.5;
		float vy = abs(fract(y / h) - 0.5) * h;
		float hh = h * mix(0.38, mix(0.2, 0.52, s), g);
		shape *= clamp(hh - vy + 0.5, 0.0, 1.0);
	}
	float e = v * shape * 3.0;
	vec3 lit = m * min(e, 1.0) + (vec3(1.0) - m) * max(e - 1.0, 0.0) * 0.35;
	lit += lin * phosphor_glow.y;
	return enc(mix(lin, lit, clamp(phosphor.x, 0.0, 1.0)));
}

void fragment() {
	if (mode == 4) {
		// Pixel art with coverage anti-aliasing: the blocks' colours, but silhouettes where the
		// polygons really run - each window pixel takes the colour of the surface covering its
		// render pixel (the block of that surface beside it, where its own block went to the
		// other surface), and within a render pixel the edge is placed from its coverage share
		// (the edge upscale's rule), the two surfaces' colours blended across it.
		vec2 bsz = max(floor(src_size / block), vec2(1.0));
		vec2 off = round(pixel_offset * factor) / max(factor, 1e-3);
		vec2 win = floor(UV * src_size * factor) + 0.5;
		vec2 pos = win / max(factor, 1e-3) + off;  // (render px)
		ivec2 sp = clampi(ivec2(floor(pos)));
		vec2 bp = pos / block;
		ivec2 q = clamp(ivec2(floor(bp)), ivec2(0), ivec2(bsz) - 1);
		vec4 here = texelFetch(info_tex, sp, 0);
		float code = here.y;
		vec3 col = code == 125.0 ? texelFetch(TEXTURE, sp, 0).rgb : surface_col(TEXTURE, code, q, bp, bsz).rgb;  // (125: a detail decal, its render pixel)
		if (here.x < 0.999 && here.y >= 0.0) {
			float s00 = share(sp + ivec2(-1, -1), code), s10 = share(sp + ivec2(0, -1), code), s20 = share(sp + ivec2(1, -1), code);
			float s01 = share(sp + ivec2(-1, 0), code), s21 = share(sp + ivec2(1, 0), code);
			float s02 = share(sp + ivec2(-1, 1), code), s12 = share(sp + ivec2(0, 1), code), s22 = share(sp + ivec2(1, 1), code);
			vec2 g = vec2((s20 + 2.0 * s21 + s22) - (s00 + 2.0 * s01 + s02),
				(s02 + 2.0 * s12 + s22) - (s00 + 2.0 * s10 + s20));
			if (length(g) >= 1.5) {
				vec2 n = normalize(g);
				vec2 o = pos - vec2(sp) - 0.5;
				float sd = dot(o, n) + (here.x - 0.5) / (abs(n.x) + abs(n.y));
				float k = clamp(sd * factor + 0.5, 0.0, 1.0);
				float best = 0.2;
				ivec2 q2 = sp;
				for (int y = -1; y <= 1; y++) {
					for (int x = -1; x <= 1; x++) {
						ivec2 d = ivec2(x, y);
						if (d == ivec2(0)) {
							continue;
						}
						float along = dot(normalize(vec2(d)), -n);
						if (along > best && !same(texelFetch(info_tex, clampi(sp + d), 0).y, code)) {
							best = along;
							q2 = sp + d;
						}
					}
				}
				vec4 other = texelFetch(info_tex, clampi(q2), 0);
				if (q2 != sp && other.z < here.z * 0.985) {
					vec2 obp = (vec2(q2) + 0.5) / block;
					vec4 bg = surface_col(TEXTURE, other.y, ivec2(floor(obp)), obp, bsz);
					if (bg.w > 0.5) {
						col = enc(mix(dec(bg.rgb), dec(col), k));
					}
					if (show_edges) {
						col = mix(col, vec3(1.0, 0.0, 0.0), 0.5);
					}
				}
			}
		}
		bool outlined = false;
		if (screen_lines && here.y >= 0.0 && here.y != 56.0 && here.y != 58.0 && here.y != 57.0) {
			// Outline: something well behind this surface (another surface farther away, the sky)
			// - or, for an object, any other surface not in front of it - within an art pixel of
			// this window pixel; the edge placed by coverage, as for the other lines. (Not grass
			// tufts or glowing dots, nor leaf against leaf of a crown; depth is reversed - nearer
			// is larger.)
			float w = block;
			int r = int(ceil(w)) + 1;
			bool obj = here.y >= 64.0;
			float dmin = 1e9;
			for (int y = -r; y <= r; y++) {
				for (int x = -r; x <= r; x++) {
					ivec2 sq = clampi(sp + ivec2(x, y));
					vec4 si = texelFetch(info_tex, sq, 0);
					if (si.y == 56.0 || si.y == 58.0 || (here.y == 59.0 && si.y == 59.0)) {
						continue;
					}
					bool behind = si.y < 0.0 || si.z < here.z * 0.99;
					bool other_obj = obj && !same(si.y, code) && si.z <= here.z * 1.01;
					if (behind || other_obj) {
						float cd = length(vec2(sq) + 0.5 - pos);
						dmin = min(dmin, max(cd - 0.5 + (1.0 - (si.y < 0.0 ? 1.0 : si.x)), 0.0));
					}
				}
			}
			float cover = clamp((w - dmin) * factor + 0.5, 0.0, 1.0);
			if (cover > 0.0) {
				float k = (obj ? max(line_outline_objects, line_outline) : line_outline) * 0.85;
				vec3 lin = dec(col);
				col = enc(mix(lin, lin * pow(1.0 - min(k, 0.95), 3.0), cover));
				outlined = cover > 0.5;
			}
		}
		if (screen_lines && here.y == 57.0) {
			// Foam: decided here too - a water pixel within an art pixel of something standing in
			// the water (another surface at about the water's depth: a bank, a wall's foot, a
			// post; not what's far in front - a deck overhead - or behind), the edge placed by
			// coverage; white at the water's own brightness (the stage's foam)
			float w = block;
			int r = int(ceil(w)) + 1;
			float dmin = 1e9;
			for (int y = -r; y <= r; y++) {
				for (int x = -r; x <= r; x++) {
					ivec2 sq = clampi(sp + ivec2(x, y));
					vec4 si = texelFetch(info_tex, sq, 0);
					if (si.y < 0.0 || si.y == 57.0 || si.y == 58.0 || abs(si.z - here.z) > here.z * 0.006) {
						continue;
					}
					float cd = length(vec2(sq) + 0.5 - pos);
					dmin = min(dmin, max(cd - 0.5 + (1.0 - si.x), 0.0));
				}
			}
			float cover = clamp((w - dmin) * factor + 0.5, 0.0, 1.0);
			if (cover > 0.0) {
				vec3 lin = dec(col);
				float lum = dot(lin, vec3(0.2126, 0.7152, 0.0722));
				vec3 foam = dec(vec3(0.92, 0.97, 1.0) * clamp(lum * 3.0, 0.6, 1.0));
				col = enc(mix(lin, foam, 0.95 * cover));
			}
			outlined = true;  // (the foam is the water's line)
		}
		if (screen_lines && here.y >= 0.0 && !outlined) {
			// (the line this surface's blocks round here carry: lit / dark corner, foam - the
			// outline is drawn above)
			float lc = 0.0;
			for (int y = -1; y <= 1; y++) {
				for (int x = -1; x <= 1; x++) {
					ivec2 n = clamp(q + ivec2(x, y), ivec2(0), ivec2(bsz) - 1);
					float a = texelFetch(TEXTURE, n * int(block), 0).a;
					if (a >= 2.0 && (lc == 0.0 || floor(a) < floor(lc)) && same(block_code(n, bsz), code)) {
						lc = a;
					}
				}
			}
			if (lc >= 2.0 && lc < 4.0) {
				// (how far this window pixel's point is from the edge, in render pixels: the
				// nearest render pixel of another surface - or this one stepped well behind / in
				// front - with the edge placed inside it by coverage: this surface reaches
				// 1 - its share into it; and this surface's own partly covered pixels - the edge
				// at its share across them)
				float w = block;
				int r = int(ceil(w)) + 1;
				float dmin = 1e9;
				for (int y = -r; y <= r; y++) {
					for (int x = -r; x <= r; x++) {
						ivec2 sq = clampi(sp + ivec2(x, y));
						vec4 si = texelFetch(info_tex, sq, 0);
						vec2 c = vec2(sq) + 0.5;
						float cd = length(c - pos);
						if (!same(si.y, code) || abs(si.z - here.z) > here.z * 0.015) {
							dmin = min(dmin, max(cd - 0.5 + (1.0 - si.x), 0.0));
						} else if (si.x < 0.999 && cd > 0.0) {
							dmin = min(dmin, max(cd + si.x - 0.5, 0.0));
						}
					}
				}
				float cover = clamp((w - dmin) * factor + 0.5, 0.0, 1.0);  // (the line's edge anti-aliased at window pixels)
				if (cover > 0.0) {
					float t = floor(lc);
					float k = fract(lc);
					vec3 lin = dec(col);
					// (4: foam - white, at the water's brightness - k + 0.5)
					vec3 lined = t == 4.0 ? dec(vec3(0.92, 0.97, 1.0) * (k + 0.5)) * 0.95 + lin * 0.05
						: t == 2.0 ? dec(lit_lift(col, k)) : lin * pow(1.0 - k, 3.0);
					col = enc(mix(lin, lined, cover));
				}
			}
		}
		vec2 qf = vec2(q);
		if (under_amount > 0.0 && here.z <= 0.0) {
			col = mix(col, vec3(0.012, 0.011, 0.014), under_amount);  // (underground: no sky)
		}
		COLOR = vec4(add_rain(add_shafts(col, qf, bsz), qf, bsz), 1.0);
		if (debug_code >= 0 && int(texelFetch(info_tex, sp, 0).y) == debug_code) {
			COLOR = vec4(1.0, 0.0, 1.0, 1.0);
		}
	} else if (mode < 0) {
		COLOR = vec4(texelFetch(TEXTURE, ivec2(FRAGCOORD.xy), 0).rgb, 1.0);
	} else if (mode == 3) {
		// Window-pixel slide: the picture moved by whole window pixels (the slide rounded to
		// them), blocks read nearest - every block a crisp single colour, no in-between edge
		// colours as it glides; at several window pixels per block the steps look smooth.
		vec2 bsz = max(floor(src_size / block), vec2(1.0));
		vec2 off = round(pixel_offset * factor) / max(factor, 1e-3);  // (render px, on the window grid)
		vec2 win = floor(UV * src_size * factor) + 0.5;  // (this window pixel's centre, window px)
		vec2 bp = (win / max(factor, 1e-3) + off) / block;
		ivec2 q = clamp(ivec2(floor(bp)), ivec2(0), ivec2(bsz) - 1);
		vec3 col = texelFetch(TEXTURE, q * int(block), 0).rgb;
		{
			// (a detail decal - code 125: its render pixel, not its block's)
			ivec2 spd = clampi(ivec2(floor(win / max(factor, 1e-3) + off)));
			// (the pixel stage marks a detail pixel's alpha -1: orthographic, no screen lines)
			vec4 dp = texelFetch(TEXTURE, spd, 0);
			if (dp.a < -0.5) {
				col = dp.rgb;
				if (debug_code == 125) {
					col = vec3(1.0, 0.0, 1.0);
				}
			}
		}
		if (held_code >= 0.0 && UV.x >= held_rect.x && UV.y >= held_rect.y && UV.x <= held_rect.z && UV.y <= held_rect.w) {
			// (the held object read at its own offset; where the slid world shows its pixels -
			// the place it held in the picture, not where the world has glided to - the world's
			// nearest block of something else fills in, at most a block's sliver)
			vec2 offh = round(held_offset * factor) / max(factor, 1e-3);
			vec2 bph = (win / max(factor, 1e-3) + offh) / block;
			ivec2 qh = clamp(ivec2(floor(bph)), ivec2(0), ivec2(bsz) - 1);
			if (same(block_code(qh, bsz), held_code)) {
				col = block_col(TEXTURE, qh, bsz);
				vec4 dh = texelFetch(TEXTURE, clampi(ivec2(floor(win / max(factor, 1e-3) + offh))), 0);
				if (dh.a < -0.5) {
					col = dh.rgb;  // (its detail decal, held with it)
				}
			} else if (same(block_code(q, bsz), held_code)) {
				vec2 away = sign(held_offset - off);
				const ivec2 NB4[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
				float best = -1e9;
				for (int k = 0; k < 4; k++) {
					ivec2 qn = clamp(q + NB4[k], ivec2(0), ivec2(bsz) - 1);
					if (!same(block_code(qn, bsz), held_code)) {
						// (prefer the side the held object moved away from: the world there)
						float score = -dot(vec2(NB4[k]), away);
						if (score > best) {
							best = score;
							col = block_col(TEXTURE, qn, bsz);
						}
					}
				}
			}
		}
		COLOR = vec4(add_rain(add_shafts(col, vec2(q), bsz), vec2(q), bsz), 1.0);
	} else if (mode == 5) {
		vec2 bsz = max(floor(src_size / block), vec2(1.0));
		vec2 uv = UV;
		float inside = 1.0;
		if (crt_mask.y > 0.0) {
			vec2 cc = uv * 2.0 - 1.0;
			cc *= 1.0 + crt_mask.y * vec2(cc.y * cc.y, cc.x * cc.x);
			uv = cc * 0.5 + 0.5;
			inside = (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) ? 0.0 : 1.0;
			uv = clamp(uv, vec2(0.0), vec2(1.0));
		}
		vec2 bp = (uv * src_size + pixel_offset) / block;  // in blocks (the exact slide)
		float ty = bp.y - 0.5;
		float r0 = floor(ty);
		float fy = ty - r0;
		vec3 l0 = crt_line(TEXTURE, int(r0), bp.x, bsz);
		vec3 l1 = crt_line(TEXTURE, int(r0) + 1, bp.x, bsz);
		vec3 col = l0 * crt_beam_at(fy, l0) + l1 * crt_beam_at(1.0 - fy, l1);
		col *= crt_beam.w;
		if (crt_mask.x > 0.0) {
			int m = int(mod(FRAGCOORD.x, 3.0));
			vec3 g = m == 0 ? vec3(1.0, 0.0, 0.0) : (m == 1 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
			col *= mix(vec3(1.0), g * 2.2 + 0.4, crt_mask.x);
		}
		if (crt_mask.z > 0.0) {
			vec2 v = uv * (1.0 - uv);
			col *= mix(1.0, clamp(pow(v.x * v.y * 16.0, 0.25), 0.0, 1.0), crt_mask.z);
		}
		COLOR = vec4(enc(col * inside), 1.0);
	} else if (mode == 2) {
		vec2 bsz = max(floor(src_size / block), vec2(1.0));
		vec2 bp = (UV * src_size + pixel_offset) / block;  // in blocks
		vec2 box = clamp(abs(dFdx(bp)) + abs(dFdy(bp)), vec2(1e-4), vec2(1.0));
		vec2 t = bp - 0.5;
		vec2 i = floor(t);
		vec2 w = smoothstep(vec2(0.0), vec2(1.0), clamp((t - i - 0.5) / box + 0.5, 0.0, 1.0));
		ivec2 q = ivec2(i);
		ivec2 bmax = ivec2(bsz) - 1;
		int b = int(block);
		vec3 a = dec(texelFetch(TEXTURE, clamp(q, ivec2(0), bmax) * b, 0).rgb);
		vec3 bb = dec(texelFetch(TEXTURE, clamp(q + ivec2(1, 0), ivec2(0), bmax) * b, 0).rgb);
		vec3 c2 = dec(texelFetch(TEXTURE, clamp(q + ivec2(0, 1), ivec2(0), bmax) * b, 0).rgb);
		vec3 d = dec(texelFetch(TEXTURE, clamp(q + ivec2(1, 1), ivec2(0), bmax) * b, 0).rgb);
		COLOR = vec4(enc(mix(mix(a, bb, w.x), mix(c2, d, w.x), w.y)), 1.0);
	} else {
		vec2 pos = UV * src_size + pixel_offset;  // in render pixels
		ivec2 sp = clampi(ivec2(floor(pos)));
		vec3 c = texelFetch(TEXTURE, sp, 0).rgb;
		vec4 here = texelFetch(info_tex, sp, 0);
		vec3 col = c;
		if (mode == 1 && here.x < 0.999 && here.y >= 0.0) {
			float code = here.y;
			float s00 = share(sp + ivec2(-1, -1), code), s10 = share(sp + ivec2(0, -1), code), s20 = share(sp + ivec2(1, -1), code);
			float s01 = share(sp + ivec2(-1, 0), code), s21 = share(sp + ivec2(1, 0), code);
			float s02 = share(sp + ivec2(-1, 1), code), s12 = share(sp + ivec2(0, 1), code), s22 = share(sp + ivec2(1, 1), code);
			vec2 g = vec2((s20 + 2.0 * s21 + s22) - (s00 + 2.0 * s01 + s02),
				(s02 + 2.0 * s12 + s22) - (s00 + 2.0 * s10 + s20));
			if (length(g) >= 1.5) {
				vec2 n = normalize(g);
				vec2 o = pos - vec2(sp) - 0.5;
				float s = dot(o, n) + (here.x - 0.5) / (abs(n.x) + abs(n.y));
				float k = clamp(s * factor + 0.5, 0.0, 1.0);
				float best = 0.2;
				ivec2 q = sp;
				for (int y = -1; y <= 1; y++) {
					for (int x = -1; x <= 1; x++) {
						ivec2 d = ivec2(x, y);
						if (d == ivec2(0)) {
							continue;
						}
						float along = dot(normalize(vec2(d)), -n);
						if (along > best && !same(texelFetch(info_tex, clampi(sp + d), 0).y, code)) {
							best = along;
							q = sp + d;
						}
					}
				}
				if (q != sp && texelFetch(info_tex, clampi(q), 0).z < here.z * 0.985) {
					vec3 bg = texelFetch(TEXTURE, clampi(q), 0).rgb;
					col = enc(mix(dec(bg), dec(c), k));
					if (show_edges) {
						col = mix(col, vec3(1.0, 0.0, 0.0), 0.5);
					}
				}
			}
		}
		COLOR = vec4(col, 1.0);
	}
	if (phosphor.x > 0.0) {
		COLOR.rgb = phosphor_mask(COLOR.rgb, FRAGCOORD.xy);
	}
}
