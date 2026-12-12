shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// The broken moon up close (MoonDeparture): cratered highlands and dark seas, lit by a far sun in a
// few hard tone steps, a jagged bite blown out of it (the rubble behind is its own mesh). All
// worked out on the sphere's own surface (object space), so it turns with it.
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

uniform vec3 sun = vec3(0.85, 0.2, 0.5);
uniform vec3 highland : source_color = vec3(0.86, 0.82, 0.62);
uniform vec3 sea : source_color = vec3(0.42, 0.45, 0.36);
// The bite: towards its middle (object space) and its angular size (cos of the half angle).
uniform vec3 bite_dir = vec3(0.6, -0.45, 0.65);
uniform float bite_cos = 0.86;

varying vec3 opos;

void vertex() {
	opos = VERTEX;
}

float h3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

// Craters at scale `s`: x = how far into one (0 edge .. 1 middle, -1 none), y = its rim (0..1).
vec2 crater(vec3 p, float s, float fill) {
	vec3 q = p * s;
	vec3 i = floor(q);
	float best = 9.0;
	float rad = 0.0;
	for (int z = -1; z <= 1; z++) for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec3 c = i + vec3(float(x), float(y), float(z));
		if (h3(c + 3.1) > fill) {
			continue;
		}
		vec3 o = c + vec3(h3(c), h3(c + 7.0), h3(c + 13.0));
		float r = 0.18 + h3(c + 19.0) * 0.3;
		float d = distance(q, o) / r;
		if (d < best) {
			best = d;
			rad = r;
		}
	}
	if (best > 1.25) {
		return vec2(-1.0, 0.0);
	}
	return vec2(1.0 - best, smoothstep(0.75, 1.0, best) * (1.0 - smoothstep(1.0, 1.25, best)));
}

void fragment() {
	vec3 n = normalize(opos);
	// the bite: a jagged cap of the sphere gone
	float jag = (vn(n * 7.0) - 0.5) * 0.08 + (vn(n * 19.0) - 0.5) * 0.03;
	if (dot(n, normalize(bite_dir)) > bite_cos + jag) {
		discard;
	}
	// seas and highlands
	float m = vn(n * 2.2) * 0.6 + vn(n * 5.0) * 0.3 + vn(n * 11.0) * 0.1;
	vec3 col = m > 0.52 ? sea : highland;
	col *= 0.92 + vn(n * 23.0) * 0.16;
	// craters, big and small: dark floors, a lit rim where the sun reaches it
	vec3 wn = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	vec3 sd = normalize(sun);
	float ndl = dot(wn, sd);
	float rimlight = 0.0;
	for (int k = 0; k < 2; k++) {
		vec2 c = crater(n, k == 0 ? 4.0 : 11.0, k == 0 ? 0.35 : 0.5);
		if (c.x > 0.0) {
			col *= mix(1.0, 0.72, smoothstep(0.0, 0.5, c.x));
		}
		rimlight = max(rimlight, c.y);
	}
	// the sun in hard steps (the terminator a ragged pixel edge), the rims catching it
	float tone = ndl > 0.4 ? 1.0 : (ndl > 0.15 ? 0.72 : (ndl > 0.0 ? 0.4 : 0.05));
	tone += rimlight * (ndl > -0.05 ? 0.22 : 0.0);
	ALBEDO = col * tone;
	N64_COVERAGE_OBJECT;
}
