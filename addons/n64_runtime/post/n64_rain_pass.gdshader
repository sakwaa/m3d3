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
// sheets fainter. One crisp art pixel wide (the user's rain_ref, 2026-12-03).
uniform sampler2D info_tex : filter_nearest;  // coverage share, code, raw depth (render size)
uniform float block = 1.0;
uniform float under_amount = 0.0;
uniform vec4 rain = vec4(0.0);
uniform vec4 rain_cam = vec4(0.0);      // camera world place xyz, w metres per art pixel
uniform vec3 rain_right = vec3(1.0, 0.0, 0.0);
uniform vec3 rain_up = vec3(0.0, 1.0, 0.0);
uniform vec3 rain_fwd = vec3(0.0, 0.0, -1.0);  // (the way the camera looks)
uniform vec2 rain_proj = vec2(1.0, 0.0);       // projection z.z, w.z (orthographic depth -> distance)
// The lit lamps nearest the camera (world xyz, w reach) and how far they're on: a drop near one
// catches its light (pr1 reference) - out g, read by the screen layer to tint it amber.
uniform vec4 rain_lamps[8];
uniform float rain_lamp_on = 0.0;
const int RAIN_SHEETS = 16;
const float RAIN_SHEET = 1.5;     // (metres between sheets)
const float RAIN_FRONT = 7.0;     // (the nearest sheet, metres in front of the player)
const float RAIN_CYCLE = 150.0;   // (art pixels between drops in a lane)
const float RAIN_SPEED = 300.0;   // (art pixels a second)


float shaft_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float lamp_lit(vec3 p) {
	float lit = 0.0;
	for (int i = 0; i < 8; i++) {
		if (rain_lamps[i].w <= 0.0) {
			continue;
		}
		// (across the view, not in depth: a drop passing in front of the lamp's glow catches it)
		vec3 dd = p - rain_lamps[i].xyz;
		dd -= rain_fwd * dot(dd, rain_fwd);
		float f = max(1.0 - length(dd) / rain_lamps[i].w, 0.0);
		lit = max(lit, f * f);
	}
	return clamp(lit * 2.2, 0.0, 1.0) * rain_lamp_on;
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
	float raw = texelFetch(info_tex, ivec2(floor(q)) * int(block), 0).z;
	float scene = raw <= 0.0 ? 1e6 : (rain_proj.y - raw) / rain_proj.x;  // (distance along the view)
	float cf = dot(p0, rain_fwd);
	float k0 = ceil((cf - RAIN_FRONT) / RAIN_SHEET);
	// (the column in the world: the same for every sheet - right is square to the view)
	float col = floor(dot(p0, rain_right) / m + 0.5);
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
	return vec2(0.0);
}


void fragment() {
	vec2 bsz = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 r = rain_amount(floor(FRAGCOORD.xy), bsz);
	COLOR = vec4(r.x, r.y, 0.0, 1.0);
}
