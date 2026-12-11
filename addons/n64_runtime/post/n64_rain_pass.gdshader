shader_type canvas_item;
// The pixel-art rain, worked out once per art pixel (RenderScale's rain pass: a SubViewport the
// size of the pixel-art picture) - the screen layer reads one texel of it per window pixel
// (n64_upscale_layer add_rain). Was in the screen layer itself, its 16-sheet loop run per window
// pixel (~25 per art pixel at 1080p): ~1.2 ms a frame. Out: r = how strongly a drop lifts the
// colour there (0 none).
// Drops on SHEETS planes square to the view, fixed in the world RAIN_SHEET metres apart, from in
// front of the player to well behind; each pixel takes the nearest sheet that has a drop there
// and lies in front of the scene's surface (its depth: info_tex, last frame's) - drops stop on
// roofs and the ground, pass behind houses and trees, fall in front of the player; farther
// sheets fainter. One crisp art pixel wide (the user's rain_ref, 2026-12-03). Also (b) the
// lamps' glow at night (lamp_glow: halo + cone haze, lt1-lt3) - the pass runs then, rain or not.
uniform sampler2D info_tex : filter_nearest;  // coverage share, code, raw depth (render size)
uniform sampler2D pic_tex : filter_nearest;   // the picture (render size): lit windows' glow
uniform float block = 1.0;
// info_tex and pic_tex are LAST frame's (this pass renders before the frame's picture): the
// snapped camera's step since then - art pixels right / up, metres forward - lines them up with
// this frame (exact: the pixel camera moves in whole art pixels). Without it everything read off
// them (window glow, where rain and drips stop) shook a pixel back and forth while walking.
uniform vec3 prev_step = vec3(0.0);

uniform float under_amount = 0.0;
uniform vec4 rain = vec4(0.0);
uniform vec4 rain_cam = vec4(0.0);      // camera world place xyz, w metres per art pixel
uniform vec3 rain_right = vec3(1.0, 0.0, 0.0);
uniform vec3 rain_up = vec3(0.0, 1.0, 0.0);
uniform vec3 rain_fwd = vec3(0.0, 0.0, -1.0);  // (the way the camera looks)
uniform vec2 rain_proj = vec2(1.0, 0.0);       // projection z.z, w.z (orthographic depth -> distance)
// The lit lamps in view (world xyz, w reach - every one on screen, up to 24: the nearest 8
// popped lamps in and out as the camera moved) and how far they're on: a drop near one
// catches its light (pr1 reference) - out g, read by the screen layer to tint it amber.
uniform vec4 rain_lamps[24];
uniform float rain_lamp_on = 0.0;
// The roof drips nearest the camera (RainDrip: world edges, RenderScale picks them): per drip
// drip_a = edge start xyz + how far the water falls, drip_b = edge end xyz + the share of the
// edge running. Drawn like the rain - one art pixel wide, the scene's colour lifted, bright at
// each drop's falling end: beads gathering under the eave, letting go one at a time.
// The lamps' glow (lamp_glow): halo radius (m), its strength when dry (1 in rain), the cone's
// haze in rain / when dry, cone spread (m wider per m down) and reach (x the lamp's reach), bands.
uniform float glow_halo = 0.9;
uniform float glow_halo_dry = 0.55;
uniform float glow_haze = 0.0;
uniform float glow_haze_dry = 0.0;
uniform float glow_cone_spread = 0.62;
uniform float glow_cone_reach = 1.25;
uniform float glow_bands = 6.0;
// The pool of light on the ground under each lamp, in rain / dry.
uniform float glow_pool = 0.7;
uniform float glow_pool_dry = 0.55;
uniform float glow_pool_drop = 2.3;  // (metres from a lamp's head down to the ground)
uniform float held_code = -1.0;  // (the player's code when held on its own layer - never lit here)
// Lit windows (and any warm light on the picture - lamp glass, fires): art pixels this bright
// and warm glow out to window_reach art pixels (window_glow strong) - read off the picture, so
// nothing has to list the windows. Cold glows (the moon's shards) are left alone.
uniform float window_bright = 0.62;
uniform float window_reach = 9.0;
uniform float window_glow = 0.85;
const int DRIPS = 32;
uniform vec4 drip_a[32];
uniform vec4 drip_b[32];
uniform int drip_n = 0;
const float DRIP_SPACING = 0.28;  // (metres between a roof's channels)
// Drips: share of a roof's channels running (x the drip's density), and how bright (subdued:
// the user asked for fewer, fainter).
uniform float drip_share = 0.22;
uniform float drip_alpha = 0.6;
const int RAIN_SHEETS = 16;
const float RAIN_SHEET = 1.5;     // (metres between sheets)
const float RAIN_FRONT = 7.0;     // (nearer than this in front of the player: the brightest, nearest streaks)
const float RAIN_BACK = 17.0;     // (the farthest sheet, metres behind the player)
const float RAIN_CYCLE = 150.0;   // (art pixels between drops in a lane)
const float RAIN_SPEED = 300.0;   // (art pixels a second)


ivec2 last_frame(vec2 q) {
	vec2 bsz = vec2(textureSize(info_tex, 0)) / block;
	vec2 a = clamp(floor(q) + vec2(prev_step.x, -prev_step.y), vec2(0.0), bsz - 1.0);
	return ivec2(a) * int(block);
}

// This pixel's scene distance along the view (this frame's camera), 1e6 for none.
float scene_at(vec2 q) {
	float raw = texelFetch(info_tex, last_frame(q), 0).z;
	return raw <= 0.0 ? 1e6 : (rain_proj.y - raw) / rain_proj.x - prev_step.z;
}

float shaft_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// How far into lamp `i`'s cone of light world point `p` is (0 outside, 1 on its axis near the
// head): a street lamp throws its light down in a wide cone (lt1 / lt3).
float lamp_cone(vec3 p, int i) {
	vec3 L = rain_lamps[i].xyz;
	float below = L.y - p.y;
	if (below < -0.15) {
		return 0.0;
	}
	float reach = rain_lamps[i].w * glow_cone_reach;
	float rc = 0.2 + max(below, 0.0) * glow_cone_spread;
	float side = length((p - L).xz);
	float inside = 1.0 - smoothstep(rc * 0.55, rc, side);
	return inside * pow(clamp(1.0 - below / reach, 0.0, 1.0), 1.3);
}

float lamp_lit(vec3 p) {
	float lit = 0.0;
	for (int i = 0; i < 24; i++) {
		if (rain_lamps[i].w <= 0.0) {
			continue;
		}
		// (across the view, not in depth: a drop passing in front of the lamp's glow catches it)
		vec3 dd = p - rain_lamps[i].xyz;
		dd -= rain_fwd * dot(dd, rain_fwd);
		float f = max(1.0 - length(dd) / rain_lamps[i].w, 0.0);
		lit = max(lit, f * f);
		// (and every drop falling through its cone of light: lit up amber - lt1 / lt3)
		lit = max(lit, lamp_cone(p, i) * 0.9);
	}
	return clamp(lit * 2.2, 0.0, 1.0) * rain_lamp_on;
}

// The lamps' glow on the picture (lt1-lt3), worked out per art pixel: a halo round each head in
// stepped, dithered bands (pixel bloom: no soft blur), and the haze of its cone of light in the
// rainy air under it - each hidden by whatever stands in front of it. 0..1, warm light added.
float bayer4(vec2 q) {
	ivec2 b = ivec2(mod(floor(q), 4.0));
	int i = b.x + b.y * 4;
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

vec2 lamp_glow(vec2 q, vec3 p0, float scene, float code) {
	if (rain_lamp_on <= 0.0) {
		return vec2(0.0);
	}
	float g = 0.0;
	float pl = 0.0;  // (the pool on the ground: lights the ground's own colour - kept apart)
	float wet = clamp(rain.x * 1.6, 0.0, 1.0);
	for (int i = 0; i < 24; i++) {
		if (rain_lamps[i].w <= 0.0) {
			continue;
		}
		vec3 L = rain_lamps[i].xyz;
		float dl = dot(L - p0, rain_fwd);  // (the lamp's distance along the view)
		vec3 o = p0 + rain_fwd * dl - L;   // (this pixel's offset from the head, in the lamp's plane)
		float r = length(o);
		// halo: round the head, over its surroundings unless a wall stands in front of the head
		if (scene > dl - 0.35 || r < glow_halo * 0.35) {
			float h = clamp(1.0 - r / glow_halo, 0.0, 1.0);
			g = max(g, h * h * mix(glow_halo_dry, 1.0, wet));
		}
		// haze: the cone in the air - only well in front of the scene, fading out before it
		// reaches a surface (it read as a flat card cut off by the ground)
		if (scene > dl - 0.6) {
			vec3 pc = p0 + rain_fwd * dl;
			float rc = 0.2 + max(L.y - pc.y, 0.0) * glow_cone_spread;
			float air = smoothstep(dl - 0.2, dl + rc * 2.5 + 0.6, scene);
			g = max(g, lamp_cone(pc, i) * air * mix(glow_haze_dry, glow_haze, wet));
		}
		// the pool: where the light lands - a round patch on the ground under the head
		// (glow_pool_drop metres below it), worked out exactly on that plane from this pixel's
		// ray; hidden where something stands in front of the ground there (the depth is only
		// good to a few tenths of a metre: used just for that)
		if (rain_fwd.y < -0.05) {
			float gy = L.y - glow_pool_drop;
			float tg = (gy - p0.y) / rain_fwd.y;
			float rg = 0.35 + glow_pool_drop * glow_cone_spread * 1.15;
			// (only on level geometry - the ground (codes 0..63): never over a character or a prop,
			// whatever their depth reads; the depth is coarse, so only a generous margin hides it
			// under something standing well above the ground, a stall's roof)
			if (code >= 0.0 && code < 63.5 && abs(code - held_code) > 0.5 && scene > tg - 1.5) {
				vec3 pg = p0 + rain_fwd * tg;
				float side = length((pg - L).xz);
				float pool = 1.0 - smoothstep(rg * 0.15, rg, side);
				pl = max(pl, pool * mix(glow_pool_dry, glow_pool, wet));
			}
		}
	}
	return vec2(g, pl) * rain_lamp_on;
}

// How much warm light on the picture glows round this art pixel: rings of taps, each lit
// window pixel adding by its brightness, nearer ones more.
float warm_src(ivec2 a) {
	vec3 c = texelFetch(pic_tex, last_frame(vec2(a)), 0).rgb;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float warm = smoothstep(0.0, 0.12, c.r - c.b);
	return clamp((l - window_bright) / (1.0 - window_bright), 0.0, 1.0) * warm;
}

float window_bloom(vec2 q, vec2 bsz) {
	if (rain_lamp_on <= 0.0) {
		return 0.0;
	}
	if (warm_src(ivec2(q)) > 0.15) {
		return 0.0;  // (the pane itself: already the light - no bands over it)
	}
	// (most pixels have no lit window near: a sparse look first - 16 taps on two rings - and the
	// full 48 only where it finds warm light)
	float near = 0.0;
	for (int k = 0; k < 8; k++) {
		float an = float(k) * 0.7854;
		for (int r = 1; r <= 2; r++) {
			vec2 a = clamp(q + floor(vec2(cos(an), sin(an)) * window_reach * float(r) * 0.5 + 0.5), vec2(0.0), bsz - 1.0);
			near += warm_src(ivec2(a));
		}
	}
	if (near <= 0.0) {
		return 0.0;
	}
	// (12 directions x 4 rings: round, not a star; nearer rings count more)
	float g = 0.0;
	for (int r = 1; r <= 4; r++) {
		float rad = window_reach * float(r) / 4.0;
		float w = 1.0 - float(r - 1) / 4.0;
		for (int k = 0; k < 12; k++) {
			float an = (float(k) + 0.5 * float(r % 2)) * 0.5236;
			vec2 a = q + floor(vec2(cos(an), sin(an)) * rad + 0.5);
			if (a.x < 0.0 || a.y < 0.0 || a.x >= bsz.x || a.y >= bsz.y) {
				continue;
			}
			g += warm_src(ivec2(a)) * w * 0.11;
		}
	}
	return clamp(g, 0.0, 1.0) * window_glow * rain_lamp_on;
}

// (stepped: whole bands, solid; only where one band meets the next a 2x2 checker - the
// pixel-art bloom ring - never a scatter of lone dots in the faint outer glow)
// `w` the art pixel's place in the WORLD (whole pixels across / up the view - fixed as the
// camera scrolls): a checker on the screen grid flipped against the world at every camera
// step and the band edges shimmered while walking.
float glow_steps(float g, vec2 w) {
	float x = g * glow_bands;
	float base = floor(x);
	float chk = mod(w.x + w.y, 2.0);
	float up = (x - base) > mix(0.38, 0.62, chk) ? 1.0 : 0.0;
	return (base + up) / glow_bands;
}

// One roof channel's water at `below` metres under the eave (time t): a bead gathering under the
// eave, letting go, falling with gravity as a short drop, gone at the ground - then the next
// (each channel its own pace). x lift (0 none).
float drip_at(float below, float drop, float m, float t, float h, float h2) {
	float period = mix(0.9, 1.8, h2) / mix(0.8, 1.4, clamp(rain.x * 1.6, 0.0, 1.0));
	float ph = fract(t / period + h * 7.0);
	float hold = 0.55;  // (share of the period the bead hangs, swelling)
	if (ph < hold) {
		// the bead: one art pixel under the eave, brightening as it swells
		return below < m * 1.2 ? mix(0.08, 0.3, ph / hold) * drip_alpha : 0.0;
	}
	float tf = (ph - hold) * period;
	float y = 4.9 * tf * tf;  // (metres fallen)
	if (y > drop + m) {
		return 0.0;
	}
	float len = clamp(9.8 * tf * (1.0 / 24.0), m * 1.5, m * 4.0);  // (stretched by its speed)
	float kk = y - below;  // (0 at the drop's leading end, rising up its length)
	if (kk < 0.0 || kk > len) {
		return 0.0;
	}
	return mix(0.45, 0.15, kk / len) * drip_alpha;
}

// The nearest drip through this pixel in front of the scene: x lift, y lamp, z distance. Water
// runs off at the roof's channels (DRIP_SPACING apart), only some running; only eaves facing
// the camera (the far eave's drips are behind the house).
vec3 drip_amount(vec3 p0, float scene, float col, float m, float t) {
	vec3 best = vec3(0.0, 0.0, 1e6);
	float share = drip_share * mix(0.6, 1.0, clamp(rain.x * 1.6, 0.0, 1.0));
	for (int i = 0; i < DRIPS; i++) {
		if (i >= drip_n) {
			break;
		}
		vec3 A = drip_a[i].xyz;
		vec3 B = drip_b[i].xyz;
		float drop = drip_a[i].w;
		float dens = drip_b[i].w * share;
		vec3 e = B - A;
		float el = length(e);
		if (el < 0.01) {
			continue;
		}
		vec3 eh = e / el;
		float s = fract(dot(A, vec3(0.1371, 0.3113, 0.7319))) * 997.0;
		vec3 n = normalize(cross(e, vec3(0.0, 1.0, 0.0)));  // (outward: RainDrip orders A, B so)
		float dn = dot(rain_fwd, n);
		if (dn > 0.2) {
			continue;  // (its outside faces away: the far eave, behind the house)
		}
		int nch = min(int(el / DRIP_SPACING), 64);
		if (dn < -0.2) {
			// facing the camera: the channel under this pixel's column, where the ray meets the curtain
			float d = dot(A - p0, n) / dn;
			if (d > scene - 0.05 || d >= best.z) {
				continue;
			}
			vec3 p = p0 + rain_fwd * d;
			float u = dot(p - A, eh);
			float k = floor(u / DRIP_SPACING);
			if (k < 0.0 || k >= float(nch)) {
				continue;
			}
			vec3 c = A + eh * ((k + 0.5) * DRIP_SPACING);
			if (abs(dot(p - c, rain_right)) > m * 0.5) {
				continue;  // (one art pixel wide, on the channel)
			}
			if (shaft_hash(vec2(k, s)) > dens) {
				continue;
			}
			float below = mix(A.y, B.y, (k + 0.5) * DRIP_SPACING / el) - p.y;
			if (below < 0.0 || below > drop + m) {
				continue;
			}
			float a = drip_at(below, drop, m, t, shaft_hash(vec2(k, s + 31.0)), shaft_hash(vec2(k, s + 91.0)));
			if (a > 0.0) {
				best = vec3(a, lamp_lit(p), d);
			}
		} else {
			// edge-on: its channels all fall in one column - the nearest running one the ray meets
			float xe = floor(dot(mix(A, B, 0.5), rain_right) / m + 0.5);
			if (abs(col - xe) > 0.5) {
				continue;
			}
			float fe = dot(rain_fwd, eh);
			if (abs(fe) < 1e-3) {
				continue;
			}
			for (int k = 0; k < 64; k++) {
				if (k >= nch) {
					break;
				}
				float kf = fe > 0.0 ? float(k) : float(nch - 1 - k);
				if (shaft_hash(vec2(kf, s)) > dens) {
					continue;
				}
				float d = ((kf + 0.5) * DRIP_SPACING - dot(p0 - A, eh)) / fe;
				if (d > scene - 0.05 || d >= best.z) {
					continue;
				}
				vec3 p = p0 + rain_fwd * d;
				float below = mix(A.y, B.y, (kf + 0.5) * DRIP_SPACING / el) - p.y;
				if (below < 0.0 || below > drop + m) {
					continue;
				}
				float a = drip_at(below, drop, m, t, shaft_hash(vec2(kf, s + 31.0)), shaft_hash(vec2(kf, s + 91.0)));
				if (a > 0.0) {
					best = vec3(a, lamp_lit(p), d);
					break;
				}
			}
		}
	}
	return best;
}

// x how strongly a drop lifts the colour (0 none), y how much a lamp lights it.
vec2 rain_amount(vec2 q, vec2 bsz) {
	if (rain.x <= 0.01 || under_amount > 0.5 || rain_cam.w <= 0.0) {
		return vec2(0.0);
	}
	float m = rain_cam.w;
	float t = floor(rain.z * 24.0) / 24.0;  // (24 fps steps, like the characters)
	// this pixel's ray (orthographic: along the view from its place on the camera's plane)
	vec2 xy = vec2(floor(q.x) + 0.5 - bsz.x * 0.5, bsz.y * 0.5 - floor(q.y) - 0.5) * m;
	vec3 p0 = rain_cam.xyz + rain_right * xy.x + rain_up * xy.y;
	float scene = scene_at(q);  // (distance along the view)
	float cf = dot(p0, rain_fwd);
	// (the sheets fill the RAIN_SHEETS * RAIN_SHEET metres in front of what this pixel sees - at
	// most out to RAIN_BACK behind the player: a band fixed round the player left the near ground
	// at the bottom of the screen (~20 m nearer the camera at this pitch) with no rain before it.
	// Whole sheets, so each stays fixed in the world.)
	float end_d = min(scene, RAIN_BACK);
	float k0 = ceil((cf + end_d - float(RAIN_SHEETS) * RAIN_SHEET) / RAIN_SHEET);
	// (the column in the world: the same for every sheet - right is square to the view)
	float col = floor(dot(p0, rain_right) / m + 0.5);
	// (the roof drips: nearer than the scene; a rain streak in front of one still wins)
	vec3 dr = drip_n > 0 ? drip_amount(p0, scene, col, m, t) : vec3(0.0, 0.0, 1e6);
	if (dr.x > 0.0) {
		scene = min(scene, dr.z);
	}
	for (int i = 0; i < RAIN_SHEETS; i++) {
		float k = k0 + float(i);
		float d = k * RAIN_SHEET - cf;  // (this sheet's distance along the view)
		if (d > scene - 0.05) {
			break;  // (behind the surface: this sheet and every farther one hidden)
		}
		vec3 p = p0 + rain_fwd * d;
		float yw = p.y / m;  // (height, art pixels)
		float u = col + floor(yw * rain.y * 0.3);  // (near vertical: a third of the wind's slant)
		float h = shaft_hash(vec2(u, k * 7.31));
		if (h > rain.x * 0.035) {
			continue;  // (this sheet has no streak in this column)
		}
		float h2 = shaft_hash(vec2(u, k * 3.17 + 91.0));
		float near = 1.0 - clamp((d + RAIN_FRONT) / (RAIN_FRONT + float(RAIN_SHEETS) * RAIN_SHEET), 0.0, 1.0);
		// (layered: near streaks long and bright, far ones short and faint)
		float len = mix(7.0, 20.0, near) + floor(h2 * mix(6.0, 24.0, near));
		float fall = yw + t * RAIN_SPEED * (0.85 + 0.3 * h2) + h2 * RAIN_CYCLE * 13.0;
		float kk = mod(fall, RAIN_CYCLE);  // (0 at a drop's falling end, rising up its length)
		if (kk >= len) {
			continue;
		}
		float a = mix(0.55, 0.15, kk / len) * mix(0.22, 1.0, near * near);
		return vec2(a, lamp_lit(p + rain_up * (kk * m)));
	}
	return dr.xy;
}


void fragment() {
	vec2 bsz = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 q = floor(FRAGCOORD.xy);
	vec2 r = rain_amount(q, bsz);
	float glow = 0.0;
	if (under_amount <= 0.5 && rain_cam.w > 0.0) {
		float m = rain_cam.w;
		vec2 xy = vec2(q.x + 0.5 - bsz.x * 0.5, bsz.y * 0.5 - q.y - 0.5) * m;
		vec3 p0 = rain_cam.xyz + rain_right * xy.x + rain_up * xy.y;
		float scene = scene_at(q);
		vec2 wpx = vec2(floor(dot(p0, rain_right) / m + 0.5), floor(dot(p0, rain_up) / m + 0.5));
		float code = texelFetch(info_tex, last_frame(q), 0).y;
		vec2 lg = lamp_glow(q, p0, scene, code);
		float air = glow_steps(max(lg.x, window_bloom(q, bsz)), wpx);
		float pool = glow_steps(lg.y, wpx);
		// (b: the air's glow in 0..0.5, screened over the picture - or the pool in 0.5..1,
		// lighting the ground's own colour, so what's dark there (a shadow) stays dark)
		glow = pool > air ? 0.5 + 0.5 * pool : 0.5 * air;
	}
	COLOR = vec4(r.x, r.y, glow, 1.0);
}
