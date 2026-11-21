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
// The part of the picture shown (render px; modes 3 / 4): from `inset`, `shown_size` across
// (0: all of it) - the perspective warp's overscan leaves a margin round it.
uniform vec2 inset = vec2(0.0);
// Perspective pixel camera (mode 3): each depth glides by its own remainder - the picture's
// alpha holds each pixel's distance (m; 0 none: the backdrop). x, y the camera's true place
// across the view, z its focal depth (0: off), w a pixel there (m).
uniform vec4 persp_snap = vec4(0.0);
uniform vec2 shown_size = vec2(0.0);
// Mode 2: sharp anti-aliased upscale of pixel-art blocks (`block` render pixels each - the
// pixel-art stage's resolve factor): each window pixel the coverage-weighted blend of the
// blocks under it, quadratic window (t3ssel8r's sharp filter) - whole-number scales sharp,
// fractional scales and the snapped camera's sub-pixel shift without uneven pixel widths.
uniform float block = 1.0;
// Light shafts (pixel-art rooms, mode 3): x strength (0 off), y the shafts' screen angle
// (radians, the sun's direction on screen), z time (s), w dust (0..1). Soft diagonal bands of
// warm light and drifting dust over the picture, worked out per game pixel in a few steps.
uniform vec4 shafts = vec4(0.0);

float shaft_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Rain (pixel-art rooms, mode 3): x amount (0 off), y slant (pixels across per pixel down),
// z time (s). Thin streaks a pixel wide falling at 24 fps steps, a splash where each lands.
uniform vec4 rain = vec4(0.0);

vec3 add_rain(vec3 c, vec2 q, vec2 bsz) {
	if (rain.x <= 0.01) {
		return c;
	}
	float t = floor(rain.z * 24.0) / 24.0;
	// shear so slanted streaks stay in one column of their own space
	float sx = q.x - q.y * rain.y;
	float col = floor(sx / 2.0);  // (a streak lane every 2 pixels)
	if (mod(sx, 2.0) >= 1.0) {
		return c;
	}
	float h = shaft_hash(vec2(col, 17.0));
	if (h > min(rain.x * 1.6, 0.95)) {
		return c;  // (lanes in use: more as it rains harder)
	}
	float speed = 260.0 + 140.0 * h;   // pixels per second
	float span = bsz.y + 60.0;
	float head = mod(t * speed + h * span * 7.0, span) - 30.0;
	float len = 6.0 + floor(h * 6.0);
	float dy = head - q.y;
	if (dy >= 0.0 && dy < len) {
		return mix(c, vec3(0.86, 0.92, 1.0), 0.5 * (1.0 - dy / len) + 0.2);
	}
	// a splash: a few frames where the streak's head would end (its lane's landing row)
	float land = floor(bsz.y * (0.45 + 0.5 * shaft_hash(vec2(col, floor((t * speed + h * span * 7.0) / span)))));
	float since = head - land;
	if (since > 0.0 && since < speed / 12.0 && abs(q.y - land) < 0.5 && abs(sx - col * 3.0 - 0.5) < 2.0) {
		return mix(c, vec3(0.9, 0.94, 1.0), 0.5);
	}
	return c;
}

vec3 add_shafts(vec3 c, vec2 q, vec2 bsz) {
	if (shafts.x <= 0.0) {
		return c;
	}
	vec2 dir = vec2(cos(shafts.y), sin(shafts.y));
	vec2 perp = vec2(-dir.y, dir.x);
	float across = dot(q, perp) / bsz.y;   // (screen heights across the bands)
	float along = dot(q, dir) / bsz.y;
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
	vec2 g = floor(q + dir * t * 3.0);
	if (shafts.w > 0.0 && b >= 0.5 && shaft_hash(g) < 0.0009 * shafts.w) {
		c = mix(c, vec3(1.0, 0.98, 0.88), 0.6);
	}
	return c;
}

vec3 dec(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 enc(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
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

void fragment() {
	if (mode == 4) {
		// Pixel art with coverage anti-aliasing: the blocks' colours, but silhouettes where the
		// polygons really run - each window pixel takes the colour of the surface covering its
		// render pixel (the block of that surface beside it, where its own block went to the
		// other surface), and within a render pixel the edge is placed from its coverage share
		// (the edge upscale's rule), the two surfaces' colours blended across it.
		vec2 bsz = max(floor(src_size / block), vec2(1.0));
		vec2 off = round(pixel_offset * factor) / max(factor, 1e-3);
		vec2 win = floor(UV * (shown_size.x > 0.0 ? shown_size : src_size) * factor) + 0.5;
		vec2 pos = win / max(factor, 1e-3) + off + inset;  // (render px)
		ivec2 sp = clampi(ivec2(floor(pos)));
		vec2 bp = pos / block;
		ivec2 q = clamp(ivec2(floor(bp)), ivec2(0), ivec2(bsz) - 1);
		vec4 here = texelFetch(info_tex, sp, 0);
		float code = here.y;
		vec3 col = surface_col(TEXTURE, code, q, bp, bsz).rgb;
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
		vec2 qf = vec2(q);
		COLOR = vec4(add_rain(add_shafts(col, qf, bsz), qf, bsz), 1.0);
	} else if (mode < 0) {
		COLOR = vec4(texelFetch(TEXTURE, ivec2(FRAGCOORD.xy), 0).rgb, 1.0);
	} else if (mode == 3) {
		// Window-pixel slide: the picture moved by whole window pixels (the slide rounded to
		// them), blocks read nearest - every block a crisp single colour, no in-between edge
		// colours as it glides; at several window pixels per block the steps look smooth.
		vec2 bsz = max(floor(src_size / block), vec2(1.0));
		vec2 off = round(pixel_offset * factor) / max(factor, 1e-3);  // (render px, on the window grid)
		vec2 win = floor(UV * (shown_size.x > 0.0 ? shown_size : src_size) * factor) + 0.5;  // (this window pixel's centre, window px)
		vec2 bp = (win / max(factor, 1e-3) + off + inset) / block;
		ivec2 q = clamp(ivec2(floor(bp)), ivec2(0), ivec2(bsz) - 1);
		if (persp_snap.z > 0.0) {
			// (this pixel's depth: the camera's remainder on that depth's own grid - the render
			// holds each depth snapped on it - so every depth glides at its own rate)
			float z = texelFetch(TEXTURE, q * int(block), 0).a;
			if (z > 0.01) {
				float pz = persp_snap.w * z / persp_snap.z;
				vec2 cz = persp_snap.xy / pz;
				vec2 rem = (cz - round(cz)) * vec2(1.0, -1.0) * block;  // (render px)
				vec2 offz = round(rem * factor) / max(factor, 1e-3);
				bp = (win / max(factor, 1e-3) + offz + inset) / block;
				q = clamp(ivec2(floor(bp)), ivec2(0), ivec2(bsz) - 1);
			}
		}
		COLOR = vec4(add_rain(add_shafts(texelFetch(TEXTURE, q * int(block), 0).rgb, vec2(q), bsz), vec2(q), bsz), 1.0);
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
}
