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

// A view-space position, drawn snapped for its depth.
vec4 n64_depth_snap(vec4 view_pos) {
	view_pos.xy += n64_depth_snap_offset(-view_pos.z);
	return view_pos;
}

// A view-space position of a part whose origin is at `origin_view` (view space): with
// part_snap, shifted by the origin's depth's snap (the whole part alike); else per vertex.
vec4 n64_part_snap(vec4 view_pos, vec3 origin_view) {
	if (n64_pixel_snap_part > 0.5) {
		view_pos.xy += n64_depth_snap_offset(-origin_view.z);
		return view_pos;
	}
	return n64_depth_snap(view_pos);
}
