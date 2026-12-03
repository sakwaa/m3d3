// Pixel-art camera helpers (orthographic; CameraDirector) - and the horizon bend, which every
// shader that includes this reaches through it.
#include "res://addons/n64_runtime/shaders/n64_bend.gdshaderinc"  // (n64_pixel_layers_ref, n64_bend)

// An actor's snap anchor (instance n64_snap_anchor, set by PixelRoomView on every mesh under
// an actor: its body, the eyes, the sword - xyz world, w 1): every part snapped to the pixel
// grid from this one point, so they step together, none a pixel off the rest. w 0: the mesh's
// own origin (`fallback`, world). Returned in view space.
vec3 n64_anchor_view(vec4 anchor, vec3 fallback, mat4 view) {
	return (view * vec4(anchor.w > 0.5 ? anchor.xyz : fallback, 1.0)).xyz;
}
