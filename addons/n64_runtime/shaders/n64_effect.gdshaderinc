#include "res://addons/n64_runtime/shaders/n64_bend.gdshaderinc"  // (the horizon bend)
// N64 effect sprites (EffectEmitter): one MultiMesh of quads per emitter, simulated in
// script. Per instance: transform (world position, size; flat sprites also their facing),
// COLOR (colour x alpha over life), INSTANCE_CUSTOM.x = flipbook frame, .y = spin (radians,
// camera-facing sprites only). Unshaded, but lit like the level per sprite: the time of
// day's light (n64_ambient_light) plus baked lamp light where it is (the rain light grid,
// shadowed), so dust doesn't glow at night. 3-point filtered, N64 fog.
#define N64_NO_FLAT
#include "res://addons/n64_runtime/shaders/n64_sampling.gdshaderinc"
#include "res://addons/n64_runtime/shaders/n64_weather.gdshaderinc"
#include "res://addons/n64_runtime/shaders/n64_rain_light.gdshaderinc"

global uniform vec4 n64_ambient_light;

uniform sampler2D sprite : source_color, filter_nearest_mipmap, repeat_disable;
// Flipbook grid: columns, rows.
uniform vec2 grid = vec2(1.0);
uniform bool billboard = true;
// Intensity texture (I4 / I8): colour from the tint, the texel only as alpha (N64Effect.intensity).
uniform bool intensity = false;
// Primitive depth (G_ZS_PRIM): the whole sprite at its centre's depth, pulled this share of
// its size towards the camera, so it never slices into walls and floors (< 0: off).
uniform float prim_depth = 0.5;
varying vec2 n64_fogv;
varying vec3 n64_fog_tintv;
varying float frame;
varying vec3 effect_light;

void vertex() {
	frame = INSTANCE_CUSTOM.x;
	vec3 world = MODEL_MATRIX[3].xyz;
	if (billboard) {
		float spin = INSTANCE_CUSTOM.y;
		VERTEX.xy = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * VERTEX.xy;
		float size = length(MODEL_MATRIX[0].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
	} else {
		world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
	effect_light = n64_ambient_light.rgb + n64_rain_grid(world);
	n64_fogv = n64_fog_vertex(world);
	n64_fog_tintv = n64_fog_tint_vertex(world);
	vec4 bent = n64_bend(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), VIEW_MATRIX, PROJECTION_MATRIX);  // (the horizon bend)
	if (prim_depth >= 0.0) {
		POSITION = n64_prim_depth(PROJECTION_MATRIX * bent, MODEL_MATRIX[3].xyz,
			prim_depth * length(MODEL_MATRIX[0].xyz), VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE);
	} else {
		POSITION = PROJECTION_MATRIX * bent;
	}
}

vec4 effect_color(vec2 uv, vec4 tint) {
	vec2 g = max(grid, vec2(1.0));
	float f = floor(frame + 0.5);
	vec2 cell = vec2(mod(f, g.x), floor(f / g.x));
	vec2 px = vec2(textureSize(sprite, 0)) / g;
	vec2 inside = clamp(uv, 0.5 / px, 1.0 - 0.5 / px);
	vec4 t = n64_texture(sprite, (inside + cell) / g);
	return intensity ? vec4(tint.rgb, t.a * tint.a) : t * tint;
}
