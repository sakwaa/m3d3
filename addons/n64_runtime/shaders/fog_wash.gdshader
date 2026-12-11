shader_type canvas_item;
// Inside a fog sea's band (FogSea): the screen washed out in the fog's milk, in pixel-art
// blocks with a 4 x 4 ordered dither, but for a small clear ring round the player (`centre`,
// window pixels). `breath` (0..1, no gear) closes the ring in and greys the milk.

uniform vec3 milk : source_color = vec3(0.9, 0.9, 0.86);
uniform float amount = 0.0;
uniform vec2 centre = vec2(0.0);
uniform float radius = 80.0;   // window pixels
uniform float block = 3.0;     // window pixels per game pixel
uniform float breath = 0.0;

float bayer(vec2 t) {
	ivec2 q = ivec2(mod(t, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[q.x + q.y * 4]) + 0.5) / 16.0;
}

void fragment() {
	vec2 b = floor(FRAGCOORD.xy / block);
	vec2 bc = (b + 0.5) * block;
	float r = radius * mix(1.0, 0.45, breath);
	float d = length((bc - centre) * vec2(1.0, 1.25)) / max(r, 1.0);
	// (clear inside the ring, the milk thickening over a ring's width past it)
	float a = amount * clamp((d - 0.55) / 0.9, 0.0, 1.0);
	if (bayer(b) >= a) {
		discard;
	}
	COLOR = vec4(mix(milk, milk * 0.72, breath * 0.6), 1.0);
}
