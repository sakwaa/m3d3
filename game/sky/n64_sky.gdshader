shader_type sky;
// N64-style textured sky: zenith/horizon gradient, two scrolling layers of an I4 cloud
// texture thresholded by cloud cover, Majora's Mask style point stars turning with the hour, a sun /
// moon disc and lightning flashes, quantised to RGBA16 with a 2x2 ordered dither.
// Colours come from DynamicSky (weather preset x time of day).

uniform vec3 zenith : source_color = vec3(0.2, 0.45, 0.9);
uniform vec3 horizon : source_color = vec3(0.65, 0.8, 0.95);
uniform vec3 cloud_light : source_color = vec3(1.0);
uniform vec3 cloud_dark : source_color = vec3(0.6, 0.65, 0.75);
uniform float stars = 0.0;
uniform float cloud_cover = 0.3;
uniform float cloud_softness = 0.35;
// Accumulated drift (texture repeats), so speed changes never jump.
uniform vec2 cloud_offset = vec2(0.0);
// Texture repeats per unit of the cloud plane.
uniform float cloud_scale = 0.35;
uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform float star_angle = 0.0;
// Stars are individual soft points (like MM's star primitives at 240p), not a texture:
// one candidate per cell of a cube-map grid, `star_fill` of cells lit.
uniform float star_density = 36.0;
uniform float star_fill = 0.4;
// Angular radius in radians (~0.002 is about one N64 pixel), and the share of the radius
// that fades out (0 = hard disc, 1 = soft from the centre).
uniform float star_size = 0.002;
uniform float star_softness = 0.35;
uniform float star_twinkle = 0.3;
// Direction towards the sun (day) or moon (night), its colour and size (cosine of radius).
uniform vec3 disc_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 disc_color : source_color = vec3(1.0, 0.95, 0.8);
uniform float disc_size = 0.9994;
uniform float disc_glow = 0.35;
uniform float flash = 0.0;
// Majora's Mask's stars (DynamicSky.mm_stars): dashes one N64 pixel tall (pixel_angle
// radians) and 0.5-2.5 wide, no twinkle; one colour per block of the lavender-to-pink
// palette, a few blue "constellation" stars and one orange.
uniform bool star_mm = false;
uniform float pixel_angle = 0.0045;
// Majora's Mask's sky tint: out = env + (prim - env) x sky, per channel (display colours).
uniform bool sky_tint_on = false;
uniform vec3 sky_prim : source_color = vec3(1.0);
uniform vec3 sky_env : source_color = vec3(0.0);

const vec3 MM_PALETTE[16] = vec3[](vec3(64, 80, 112), vec3(96, 96, 128), vec3(128, 112, 144), vec3(160, 128, 160),
	vec3(192, 144, 168), vec3(224, 160, 176), vec3(224, 160, 176), vec3(104, 104, 136), vec3(136, 120, 152),
	vec3(168, 136, 168), vec3(200, 152, 184), vec3(232, 168, 184), vec3(224, 176, 184), vec3(240, 192, 192),
	vec3(232, 184, 192), vec3(248, 200, 192));
const vec3 MM_BRIGHT[8] = vec3[](vec3(65, 164, 255), vec3(131, 164, 230), vec3(98, 205, 255), vec3(82, 82, 255),
	vec3(123, 164, 164), vec3(98, 205, 255), vec3(98, 164, 230), vec3(255, 90, 0));
uniform bool dither = true;

vec3 star_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// Direction for a point (-1..1) on cube face `f` (0/1 = +-X, 2/3 = +-Y, 4/5 = +-Z).
vec3 face_dir(float f, vec2 uv) {
	float s = mod(f, 2.0) < 0.5 ? 1.0 : -1.0;
	if (f < 1.5) {
		return vec3(s, uv);
	} else if (f < 3.5) {
		return vec3(uv.x, s, uv.y);
	}
	return vec3(uv, s);
}

vec3 star_field(vec3 d, float time) {
	vec3 a = abs(d);
	float f;
	vec2 uv;
	if (a.x >= a.y && a.x >= a.z) {
		f = d.x > 0.0 ? 0.0 : 1.0;
		uv = d.yz / a.x;
	} else if (a.y >= a.z) {
		f = d.y > 0.0 ? 2.0 : 3.0;
		uv = d.xz / a.y;
	} else {
		f = d.z > 0.0 ? 4.0 : 5.0;
		uv = d.xy / a.z;
	}
	vec2 g = (uv * 0.5 + 0.5) * star_density;
	vec2 base = floor(g);
	vec3 col = vec3(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 cell = base + vec2(float(i), float(j));
			vec3 h = star_hash(vec3(cell, f * 17.0 + 3.0));
			if (h.z > star_fill) {
				continue;
			}
			vec3 h2 = star_hash(vec3(cell.yx, f * 31.0 + 11.0));
			vec2 p = (cell + 0.15 + 0.7 * h.xy) / star_density * 2.0 - 1.0;
			if (star_mm) {
				// A dash: 1 pixel tall, 0.5-2.5 wide (coverage-blended edges, as their AA lines).
				vec3 sdir = normalize(face_dir(f, p));
				vec3 hx = normalize(cross(vec3(0.0, 1.0, 0.0), sdir) + vec3(1e-5));
				vec3 vy = cross(sdir, hx);
				vec3 dd = d - sdir;
				float px = dot(dd, hx) / pixel_angle;
				float py = dot(dd, vy) / pixel_angle;
				float w = (h2.z * h2.z * 8.0 + 2.0) / 4.0;
				float cov = clamp(w * 0.5 + 0.5 - abs(px), 0.0, 1.0) * clamp(1.0 - abs(py), 0.0, 1.0);
				if (cov <= 0.0 || dot(d, sdir) < 0.0) {
					continue;
				}
				vec3 tint = h2.y < 0.03 ? MM_BRIGHT[int(h2.x * 8.0) % 8] / 255.0 : MM_PALETTE[int(h2.x * 16.0) % 16] / 255.0;
				col += tint * cov;
				continue;
			}
			float ang = length(cross(d, normalize(face_dir(f, p))));
			// Mostly faint, a few bright (and slightly bigger) ones.
			float bright = 0.25 + 0.75 * pow(h2.x, 3.0);
			float r = star_size * mix(0.75, 1.5, h2.x * h2.x);
			// Solid core, short filtered rim.
			float k = clamp((1.0 - ang / r) / max(star_softness, 0.01), 0.0, 1.0);
			if (k <= 0.0) {
				continue;
			}
			// Pale white / blue / yellow / orange, like MM's star colours.
			vec3 tint = h2.y < 0.55 ? vec3(1.0) : h2.y < 0.75 ? vec3(0.78, 0.87, 1.0)
				: h2.y < 0.92 ? vec3(1.0, 0.96, 0.78) : vec3(1.0, 0.82, 0.68);
			float tw = 1.0 - star_twinkle * (0.5 + 0.5 * sin(time * (1.3 + 2.5 * h2.z) + h2.z * 40.0));
			col += tint * k * bright * tw;
		}
	}
	return col;
}

vec3 mm_tint(vec3 c) {
	vec3 g = pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2));
	vec3 e = pow(sky_env, vec3(1.0 / 2.2));
	g = e + (pow(sky_prim, vec3(1.0 / 2.2)) - e) * g;
	return pow(clamp(g, 0.0, 1.0), vec3(2.2));
}

// The orthographic pixel camera sees one sky direction only (a flat colour): `screen_dir` makes
// one up from the screen place instead - the top of the screen high in the sky, its middle down
// at the horizon, across the view +-40 degrees round the camera's heading (`screen_yaw`) - so the
// sky past the bent horizon (Zone.horizon_bend) has its gradient, clouds, sun and stars.
uniform bool screen_dir = false;
uniform float screen_yaw = 0.0;
uniform float screen_horizon = 0.3;  // (UV y of the horizon: CameraDirector.horizon_uv)

void sky() {
	vec3 d = EYEDIR;
	if (screen_dir && !AT_CUBEMAP_PASS) {
		// (the horizon at screen_horizon, the zenith-ish at the top of the screen)
		float h = max(screen_horizon, 0.04);
		float el = clamp((h - SCREEN_UV.y) / h, -0.4, 1.0) * 1.1;
		float az = screen_yaw + (SCREEN_UV.x - 0.5) * 1.4;
		d = normalize(vec3(-sin(az) * cos(el), sin(el), -cos(az) * cos(el)));
	}
	if (AT_CUBEMAP_PASS) {
		COLOR = mix(horizon, zenith, clamp(d.y, 0.0, 1.0));
	} else {
		float up = clamp(d.y, 0.0, 1.0);
		vec3 col = mix(horizon, zenith, sqrt(up));
		// Below the horizon: darker horizon colour (fog hides the seam with the ground).
		col = mix(col, horizon * 0.6, smoothstep(0.0, -0.25, d.y));

		// Clouds: planar projection, two layers at different scales and drift.
		vec2 plane = d.xz / (max(d.y, 0.0) + 0.12);
		vec2 p = plane * cloud_scale;
		float n = texture(cloud_tex, p + cloud_offset).r * 0.65
			+ texture(cloud_tex, p * 1.7 + vec2(0.37, 0.11) + cloud_offset * 0.6).r * 0.35;
		float edge = 1.0 - cloud_cover;
		float density = smoothstep(edge - cloud_softness * 0.5, edge + cloud_softness * 0.5, n);
		// The projected texture compresses into streaks at the horizon: fade it out there and
		// let a flat band of average cloud colour (stronger with more cover) take over.
		float near_horizon = smoothstep(0.02, 0.2, d.y);
		density *= near_horizon;
		vec3 cloud_band = mix(cloud_dark, cloud_light, 0.55);
		col = mix(col, cloud_band, cloud_cover * 0.85 * (1.0 - near_horizon) * smoothstep(-0.15, 0.0, d.y));
		float lit = clamp(n * 1.4 - 0.25 + 0.3 * dot(d, disc_dir) * step(0.0, disc_dir.y), 0.0, 1.0);
		vec3 cloud = mix(cloud_dark, cloud_light, lit);
		if (sky_tint_on) {
			// (MM: the sky picture, clouds and all, remapped onto two colours; stars, sun and
			// moon drawn on top untinted)
			col = mm_tint(col);
			cloud = mm_tint(cloud);
		}

		// Stars, turning about the zenith with the hour; faded near the horizon.
		float sa = sin(star_angle);
		float ca = cos(star_angle);
		vec3 sd = vec3(ca * d.x - sa * d.z, d.y, sa * d.x + ca * d.z);
		if (stars > 0.001 && d.y > 0.0) {
			col += star_field(sd, TIME) * stars * smoothstep(0.03, 0.3, d.y) * (1.0 - density);
		}

		// Sun / moon disc and glow, hidden by clouds.
		float s = dot(d, normalize(disc_dir));
		float disc = smoothstep(disc_size - 0.0004, disc_size, s);
		float glow = pow(max(s, 0.0), 48.0) * disc_glow;
		col += disc_color * (disc + glow) * (1.0 - density * 0.9) * step(-0.05, disc_dir.y);

		col = mix(col, cloud, density);
		// Lightning: OoT's (200, 200, 255) fill over the sky at its flash alpha.
		col = mix(col, vec3(0.578, 0.578, 1.0), clamp(flash, 0.0, 1.0));

		if (dither) {
			vec2 f = mod(floor(FRAGCOORD.xy), 2.0);
			// 2x2 Bayer: 0, 2, 3, 1 (/4), centred.
			float b = mod(f.x * 2.0 + f.y * 3.0, 4.0) / 4.0 - 0.375;
			// Quantise in display (sRGB) space, like a real 5-bit framebuffer; in linear space
			// dark night tones would get huge steps.
			vec3 g = pow(clamp(col, 0.0, 1.0), vec3(1.0 / 2.2));
			g = floor(g * 31.0 + 0.5 + b) / 31.0;
			col = pow(g, vec3(2.2));
		}
		COLOR = col;
	}
}
