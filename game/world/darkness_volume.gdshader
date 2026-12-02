shader_type spatial;
// Darkens every opaque pixel inside the box toward black along local -Z, as if the surface
// there were black: blended toward the fog that black would still show at that distance
// (the pixels are already fogged), so in fog the corridor fades into the fog, not a void.
// Drawn as back faces without depth test so it also works with the camera inside.
render_mode unshaded, blend_mix, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://addons/n64_runtime/shaders/n64_bend.gdshaderinc"  // (the horizon bend)

#include "res://addons/n64_runtime/shaders/n64_sampling.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 box_min = vec3(-1.5, -0.5, -5.0);
uniform vec3 box_max = vec3(1.5, 3.5, 0.0);
// 0 = the box_max.z face (threshold), 1 = the box_min.z face (deep end).
uniform float fade_start : hint_range(0.0, 1.0) = 0.1;
uniform float fade_end : hint_range(0.0, 1.0) = 0.8;
// Pixels that see through the box (nothing inside it) take the fade at its exit point,
// so looking down a corridor past its floor shows black instead of sky.
uniform bool black_beyond = true;
// The threshold's opening (x from / to, y from / to; all zero = none): surfaces at or in front
// of the threshold (z >= 0) outside it, i.e. the room's wall around the doorway, stay lit.
uniform vec4 opening = vec4(0.0);
// Arched opening: x = 1 round / 2 pointed (0 flat), y = springing height; round: z = half
// width, w = rise; pointed: z = arc centre x, w = radius.
uniform vec4 opening_arch = vec4(0.0);
// Metres over which the darkening eases in at the box's sides and top (0: a hard edge).
// Passages use their margin: inside a corridor it's within the walls (unseen); in the open
// it's a soft border instead of a dark rectangle cut into the ground.
uniform float edge_soft = 0.0;

bool outside_arch(vec3 p) {
	if (opening_arch.x < 0.5 || p.y <= opening_arch.y) {
		return false;
	}
	vec2 q = vec2(p.x, p.y - opening_arch.y);
	if (opening_arch.x < 1.5) {
		vec2 e = q / max(opening_arch.zw + vec2(0.02), vec2(0.001));
		return dot(e, e) > 1.0;
	}
	return length(vec2(-abs(q.x) - opening_arch.z, q.y)) > opening_arch.w + 0.02;
}

void vertex() {
	POSITION = n64_bend_position(VERTEX, MODELVIEW_MATRIX, VIEW_MATRIX, PROJECTION_MATRIX);  // (last: the horizon bend)
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	mat4 to_local = inverse(MODEL_MATRIX);
	vec3 scene = (to_local * (INV_VIEW_MATRIX * vec4(view.xyz, 1.0))).xyz;
	vec3 cam = (to_local * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz;

	// Clip the camera -> scene segment against the box (slab test, t in 0..1).
	vec3 dir = scene - cam;
	vec3 inv_dir = 1.0 / dir;
	vec3 t0 = (box_min - cam) * inv_dir;
	vec3 t1 = (box_max - cam) * inv_dir;
	vec3 t_lo = min(t0, t1);
	vec3 t_hi = max(t0, t1);
	float t_enter = max(max(t_lo.x, t_lo.y), t_lo.z);
	float t_exit = min(min(t_hi.x, t_hi.y), t_hi.z);
	if (t_exit < max(t_enter, 0.0) || t_enter > 1.0) {
		discard;
	}
	vec3 p = scene;
	if (t_exit < 1.0) {
		// Only rays that leave through the deep end (looking down the corridor) go dark;
		// leaving through the top or sides is open sky / the zone, untouched.
		bool deep_end = dir.z < 0.0 && t_hi.z <= min(t_hi.x, t_hi.y);
		if (!black_beyond || !deep_end) {
			discard;
		}
		p = cam + dir * t_exit;
	} else if (opening != vec4(0.0) && p.z > -0.05
			&& (p.x < opening.x - 0.02 || p.x > opening.y + 0.02 || p.y < opening.z - 0.02 || p.y > opening.w + 0.02
				|| outside_arch(p))) {
		discard;
	}
	float into = clamp((box_max.z - p.z) / max(box_max.z - box_min.z, 0.001), 0.0, 1.0);
	// Half linear, half eased: darkening starts visibly at the front edge, no hard knee.
	float t = clamp((into - fade_start) / max(fade_end - fade_start, 0.001), 0.0, 1.0);
	float dark = mix(t, t * t * (3.0 - 2.0 * t), 0.5);
	if (edge_soft > 0.0) {
		float edge = min(min(p.x - box_min.x, box_max.x - p.x), box_max.y - p.y);
		dark *= smoothstep(0.0, edge_soft, edge);
	}
	// Fogged pixel C = mix(S, fog, f); the same surface darkened by `dark`:
	// mix(S * (1 - dark), fog, f) = C * (1 - dark) + fog * f * dark.
	vec3 world = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	float f = n64_fog_amount(distance(world, n64_fog_origin)) * n64_fog.w;
	ALBEDO = n64_fog_color.rgb * f;
	ALPHA = dark;
}
