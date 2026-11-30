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
// The part of the picture shown (render px; modes 3 / 4): from `inset`, `shown_size` across
// (0: all of it) - the perspective warp's overscan leaves a margin round it.
uniform vec2 inset = vec2(0.0);
// Perspective pixel camera (mode 3): each depth glides by its own remainder - the picture's
// alpha holds each pixel's distance (m; 0 none: the backdrop). x, y the camera's true place
// across the view, z its focal depth (0: off), w a pixel there (m).
uniform vec4 persp_snap = vec4(0.0);
// Perspective pixel camera with an orthographic source (mode 3): each window pixel's ray
// through the perspective camera, tried at the distances of its block and the 4 beside it
// (nearest first) - the first whose point the orthographic picture holds (its distance there
// agrees) wins, and shows the orthographic pixel art there, sharp-filtered: textures, tones,
// outlines and silhouettes glide with the stable snapped picture at window-pixel precision.
// No hit (unseen by the orthographic camera): the perspective pass's own pixel.
uniform bool osrc_on = false;
uniform sampler2D osrc : filter_nearest;  // finished blocks, linear; a = distance (1e9 backdrop)
uniform mat4 osrc_cam;   // perspective view -> world
uniform mat4 osrc_w2o;   // world -> orthographic view
uniform vec2 osrc_proj = vec2(1.0);
uniform vec2 osrc_half = vec2(1.0);
uniform float osrc_tol = 0.25;
// Probe mode (CameraDirector probe): the source a perspective probe at the eye snapped to a
// world grid. Every window pixel's surface point - its ray at the render's own depth there
// (info_tex, raw reversed-Z: distance = main_pz.y / (raw + main_pz.x)) - projected into the
// probe (world -> probe view, tan half-angles); its block taken whole (nearest) where the probe
// saw that same surface (distance within osrc_tol) - pixel art pinned to the world, gliding at
// window resolution. Elsewhere (what the probe can't see): this frame's own picture.
uniform bool osrc_persp = false;
uniform vec2 osrc_probe_half = vec2(1.0);
uniform mat4 osrc_probe_w2v;
uniform vec2 main_pz = vec2(0.0);
// The other probe (moving into a new cell) and how far the screen has dissolved over to it: a
// window pixel takes it where its 4 x 4 dither threshold is under osrc_fade.
uniform sampler2D osrc_b : filter_nearest;
uniform vec2 osrc_b_half = vec2(1.0);
uniform mat4 osrc_b_w2v;
uniform float osrc_fade = 0.0;
// Blocks of the shown probe whose hash is under this show this frame's own picture instead
// (a turn: all of it; the turn's end probe then dissolves in).
uniform float osrc_live = 0.0;

// Probe `which` (0 shown, 1 the other)'s colour (linear) for a world point at distance check:
// w 1 where that probe saw this surface there.
vec4 probe_col(int which, vec3 wp) {
	mat4 w2v = which == 0 ? osrc_probe_w2v : osrc_b_w2v;
	vec2 half_ = which == 0 ? osrc_probe_half : osrc_b_half;
	vec3 pv = (w2v * vec4(wp, 1.0)).xyz;
	float d = -pv.z;
	ivec2 sz = which == 0 ? textureSize(osrc, 0) : textureSize(osrc_b, 0);
	vec2 t = (vec2(pv.x, -pv.y) / max(d, 1e-3) / half_ * 0.5 + 0.5) * vec2(sz);
	ivec2 c = ivec2(floor(t));
	if (d <= 0.0 || any(lessThan(c, ivec2(0))) || any(greaterThanEqual(c, sz))) {
		return vec4(0.0);
	}
	vec4 tx = which == 0 ? texelFetch(osrc, c, 0) : texelFetch(osrc_b, c, 0);
	return vec4(tx.rgb, tx.a < 1e8 && abs(tx.a - d) < osrc_tol ? 1.0 : 0.0);
}

float bayer4(ivec2 p) {
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[(p.x & 3) + (p.y & 3) * 4]) + 0.5) / 16.0;
}

// The probe's texel (xy) and distance (z) for a world point.
vec3 probe_at(vec3 wp) {
	vec3 pv = (osrc_probe_w2v * vec4(wp, 1.0)).xyz;
	float d = -pv.z;
	vec2 n = vec2(pv.x, -pv.y) / max(d, 1e-3) / osrc_probe_half;
	return vec3((n * 0.5 + 0.5) * vec2(textureSize(osrc, 0)), d);
}

// Where on the orthographic picture (texels) the perspective ray at `ndc` meets distance `z`;
// w: that point's distance in the orthographic view.
vec3 osrc_at(vec2 ndc, float z) {
	vec3 vp = vec3(ndc.x / osrc_proj.x, -ndc.y / osrc_proj.y, -1.0) * z;
	vec3 wp = (osrc_cam * vec4(vp, 1.0)).xyz;
	vec3 ov = (osrc_w2o * vec4(wp, 1.0)).xyz;
	vec2 t = (vec2(ov.x / osrc_half.x, -ov.y / osrc_half.y) * 0.5 + 0.5) * vec2(textureSize(osrc, 0));
	return vec3(t, -ov.z);
}

bool osrc_holds(vec2 t, float d) {
	ivec2 os = textureSize(osrc, 0);
	ivec2 c = ivec2(floor(t));
	if (any(lessThan(c, ivec2(0))) || any(greaterThanEqual(c, os))) {
		return false;
	}
	float a = texelFetch(osrc, c, 0).a;
	return a < 1e8 && abs(a - d) < osrc_tol;
}
uniform vec2 shown_size = vec2(0.0);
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
// (probe mode, n64/pixel_art/probe_lines: the probes draw the lines into their own picture -
// world-fixed like its surfaces; here only where no probe gave the pixel)
uniform bool probe_lines = false;
// (the grass tufts are in the probes: their pixels looked up like the ground's)
uniform bool probe_tufts = false;
// (the probes are snapshots of the live picture - n64/pixel_art/probe_self: actors and props
// are in them too, and only the room - codes under 64 - is looked up)
uniform bool probe_room_only = false;
// Actors' blob shadows (PixelRoomView casters: x y z, w radius; 0 none) now, and as each probe
// picture was taken; caster_away the blob's push along the sun. The ground under a blob, now
// or then, is taken from this frame's picture - in a probe, the blob stood where the actor was.
uniform vec4 casters_now[4];
uniform vec4 casters_a[4];
uniform vec4 casters_b[4];
uniform vec2 caster_away = vec2(0.0);
// Rain splashes on the ground drawn here (snapshot probes: the ground's own, held in a
// snapshot, stood still): pixel_surface's, at the world texel under each window pixel -
// splash_col the drop's colour (linear), splash_on whether.
uniform bool splash_on = false;
// (underground: how far the room over the cut has dissolved - the backdrop goes dark with it)
uniform float under_amount = 0.0;
uniform int debug_code = -1;  // (debug: pixels of this coverage code drawn magenta)
uniform vec3 splash_col = vec3(0.8);
uniform float splash_lift = 1.8;  // (RenderScale.splash_lift: high up)
uniform vec4 splash_height = vec4(0.0, 1.4, 1.5, 4.0);  // floor y, lift there, rise from, to (m)
global uniform float n64_time;
// (probe mode: water - worked out per world texel, pixel_water texel_pick - shown texel by
// texel at window pixels: each window pixel takes a render pixel of the water texel its own
// point lies in. Its texel size, metres)
uniform float water_texel = 0.0416667;
// (the outlines decided here, from the coverage and depth: unbroken, at least an art pixel wide -
// the stage's per-block marks broke into dots on thin parts. Strengths: PixelArt.outline, and
// object_outline for objects - actors, props)
uniform float line_outline = 0.3;
uniform float line_outline_objects = 0.0;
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
// The streaks drawn over the picture (add_rain / world_rain). Off: the 3D rain (Rain, vertical
// drops in the scene) is the only rain - both showed at once, a white slanted layer over it.
// rain.x still drives the ground splashes.
uniform bool rain_streaks = false;

vec3 add_rain(vec3 c, vec2 q, vec2 bsz) {
	if (rain.x <= 0.01 || !rain_streaks) {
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

// World rain (perspective pixel camera, the layer's world lookup set - osrc_cam, main_pz):
// drops in vertical sheets across the view, RAIN_SHEET metres apart along it and fixed in the
// world, so they move with parallax, hide behind what stands in front of them and end at the
// ground. Each sheet: lanes RAIN_LANE apart, some carrying a drop (more as it rains harder)
// that falls at RAIN_SPEED, slanted by the wind, one art pixel wide at its own depth
// (rain_px: a pixel's metres at the focal depth, the focal depth), in 24 fps steps.
uniform vec2 rain_px = vec2(0.0);
const float RAIN_SHEET = 2.0;
const float RAIN_LANE = 0.3;
const float RAIN_SPEED = 7.5;
const float RAIN_SPAN = 14.0;  // (metres a drop's cycle covers: from RAIN_TOP down)
const float RAIN_TOP = 11.0;
// (the rain's depth: from RAIN_FRONT metres nearer than the focal depth to RAIN_BACK behind it -
// fixed in the view, not in front of each surface: over the void too, the front rain the
// same as over the level; a surface nearer ends it)
const float RAIN_FRONT = 10.0;
const float RAIN_BACK = 8.0;
// (depth cue, stronger than the narrow lens gives: a drop RAIN_FALLOFF metres nearer than the
// focal depth is RAIN_NEAR times its size, as far behind it RAIN_FAR - length, brightness -
// and each drop 0.7 - 1.2x its own)
const float RAIN_FALLOFF = 9.0;
const float RAIN_NEAR = 1.0;
const float RAIN_FAR = 0.25;

vec3 world_rain(vec3 c, vec2 rpos, float raw) {
	if (rain.x <= 0.01 || rain_px.y <= 0.0 || !rain_streaks) {
		return c;
	}
	float zs = min(raw > 0.0 ? main_pz.y / (raw + main_pz.x) : 1e6, rain_px.y + RAIN_BACK);
	vec2 ndc = rpos / src_size * 2.0 - 1.0;
	vec3 o = osrc_cam[3].xyz;
	vec3 d = mat3(osrc_cam) * vec3(ndc.x / osrc_proj.x, -ndc.y / osrc_proj.y, -1.0);  // (per metre of view depth)
	vec3 fwd = -osrc_cam[2].xyz;
	vec3 fh = normalize(vec3(fwd.x, 0.0, fwd.z));
	vec3 rh = vec3(-fh.z, 0.0, fh.x);
	float a = dot(o, fh);
	float k = dot(d, fh);
	if (k <= 1e-3) {
		return c;
	}
	float t = floor(rain.z * 24.0) / 24.0;
	// sheets from the nearest in range back to the surface (the first drop met is drawn)
	float z0 = max(rain_px.y - RAIN_FRONT, 0.5);
	int i0 = int(ceil((a + z0 * k) / RAIN_SHEET));
	int i1 = int(floor((a + zs * k) / RAIN_SHEET - 1e-3));
	for (int i = i0; i <= i1 && i < i0 + 24; i++) {
		float z = (float(i) * RAIN_SHEET - a) / k;
		vec3 p = o + d * z;
		float pw = rain_px.x * z / rain_px.y;  // (an art pixel here, metres)
		// (on the sheet's art-pixel grid at this depth - across, up - so a drop is a one-pixel
		// staircase like the rest of the art; slanted by the wind a whole pixel at a time)
		float sx = floor(dot(p, rh) / pw);
		float sy = floor(p.y / pw);
		float ux = sx + floor(rain.y * sy);  // (pixels: the drop's column, slant undone)
		float lane = floor(ux * pw / RAIN_LANE);
		float h = shaft_hash(vec2(lane, float(i) * 1.731));
		if (h > min(rain.x * 1.6, 0.95)) {
			continue;
		}
		float cu = floor((lane + 0.2 + 0.6 * shaft_hash(vec2(lane, float(i) + 0.37))) * RAIN_LANE / pw);
		// (one ramp front to back: RAIN_NEAR at RAIN_FALLOFF nearer than the focal depth down to
		// RAIN_FAR as far behind it)
		float back_ = clamp((z - rain_px.y + RAIN_FALLOFF) / (2.0 * RAIN_FALLOFF), 0.0, 1.0);
		float sz = mix(RAIN_NEAR, RAIN_FAR, back_);
		// (and each drop its own: some lighter, some heavier - the sheets' even spacing hidden)
		sz *= mix(0.7, 1.2, shaft_hash(vec2(lane + 0.5, float(i) * 0.613)));
		if (ux != cu && !(sz > 1.35 && ux == cu + 1.0)) {
			continue;
		}
		float head = floor((RAIN_TOP - mod(t * RAIN_SPEED + h * RAIN_SPAN * 5.0, RAIN_SPAN)) / pw);
		float len = max(floor((0.3 + 0.25 * h) * sz / pw), 2.0);
		float dy = sy - head;
		if (dy >= 0.0 && dy < len) {
			return mix(c, vec3(0.86, 0.92, 1.0), (0.5 * (1.0 - dy / len) + 0.2) * clamp(sz, 0.55, 1.2));
		}
	}
	return c;
}

// The sun shafts' band strength (0..1, in steps) at screen point `q`.
float shaft_band(vec2 q, vec2 bsz) {
	vec2 dir = vec2(cos(shafts.y), sin(shafts.y));
	vec2 perp = vec2(-dir.y, dir.x);
	float across = dot(q, perp) / bsz.y;
	float t = shafts.z;
	float b = 0.0;
	b += smoothstep(0.55, 0.95, sin(across * 9.0 + t * 0.05) * 0.5 + 0.5) * 0.55;
	b += smoothstep(0.6, 0.98, sin(across * 23.0 - t * 0.08 + 1.3) * 0.5 + 0.5) * 0.35;
	b += smoothstep(0.7, 1.0, sin(across * 4.0 + t * 0.03 + 2.1) * 0.5 + 0.5) * 0.45;
	vec2 corner = vec2(dir.x > 0.0 ? 0.0 : bsz.x, dir.y > 0.0 ? 0.0 : bsz.y);
	float down = dot(q - corner, dir) / length(bsz);
	b *= clamp(1.15 - down * 0.8, 0.25, 1.0);
	return floor(b * 4.0 + 0.5) / 4.0;
}

// World dust (as world_rain): motes in the rain's world-fixed sheets, a sparse grid of cells
// on each with a mote at its own place in some, drifting slowly down and swaying; hidden behind
// what stands in front, one art pixel at their depth - two when near - and brighter near,
// dimmer far (the rain's depth ramp). Shown only in the sun shafts' bright bands (`band`).
const float DUST_CELL = 0.7;  // (metres: a mote per cell at most)
const float DUST_FALL = 0.06;  // (m/s down)

vec3 world_dust(vec3 c, vec2 rpos, float raw, float band) {
	if (shafts.w <= 0.0 || band < 0.5 || rain_px.y <= 0.0) {
		return c;
	}
	float zs = min(raw > 0.0 ? main_pz.y / (raw + main_pz.x) : 1e6, rain_px.y + RAIN_BACK);
	vec2 ndc = rpos / src_size * 2.0 - 1.0;
	vec3 o = osrc_cam[3].xyz;
	vec3 d = mat3(osrc_cam) * vec3(ndc.x / osrc_proj.x, -ndc.y / osrc_proj.y, -1.0);
	vec3 fwd = -osrc_cam[2].xyz;
	vec3 fh = normalize(vec3(fwd.x, 0.0, fwd.z));
	vec3 rh = vec3(-fh.z, 0.0, fh.x);
	float a = dot(o, fh);
	float k = dot(d, fh);
	if (k <= 1e-3) {
		return c;
	}
	float t = floor(shafts.z * 12.0) / 12.0;  // (12 fps: drifting, not gliding)
	float z0 = max(rain_px.y - RAIN_FRONT, 0.5);
	int i0 = int(ceil((a + z0 * k) / RAIN_SHEET));
	int i1 = int(floor((a + zs * k) / RAIN_SHEET - 1e-3));
	for (int i = i0; i <= i1 && i < i0 + 24; i++) {
		float z = (float(i) * RAIN_SHEET - a) / k;
		vec3 p = o + d * z;
		float pw = rain_px.x * z / rain_px.y;
		float back_ = clamp((z - rain_px.y + RAIN_FALLOFF) / (2.0 * RAIN_FALLOFF), 0.0, 1.0);
		float sz = mix(RAIN_NEAR, RAIN_FAR, back_);
		float u = dot(p, rh);
		// (the mote's cell: drifting down with it, so it carries its mote along)
		float yv = p.y + t * DUST_FALL;
		vec2 cell = floor(vec2(u, yv) / DUST_CELL);
		vec2 key = cell + vec2(float(i) * 7.31, float(i) * 3.17);
		if (shaft_hash(key) > shafts.w * 0.35) {
			continue;  // (most cells empty)
		}
		vec2 m = (cell + vec2(0.15 + 0.7 * shaft_hash(key + 1.7), 0.15 + 0.7 * shaft_hash(key + 4.3))) * DUST_CELL;
		m.x += sin(t * 0.7 + shaft_hash(key + 9.1) * 6.28) * 0.04;  // (a slow sway)
		int npx = sz > 0.85 ? 2 : 1;
		vec2 mp = floor(m / pw);
		vec2 sp = floor(vec2(u, yv) / pw);
		vec2 dd = sp - mp;
		if (dd.x >= 0.0 && dd.y >= 0.0 && dd.x < float(npx) && dd.y < float(npx)) {
			return mix(c, vec3(1.0, 0.98, 0.88), 0.35 + 0.35 * sz);
		}
	}
	return c;
}

vec3 add_shafts(vec3 c, vec2 q, vec2 bsz, bool screen_dust) {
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
	if (screen_dust && shafts.w > 0.0 && b >= 0.5 && shaft_hash(g) < 0.0009 * shafts.w) {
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
	vec3 ca = dec(add_rain(add_shafts(texelFetch(pic, qa * b, 0).rgb, vec2(qa), bsz, true), vec2(qa), bsz));
	vec3 cb = dec(add_rain(add_shafts(texelFetch(pic, qb * b, 0).rgb, vec2(qb), bsz, true), vec2(qb), bsz));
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

// Probe mode: the probes' colour (sRGB-encoded; w 1 found) for the surface at reversed-Z depth
// `raw` along the window ray through render px `pos`. Dissolving into a new cell, a hash per
// block of the new probe picks which is tried first (each block switches over once, in a
// scattered order, its window pixels together); where it didn't see the surface, the other.
vec4 probe_lookup(vec2 pos, float raw) {
	if (raw <= 0.0 || main_pz.y == 0.0) {
		return vec4(0.0);
	}
	float z = main_pz.y / (raw + main_pz.x);
	vec2 ndc = pos / src_size * 2.0 - 1.0;
	vec3 vp = vec3(ndc.x / osrc_proj.x, -ndc.y / osrc_proj.y, -1.0) * z;
	vec3 wp = (osrc_cam * vec4(vp, 1.0)).xyz;
	int first = 0;
	if (osrc_fade > 0.0) {
		vec3 pvb = (osrc_b_w2v * vec4(wp, 1.0)).xyz;
		vec2 tb = (vec2(pvb.x, -pvb.y) / max(-pvb.z, 1e-3) / osrc_b_half * 0.5 + 0.5) * vec2(textureSize(osrc_b, 0));
		float h = fract(sin(dot(floor(tb), vec2(12.9898, 78.233))) * 43758.5453);
		first = h < osrc_fade ? 1 : 0;
	}
	if (osrc_live > 0.0) {
		if (osrc_live >= 1.0) {
			return vec4(0.0);
		}
		vec3 pv = (osrc_probe_w2v * vec4(wp, 1.0)).xyz;
		vec2 t0 = (vec2(pv.x, -pv.y) / max(-pv.z, 1e-3) / osrc_probe_half * 0.5 + 0.5) * vec2(textureSize(osrc, 0));
		if (fract(sin(dot(floor(t0), vec2(12.9898, 78.233))) * 43758.5453) < osrc_live) {
			return vec4(0.0);
		}
	}
	vec4 pc = probe_col(first, wp);
	if (pc.w < 0.5 && osrc_fade > 0.0) {
		pc = probe_col(1 - first, wp);
	}
	return vec4(enc(pc.rgb), pc.w);
}

// The probes' colour for the surface covering render pixel `sp` (window ray through `pos`): its
// own depth first; missed (at a silhouette the render pixel's centre depth can be a hair off
// what the probe saw - or the probe's own edge fell the other way), the depths of the render
// pixels round it of the same surface (`code`).
vec4 probe_surface(vec2 pos, ivec2 sp, float code) {
	vec4 r = probe_lookup(pos, texelFetch(info_tex, sp, 0).z);
	if (r.w > 0.5) {
		return r;
	}
	const ivec2 NB[8] = ivec2[8](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1), ivec2(1, 1), ivec2(-1, -1), ivec2(1, -1), ivec2(-1, 1));
	for (int k = 0; k < 8; k++) {
		vec4 i = texelFetch(info_tex, clampi(sp + NB[k]), 0);
		if (i.z > 0.0 && same(i.y, code)) {
			r = probe_lookup(pos, i.z);
			if (r.w > 0.5) {
				return r;
			}
		}
	}
	return vec4(0.0);
}

// Probe silhouettes: which surface this window pixel shows, decided by the probe - world-fixed
// - not by its render pixel (a render pixel's worth of stepping against the probe's picture at
// every depth but the player's). Its render pixel's own surface first; failing that the
// surfaces of the render pixels round it, nearest first: the first the probe saw along this
// window pixel's ray. Not for what the probes don't draw - actors, water, grass tufts: their
// pixels stay their own (else what's behind an actor showed through it), and they're no
// candidates. Backdrop pixels too: a surface edge against the sky. Found: w 1, `code` / `raw`
// the surface's.
bool probe_kind(float c) {
	return (c != 56.0 || probe_tufts) && c != 57.0 && c != 58.0 && (!probe_room_only || c < 64.0 || c == 126.0);  // (126: static objects - Ladder.STATIC_OBJECT_ID)
}

vec4 probe_pick(vec2 pos, ivec2 sp, inout float code, inout float raw) {
	vec4 own = texelFetch(info_tex, sp, 0);
	if (own.z > 0.0 && !probe_kind(own.y)) {
		// (a tuft, water: not in the probes - looked up, the ground just behind passed the depth
		// test and painted over it, pixel by pixel as the depths shifted: the grass shimmered)
		return vec4(0.0);
	}
	if (own.z > 0.0) {
		vec4 r = probe_lookup(pos, own.z);
		if (r.w > 0.5) {
			return r;
		}
		if (!probe_kind(own.y) || own.y >= 64.0) {
			// (an object - an actor, or a prop the probe drew: only its own surface's depths)
			return own.y >= 64.0 ? probe_surface(pos, sp, own.y) : vec4(0.0);
		}
	}
	const ivec2 NB[8] = ivec2[8](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1), ivec2(1, 1), ivec2(-1, -1), ivec2(1, -1), ivec2(-1, 1));
	vec4 cand[8];
	int n = 0;
	for (int k = 0; k < 8; k++) {
		vec4 i = texelFetch(info_tex, clampi(sp + NB[k]), 0);
		if (i.z > 0.0 && probe_kind(i.y) && abs(i.z - own.z) > 1e-7) {
			cand[n] = i;
			n++;
		}
	}
	// (nearest first: reversed Z, larger is nearer)
	for (int a = 0; a < n; a++) {
		int best = a;
		for (int b = a + 1; b < n; b++) {
			if (cand[b].z > cand[best].z) {
				best = b;
			}
		}
		vec4 t = cand[a];
		cand[a] = cand[best];
		cand[best] = t;
		vec4 r = probe_lookup(pos, cand[a].z);
		if (r.w > 0.5) {
			code = cand[a].y;
			raw = cand[a].z;
			return r;
		}
	}
	return vec4(0.0);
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

// A render pixel's world point (its centre, its depth) - probe mode's cameras.
vec3 world_at(vec2 rpos, float raw) {
	float z = main_pz.y / (raw + main_pz.x);
	vec2 ndc = rpos / src_size * 2.0 - 1.0;
	return (osrc_cam * vec4(vec3(ndc.x / osrc_proj.x, -ndc.y / osrc_proj.y, -1.0) * z, 1.0)).xyz;
}

bool blob_in(vec4 c, vec3 wp) {
	if (c.w <= 0.0 || abs(wp.y - c.y) > 0.6) {
		return false;
	}
	vec2 o = wp.xz - (c.xz + caster_away * c.w * 0.35);
	return length(o / vec2(c.w * 1.15, c.w)) < 1.0;  // (the blob reaches 0.95: a little more)
}

// Whether the surface at render point `rpos` (raw depth) lies under an actor's blob now or in
// either probe picture.
bool under_blob(vec2 rpos, float raw) {
	if (raw <= 0.0) {
		return false;
	}
	vec3 wp = world_at(rpos, raw);
	for (int i = 0; i < 4; i++) {
		if (blob_in(casters_now[i], wp) || blob_in(casters_a[i], wp) || blob_in(casters_b[i], wp)) {
			return true;
		}
	}
	return false;
}

float splash_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Whether a drop is landing on the ground texel at world point wp now (pixel_surface's rain).
bool splash_at(vec3 wp) {
	float texel = water_texel;
	vec2 gt = floor(wp.xz / texel);
	vec2 cs = vec2(floor(0.42 / texel));
	vec2 cell = floor(gt / cs);
	float per = 0.7 + splash_hash(cell + 3.1) * 0.6;
	float u = n64_time / per + splash_hash(cell);
	float k = floor(u);
	float lt = fract(u) * per;
	if (lt >= 0.28 || splash_hash(cell + k * 1.37) >= rain.x * 1.1) {
		return false;
	}
	vec2 at = cell * cs + 1.0 + floor(vec2(splash_hash(cell + k), splash_hash(cell + k + 9.0)) * (cs - 2.0));
	vec2 dd = gt - at;
	return lt < 0.08 ? dd == vec2(0.0) : (lt < 0.18 ? ((abs(dd.x) == 1.0 && dd.y == 0.0) || dd == vec2(0.0, 1.0) || dd == vec2(0.0, -1.0)) : (abs(dd.x) == 2.0 && dd.y == 0.0) || (abs(dd.x) == 1.0 && abs(dd.y) == 1.0));
}

// The room surface at render pixel sp faces up (its neighbours' depths, same surface).
bool faces_up(ivec2 sp, float code) {
	vec4 i0 = texelFetch(info_tex, sp, 0);
	ivec2 d = ivec2(1);
	vec4 ix = texelFetch(info_tex, clampi(sp + ivec2(1, 0)), 0);
	vec4 iy = texelFetch(info_tex, clampi(sp + ivec2(0, 1)), 0);
	if (ix.y != code || ix.z <= 0.0) {
		d.x = -1;
		ix = texelFetch(info_tex, clampi(sp - ivec2(1, 0)), 0);
	}
	if (iy.y != code || iy.z <= 0.0) {
		d.y = -1;
		iy = texelFetch(info_tex, clampi(sp - ivec2(0, 1)), 0);
	}
	if (ix.y != code || iy.y != code || ix.z <= 0.0 || iy.z <= 0.0) {
		return false;
	}
	vec2 c = vec2(sp) + 0.5;
	vec3 p0 = world_at(c, i0.z);
	vec3 n = normalize(cross(world_at(c + vec2(float(d.x), 0.0), ix.z) - p0, world_at(c + vec2(0.0, float(d.y)), iy.z) - p0));
	return abs(n.y) > 0.7;
}

// The water texel under window point `pos` (render px; its render pixel sp is water): the
// window ray met with the water's plane (its render pixel's height), and of the blocks round
// it the one whose centre lies in that texel - its colour (w 1 found).
vec4 water_pick(sampler2D pic, vec2 pos, ivec2 sp, vec2 bsz) {
	vec4 own = texelFetch(info_tex, sp, 0);
	float wy = world_at(vec2(sp) + 0.5, own.z).y;
	vec3 o = osrc_cam[3].xyz;
	vec3 far_ = world_at(pos, own.z);
	vec3 dir = far_ - o;
	if (abs(dir.y) < 1e-5) {
		return vec4(0.0);
	}
	vec3 wp = o + dir * ((wy - o.y) / dir.y);
	vec2 tx = floor(wp.xz / water_texel);
	ivec2 q = ivec2(floor(pos / block));
	float best = 1e9;
	vec4 r = vec4(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 b = clamp(q + ivec2(x, y), ivec2(0), ivec2(bsz) - 1);
			vec2 c = (vec2(b) + 0.5) * block;
			vec4 i = texelFetch(info_tex, clampi(ivec2(floor(c))), 0);
			if (i.y != 57.0) {
				continue;
			}
			vec3 bp = world_at(c, i.z);
			if (all(equal(floor(bp.xz / water_texel), tx))) {
				float dd = length(c - pos);
				if (dd < best) {
					best = dd;
					r = vec4(block_col(pic, b, bsz), 1.0);
				}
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
		vec3 col = code == 125.0 ? texelFetch(TEXTURE, sp, 0).rgb : surface_col(TEXTURE, code, q, bp, bsz).rgb;  // (125: a detail decal, its render pixel)
		bool probed = osrc_on && osrc_persp && main_pz.y != 0.0;
		bool probe_hit = false;
		if (probed) {
			// (probe mode here too: this window pixel's surface - probe_pick: the probe's
			// silhouettes - looked up in the probe; the coverage edges and screen lines go on
			// over it)
			float pcode = code;
			float praw = here.z;
			vec4 pc = under_blob(pos, here.z) ? vec4(0.0) : probe_pick(pos, sp, pcode, praw);
			if (pc.w > 0.5) {
				col = pc.rgb;
				probe_hit = true;
				code = pcode;
				here.y = pcode;
				here.z = praw;
				here.x = 1.0;
			}
		}
		probed = probed && here.z > 0.0;
		bool own_lines = screen_lines && !(probe_lines && probe_hit);
		if (probed && !probe_hit && here.y == 57.0) {
			vec4 wc = water_pick(TEXTURE, pos, sp, bsz);
			if (wc.w > 0.5) {
				col = wc.rgb;
			}
		}
		if (splash_on && rain.x > 0.01 && here.z > 0.0 && here.y < 56.0) {
			vec3 wp = world_at(pos, here.z);
			if (splash_at(wp) && faces_up(sp, here.y)) {
				// (the surface lifted, not a flat light colour: dim in shadow and at night)
				float lift = mix(splash_height.y, splash_lift, smoothstep(splash_height.z, splash_height.w, wp.y - splash_height.x));
				col = enc(min(dec(col) * lift + splash_col * 0.03, splash_col));
			}
		}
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
					// (the surface behind the edge from the probe too, else its block on this
					// frame's picture - it changed every frame along every silhouette)
					vec4 bg = probed ? probe_surface(pos, clampi(q2), other.y) : vec4(0.0);
					if (bg.w < 0.5) {
						bg = surface_col(TEXTURE, other.y, ivec2(floor(obp)), obp, bsz);
					}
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
		if (own_lines && here.y >= 0.0 && here.y != 56.0 && here.y != 58.0 && here.y != 57.0) {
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
		if (own_lines && here.y >= 0.0 && !outlined) {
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
		bool rain_world = osrc_on && osrc_persp && main_pz.y != 0.0 && rain_px.y > 0.0;
		vec3 cs = add_shafts(col, qf, bsz, !rain_world);
		if (rain_world && shafts.x > 0.0) {
			cs = world_dust(cs, pos, here.z, shaft_band(qf, bsz));  // (the motes in the world)
		}
		COLOR = vec4(rain_world ? world_rain(cs, pos, here.z) : add_rain(cs, qf, bsz), 1.0);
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
		vec3 col = texelFetch(TEXTURE, q * int(block), 0).rgb;
		{
			// (a detail decal - code 125: its render pixel, not its block's)
			ivec2 spd = clampi(ivec2(floor(win / max(factor, 1e-3) + off + inset)));
			// (the pixel stage marks a detail pixel's alpha -1: orthographic, no screen lines)
			vec4 dp = texelFetch(TEXTURE, spd, 0);
			if (dp.a < -0.5) {
				col = dp.rgb;
				if (debug_code == 125) {
					col = vec3(1.0, 0.0, 1.0);
				}
			}
		}
		if (osrc_on && osrc_persp) {
			// (this window pixel's surface point looked up in the probes - probe_surface; else
			// this frame's own picture)
			vec2 posr = win / max(factor, 1e-3) + off + inset;  // (render px)
			ivec2 spr = clampi(ivec2(floor(posr)));
			float pcode = 0.0;
			float praw = 0.0;
			vec4 pc = under_blob(posr, texelFetch(info_tex, spr, 0).z) ? vec4(0.0) : probe_pick(posr, spr, pcode, praw);
			if (pc.w > 0.5) {
				col = pc.rgb;
			}
		} else if (osrc_on) {
			vec2 posr = win / max(factor, 1e-3) + off + inset;  // (render px)
			vec2 ndc = posr / src_size * 2.0 - 1.0;
			// candidates: this block's distance and its 4 neighbours', nearest first
			float zs[5];
			const ivec2 NB[5] = ivec2[5](ivec2(0), ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
			for (int k = 0; k < 5; k++) {
				ivec2 qn = clamp(q + NB[k], ivec2(0), ivec2(bsz) - 1);
				float z = texelFetch(TEXTURE, qn * int(block), 0).a;
				zs[k] = z > 0.01 ? z : 1e9;
			}
			for (int i = 1; i < 5; i++) {
				float v = zs[i];
				int j = i - 1;
				while (j >= 0 && zs[j] > v) {
					zs[j + 1] = zs[j];
					j--;
				}
				zs[j + 1] = v;
			}
			for (int k = 0; k < 5; k++) {
				if (zs[k] >= 1e8 || (k > 0 && abs(zs[k] - zs[k - 1]) < 1e-3)) {
					continue;
				}
				vec3 o = osrc_at(ndc, zs[k]);
				if (osrc_holds(o.xy, o.z)) {
					// (sharp filter: the 4 texels round it, blended only across about a window
					// pixel at texel borders; one of another surface keeps the centre's colour)
					vec2 tt = o.xy - 0.5;
					vec2 i0 = floor(tt);
					vec2 box = max(fwidth(o.xy), vec2(1e-3));
					vec2 w = clamp((tt - i0 - 0.5) / box + 0.5, 0.0, 1.0);
					vec3 cc = texelFetch(osrc, ivec2(floor(o.xy)), 0).rgb;
					vec3 c4[4];
					for (int m = 0; m < 4; m++) {
						ivec2 tc = ivec2(i0) + ivec2(m & 1, m >> 1);
						vec4 tx = texelFetch(osrc, clamp(tc, ivec2(0), textureSize(osrc, 0) - 1), 0);
						c4[m] = abs(tx.a - o.z) < osrc_tol + 0.1 ? tx.rgb : cc;
					}
					col = enc(mix(mix(c4[0], c4[1], w.x), mix(c4[2], c4[3], w.x), w.y));
					break;
				}
			}
		}
		if (held_code >= 0.0) {
			// (the held object read at its own offset; where the slid world shows its pixels -
			// the place it held in the picture, not where the world has glided to - the world's
			// nearest block of something else fills in, at most a block's sliver)
			vec2 offh = round(held_offset * factor) / max(factor, 1e-3);
			vec2 bph = (win / max(factor, 1e-3) + offh + inset) / block;
			ivec2 qh = clamp(ivec2(floor(bph)), ivec2(0), ivec2(bsz) - 1);
			if (same(block_code(qh, bsz), held_code)) {
				col = block_col(TEXTURE, qh, bsz);
				vec4 dh = texelFetch(TEXTURE, clampi(ivec2(floor(win / max(factor, 1e-3) + offh + inset))), 0);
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
		COLOR = vec4(add_rain(add_shafts(col, vec2(q), bsz, true), vec2(q), bsz), 1.0);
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
}
