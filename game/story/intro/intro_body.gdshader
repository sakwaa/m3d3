shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// The opening shot's bodies (MoonDeparture: the broken moon's pieces, the debris, the ship): lit by
// one far sun in a few hard tone steps - pixel-art shading, no engine lights in the shot - with a
// pale rim on the lit edge. Tagged as an object for the pixel stage (outlined, banded).
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

uniform vec4 albedo : source_color = vec4(0.8, 0.78, 0.72, 1.0);
// Towards the sun (world).
uniform vec3 sun = vec3(-0.8, 0.25, 0.55);
uniform float ambient = 0.12;
// Lit edge: a thin pale band where the face turns from the sun towards the view.
uniform float rim = 0.35;
// Self-lit (the ship's windows, engines): drawn as their own colour.
uniform float glow = 0.0;

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float d = dot(n, normalize(sun));
	float tone = d > 0.6 ? 1.0 : (d > 0.25 ? 0.66 : (d > -0.05 ? 0.36 : ambient));
	vec3 c = albedo.rgb * tone;
	// (the lit side's silhouette catches the light: the crescent's bright edge)
	float edge = 1.0 - clamp(dot(n, v), 0.0, 1.0);
	if (d > 0.1 && edge > 0.55) {
		c = mix(c, vec3(1.0, 0.97, 0.88), rim);
	}
	ALBEDO = mix(c, albedo.rgb, glow);
	N64_COVERAGE_OBJECT;
}
