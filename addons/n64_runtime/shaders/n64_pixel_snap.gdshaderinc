// Pixel-art perspective camera (CameraDirector, n64/pixel_art/fov > 0): per-depth snapping.
// The camera snaps to the pixel grid at its focal depth (the player); a vertex at another
// depth is drawn shifted across the view as if the camera were snapped on that depth's own
// grid (a pixel there: px x depth / focal) - each depth's content steps whole pixels at its
// own parallax speed instead of sliding by fractions (edges and textures crawling). The shift
// is under half a pixel; only where it's drawn changes (write POSITION, leave VERTEX: the
// fragment still sees the surface's true place, so textures move with the geometry).
// (Kaze Emanuar's rendering-only level warp, applied to parallax.)
// n64_pixel_snap: x, y the camera's true place across the view (m, along its right / up);
// z its focal depth (0: orthographic or off); w a pixel at that depth (m).
// n64_pixel_snap_at: the render camera's snapped place (m).
global uniform vec4 n64_pixel_snap;
global uniform vec2 n64_pixel_snap_at;
// n64/pixel_art/part_snap: 1 - each part (a brush, an actor) shifted whole by the snap of its
// origin's depth (n64_part_snap), not each vertex by its own: the part stays rigid and steps
// whole pixels, its edges and texels keeping their phase on the pixel grid.
global uniform float n64_pixel_snap_part;

// The view-space shift for a point `depth` metres in front of the camera.
vec2 n64_depth_snap_offset(float depth) {
	if (n64_pixel_snap.z <= 0.0) {
		return vec2(0.0);
	}
	float pz = n64_pixel_snap.w * max(depth, 0.01) / n64_pixel_snap.z;
	return n64_pixel_snap_at - round(n64_pixel_snap.xy / pz) * pz;
}

// A view-space position, drawn snapped for its depth. (n64_pixel_snap_part 2: actors only -
// the level's surfaces stay where they are)
vec4 n64_depth_snap(vec4 view_pos) {
	if (n64_pixel_snap_part > 1.5) {
		return view_pos;
	}
	view_pos.xy += n64_depth_snap_offset(-view_pos.z);
	return view_pos;
}

// An actor's vertex: the whole actor shifted by the snap of its origin's depth (an actor is one
// rigid thing - unlike the level's parts it has no neighbours to step apart from).
// An actor's snap anchor (instance n64_snap_anchor, set by PixelRoomView on every mesh under
// an actor: its body, the eyes, the sword - xyz world, w 1): every part snapped for the depth
// of this one point, so they step together, none a pixel off the rest. w 0: the mesh's own
// origin (`fallback`, world).
vec3 n64_anchor_view(vec4 anchor, vec3 fallback, mat4 view) {
	return (view * vec4(anchor.w > 0.5 ? anchor.xyz : fallback, 1.0)).xyz;
}

vec4 n64_actor_snap(vec4 view_pos, vec3 origin_view) {
	view_pos.xy += n64_depth_snap_offset(-origin_view.z);
	return view_pos;
}

// Parallax layers (n64/pixel_art/layers, orthographic camera): the world cut into N slabs of
// depth (fixed in the world, layer_range / N thick); everything anchored in a slab - a part's
// group centre, a terrain tile's column, an actor's origin - is moved as one, by where a
// layer_fov perspective would put that slab's depth: (room centre - focus) x (scale - 1), in
// whole pixels. Inside a slab everything stays orthographic (rigid, no shimmer); slabs at
// different depths step at different speeds (the parallax).
// n64_pixel_layers: x the perspective's focal distance (m), y a slab's thickness (m), z a pixel
// (m), w 1 on. n64_pixel_layers_ref: xyz the focus (the camera's target, world); w unused.
// n64_pixel_layers_centre: the room's centre (world) - the expansion's centre.
global uniform vec4 n64_pixel_layers;
global uniform vec4 n64_pixel_layers_ref;
global uniform vec4 n64_pixel_layers_centre;

bool n64_layers_on() {
	return n64_pixel_layers.w > 0.5;
}

// The view-space shift (xy, m) of everything anchored at `anchor` (world). `view`: VIEW_MATRIX.
vec2 n64_layer_offset(vec3 anchor, mat4 view) {
	vec3 centre = n64_pixel_layers_centre.xyz;
	vec3 row_z = vec3(view[0][2], view[1][2], view[2][2]);  // (world -> view z)
	float d = -dot(row_z, anchor);
	float dp = -dot(row_z, n64_pixel_layers_ref.xyz);
	float t = max(n64_pixel_layers.y, 0.01);
	float dz = (floor(d / t) + 0.5) * t - dp;  // (the slab's middle, past the focus)
	float f = n64_pixel_layers.x;
	float s = f / max(f + dz, 1.0);
	vec2 c = (mat3(view) * (centre - n64_pixel_layers_ref.xyz)).xy;
	float px = max(n64_pixel_layers.z, 1e-4);
	return round(c * (s - 1.0) / px) * px;
}

// A view-space position moved with its anchor's slab (layers on), else as n64_part_snap.
vec4 n64_layer_pos(vec4 view_pos, vec3 anchor, mat4 view) {
	view_pos.xy += n64_layer_offset(anchor, view);
	return view_pos;
}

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

// A view-space position of a part whose origin is at `origin_view` (view space): with
// part_snap, shifted by the origin's depth's snap (the whole part alike); else per vertex.
vec4 n64_part_snap(vec4 view_pos, vec3 origin_view) {
	if (n64_pixel_snap_part > 1.5) {
		return view_pos;  // (actors only)
	}
	if (n64_pixel_snap_part > 0.5) {
		view_pos.xy += n64_depth_snap_offset(-origin_view.z);
		return view_pos;
	}
	return n64_depth_snap(view_pos);
}
