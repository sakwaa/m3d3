// The broken moon (references/story/the_long_rain.md: the Crossing burst above it, long ago), in
// every sky from the start and never remarked on - and, the pixel camera seeing little open sky, in
// its water: a far body's reflection under an orthographic camera sits at one place on the screen,
// so any river, pond or puddle that passes under that place shows it. Drawn in game pixels: a pale
// disc with a jagged bite gone from one side, its pieces drifting off the break, a thin tilted ring
// of debris. Now and then a stone falls from near it (the Long Rain hasn't quite stopped).
// broken_moon(screen game pixel, the moon's middle in game pixels, radius, mirrored?, time, night
// 0..1) -> rgb + coverage.

float bm_hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

vec4 broken_moon(vec2 g, vec2 mc, float moon_r, bool mirrored, float time, float night, float fall_every) {
	vec3 lit = vec3(0.96, 0.93, 0.82);
	vec3 dark = vec3(0.7, 0.7, 0.72);
	vec2 q = g + 0.5 - mc;
	if (mirrored) {
		q.y = -q.y;  // (seen in water: upside down)
	}
	vec4 out_c = vec4(0.0);
	float vis = mix(0.45, 1.0, night);
	float r = length(q);
	// the bite: a big jagged circle gone from the lower right, its edge ragged per pixel
	vec2 bc = vec2(moon_r * 0.85, moon_r * 0.55);
	float br = moon_r * 0.75 + (bm_hash(floor(atan(q.y - bc.y, q.x - bc.x) * 6.0)) - 0.5) * 2.2;
	bool bitten = length(q - bc) < br;
	if (r < moon_r && !bitten) {
		// mottled: a few dark seas; the side away from the light shaded
		float sea = bm_hash(floor(q.x / 3.0) * 7.0 + floor(q.y / 3.0) * 13.0);
		vec3 m = sea > 0.72 ? dark : lit;
		if (dot(q, vec2(0.7, 0.7)) > moon_r * 0.55) {
			m *= 0.86;
		}
		out_c = vec4(m, vis);
	} else {
		// the pieces off the break: a few loose chunks, 1 - 3 pixels
		for (int i = 0; i < 6; i++) {
			float fi = float(i);
			vec2 at = bc * 1.1 + vec2(bm_hash(fi + 1.0) * 9.0, bm_hash(fi + 7.0) * 7.0 - 1.0) + vec2(fi * 1.6, fi * 0.9);
			if (length(q - at) < 0.6 + bm_hash(fi + 3.0) * 1.1) {
				out_c = vec4(dark * 1.05, vis);
			}
		}
		// the debris ring: a tilted ellipse of short runs (two pixels at least: the pixel stage's
		// clean-up takes a lone pixel back to its neighbours)
		vec2 e = vec2(q.x * 0.94 + q.y * 0.34, -q.x * 0.34 + q.y * 0.94);
		float er = length(e / vec2(moon_r * 2.1, moon_r * 0.55));
		if (abs(er - 1.0) < 0.09 && bm_hash(floor(atan(e.y, e.x) * 11.0) + 5.0) > 0.35) {
			out_c = vec4(lit * 0.9, vis * 0.8);
		}
	}
	// a falling stone now and then: from near the moon down toward the horizon, ~1.6 s
	float cyc = floor(time / fall_every);
	float tin = time - cyc * fall_every - bm_hash(cyc) * (fall_every - 3.0);
	if (tin > 0.0 && tin < 1.6) {
		vec2 from = vec2(-moon_r * 2.0 - bm_hash(cyc + 9.0) * 40.0, -moon_r * 1.5);
		vec2 dir = normalize(vec2(-0.55 - bm_hash(cyc + 4.0) * 0.3, -1.0));
		vec2 rel = q - (from + dir * tin * 38.0);
		float along = -dot(rel, dir);
		float across = abs(rel.x * dir.y - rel.y * dir.x);
		if (across < 0.75 && along > -0.5 && along < 9.0) {
			float fade = 1.0 - along / 9.0;
			if (along < 1.0 || bm_hash(g.x * 3.1 + g.y * 7.7) < fade * 0.9) {
				out_c = along < 1.0 ? vec4(1.0, 0.95, 0.8, vis) : vec4(lit, vis * 0.7);
			}
		}
	}
	return out_c;
}
