#[compute]
#version 450
// N64VideoOut, 3D pixel art (PixelArt), from the RDP emulation's per-pixel data: the coverage
// pass's front tag (object ID / level facing + brush) and the front surface's coverage, and
// the full-precision depth. Three stages:
//  0 Coverage-majority resolve: the picture is rendered at `factor` x the pixel-art size;
//    each pixel-art pixel (a factor x factor block) takes the surface whose RDP coverage
//    holds most of the block, its colour the average of that surface's samples only, its
//    depth the surface's nearest - no nearest-sample flicker, lines stay put as the view
//    glides. -> block colour + block info (coverage, code, raw depth).
//  1 The look, per block: facet light (depth-rebuilt normal against the sun, in a few
//    dithered steps), flat-surface smoothing, tone bands with ordered-dither boundaries (the
//    RDP's 4 x 4 magic square), and the one-pixel edges:
//    - silhouette: a neighbour well behind (or another object), on the near surface's block
//      only where its coverage holds the block (>= coverage_own) - slivers don't take it.
//    - convex crease (neighbour behind this face's plane): a bright line on the face turned
//      more to the light; concave: a dark line on the less lit face.
//  2 The blocks written back over the full-size colour (the screen layer enlarges it as
//    nearest blocks).

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform restrict image2D color;        // full size
layout(rgba16f, set = 0, binding = 1) uniform restrict readonly image2D info;  // full: cov, code (-1 untagged), raw depth (16-bit)
layout(set = 0, binding = 2) uniform sampler2D depth_tex;                    // full: raw depth (resolved)
layout(rgba16f, set = 0, binding = 3) uniform restrict image2D bcol;         // blocks: colour
layout(rgba32f, set = 0, binding = 4) uniform restrict image2D binfo;        // blocks: coverage share, code, raw depth
layout(rgba16f, set = 0, binding = 5) uniform restrict image2D bout;         // blocks: result
// Temporal stabiliser history (ping-pong: read one pair, write the other).
layout(rgba16f, set = 0, binding = 7) uniform restrict readonly image2D hist_col_in;    // rgb, frames a change has held
layout(rgba32f, set = 0, binding = 8) uniform restrict readonly image2D hist_info_in;   // code, view distance
layout(rgba16f, set = 0, binding = 9) uniform restrict writeonly image2D hist_col_out;
layout(rgba32f, set = 0, binding = 10) uniform restrict writeonly image2D hist_info_out;
// Exact surface normals (the engine's depth pre-pass normal buffer, view space, resolved).
layout(set = 0, binding = 11) uniform sampler2D normal_tex;
layout(rgba16f, set = 0, binding = 12) uniform restrict image2D bnrm;   // blocks: normal xyz, w 1 valid
layout(rgba16f, set = 0, binding = 13) uniform restrict image2D bedge;  // blocks: edge type (0 none, 1 silhouette, 2 lit corner, 3 dark corner)
layout(r32ui, set = 0, binding = 14) uniform restrict uimage2D pwarp;   // blocks: the warp's splat (depth << 19 | source block)
layout(rgba32f, set = 0, binding = 15) uniform restrict image2D bfinal;  // blocks: this pass's finished colour, a = distance (1e9 backdrop)
layout(rgba32f, set = 0, binding = 16) uniform restrict readonly image2D ofinal;  // the orthographic source pass's bfinal
layout(set = 0, binding = 6, std140) uniform Px {
	vec4 v[54];  // 12 settings, up to 32 palette colours (OKLab), the warp, the ortho source, extras
} px;
layout(push_constant, std430) uniform Params {
	vec2 size;     // full size
	float stage;
	float ortho;   // 1: orthographic projection (raw depth linear)
	vec4 proj;     // |P00|, |P11|, P22, P32
	vec4 temporal; // xy: where this frame's blocks were last frame (block offset), z: camera moved along the view (m), w: 1 history valid / 0 reset
	vec4 temporal2; // x: frames a change must hold (0 off), y: depth tolerance (m), z: debug, w: 1 normal buffer bound
	vec4 m0;        // this frame's view space -> last frame's (3 x 4 rows): each block reprojected
	vec4 m1;
	vec4 m2;
} p;

// (px.v layout - PixelArt.ubo())
#define OUTLINE px.v[0].x
#define OUTLINE_DEPTH px.v[0].y
#define OUTLINE_OBJECTS px.v[0].z
#define HIGHLIGHT px.v[0].w
#define BANDS px.v[1].x
#define BAND_SOFT px.v[1].y
#define SHADOW_AMOUNT px.v[1].z
#define SATURATION px.v[1].w
#define SHADOW_TINT px.v[2].xyz
#define SHOW px.v[2].w
#define FLATTEN px.v[3].x
#define FLATTEN_RADIUS px.v[3].y
#define EXPOSURE px.v[3].z
#define FACTOR px.v[3].w
#define LIGHT px.v[4].xyz
#define CREASE px.v[4].w
#define CREASE_THRESHOLD px.v[5].x
#define COVERAGE_OWN px.v[5].y
#define HAS_DEPTH px.v[5].z
#define DITHER px.v[5].w
#define FACET px.v[6].x
#define FACET_STEPS px.v[6].y
#define FACET_AMBIENT px.v[6].z
#define PALETTE_N px.v[6].w
#define HIGHLIGHT_TINT px.v[7].xyz
#define HIGHLIGHT_SHIFT px.v[7].w
#define CLEANUP_V px.v[8].x
#define NIGHT_FLOOR px.v[8].y
#define TIME_TINT px.v[9].xyz
#define VIEW_UP vec3(px.v[8].z, px.v[8].w, px.v[9].w)
#define RAMP_BELL px.v[10].x
#define BEVEL px.v[10].y
#define THIN_RESCUE px.v[10].z
#define FORM_RULES px.v[10].w
// Objects' inner lines (lit-edge highlights, creases, bevels) - 1 as the room's, 0 none
// (characters as flat colour blocks inside their outline).
#define OBJECT_DETAIL px.v[11].x
// A room's vignette: the picture's corners darkened (0 none .. 1 strong).
#define VIGNETTE px.v[11].y
// A room's glow: bright pixels bleeding light into those round them, in a few stepped tones
// (0 off); and its textures softened (0 off .. 1 a full neighbour blend, within each surface).
// Worked out per pixel-art pixel, so the picture stays crisp pixels.
#define BLOOM px.v[11].z
#define SOFTEN px.v[11].w
// Perspective warp: x the virtual camera's distance in front of the focal plane (m), y / z the
// march's near / far (m along the view), w on.
#define WARP px.v[44]
// Orthographic source (perspective camera): x on, y / z the source view's half width / height
// (m), w depth tolerance (m); 47-49 world -> source view rows; 50-52 this view -> world rows.
#define OSRC px.v[46]
// Baked edges (n64/pixel_art/baked_edges): x on - the room's surfaces draw their own one-pixel
// lines (pixel_surface PX_EDGES, as the normal buffer's roughness), stage 1 takes them as they are.
#define BAKED_EDGES px.v[45].x
// Screen lines (n64/pixel_art/screen_lines): the one-pixel lines (outline, lit / dark corner)
// not painted into the blocks - each block's line passed on in its alpha (type + amount:
// 1 outline, 2 lit, 3 dark; the fraction its strength) for the screen layer to draw along the
// polygons' own edges at window resolution (n64_upscale_layer mode 4).
#define SCREEN_LINES px.v[45].y
// Outline width in pixels (PixelArt.outline_width): a silhouette's line grown inwards over
// the nearer surface's own pixels (1: the one-pixel line).
#define OUTLINE_WIDTH px.v[53].x
#define NO_OUTLINE_CODE px.v[53].y  // (an object drawn without its outline: -1 none)

// A step's height (metres) that marks its nosing as an edge: about a game pixel (0.074 m).
#define STEP_EDGE 0.1
// Surface code of pixel-art grass (pixel_grass.gdshader): unused by levels (0..47) and
// objects (64..127).
#define GRASS_CODE 56.0
// Surface code of pixel-art water (pixel_water.gdshader): its own palette slots.
#define WATER_CODE 57.0
// How near in depth (metres) something beside the water must be to meet it (foam there).
#define WATER_FOAM_DEPTH 0.5
// Surface code of glowing pixels (n64_actor `glow`: eyes): their own colour as drawn - no
// edges, bands, palette or hour's tint (they stay lit at night).
#define GLOW_CODE 58.0
// Surface code of effects drawn as light (n64_fx_glow.gdshader: sword trails, hit streaks,
// rings): like GLOW - their own colour, no edges, bands, palette or tint - but areas, not
// dots: a block a quarter or more covered by them takes their colour.
#define FX_CODE 55.0
#define FX_SHARE 0.25
// Surface code of pixel-art leaves (pixel_surface PX_LEAVES): a tree's blobs are one crown -
// no outline where one stands a little in front of another (up to LEAF_DEPTH metres).
#define LEAF_CODE 59.0
// Surface code of detail decals (n64_actor `detail_part`: the wanderer's back emblem): an
// object, but its samples are kept at the full render size (toned as their block) - no edge
// against the object it's on.
#define DETAIL_CODE 125.0
#define LEAF_DEPTH 0.9
// A face turned further from the camera than this (view-space normal z) is seen edge-on: a
// sliver, not a face of the picture (about 80 degrees off).
#define GRAZING 0.17

ivec2 bsize() {
	return (ivec2(p.size) + int(FACTOR) - 1) / int(FACTOR);
}

// Distance along the view (metres) from raw reversed-Z depth; sky / nothing: far.
float dist(float raw) {
	if (raw <= 0.0) {
		return 1e6;
	}
	return p.ortho > 0.5 ? (p.proj.w - raw) / p.proj.z : p.proj.w / (raw + p.proj.z);
}

vec4 binfo_at(ivec2 q) {
	return imageLoad(binfo, clamp(q, ivec2(0), bsize() - 1));
}

// View-space position of block q (its surface's depth).
vec3 vpos(ivec2 q) {
	float z = dist(binfo_at(q).z);
	vec2 ndc = (vec2(q) + 0.5) / vec2(bsize()) * 2.0 - 1.0;
	if (p.ortho > 0.5) {
		return vec3(ndc.x / p.proj.x, -ndc.y / p.proj.y, -z);
	}
	return vec3(ndc.x * z / p.proj.x, -ndc.y * z / p.proj.y, -z);
}

// Normal at block q (one-sided differences, the smaller step: no smearing across edges).
vec3 vnormal(ivec2 q) {
	vec3 c = vpos(q);
	vec3 r = vpos(q + ivec2(1, 0)) - c;
	vec3 l = c - vpos(q - ivec2(1, 0));
	vec3 u = vpos(q + ivec2(0, 1)) - c;
	vec3 d = c - vpos(q - ivec2(0, 1));
	vec3 dx = abs(r.z) < abs(l.z) ? r : l;
	vec3 dy = abs(u.z) < abs(d.z) ? u : d;
	vec3 n = normalize(cross(dx, dy));
	return n.z < 0.0 ? -n : n;
}

// A block's normal: the engine's exact one when bound, else rebuilt from depth.
vec3 bnormal(ivec2 q) {
	vec4 nb = imageLoad(bnrm, clamp(q, ivec2(0), bsize() - 1));
	return nb.w > 0.5 ? nb.xyz : vnormal(q);
}

// The RDP's 4 x 4 magic-square dither threshold (0..1).
float magic(ivec2 q) {
	ivec2 m = q & 3;
	int t[16] = int[16](0, 6, 1, 7, 4, 2, 5, 3, 1, 7, 0, 6, 5, 3, 4, 2);
	return (float(t[m.y * 4 + m.x]) + 0.5) / 8.0;
}

// OKLab (linear sRGB in).
vec3 to_lab(vec3 c) {
	float l = 0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b;
	float m = 0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b;
	float s = 0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b;
	l = pow(max(l, 0.0), 1.0 / 3.0);
	m = pow(max(m, 0.0), 1.0 / 3.0);
	s = pow(max(s, 0.0), 1.0 / 3.0);
	return vec3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s);
}

vec3 from_lab(vec3 c) {
	float l = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z;
	float m = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z;
	float s = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z;
	l = l * l * l;
	m = m * m * m;
	s = s * s * s;
	return vec3(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
		-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
		-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
}

bool is_object(float code) {
	return code >= 64.0;
}

// Stage 0: the block's majority surface by coverage.
void resolve_block(ivec2 b) {
	int f = int(FACTOR);
	float codes[16];
	float weight[16];
	vec3 sums[16];
	float raws[16];
	vec3 nsum[16];
	float wsum[16];
	vec3 ecnt[16];  // (baked edges: the surface's samples on an outline / lit / dark line)
	int n = 0;
	for (int j = 0; j < f; j++) {
		for (int i = 0; i < f; i++) {
			ivec2 q = min(b * f + ivec2(i, j), ivec2(p.size) - 1);
			vec4 inf = imageLoad(info, q);
			float raw = HAS_DEPTH > 0.5 ? texelFetch(depth_tex, q, 0).r : inf.z;
			// (every sample counts once for the surface in it: weighting by coverage made the
			// background decide where an edge falls - empty sky counted whole, the ground behind
			// an edge only its partial coverage - so one straight edge stepped a pixel wherever
			// what was behind it changed)
			float w = 1.0;
			int k = 0;
			while (k < n && codes[k] != inf.y) {
				k++;
			}
			if (k == n && n < 16) {
				codes[n] = inf.y;
				weight[n] = 0.0;
				sums[n] = vec3(0.0);
				raws[n] = 0.0;
				nsum[n] = vec3(0.0);
				wsum[n] = 0.0;
				ecnt[n] = vec3(0.0);
				n++;
			}
			weight[k] += w;
			// (a face seen edge-on - a box's side when the camera looks square at it - shows
			// as a sliver a render pixel wide: it gives the block no colour or normal while a
			// face that's really seen shares the block; it's not a face of the picture)
			float seen = 1.0;
			vec3 nq = vec3(0.0, 0.0, 1.0);
			if (p.temporal2.w > 0.5) {
				vec4 nr = texelFetch(normal_tex, q, 0);
				nq = normalize(nr.xyz * 2.0 - 1.0);
				seen = smoothstep(GRAZING * 0.5, GRAZING, nq.z);
				if (BAKED_EDGES > 0.5) {
					// (roughness * 127 / 255 for static meshes: 1 none, (t - 0.5) / 4 type t)
					float r = nr.w * 255.0 / 127.0;
					if (r < 0.8) {
						ecnt[k][clamp(int(floor(r * 4.0)), 0, 2)] += 1.0;  // (0.125 outline, 0.375 lit, 0.625 dark)
					}
				}
			}
			float ws = w * max(seen, 1e-3);
			sums[k] += imageLoad(color, q).rgb * ws;
			nsum[k] += nq * ws;
			wsum[k] += ws;
			raws[k] = max(raws[k], raw);
		}
	}
	int best = 0;
	for (int k = 1; k < n; k++) {
		// (ties - half a pixel each side of an edge - go to the farther surface: the nearer one
		// took them, and every stepped edge came out a pixel fat - 4-connected - then lost a
		// pixel a step to thinning, leaving the surface's own colour outside its outline. Thin
		// parts still keep their pixel: the rescue below.)
		if (weight[k] > weight[best] + 1e-4 || (abs(weight[k] - weight[best]) <= 1e-4 && raws[k] < raws[best])) {
			best = k;
		}
	}
	// An effect drawn as light (FX_CODE): the block takes its colour as drawn once enough of it
	// is covered (read as a glowing pixel from here on: GLOW_CODE).
	for (int k = 0; k < n; k++) {
		if (codes[k] != FX_CODE || weight[k] < FX_SHARE * float(f * f)) {
			continue;
		}
		vec3 fc = vec3(0.0);
		float fn = 0.0;
		for (int j = 0; j < f; j++) {
			for (int i = 0; i < f; i++) {
				ivec2 q = min(b * f + ivec2(i, j), ivec2(p.size) - 1);
				if (imageLoad(info, q).y == FX_CODE) {
					fc += imageLoad(color, q).rgb;
					fn += 1.0;
				}
			}
		}
		imageStore(bnrm, b, vec4(0.0, 0.0, 1.0, p.temporal2.w));
		imageStore(bcol, b, vec4(fc / max(fn, 1.0), 1.0));
		imageStore(binfo, b, vec4(1.0, GLOW_CODE, raws[k], 0.0));
		return;
	}
	// A glowing dot (an eye: GLOW_CODE) is exactly one pixel: the block holding most of it takes
	// it outright - the dot is far smaller than a block, so it never wins a majority - and the
	// neighbouring blocks it spills into don't (ties go left / up).
	for (int k = 0; k < n; k++) {
		if (codes[k] != GLOW_CODE) {
			continue;
		}
		float mine = weight[k];
		bool take = true;
		const ivec2 N4[4] = ivec2[4](ivec2(-1, 0), ivec2(0, -1), ivec2(1, 0), ivec2(0, 1));
		for (int m = 0; m < 4 && take; m++) {
			float theirs = 0.0;
			for (int j = 0; j < f; j++) {
				for (int i = 0; i < f; i++) {
					ivec2 q = clamp((b + N4[m]) * f + ivec2(i, j), ivec2(0), ivec2(p.size) - 1);
					if (imageLoad(info, q).y == GLOW_CODE) {
						theirs += 1.0;
					}
				}
			}
			take = m < 2 ? mine > theirs : mine >= theirs;
		}
		if (take) {
			// (its colour a plain mean of its samples: the edge-on weighting - normals of a dot
			// a sample or two across - came out zero or NaN at some angles: black eyes)
			vec3 gc = vec3(0.0);
			float gn = 0.0;
			for (int j = 0; j < f; j++) {
				for (int i = 0; i < f; i++) {
					ivec2 q = min(b * f + ivec2(i, j), ivec2(p.size) - 1);
					if (imageLoad(info, q).y == GLOW_CODE) {
						gc += imageLoad(color, q).rgb;
						gn += 1.0;
					}
				}
			}
			imageStore(bnrm, b, vec4(0.0, 0.0, 1.0, p.temporal2.w));
			imageStore(bcol, b, vec4(gc / max(gn, 1.0), 1.0));
			imageStore(binfo, b, vec4(1.0, GLOW_CODE, raws[k], 0.0));
			return;
		}
		// (a block next door holds more of it: here it's out of the vote and the rescue, else
		// a tie went to it here too - a second, black pixel)
		weight[k] = -1.0;
		codes[k] = -1000.0;
		if (best == k && n > 1) {
			// (the vote again without it)
			best = k == 0 ? 1 : 0;
			for (int o = 0; o < n; o++) {
				if (o != k && (weight[o] > weight[best] + 1e-4 || (abs(weight[o] - weight[best]) <= 1e-4 && raws[o] < raws[best]))) {
					best = o;
				}
			}
		}
	}
	// Thin-feature rescue (the rope shader's 1-pixel minimum, for every shape): a surface in
	// front of the winner that is thin around here - a pole, a rail, a wire: it fills only a
	// narrow strip of the 3 x 3 blocks round this one - takes the block, so it never breaks
	// into gaps. Big objects' edges (about half the neighbourhood) keep the majority vote.
	if (THIN_RESCUE > 0.5 && codes[best] >= -1.0) {
		float best_d = dist(raws[best]);
		int pick = -1;
		for (int k = 0; k < n; k++) {
			// (not leaves: a crown's edge slivers aren't a rope to keep whole - they came out as
			// lone pixels beside it, outlined dark)
			if (k == best || codes[k] < 0.0 || codes[k] == LEAF_CODE || dist(raws[k]) > best_d - OUTLINE_DEPTH) {
				continue;
			}
			if (pick >= 0 && raws[k] <= raws[pick]) {
				continue;  // (the nearest thin one)
			}
			int cnt = 0;
			for (int j = -f; j < 2 * f; j++) {
				for (int i = -f; i < 2 * f; i++) {
					ivec2 q = clamp(b * f + ivec2(i, j), ivec2(0), ivec2(p.size) - 1);
					if (imageLoad(info, q).y == codes[k]) {
						cnt++;
					}
				}
			}
			// (not the corner of a solid body: a box's side face, at the very tip of its corner,
			// also fills only a little of the 3 blocks round - but it fills most of a block next
			// door, where it's solid. A thin part - a rope, a pole - never fills more than half
			// of any block, so it keeps its rescue; the corner went to the face as a spur, a
			// pixel sticking out past the silhouette.)
			bool solid = false;
			for (int by = -1; by <= 1 && !solid; by++) {
				for (int bx = -1; bx <= 1 && !solid; bx++) {
					if (bx == 0 && by == 0) {
						continue;
					}
					int own = 0;
					for (int j = 0; j < f; j++) {
						for (int i = 0; i < f; i++) {
							ivec2 q = clamp((b + ivec2(bx, by)) * f + ivec2(i, j), ivec2(0), ivec2(p.size) - 1);
							if (imageLoad(info, q).y == codes[k]) {
								own++;
							}
						}
					}
					solid = own * 2 > f * f;
				}
			}
			if (cnt <= 3 * f + f && !solid) {  // (about a one-render-pixel-wide strip through the 3 blocks)
				pick = k;
			}
		}
		if (pick >= 0) {
			best = pick;
		}
	}
	imageStore(bnrm, b, vec4(length(nsum[best]) > 1e-4 ? normalize(nsum[best]) : vec3(0.0, 0.0, 1.0), p.temporal2.w));
	imageStore(bcol, b, vec4(sums[best] / max(wsum[best], 1e-6), 1.0));
	// (baked edges: the line the winner's samples mostly lie on - the outline first, then lit,
	// then dark - else none; w = type + 1, 0 none)
	float be = 0.0;
	if (BAKED_EDGES > 0.5) {
		float half_w = weight[best] * 0.5;
		be = ecnt[best].x > half_w ? 2.0 : (ecnt[best].y > half_w ? 3.0 : (ecnt[best].z > half_w ? 4.0 : 0.0));
	}
	imageStore(binfo, b, vec4(clamp(weight[best] / float(f * f), 0.0, 1.0), codes[best], raws[best], be));
}

// Stage 1: edges as boundaries between regions (exact normals, depth, tags): each boundary
// between two neighbouring blocks gets exactly one owner - the nearer surface for a
// silhouette, the more lit face for a convex corner, the less lit for a concave one (ties: the
// +x / +y side) - so every edge is one continuous line, never a threshold test that drops
// pixels along a diagonal.
void mark_edges(ivec2 xy) {
	vec4 here = binfo_at(xy);
	float code = here.y;
	float t = 0.0;
	// (GRASS_CODE: pixel-art grass sprites - no edges of their own; a tuft standing in front
	// of the ground isn't a silhouette to outline or a step to highlight)
	if (BAKED_EDGES > 0.5 && code >= 0.0 && !is_object(code) && code != GRASS_CODE && code != GLOW_CODE && code != LEAF_CODE && code != WATER_CODE) {
		// (the room's surfaces drew their own lines: taken as they are - only against an
		// object nearby, the outline goes on as before)
		t = max(here.w - 1.0, 0.0);
		if (t == 2.0 && HIGHLIGHT <= 0.0 || t == 3.0 && CREASE <= 0.0) {
			t = 0.0;
		}
	} else if (code >= 0.0 && code != GRASS_CODE && code != GLOW_CODE) {
		const ivec2 N4[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
		vec3 L = normalize(LIGHT);
		float d = dist(here.z);
		vec3 P = vpos(xy);
		vec3 N = bnormal(xy);
		float lit = dot(N, L);
		float tol = OUTLINE_DEPTH * (1.0 + d * 0.02);
		for (int k = 0; k < 4; k++) {
			ivec2 q = xy + N4[k];
			vec4 n = binfo_at(q);
			if (n.y == GRASS_CODE || n.y == GLOW_CODE) {
				continue;  // (grass in front or behind, a glowing eye: no edge against it)
			}
			float gap = dist(n.z) - d;
			if (code == LEAF_CODE && n.y == LEAF_CODE && abs(gap) < LEAF_DEPTH) {
				continue;  // (blob in front of blob, in one crown)
			}
			bool other_obj = OUTLINE_OBJECTS > 0.0 && n.y != code && (is_object(code) || is_object(n.y))
				&& code != DETAIL_CODE && n.y != DETAIL_CODE;  // (a decal is part of what it's on)
			if (gap > tol || n.y < 0.0 || (other_obj && gap > tol * 0.25)) {
				t = 1.0;  // (we're the nearer surface: the outline is ours)
				break;
			}
			if (gap < -tol || (other_obj && gap < -tol * 0.25)) {
				continue;  // (the neighbour's outline)
			}
			if (other_obj) {
				// Touching (a shape standing on the ground): the outline goes to the one that
				// isn't the ground - the surface facing up less (ties: the higher code).
				float up_here = dot(N, VIEW_UP);
				float up_there = dot(bnormal(q), VIEW_UP);
				if (up_here < up_there - 0.05 || (abs(up_here - up_there) <= 0.05 && code > n.y)) {
					t = 1.0;
					break;
				}
				continue;
			}
			vec3 Nq = bnormal(q);
			vec3 Pq = vpos(q);
			// A step: the neighbour faces the same way but lies on a lower parallel plane (a
			// stair's tread seen from above and behind, the lower tread past its nosing; a
			// ledge onto the floor below) - a depth jump too small for an outline, no change of
			// normal for a crease. The nosing is a convex corner whose other face is hidden: the
			// nearer surface owns it and catches the highlight, as the front view's crease does.
			if (gap > 0.0 && n.y == code && 1.0 - dot(N, Nq) < CREASE_THRESHOLD && dot(P - Pq, N) > STEP_EDGE) {
				if (HIGHLIGHT > 0.0) {
					t = max(t, 2.0);
				}
				continue;
			}
			if (1.0 - dot(N, Nq) < CREASE_THRESHOLD) {
				continue;
			}
			// (a crease needs both faces seen: against an edge-on sliver it's the silhouette,
			// whose outline is drawn already - a highlight beside it doubles the edge)
			if (Nq.z < GRAZING || N.z < GRAZING) {
				continue;
			}
			bool convex = dot(Pq - P, N) + dot(P - Pq, Nq) < 0.0;
			float lq = dot(Nq, L);
			bool tie_ours = k == 0 || k == 2;
			if (convex && HIGHLIGHT > 0.0 && (lit > lq + 1e-3 || (abs(lit - lq) <= 1e-3 && tie_ours))) {
				t = max(t, 2.0);
			} else if (!convex && CREASE > 0.0 && (lit < lq - 1e-3 || (abs(lit - lq) <= 1e-3 && tie_ours)) && t < 2.0) {
				t = 3.0;
			}
		}
		if (t == 1.0 && code == NO_OUTLINE_CODE) {
			t = 0.0;  // (this object goes without its outline)
		}
	}
	imageStore(bedge, xy, vec4(t, 0.0, 0.0, 0.0));
}

float edge_at(ivec2 q) {
	if (px.v[45].z > 0.5 || any(lessThan(q, ivec2(0))) || any(greaterThanEqual(q, bsize()))) {
		return 0.0;
	}
	return imageLoad(bedge, q).x;
}

// Pixel-perfect thinning: a traced boundary is 4-connected - every diagonal step an L of
// three pixels. The corner of each L (its vertical neighbour below, its horizontal one
// beside, the diagonal between them empty, nothing else) is dropped: lines 1 pixel wide,
// 8-connected, unbroken (the dropped corner's neighbours keep theirs, so no gap opens).
float edge_thin(ivec2 xy) {
	float t = edge_at(xy);
	if (t == 0.0) {
		return 0.0;
	}
	bool l = edge_at(xy + ivec2(-1, 0)) == t, r = edge_at(xy + ivec2(1, 0)) == t;
	bool u = edge_at(xy + ivec2(0, -1)) == t, dn = edge_at(xy + ivec2(0, 1)) == t;
	int cnt = int(l) + int(r) + int(u) + int(dn);
	// (a real corner keeps its pixel: where the line goes on straight down 3 pixels or more -
	// a box's diagonal top edge turning into its upright side edge - the L is the silhouette's
	// corner, not a step of a diagonal line, and dropping it clipped the corner)
	bool upright = edge_at(xy + ivec2(0, 2)) == t && edge_at(xy + ivec2(0, 3)) == t;
	if (cnt == 2 && dn && (l || r) && !upright) {
		ivec2 h = l ? ivec2(-1, 0) : ivec2(1, 0);
		if (edge_at(xy + h + ivec2(0, 1)) != t) {
			return 0.0;
		}
	}
	return t;
}

// Something standing in the water at a water pixel of depth d: drawn, not water, about as
// near as the water (an overhead deck is far nearer than the water seen beside it).
bool meets_water(vec4 n, float d) {
	return n.y >= 0.0 && n.y != WATER_CODE && n.y != GLOW_CODE && abs(dist(n.z) - d) < WATER_FOAM_DEPTH;
}

// Stage 2: the look, per block.
void shade_block(ivec2 xy) {
	vec3 c = imageLoad(bcol, xy).rgb;
	vec4 here = binfo_at(xy);
	float code = here.y;
	if (code == GLOW_CODE) {
		imageStore(bout, xy, vec4(c, 1.0));  // (a glowing pixel: as drawn, day or night)
		return;
	}
	float d = dist(here.z);
	bool tagged = code >= 0.0;
	const ivec2 N4[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
	bool foamed = false;
	float line_code = 0.0;  // (screen lines: this block's line - type + strength; 4 foam)
	if (code == WATER_CODE && dot(bnormal(xy), VIEW_UP) > 0.7) {
		// Foam where the water meets what stands in it (a wall's foot, a bank, a post): a water
		// pixel beside a drawn pixel of something else at about its own depth - the line where
		// the two meet, found on the picture itself, so it follows the edge pixel by pixel (no
		// sawtooth from a coarser map). Overhead things (a deck, a bridge's underside) are far
		// nearer than the water seen beside them: no foam. A thin pixel-art line: the water
		// pixel just under the edge, or beside it where the edge stands upright (a 2:1 edge
		// gets one pixel a column, not a beaded double line). Flat water only (a fall's sheet
		// is water too).
		bool up = meets_water(binfo_at(xy + ivec2(0, -1)), d);
		bool side = false;
		for (int k = 0; k < 2; k++) {
			ivec2 sx = ivec2(k == 0 ? 1 : -1, 0);
			if (meets_water(binfo_at(xy + sx), d) && meets_water(binfo_at(xy + sx + ivec2(0, -1)), d)
					&& meets_water(binfo_at(xy + sx + ivec2(0, 1)), d)) {
				side = true;
			}
		}
		if (up || side) {
			float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
			if (SCREEN_LINES > 0.5) {
				line_code = 4.0 + clamp(lum * 3.0, 0.6, 0.99) - 0.5;  // (foam, drawn by the screen layer: its brightness)
			} else {
				c = mix(c, vec3(0.92, 0.97, 1.0) * clamp(lum * 3.0, 0.6, 1.0), 0.95);
			}
			foamed = true;  // (no outline over it: the line is the foam)
		}
	}
	vec3 L = normalize(LIGHT);
	// Edges: marked by stage 1 (region boundaries, one owner each), thinned here.
	float etype = edge_thin(xy);
	if (etype == 0.0 && OUTLINE_WIDTH > 1.5 && tagged) {
		// (wider lines: a line pixel - outline, lit or dark corner - of this same face (surface,
		// about this depth, same facing) within width - 1 pixels: the line thickened into the
		// face that owns it, never across the corner)
		// (cheapest test first: the raw edge mark, then the surface, then the thinning and the
		// facing - most pixels see no mark nearby and stop at one load a neighbour)
		int w = int(OUTLINE_WIDTH + 0.5) - 1;
		bool have_n = false;
		vec3 Nw = vec3(0.0);
		for (int r = 1; r <= w && etype == 0.0; r++) {
			for (int k = 0; k < 4; k++) {
				ivec2 q = xy + N4[k] * r;
				if (edge_at(q) == 0.0) {
					continue;
				}
				vec4 nq = binfo_at(q);
				if (nq.y != code || abs(dist(nq.z) - d) >= OUTLINE_DEPTH) {
					continue;
				}
				float tq = edge_thin(q);
				if (tq == 0.0) {
					continue;
				}
				if (HAS_DEPTH > 0.5) {
					if (!have_n) {
						Nw = bnormal(xy);
						have_n = true;
					}
					if (dot(bnormal(q), Nw) <= 0.95) {
						continue;
					}
				}
				etype = tq;
				break;
			}
		}
	}
	bool rim = etype == 1.0 && OUTLINE > 0.0 && !foamed;
	// Bevel: one pixel inside a silhouette (the outline's neighbour on this surface), lit or
	// shaded by which way that edge faces against the light on screen.
	float bevel = 0.0;
	if (tagged && !rim && BEVEL > 0.0) {
		vec2 l2 = normalize(vec2(LIGHT.x, -LIGHT.y) + vec2(1e-4));
		for (int k = 0; k < 4; k++) {
			vec4 n1 = binfo_at(xy + N4[k]);
			vec4 n2 = binfo_at(xy + N4[k] * 2);
			if (n1.y == code && abs(dist(n1.z) - d) < OUTLINE_DEPTH && dist(n2.z) - dist(n1.z) > OUTLINE_DEPTH * (1.0 + d * 0.02)) {
				bevel += dot(vec2(N4[k]), l2);  // (+ : this edge faces the light - l2 points at it on screen)
			}
		}
		bevel = clamp(bevel, -1.0, 1.0);
	}
	// Creases and facet light from the normal.
	float lit_edge = 0.0;
	float dark_edge = 0.0;
	float facet = 1.0;
	bool curved = false;
	float spec = 0.0;
	if (tagged && HAS_DEPTH > 0.5) {
		vec3 N = bnormal(xy);
		// (near-level faces - bumpy ground, a slight slope - lit as level: one tone, not a
		// patchwork of per-triangle steps)
		if (!is_object(code) && dot(N, VIEW_UP) > 0.94) {
			N = VIEW_UP;  // (level geometry only: objects keep their rounded tops)
		}
		float lit = dot(N, L);
		// Curved here (a sphere, a cylinder, a torus): normals turn a little between neighbours
		// on the same surface - not a crease, not flat.
		// (looked at 1 and 3 blocks out: a faceted mesh - a 16-sided torus, a 32-sided
		// cylinder - is flat inside each facet; the facet beyond shows it's turning)
		float curv = 0.0;
		float sharp = 0.0;
		for (int k = 0; k < 8; k++) {
			ivec2 o = N4[k & 3] * (k < 4 ? 1 : 3);
			vec4 nq = binfo_at(xy + o);
			if (nq.y == code && abs(dist(nq.z) - d) < OUTLINE_DEPTH * 2.0) {
				float t = 1.0 - dot(N, bnormal(xy + o));
				if (t < CREASE_THRESHOLD) {
					curv = max(curv, t);
				} else {
					sharp = max(sharp, t);
				}
			}
		}
		curved = curv > 0.002;
		if (FACET > 0.0) {
			float s = max(FACET_STEPS, 1.0);
			float shade = clamp(lit, 0.0, 1.0);
			if (FORM_RULES > 0.5) {
				// Form light (pixel-art rules): one value per plane on flat faces; on curved
				// forms a sharp terminator, the core shadow (just past it) the darkest band,
				// and reflected light lifting the far shadow side - never above the mid-tones.
				if (lit < 0.0) {
					float core = curved ? smoothstep(0.0, -0.12, lit) * (1.0 - smoothstep(-0.35, -0.6, lit)) : 0.0;
					float bounce = smoothstep(-0.35, -0.8, lit) * 0.18;
					shade = bounce - core * 0.08;
				}
			}
			float t = shade * s + (magic(xy) - 0.5) * DITHER;
			float stepped = clamp(floor(t + 0.5) / s, -0.2, 1.0);
			facet = mix(1.0, FACET_AMBIENT + (1.0 - FACET_AMBIENT) * stepped, FACET);  // (lit faces at their own colour: never clipped)
			if (FORM_RULES > 0.5) {
				// Tone regions as pixel artists place them: flat planes LIGHT (facing the light),
				// MID (side-on), SHADOW (away); curved forms LIGHT on the lit cap, one MID across
				// the turn, then the shadow family - the core band darkest just past the
				// terminator, reflected light lifting the far side, never up to MID.
				float tone;
				if (!curved) {
					tone = lit > 0.6 ? 1.0 : (lit > 0.2 ? 0.74 : FACET_AMBIENT);
				} else if (lit > 0.5) {
					tone = 1.0;
				} else if (lit > 0.05) {
					tone = 0.74;
				} else {
					float core = smoothstep(0.05, -0.1, lit) * (1.0 - smoothstep(-0.3, -0.55, lit));
					tone = FACET_AMBIENT - 0.03 * core + 0.05 * smoothstep(-0.4, -0.8, lit);
				}
				facet = mix(1.0, tone, FACET);
			}
			// The highlight: a small spot on curved forms only, a step above everything.
			if (FORM_RULES > 0.5 && curved) {
				vec3 H = normalize(L + vec3(0.0, 0.0, 1.0));
				spec = smoothstep(0.975, 0.99, dot(N, H));
			}
		}
		if (etype == 2.0) {
			lit_edge = smoothstep(-0.1, 0.6, lit);
		} else if (etype == 3.0) {
			dark_edge = 1.0;
		}
	}
	// Same-surface smoothing.
	if (tagged && FLATTEN > 0.0) {
		int r = int(FLATTEN_RADIUS);
		vec3 sum = vec3(0.0);
		float n = 0.0;
		for (int y = -r; y <= r; y++) {
			for (int x = -r; x <= r; x++) {
				ivec2 q = clamp(xy + ivec2(x, y), ivec2(0), bsize() - 1);
				vec4 qi = imageLoad(binfo, q);
				if (qi.y == code && abs(dist(qi.z) - d) < OUTLINE_DEPTH) {
					sum += imageLoad(bcol, q).rgb;
					n += 1.0;
				}
			}
		}
		c = mix(c, sum / max(n, 1.0), FLATTEN);
	}
	// Pattern clean-up: a lone pixel unlike its same-surface neighbours, which agree, takes
	// their colour (no orphan specks; lines - runs of two or more - stay).
	if (tagged && CLEANUP_V > 0.0) {
		vec3 nb[4];
		int m = 0;
		for (int k = 0; k < 4; k++) {
			ivec2 q = clamp(xy + N4[k], ivec2(0), bsize() - 1);
			vec4 qi = imageLoad(binfo, q);
			if (qi.y == code && abs(dist(qi.z) - d) < OUTLINE_DEPTH) {
				nb[m] = imageLoad(bcol, q).rgb;
				m++;
			}
		}
		if (m >= 3) {
			vec3 avg = vec3(0.0);
			for (int k = 0; k < m; k++) {
				avg += nb[k];
			}
			avg /= float(m);
			float la = max(dot(avg, vec3(0.2126, 0.7152, 0.0722)), 1e-3);
			bool agree = true;
			for (int k = 0; k < m; k++) {
				agree = agree && abs(dot(nb[k], vec3(0.2126, 0.7152, 0.0722)) / la - 1.0) < 0.06;
			}
			if (agree && abs(dot(c, vec3(0.2126, 0.7152, 0.0722)) / la - 1.0) > 0.08) {
				c = avg;
			}
		}
	}
	// (the facet tone goes on after the bands - see below - so each face stays its own tone)
	// (time of day: the scene is drawn at noon colour; the hour's tint goes on after the palette)
	float tl = clamp(dot(TIME_TINT, vec3(0.2126, 0.7152, 0.0722)), 0.03, 1.0);
	// Tones: bands with ordered-dither boundaries.
	vec3 lab = to_lab(max(c, vec3(0.0)));
	lab.x = min(lab.x * EXPOSURE, 1.0);
	if (BANDS > 0.5) {
		// (bell ramp: lightness warped so the middle bands are wide and the extremes narrow -
		// a smoothstep-like curve pulls values towards the middle before the cut)
		// (inverse smoothstep: values spread away from the ends, so the end bands - darkest,
		// highlight - catch only the extremes and the middle bands most of the form)
		float lx = clamp(lab.x, 0.0, 1.0);
		float inv = 0.5 - sin(asin(1.0 - 2.0 * lx) / 3.0);
		lx = mix(lx, inv, RAMP_BELL);
		float l = clamp(lx, 0.0, 0.999) * BANDS;
		float band = floor(l + (magic(xy) - 0.5) * DITHER);
		float q = (band + 0.5) / BANDS;
		lab.x = mix(q, l / BANDS, BAND_SOFT);
	}
	// Face tone after the bands: lit / mid / shadow faces always land on different steps
	// of the ramp (multiplied in before, two of them could share a band and merge).
	lab.x *= pow(max(facet, 0.0), 1.0 / 3.0);
	vec3 tint = to_lab(SHADOW_TINT);
	float dark = clamp(1.0 - lab.x / 0.65, 0.0, 1.0);
	lab.yz = mix(lab.yz * SATURATION, tint.yz * 0.6 + lab.yz * 0.6, dark * SHADOW_AMOUNT);
	// (highlights shifted warm, as shadows are cool)
	float bright = clamp((lab.x - 0.6) / 0.35, 0.0, 1.0);
	lab.yz = mix(lab.yz, to_lab(HIGHLIGHT_TINT).yz * 0.7 + lab.yz * 0.5, bright * HIGHLIGHT_SHIFT);
	if (spec > 0.0) {
		lab.x = min(lab.x + 0.16 * spec, 1.0);
	}
	if (rim) {
		if (FORM_RULES > 0.5) {
			// Selective outline: a darker shade of this object's own colour - lighter on
			// edges facing the light, darkest on edges away - and always darker than what's
			// behind it (an outline only ever adds contrast).
			vec2 outward = vec2(0.0);
			vec3 behind = vec3(0.0);
			float nb = 0.0;
			for (int k = 0; k < 4; k++) {
				vec4 n = binfo_at(xy + N4[k]);
				if (dist(n.z) - d > OUTLINE_DEPTH * (1.0 + d * 0.02) || (n.y != code && (is_object(code) || is_object(n.y)))) {
					outward += vec2(N4[k]);
					behind += imageLoad(bcol, clamp(xy + N4[k], ivec2(0), bsize() - 1)).rgb;
					nb += 1.0;
				}
			}
			// The edge's facing from a 5 x 5 window, not the 4 neighbours: on a stepped line (a
			// 2:1 edge) the neighbours alternate from pixel to pixel (above / above and beside),
			// so the facing - and the outline's tone - alternated, and a straight edge read as a
			// dotted one. Over the window every pixel of one straight edge sees the same side.
			vec2 wide = vec2(0.0);
			for (int j = -2; j <= 2; j++) {
				for (int i = -2; i <= 2; i++) {
					if (i == 0 && j == 0) {
						continue;
					}
					vec4 n = binfo_at(xy + ivec2(i, j));
					if (dist(n.z) - d > OUTLINE_DEPTH * (1.0 + d * 0.02) || (n.y != code && (is_object(code) || is_object(n.y)))) {
						wide += vec2(i, j) / dot(vec2(i, j), vec2(i, j));
					}
				}
			}
			if (length(wide) > 1e-3) {
				outward = wide;
			}
			vec2 l2 = normalize(vec2(LIGHT.x, -LIGHT.y) + vec2(1e-4));
			float facing = length(outward) > 0.0 ? dot(normalize(outward), l2) : 0.0;  // (+: this edge faces the light)
			// (objects - actors, props - their own strength: outline_objects; the room's surfaces
			// the room's outline)
			float ol = is_object(code) ? max(OUTLINE_OBJECTS, OUTLINE) : OUTLINE;
			float k = ol * mix(1.0, 0.45, clamp(facing, 0.0, 1.0)) * mix(1.0, 1.3, clamp(-facing, 0.0, 1.0));
			line_code = 1.0 + clamp(k, 0.0, 0.99);
			if (SCREEN_LINES > 0.5) {
				k = 0.0;  // (drawn by the screen layer)
			}
			lab.x *= 1.0 - k;
			lab.yz *= 1.0 + 0.25 * k;  // (a darker shade keeps - deepens - its hue)
			// (no longer clamped below what's behind: that made one straight edge two tones -
			// mid where sky was behind it, light where the ground was - with a jog at the change.
			// The outline is the object's own darker shade, the same all along the edge.)
			lab.x = max(lab.x, 0.05);
		} else {
			line_code = 1.0 + clamp(OUTLINE, 0.0, 0.99);
			if (SCREEN_LINES < 0.5) {
				lab.x *= 1.0 - OUTLINE;
				lab.yz = mix(lab.yz, tint.yz, 0.35 * OUTLINE);
			}
		}
	}
	if (is_object(code)) {
		bevel *= OBJECT_DETAIL;
		lit_edge *= OBJECT_DETAIL;
		dark_edge *= OBJECT_DETAIL;
	}
	if (SCREEN_LINES > 0.5) {
		// (the lines go to the screen layer: lit / dark corners as their type and strength; no
		// bevel - a stepped one-pixel band inside the outline)
		if (lit_edge > 0.0 && line_code == 0.0) {
			line_code = 2.0 + clamp(HIGHLIGHT * 0.25 * lit_edge, 0.0, 0.99);
		} else if (dark_edge > 0.0 && line_code == 0.0) {
			line_code = 3.0 + clamp(CREASE, 0.0, 0.99);
		}
		bevel = 0.0;
		lit_edge = 0.0;
		dark_edge = 0.0;
	}
	if (bevel > 0.25) {
		lab.x = min(lab.x + BEVEL * 0.16, 1.0);
	} else if (bevel < -0.25) {
		lab.x *= 1.0 - BEVEL * 0.22;
	}
	if (lit_edge > 0.0) {
		lab.x = min(lab.x + HIGHLIGHT * 0.25 * lit_edge, 1.0);
	}
	if (dark_edge > 0.0) {
		lab.x *= 1.0 - CREASE;
		lab.yz = mix(lab.yz, tint.yz, 0.25 * CREASE);
	}
	// Palette: the nearest of the palette's colours (OKLab, lightness weighted up so tones
	// keep their order). The room's surfaces only: objects (actors, props) and the sky
	// (untagged) keep their own colours - the palette is made from the room and has none of
	// theirs.
	int pn = int(PALETTE_N);
	if (pn > 0 && code >= 0.0 && !is_object(code)) {
		float best = 1e9;
		vec3 pick = lab;
		// (water pixels map among the water slots, everything else among the rest)
		bool water_px = code == WATER_CODE;
		bool any_water = false;
		for (int i = 0; i < 32; i++) {
			if (i < pn && px.v[12 + i].w > 0.5) {
				any_water = true;
			}
		}
		for (int i = 0; i < 32; i++) {
			if (i >= pn) {
				break;
			}
			bool w_slot = px.v[12 + i].w > 0.5;
			// (the rest of the room never takes a water slot - no teal flecks)
			if (!water_px && w_slot) {
				continue;
			}
			vec3 q = px.v[12 + i].xyz;
			vec3 dd = (q - lab) * vec3(2.0, 1.0, 1.0);
			float e = dot(dd, dd);
			// (water: its own slots and the room's lightest preferred - glints and foam stay
			// white - but any colour when it's far from those: a reflection keeps its darks,
			// it came out a flat pale blob when water could only use its own slots)
			if (water_px && any_water && !(w_slot || q.x > 0.82)) {
				e = e * 2.5 + 0.004;
			}
			if (e < best) {
				best = e;
				pick = q;
			}
		}
		lab = pick;
	}
	c = max(from_lab(lab), vec3(0.0));
	// The hour's light as a palette shift: its hue, its darkness eased up to night_floor.
	vec3 hue = TIME_TINT / max(max(TIME_TINT.r, max(TIME_TINT.g, TIME_TINT.b)), 1e-3);
	c *= mix(vec3(1.0), hue, 0.6) * mix(NIGHT_FLOOR, 1.0, tl);
	if (p.temporal2.z > 2.5) {
		// (debug: which surface won each block - red its tag, green its depth, blue edge type)
		c = vec3(code < 0.0 ? 0.0 : (code + 1.0) / 40.0, fract(d / 8.0), edge_at(xy) / 4.0);
	} else if (p.temporal2.z > 1.5) {
		c = bnormal(xy) * 0.5 + 0.5;  // (debug: the block normals)
		c *= c;
	} else if (SHOW > 0.5) {
		c = rim ? vec3(1.0, 0.1, 0.1) : lit_edge > 0.0 ? vec3(1.0, 0.9, 0.1) : dark_edge > 0.0 ? vec3(0.1, 0.4, 1.0) : c * 0.4;
	}
	imageStore(bout, xy, vec4(c, SCREEN_LINES > 0.5 ? line_code : 1.0));
}

// Stage 2: temporal stabiliser. A block that shows the same surface at the same depth as
// where it was last frame (its point reprojected through last frame's camera) hasn't moved;
// a colour change there must hold for `hold` frames before it shows (flicker - a pixel
// toggling across a threshold - never does). A different surface or depth = real movement:
// shown at once.
void stabilise(ivec2 xy) {
	vec3 c = imageLoad(bout, xy).rgb;
	float line_code = imageLoad(bout, xy).a;
	vec4 here = imageLoad(binfo, xy);
	float d = dist(here.z);
	float held = 0.0;
	// (where this block's surface point was last frame: its view position through last
	// frame's camera - per block, so under perspective each depth finds its own place)
	vec4 v = vec4(vpos(xy), 1.0);
	vec3 pv = vec3(dot(p.m0, v), dot(p.m1, v), dot(p.m2, v));
	vec2 ndc = p.ortho > 0.5 ? vec2(pv.x * p.proj.x, -pv.y * p.proj.y)
		: vec2(pv.x * p.proj.x, -pv.y * p.proj.y) / max(-pv.z, 1e-3);
	ivec2 pq = ivec2(round((ndc * 0.5 + 0.5) * vec2(bsize()) - 0.5));
	bool inside = all(greaterThanEqual(pq, ivec2(0))) && all(lessThan(pq, bsize()));
	if (p.temporal.w > 0.5 && p.temporal2.x > 0.0 && inside && here.y >= 0.0) {
		vec4 ph = imageLoad(hist_col_in, pq);
		vec4 pi = imageLoad(hist_info_in, pq);
		bool same = pi.x == here.y && abs(pi.y - (-pv.z)) < p.temporal2.y;
		if (same) {
			if (distance(ph.rgb, c) > 0.004) {
				held = ph.a + 1.0;
				if (held < p.temporal2.x) {
					c = ph.rgb;  // (not yet: keep what was shown)
				} else {
					held = 0.0;
				}
			}
		}
	}
	imageStore(hist_col_out, xy, vec4(c, held));
	if (p.temporal2.z > 0.5) {
		// (debug: magenta = held back this frame, cyan = no history / redrawn as moved)
		bool valid = p.temporal.w > 0.5 && inside && here.y >= 0.0;
		c = held > 0.0 ? vec3(1.0, 0.0, 1.0) : (valid ? c * 0.5 : vec3(0.0, 0.8, 0.8));
	}
	imageStore(bout, xy, vec4(c, line_code));
	imageStore(hist_info_out, xy, vec4(here.y, d, 0.0, 0.0));
}

vec3 finish_block(ivec2 b) {
	vec3 c = imageLoad(bout, b).rgb;
	ivec2 bs = bsize();
	vec4 hi = binfo_at(b);
	if (SOFTEN > 0.0 && hi.y != WATER_CODE) {
		// (each pixel blended a little with its neighbours on the same surface - textures
		// softened, outlines and object edges kept: a neighbour of another surface or depth
		// doesn't count. Not water: its colours are flat already, and blending greyed its
		// one-pixel foam line into beads and haloed its glints)
		float d = dist(hi.z);
		vec3 acc = c;
		float n = 1.0;
		const ivec2 N8[8] = ivec2[8](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1), ivec2(1, 1), ivec2(-1, 1), ivec2(1, -1), ivec2(-1, -1));
		for (int k = 0; k < 8; k++) {
			ivec2 q = clamp(b + N8[k], ivec2(0), bs - 1);
			vec4 ni = binfo_at(q);
			if (ni.y == hi.y && abs(dist(ni.z) - d) < OUTLINE_DEPTH && hi.y >= 0.0) {
				float w = k < 4 ? 1.0 : 0.5;
				acc += imageLoad(bout, q).rgb * w;
				n += w;
			}
		}
		c = mix(c, acc / n, SOFTEN);
	}
	if (VIGNETTE > 0.0) {
		// (in steps of a few tones over a stable ordered dither: pixel art, not a smooth fade;
		// after the stabiliser - fixed to the screen, it would read as the world's colours
		// changing as the camera steps, and lag)
		vec2 uvv = (vec2(b) + 0.5) / vec2(bs) - 0.5;
		float vg = smoothstep(0.32, 0.78, length(uvv * vec2(1.15, 1.0)));
		float stepped = floor(vg * 4.0 + (magic(b) - 0.5)) / 4.0;
		c *= 1.0 - VIGNETTE * clamp(stepped, 0.0, 1.0);
	}
	if (BLOOM > 0.0) {
		vec3 glow = vec3(0.0);
		float wsum = 0.0;
		for (int j = -4; j <= 4; j += 2) {
			for (int i = -4; i <= 4; i += 2) {
				vec3 n = imageLoad(bout, clamp(b + ivec2(i, j), ivec2(0), bs - 1)).rgb;
				float l = dot(n, vec3(0.2126, 0.7152, 0.0722));
				float w = 1.0 / (1.0 + float(i * i + j * j) * 0.15);
				glow += n * max(l - 0.55, 0.0) * w;
				wsum += w;
			}
		}
		glow = glow / wsum * 2.6 * BLOOM;
		// (in steps of an eighth: bands of glow, not a smooth haze)
		float gl = dot(glow, vec3(0.333));
		float st = floor(gl * 8.0 + (magic(b) - 0.5) * 0.9) / 8.0;
		c += gl > 1e-4 ? glow * (max(st, 0.0) / gl) : vec3(0.0);
	}
	return c;
}

// Perspective warp, forward: each finished block placed where a narrow perspective camera
// (WARP.x metres in front of the focal plane, scale 1 there) sees it - across the 1 - 2 output
// blocks it covers (near things grow) - the nearest winning each output block (depth in the
// key's top bits). Every block shows at most once: nothing doubles. The gaps (what the
// orthographic view never saw, behind things) are filled at the write from the farthest
// neighbour: the background stretches a pixel or two.
const uint WARP_EMPTY = 0xFFFFFFFFu;

uint warp_key(float d, ivec2 b) {
	float f = clamp((d - WARP.y) / max(WARP.z - WARP.y, 1e-3), 0.0, 1.0);
	return (uint(f * 8191.0) << 19) | uint(b.y * bsize().x + b.x);
}

void warp_splat(ivec2 b) {
	ivec2 bs = bsize();
	bool sky = binfo_at(b).z <= 0.0;
	float d = min(dist(binfo_at(b).z), WARP.z);  // (sky: the farthest)
	float D = WARP.x;
	// (its size on screen, in blocks; the backdrop stays where it is - placed as if far off
	// it was pulled in under the scene and showed through as dark lines)
	float k = sky ? 1.0 : D / max(D + d, 0.05);
	vec2 ndc = (vec2(b) + 0.5) / vec2(bs) * 2.0 - 1.0;
	vec2 oc = (ndc * k * 0.5 + 0.5) * vec2(bs);  // (its centre on screen, blocks)
	// (a little overlap: a slanting surface's blocks, each at its own depth and scale, tile
	// without cracks; the nearest wins where they overlap)
	float hw = k * 0.5 + (sky ? 0.0 : 0.2);
	ivec2 lo = ivec2(ceil(oc - hw - 0.5));
	ivec2 hi = ivec2(floor(oc + hw - 0.5));
	if (hi.x < lo.x) {
		lo.x = hi.x = int(round(oc.x - 0.5));
	}
	if (hi.y < lo.y) {
		lo.y = hi.y = int(round(oc.y - 0.5));
	}
	uint key = warp_key(d, b);
	for (int y = lo.y; y <= hi.y; y++) {
		for (int x = lo.x; x <= hi.x; x++) {
			ivec2 o = ivec2(x, y);
			if (all(greaterThanEqual(o, ivec2(0))) && all(lessThan(o, bs))) {
				imageAtomicMin(pwarp, o, key);
			}
		}
	}
}

// The source block shown at output block b (a gap: its farthest neighbour's, 2 rings out).
ivec2 warp_block(ivec2 b) {
	ivec2 bs = bsize();
	uint key = imageLoad(pwarp, b).x;
	if (key == WARP_EMPTY) {
		// (an empty spot. Either something beyond it shrank inward with distance and left it
		// - the backdrop past the level's far edge, more far ground past a ledge: along the
		// line out from the centre, the block whose place on screen lands exactly here (its
		// place crossing this spot from the inside) is what shows. Or something near the
		// camera grew outward and uncovered it - what was behind it was never seen: the
		// nearest placed block on the centre side of the gap stretches across, never the
		// thing that moved away)
		vec2 o = (vec2(b) + 0.5) / vec2(bs) * 2.0 - 1.0;
		float ol = max(length(o), 1e-4);
		float stp = 2.0 / (float(bs.y) * ol);
		ivec2 outer = b;
		bool off_edge = false;
		float prev_m = -1.0;
		for (float t = 1.0; t < 2.5; t += stp) {
			ivec2 q = ivec2(floor(((o * t) * 0.5 + 0.5) * vec2(bs)));
			if (any(lessThan(q, ivec2(0))) || any(greaterThanEqual(q, bs))) {
				off_edge = true;
				break;
			}
			outer = q;
			float raw = binfo_at(q).z;
			bool sky = raw <= 0.0;
			float m = (sky ? 1.0 : WARP.x / max(WARP.x + min(dist(raw), WARP.z), 0.05)) * t;
			if (m >= 1.0) {
				if (prev_m >= 0.0 && prev_m < 1.0) {
					return q;  // (crossed onto this spot from the inside)
				}
				if (prev_m < 0.0 && sky) {
					return q;  // (the backdrop stays in place)
				}
				if (prev_m < 0.0) {
					break;  // (a near thing grew over here: uncovered, not shrunk - below)
				}
			}
			prev_m = m;
		}
		if (off_edge && prev_m >= 0.0) {
			return outer;  // (the level goes on past the rendered margin: a short stretch)
		}
		// (uncovered: the nearest placed block towards the centre)
		vec2 dir = -normalize(o * vec2(bs) + 1e-4);  // (towards the centre, in blocks)
		for (int i = 1; i < 48; i++) {
			ivec2 qo = ivec2(floor(vec2(b) + 0.5 + dir * float(i)));
			if (any(lessThan(qo, ivec2(0))) || any(greaterThanEqual(qo, bs))) {
				break;
			}
			uint kn = imageLoad(pwarp, qo).x;
			if (kn != WARP_EMPTY) {
				int idx = int(kn & 0x7FFFFu);
				return ivec2(idx % bs.x, idx / bs.x);
			}
		}
		uint best = 0u;
		bool found = false;
		for (int r = 1; r <= 2 && !found; r++) {
			for (int y = -r; y <= r; y++) {
				for (int x = -r; x <= r; x++) {
					ivec2 o = b + ivec2(x, y);
					if (any(lessThan(o, ivec2(0))) || any(greaterThanEqual(o, bs))) {
						continue;
					}
					uint kn = imageLoad(pwarp, o).x;
					if (kn != WARP_EMPTY && (!found || (kn >> 19) > (best >> 19))) {
						best = kn;
						found = true;
					}
				}
			}
		}
		if (!found) {
			return b;
		}
		key = best;
	}
	int idx = int(key & 0x7FFFFu);
	return ivec2(idx % bs.x, idx / bs.x);
}

// The perspective picture's colour taken from the orthographic source pass (pixel art made by
// the snapped orthographic camera - stable as it moves): this block's surface point found in
// the source picture; the source's finished pixel shows where it holds the same surface (its
// distance agrees), else this pass's own. Textures, tones and outlines come from a picture
// pinned to the world in whole pixels: they move with it, never flick.
vec3 ortho_colour(ivec2 b, vec3 c) {
	float raw = binfo_at(b).z;
	if (raw <= 0.0) {
		return c;
	}
	vec4 v = vec4(vpos(b), 1.0);
	vec4 w = vec4(dot(px.v[50], v), dot(px.v[51], v), dot(px.v[52], v), 1.0);
	vec3 ov = vec3(dot(px.v[47], w), dot(px.v[48], w), dot(px.v[49], w));
	ivec2 os = imageSize(ofinal);
	vec2 n = vec2(ov.x / OSRC.y, -ov.y / OSRC.z) * 0.5 + 0.5;
	ivec2 q = ivec2(floor(n * vec2(os)));
	if (any(lessThan(q, ivec2(0))) || any(greaterThanEqual(q, os))) {
		return c;
	}
	vec4 o = imageLoad(ofinal, q);
	if (o.a < 1e8 && abs(o.a - (-ov.z)) < OSRC.w) {
		return o.rgb;
	}
	return c;
}

vec3 px_enc(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

vec3 px_dec(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

// A source pass baking its lines (Px v[45].w = the outline strength): a block's line code
// (type + strength) drawn as the screen layer (n64_upscale_layer mode 4) draws it - outline:
// darker by the outline (x 0.85, cubed); lit corner: + strength x 0.9 in display values; dark
// corner: x (1 - strength) cubed. (Foam is the water's: not in a probe.)
vec3 bake_line(vec3 c, float lc) {
	float t = floor(lc);
	float k = fract(lc);
	if (t == 1.0) {
		return c * pow(1.0 - min(px.v[45].w * 0.85, 0.95), 3.0);
	} else if (t == 2.0) {
		// (the surface's own colour lighter, hue and saturation kept - the screen layer's
		// lit_lift; white added washed green creases out)
		return px_dec(min(px_enc(c) * (1.0 + k * 0.9), vec3(1.0)));
	} else if (t == 3.0) {
		return c * pow(1.0 - k, 3.0);
	}
	return c;
}

void main() {
	ivec2 xy = ivec2(gl_GlobalInvocationID.xy);
	if (p.stage < 0.5) {
		if (all(lessThan(xy, bsize()))) {
			resolve_block(xy);
		}
	} else if (p.stage < 1.5) {
		if (all(lessThan(xy, bsize()))) {
			mark_edges(xy);
		}
	} else if (p.stage < 2.5) {
		if (all(lessThan(xy, bsize()))) {
			shade_block(xy);
		}
	} else if (p.stage < 3.5) {
		if (all(lessThan(xy, bsize()))) {
			stabilise(xy);
		}
	} else if (p.stage < 4.5) {
		if (all(lessThan(xy, bsize()))) {
			imageStore(pwarp, xy, uvec4(WARP_EMPTY));  // (stage 4: the warp's splat cleared)
		}
	} else if (p.stage < 5.5) {
		if (all(lessThan(xy, bsize()))) {
			warp_splat(xy);  // (stage 5)
		}
	} else if (all(lessThan(xy, ivec2(p.size)))) {
		ivec2 b = xy / int(FACTOR);
		ivec2 wb = WARP.w > 0.5 ? warp_block(b) : b;
		// (alpha: the block's distance under perspective - the screen layer glides each depth
		// by its own remainder; 0 the backdrop, 1 orthographic)
		float ad = 1.0;
		if (p.ortho < 0.5) {
			float raw = binfo_at(wb).z;
			ad = raw <= 0.0 ? 0.0 : min(dist(raw), 1000.0);
		}
		vec3 fc = finish_block(wb);
		if (all(equal(xy % int(FACTOR), ivec2(0)))) {
			float raw0 = binfo_at(b).z;
			// (a = distance - negative in front of an orthographic camera at the player; the
			// backdrop 1e9. Lines baked in here only: the shown colour gets the screen layer's)
			vec3 ff = px.v[45].w > 0.0 ? bake_line(fc, imageLoad(bout, wb).a) : fc;
			// (snapshots - lines baked in: v45.w - hold the room only: a moving object's pixels
			// (actors, faded objects; not the static 126) marked as no surface - held, a moving
			// character left a trail of itself wherever it had been when the snapshot was taken)
			float c0 = binfo_at(b).y;
			bool mover = px.v[45].w > 0.0 && ((is_object(c0) && c0 != 126.0) || c0 == GLOW_CODE);  // (glow: actors' eyes)
			imageStore(bfinal, b, vec4(ff, raw0 <= 0.0 || mover ? 1e9 : dist(raw0)));
		}
		if (OSRC.x > 0.5) {
			fc = ortho_colour(b, fc);
		}
		bool detail = imageLoad(info, xy).y == DETAIL_CODE;
		if (detail) {
			// (a detail decal: its own sample, toned as the block it's in - the block's finish
			// over the block's average - so it keeps the full render size's detail)
			vec3 avg = max(imageLoad(bcol, wb).rgb, vec3(0.02));
			fc = clamp(imageLoad(color, xy).rgb * fc / avg, vec3(0.0), vec3(4.0));
		}
		if (SCREEN_LINES > 0.5) {
			ad = imageLoad(bout, wb).a;  // (the block's line, for the screen layer)
		}
		if (detail && p.ortho > 0.5 && SCREEN_LINES < 0.5 && OSRC.x < 0.5) {
			ad = -1.0;  // (the screen layer reads this pixel itself, not its block)
		}
		imageStore(color, xy, vec4(fc, ad));  // (stage 3)
	}
}
