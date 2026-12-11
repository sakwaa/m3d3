shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://addons/n64_runtime/shaders/n64_bend.gdshaderinc"  // (the horizon bend)
// The lid of a gorge's fog sea (FogSea, game/world/fog_sea.gd): one of three stacked layers -
// the lowest solid, the higher ones in drifting billows - so from above the gorge reads as
// brimming with thick milk, stepped like a cloud top in flat gouache tones. Drawn in game-pixel
// pixels (resolve) with a 4 x 4 ordered dither between the tones; the billows move at
// 12 fps. `gone` dissolves it (the player in or under the fog). No outlines (HAZE_CODE); the
// pixel stage tints it with the hour like the rest.
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

uniform float layer = 0.0;     // 0 the lowest
uniform float layers = 3.0;
uniform vec3 milk : source_color = vec3(0.9, 0.9, 0.86);
uniform vec3 shade : source_color = vec3(0.66, 0.7, 0.74);
uniform float billow = 5.0;    // m between billows
uniform vec2 drift = vec2(0.25, 0.08);
uniform float gone = 0.0;
// The fog's extent (x0, z0, x1, z1) and how far in from its edges it thins in a dither - where
// it meets the gorge's walls, so it doesn't stop at the wall in a hard line.
uniform vec4 extent = vec4(-1e6, -1e6, 1e6, 1e6);
uniform float edge_fade = 2.4;
uniform float fps = 12.0;
// Render pixels per pixel-art pixel (PixelArt.resolve): the dither runs on screen blocks.
uniform float resolve = 2.0;
global uniform float n64_time;
global uniform float n64_pixel_metres;
global uniform vec4 n64_pixel_night;

void vertex() {
	POSITION = n64_bend_position(VERTEX, MODELVIEW_MATRIX, VIEW_MATRIX, PROJECTION_MATRIX);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float bayer(vec2 t) {
	ivec2 q = ivec2(mod(t, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[q.x + q.y * 4]) + 0.5) / 16.0;
}

void fragment() {
	// (dithered on the screen's own pixel-art pixels, sampled at each one's centre on the lid:
	// world texels on a lid seen at a slant are under a pixel deep, and their Bayer rows
	// aliased into vertical stripes and sawtooth edges)
	vec2 blk = floor(FRAGCOORD.xy / max(resolve, 1.0));
	vec2 d = (blk + 0.5) * max(resolve, 1.0) - FRAGCOORD.xy;
	vec3 vc = VERTEX + dFdx(VERTEX) * d.x + dFdy(VERTEX) * d.y;
	vec3 cw = (INV_VIEW_MATRIX * vec4(vc, 1.0)).xyz;
	vec2 c = cw.xz;
	// (the dither's cell: this pixel counted on the camera's own axes from the world's origin,
	// not from the screen's corner - the camera steps in whole pixels, so each spot on the lid
	// keeps its cell as the view moves; on the screen's grid the pattern slid over the fog)
	float pm = max(n64_pixel_metres, 1e-4);
	vec2 cell = round(vec2(dot(cw, INV_VIEW_MATRIX[0].xyz), dot(cw, INV_VIEW_MATRIX[1].xyz)) / pm);
	float th = bayer(cell);
	if (gone > 0.0 && th < gone) {
		discard;
	}
	// (against the walls: thinning out over the last edge_fade, the wall showing through)
	float ed = min(min(c.x - extent.x, extent.z - c.x), min(c.y - extent.y, extent.w - c.y));
	if (th > clamp((ed + 0.3 - layer * 0.3) / max(edge_fade, 0.01), 0.0, 1.0)) {
		discard;
	}
	float t = floor(n64_time * fps) / fps;
	// the billows: two octaves drifting at different speeds (the higher layers a little faster)
	vec2 q = c / billow;
	float n = vnoise(q - drift * t / billow * (1.0 + layer * 0.3)) * 0.65
		+ vnoise(q * 2.3 + vec2(5.2, 1.3) - drift * t / billow * 1.7) * 0.35;
	// (the higher a layer, the less of it: the cloud top steps up in mounds)
	float k = layer / max(layers - 1.0, 1.0);
	float cover = mix(-1.0, 0.7, pow(k, 0.8));
	if (n < cover + (th - 0.5) * 0.06) {
		discard;
	}
	// tone: mounds lit on top, the folds round their feet in shade - four flat steps, dithered
	float lit = clamp((n - cover) / 0.22, 0.0, 1.0) * 0.6 + k * 0.4;
	lit = clamp(floor(lit * 3.0 + th) / 3.0, 0.0, 1.0);
	vec3 col = mix(shade, milk, lit);
	ALBEDO = col * mix(1.0, n64_pixel_night.x, 0.85);
#if defined(M3D3_COVERAGE) && CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	N64_TAG(N64_TRI, 1.0, 54.0);  // (HAZE_CODE: no edges)
#endif
}
