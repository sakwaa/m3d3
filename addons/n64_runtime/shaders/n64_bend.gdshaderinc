// The horizon bend on its own (n64_pixel_snap includes it too): any world shader draws its
// vertices bent with the pixel zones' curved ground - n64_bend_position() at the end of its
// vertex(). n64_pixel_layers_ref: xyz the camera's focus (world), w the bend (1/m, 0 flat).
#ifndef N64_BEND_INC
#define N64_BEND_INC
global uniform vec4 n64_pixel_layers_ref;

// The horizon bend (Zone.horizon_bend, n64_pixel_layers_ref.w, 1/m): a view-space position
// drawn lower along the world's up by k x (its level distance from the focus)^2 - the ground
// curving away towards the horizon - mostly into the distance, less across (a long curve, not
// a ball). Off (0), or a perspective camera (a cutscene's): unchanged. `view`: VIEW_MATRIX,
// `proj`: PROJECTION_MATRIX.
vec4 n64_bend(vec4 view_pos, mat4 view, mat4 proj) {
	float k = n64_pixel_layers_ref.w;
	if (k <= 0.0 || proj[3][3] < 0.5) {
		return view_pos;
	}
	vec3 up = mat3(view) * vec3(0.0, 1.0, 0.0);
	vec3 d = view_pos.xyz - (view * vec4(n64_pixel_layers_ref.xyz, 1.0)).xyz;
	vec3 lv = d - up * dot(d, up);
	lv.x *= 0.45;
	// (no cap: past the horizon the ground keeps falling away, behind the nearer ground - a cap
	// let the far ground climb back up the screen into the sky)
	view_pos.xyz -= up * (k * dot(lv, lv));
	return view_pos;
}

// The clip position of a model-space vertex, bent (POSITION = n64_bend_position(VERTEX,
// MODELVIEW_MATRIX, VIEW_MATRIX, PROJECTION_MATRIX) last in vertex(); pass VIEW_MATRIX as
// `modelview` under world_vertex_coords, or an identity under skip_vertex_transform).
vec4 n64_bend_position(vec3 v, mat4 modelview, mat4 view, mat4 proj) {
	return proj * n64_bend(modelview * vec4(v, 1.0), view, proj);
}
#endif
