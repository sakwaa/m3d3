shader_type spatial;
render_mode specular_disabled, cull_back, ambient_light_disabled;
// Pixel-art surface (PixelRoom): a brush drawn without its N64 texture - a converted pixel
// image (or a procedural pattern) under the room's own light. Everything is read at the
// centre of this fragment's pixel-art pixel (the resolve x resolve render block the pixel
// stage turns into one pixel), on this triangle's plane: every sample of a block on one face
// gets the same value, so the resolve keeps it crisp, and it stays fixed to the surface as
// the snapped camera moves.
// Light: warm sun + cool sky. Floors take the room's baked sun (blurred shadows) and ambient
// occlusion (room_light, PixelLightBaker); walls, roofs and floors under overhangs work theirs
// out here over the room's two-layer height map (room_height: R top, G floor under an
// overhang, B its underside). No engine lights.
#include "res://addons/n64_runtime/shaders/n64_coverage.gdshaderinc"

global uniform float n64_water_clip;
global uniform float n64_time;

uniform vec3 base : source_color = vec3(0.6);
// 0 none, 1 brick, 2 planks, 3 shingles, 4 cobbles, 5 speckle, 6 stone blocks
uniform int pattern = 0;
// One shade step (fraction of the colour) for pattern lines / tiles.
uniform float step_size = 0.2;
// Pattern texel in metres.
uniform float texel = 0.0416667;
uniform float brush_id = 7.0;
// Upright faces' light (the room's pixel_wall_shade) and the room's base fading into the dark
// (fade: from y .. to y; zero: off).
uniform float wall_shade = 1.0;
uniform vec2 fade = vec2(0.0);
// The lightning flash (0..1, DynamicSky): everything lit by it at once.
global uniform float n64_pixel_flash;
#include "res://addons/n64_runtime/shaders/n64_pixel_snap.gdshaderinc"
// The rain (0..1, PixelRoomView): splashes on upward faces, the ground a little darker wet.
global uniform float n64_pixel_rain;
// A fog sea (FogSea): x its top, y where it clears, z how far over the top it wisps up the walls,
// w how far under the clearing the walls go pale into its ceiling (0: none); inside the rect
// (world x0, z0, x1, z1) only.
global uniform vec4 n64_fog_sea;
global uniform vec4 n64_fog_sea_rect;
global uniform vec4 n64_fog_sea_color : source_color;
// The texel lock's camera (CameraDirector, held at the zone's base pitch through the idle and
// targeting tilts, or the patterns would slide): its right and up (xyz); w of lock_r - which
// faces lock (1 walls - n64/pixel_art/wall_texel_lock, 2 the rest - ground_texel_lock, 3 both;
// 0 off: square texels). Each face's texels are sized so one texel step along either of its
// pattern's axes is one screen pixel - from its normal and how the pattern lies on it.
global uniform vec4 n64_pixel_lock_r;
global uniform vec4 n64_pixel_lock_u;
// Leaves (PX_LEAVES): the canopy's centre, and how far each blob's facing is pulled out from it.
uniform vec3 canopy_center = vec3(0.0);
uniform float canopy_blend = 0.7;
// The face's image (a converted N64 texture, one texel per pattern texel) x tint, instead of
// base + pattern.
uniform sampler2D pix_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform bool use_tex = false;
// Anti-tiling (PixelRoom sets it, PixelSurface.tiling): 2 - aligned, whole tiles mirrored on the
// grid (3 - planks/boards: by whole columns and rows, so long seams stay one line);
// regular patterns; 1 - for natural images (grass, earth, rock): each tile-sized
// cell of the texel grid takes the image at its own offset (and maybe mirrored), the cells'
// borders wandering with noise so their grid doesn't show; and a broad drift of the tone in
// a few steps (patches a few metres across, lighter and darker) - the N64's variation layer.
uniform float anti_tile = 0.0;
// Paving at half size on locked flat ground (n64/pixel_art/ground_texel_half, regular looks):
// the image halved along the screen's depth (pairs averaged) on the same texel grid.
uniform bool ground_half = false;
uniform float tone_drift = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
// Moss: coverage from noise, near the ground and on upward faces, cut against a 4 x 4 dither
// at texel scale (hard pixel edges, a short dithered fringe).
uniform float moss = 0.0;
uniform vec3 moss_color : source_color = vec3(0.30, 0.45, 0.16);
uniform sampler2D moss_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform bool use_moss_tex = false;
uniform float moss_height = 1.2;
uniform float moss_fringe = 0.0;
// The brush's base and top (world y): walls darken toward the base, catch light along the
// top edge; a grass cap covers every upward face and spills a ragged lip down the sides.
uniform float base_y = 0.0;
uniform float top_y = 1000.0;
uniform float soft = 1.0;
uniform float edge_light = 0.18;
uniform float cap = 0.0;
uniform float cap_depth = 0.3;
uniform float cap_slope = 0.55;
uniform sampler2D cap_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 cap_color : source_color = vec3(0.36, 0.52, 0.2);
uniform bool use_cap_tex = false;
// Worn patches on the grass top (PixelSurface.cap_wear), the bare earth showing through.
uniform float cap_wear = 0.0;
uniform sampler2D wear_tex : source_color, filter_nearest_mipmap, repeat_enable;
// Earth patches on upright faces (PixelSurface.wall_blend): the wear image through broad
// noise, dithered at the edges, and a tone drift over the rest - a cliff's repeat broken up.
uniform float wall_blend = 0.0;
// Grime streaks on upright faces (PixelSurface.grime).
uniform float grime = 0.0;
// Lit at night (PixelSurface night_glow): once the lamps are on, the face glows this colour,
// drawn as light (FX_CODE: no palette or hour's tint, as the lamps' glass). Alpha 0: never.
uniform vec4 night_glow = vec4(0.0);
// Light through it (PixelSurface.self_light): shade never takes it below this share of its lit colour.
uniform float self_light = 0.0;
uniform vec3 cap_top_tint = vec3(1.06, 1.04, 0.96);
uniform vec3 cap_tint = vec3(1.0);  // (the room's grass colour, on the lip too)
// The tile terrains' grass from above (PixelRoom._bake_grass_edge): R grass 0..1, filtered over
// the tiles; G the tile's top. Over the room's x0, z0, width, depth; zero: none.
uniform sampler2D grass_edge : filter_nearest, repeat_disable;
uniform vec4 grass_edge_rect = vec4(0.0);
const float GRASS_REACH = 0.7;  // (m: how far the grass's ragged edge reaches over the dirt)
// Room light (PixelRoom). room_rect: x, z, width, depth (metres) of both maps.
uniform sampler2D room_height : filter_nearest, repeat_disable;
uniform sampler2D room_light : filter_nearest, repeat_disable;
uniform vec4 room_rect = vec4(0.0);
uniform vec3 sun = vec3(-0.5, 0.95, 0.42);
// Atmospheric depth (LevelData.pixel_haze): x start, y full (m past the play space's edge), z
// amount (0 off), w the edge along haze_dir; toward haze_color, lighter, cooler, flatter.
uniform vec4 haze = vec4(0.0);
uniform vec3 haze_dir = vec3(0.0, 0.0, 1.0);
uniform vec3 haze_color = vec3(0.72, 0.8, 0.84);
// Past this share of the haze ramp a surface draws no outlines (HAZE_CODE in the pixel stage).
const float HAZE_EDGELESS = 0.3;
// Palette discipline (LevelData.pixel_harmony): x strength, y saturation kept.
uniform vec2 harmony = vec2(0.0, 1.0);
uniform vec3 harmony_shadow = vec3(1.0);
uniform vec3 harmony_light = vec3(1.0);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.94, 0.8);
uniform vec3 sky_tint : source_color = vec3(0.78, 0.86, 1.0);
uniform float sun_strength = 1.15;
uniform float ambient = 0.36;
// An underground surface (PixelRoom: brushes tagged "under"): never dissolved with the room over
// the cut; lit by the lamps (xyz, w radius; colour rgb, a strength - LevelData.pixel_lamps),
// falling off smoothly (the pixel stage's tone steps band it).
uniform bool under_layer = false;
// Thin parts drawn with no outline of their own, nor one against them (a ladder's rails and
// rungs: 2 - 3 pixels thick, their outlines jumped a pixel between snapshots - the shimmer):
// the pixel stage's no-edges code (56). PixelRoom: brushes tagged "...ladder...".
uniform bool edgeless = false;
uniform vec4 lamps[24];  // (MAX_LAMPS in pixel_room_view.gd)
// The lamps as the engine's own lights (PixelRoomView: an OmniLight3D each, on the room's
// layer): no cap on how many, the clustered list picks those near each pixel - light() below
// adds them. Off: the lamps[] loop.
uniform bool engine_lamps = false;
// Moving things' shadows (MoverShadow): distance along the sun to the nearest mover per sun-view
// texel, the world -> sun-view matrix, and x metres covered, y far, z on, w bias.
global uniform sampler2D n64_mover_depth : filter_nearest, repeat_disable;
global uniform mat4 n64_mover_view;
global uniform vec4 n64_mover_info;
const float MOVER_BLUR = 0.3;  // (m: the moving things' shadow softening - see fragment())
varying vec3 lamp_albedo;  // (what the lamps light: the surface's colour, wet, hazed - light())
varying vec3 lamp_gain_k;  // (the lamps' tint and boost here: lamp_k)
varying float lamp_wall;
const float LAMP_RANGE = 5.5;  // (a street lamp's reach: _lamp_lights / TownProp)   // (1: an upright face - light() lights it as characters are lit)
uniform vec4 lamp_cols[24];
// Street lamps above ground at night (pr1-style warm pools): rgb the gain that undoes the pixel
// stage's hour tint (so a pool comes out warm amber, not darkened and cooled with the rest), a
// how far the lamps are on (0 by day, 1 at night) - set by PixelRoomView each frame.
uniform vec4 lamp_gain = vec4(1.0, 1.0, 1.0, 0.0);
const float LAMP_BOOST = 2.2;  // (a street lamp's pool against the night)
const float NIGHT_DIM = 0.6;
const float NIGHT_DIRECT = 0.3;  // (how much of the night dimming the direct light takes)
// Moonlight at night: a faint cool light on what faces the sky (roofs, tops) - the houses went
// near black between the lamps. Strength at full night, and its tint.
const float MOON = 0.22;
const vec3 MOON_TINT = vec3(0.62, 0.72, 1.0);
const vec3 LAMP_WARM = vec3(1.0, 0.8, 0.5);
// A lamp's light fading out loses its colour: warm where it's strong, neutral at the dim edge of
// its pool (the fading amber had no colour in a room's palette but red - a red ring round pools).
vec3 lamp_fade_tint(vec3 c, float fall) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	return mix(vec3(l), c, smoothstep(0.15, 0.75, fall));
}
// Wet ground in rain: a shade darker. (Lamp reflections were tried and removed, 2026-12-04.)
const float WET_DARK = 0.22;
// Puddles in rain: where the ground lies low - a soft noise field (PUDDLE_SCALE m) with a
// broader one deciding which stretches are wet at all, deeper at the feet of walls and in
// corners (the floor's baked occlusion), so pools cluster and come in every size: a sheet
// along a wall, a few small ones round it, dry stretches between. The water fills the joints
// first and the stone tops break its surface at the shallow edge (the texture's own light
// and dark as the height). PUDDLE_COVER: about how much of the ground holds water.
const float PUDDLE_SCALE = 1.6;
// The people standing round a puddle, mirrored (PixelRoomView._update_wet): the picture, its
// camera's view-projection, and the floor it mirrors across (x) - y 0 when there is none.
uniform sampler2D wet_reflection : filter_nearest;
uniform mat4 wet_view_proj = mat4(1.0);
uniform vec2 wet_plane = vec2(0.0);
const float PUDDLE_COVER = 0.27;

// Water this brush stands in (PixelRoom): its level and up to 4 water footprints (x0, z0,
// x1, z1). The faces get a foam line where they meet the water.
uniform float water_line = -1e9;
uniform vec4 water_rects[4];
uniform int water_rect_count = 0;
// The shore: ground just above the water turns to mud (wet, at the waterline) then dirt, a
// ragged band (shore_height metres above the water at its widest).
uniform vec3 mud_color : source_color = vec3(0.36, 0.27, 0.18);
uniform vec3 dirt_color : source_color = vec3(0.55, 0.43, 0.29);
uniform float shore_height = 0.04;
// Render pixels per pixel-art pixel (PixelArt.resolve).
uniform float resolve = 2.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

// (rain's puddles here: how deep (0 at the waterline, about 0.1 a deep pool; below 0 dry).
// `stone`: the texture's brightness here (high = a stone's top), `occ`: 1 - baked occlusion)
float puddle_at(vec2 xz, float tx, float stone, float occ) {
	vec2 p = (floor(xz / tx) + 0.5) * tx;
	vec2 q = p / PUDDLE_SCALE;
	// (warped a little: long, bent, ragged shapes rather than round blobs)
	q += vec2(vnoise(q * 0.5 + 3.7), vnoise(q * 0.5 + 9.2)) * 1.3;
	float low = vnoise(q) * 0.55 + vnoise(q * 2.3 + 5.1) * 0.3 + vnoise(q * 5.7 + 1.9) * 0.15;
	float region = vnoise(p / (PUDDLE_SCALE * 5.0) + 21.0);  // (wet and dry stretches)
	float depth = low - (1.0 - PUDDLE_COVER) + (region - 0.5) * 0.35 + occ * 0.6;
	return depth - (stone - 0.5) * 0.09;  // (the joints fill first, the stone tops last)
}
// A splash: the wet surface under it times this (plus a touch of sky light) - splash_height.y
// at the floor (splash_height.x: the player's feet), rising to splash_lift from .z to .w metres above.
uniform float splash_lift = 1.8;
uniform vec4 splash_height = vec4(0.0, 1.4, 1.5, 4.0);
uniform float top_sky = 1.35;
uniform float ao_strength = 0.8;
uniform float ao_radius = 1.6;
uniform float blur_radius = 0.6;
uniform float shadow_expand = 1.6;
uniform float shadow_alpha = 1.0;
// Painted moss: spots (x, y, z, radius; room space = world here) add to the moss mask.
uniform vec4 moss_spots[32];
uniform int moss_spot_count = 0;
// Signs (PixelSign): the image placed once (no wrap) from tex_origin (texels), alpha cut.
uniform bool sign_card = false;
uniform vec2 tex_origin = vec2(0.0);
// Actor shadows (PixelRoom): x, y, z (feet), radius (0 none) - blurred blobs on floors,
// cast a little along the sun.
global uniform vec4 n64_pixel_caster0;
global uniform vec4 n64_pixel_caster1;
global uniform vec4 n64_pixel_caster2;
global uniform vec4 n64_pixel_caster3;
// The sun on upright faces, baked (PixelLightBaker.BakeWallGrid): a 3D grid, x / z across,
// y the layers; wall_grid_min.xyz its corner, .w the cell (metres); wall_grid_dims cells.
uniform sampler3D wall_light : filter_linear, repeat_disable;
// The upright faces' ambient occlusion, baked on the same grid (PixelLightBaker.BakeWallAo):
// rgba = what a face turned +X, -X, +Z, -Z sees. Off (an older bake): worked out live.
uniform sampler3D wall_ao : filter_linear, repeat_disable;
uniform bool wall_ao_on = false;
// Cloud shadows (PixelRoomView, from the weather): x cover 0..1, y how much sun a cloud takes,
// zw the cloud field's drift (world units / 46 m).
uniform vec4 cloud_shadow = vec4(0.0);
uniform vec4 wall_grid_min = vec4(0.0);
uniform vec3 wall_grid_dims = vec3(1.0);
// Variants (PixelRoom builds the code with the defines a brush needs): PX_PATTERN procedural
// pattern, PX_SIGN sign card, PX_MOSS moss (amount / painted spots), PX_WATERSIDE shore band, PX_CAP grass cap, PX_WALLGRID sun on upright faces from the baked grid
// (else marched live).
// 0 normal, 1 sun only (white lit, black shadowed), 2 ambient occlusion only.
uniform int debug_view = 0;
// The brush's rotation (its basis, inverted) and origin: patterns are projected in its turned
// frame, so they stay on a rotated brush (identity: world space - patterns run on across
// neighbouring blocks).
uniform mat3 brush_inv = mat3(1.0);
uniform vec3 brush_origin = vec3(0.0);
// Merged parts (PixelRoom: several brushes drawn alike in one mesh): each vertex carries its
// part's frame - CUSTOM0 origin xyz and inverse turn about the vertical, CUSTOM1 its height
// range - in place of brush_inv / brush_origin / base_y / top_y.
uniform bool vertex_frame = false;
#ifdef PX_PAINT
// The ground's painted layers (PixelRoom: dirt paths, paving): a top-down map over the room
// (RGBA: layers 0-3), each layer's pixel image and colour, and its mode (-1 off; 0 over in its
// colour, 1 multiplied in its colour, 2 over as its image, 3 multiplied as its image).
uniform sampler2D paint_map : filter_nearest, repeat_disable;
uniform sampler2D paint_tex0 : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D paint_tex1 : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D paint_tex2 : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D paint_tex3 : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 paint_col0 : source_color = vec3(1.0);
uniform vec3 paint_col1 : source_color = vec3(1.0);
uniform vec3 paint_col2 : source_color = vec3(1.0);
uniform vec3 paint_col3 : source_color = vec3(1.0);
uniform vec4 paint_modes = vec4(-1.0);
#endif
#ifdef PX_FACEPAINT
// Painted walls (PixelRoom: a house's trim, a plinth's stone): the faces' masks in an atlas
// (UV2; RGBA layers 0-3 of the face's set) and the set's layer looks (modes as paint_modes).
uniform sampler2D face_mask0 : filter_nearest, repeat_disable;
uniform sampler2D face_mask1 : filter_nearest, repeat_disable;
uniform sampler2D face_mask2 : filter_nearest, repeat_disable;
uniform sampler2D face_mask3 : filter_nearest, repeat_disable;
uniform sampler2D face_tex0 : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D face_tex1 : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D face_tex2 : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D face_tex3 : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 face_col0 : source_color = vec3(1.0);
uniform vec3 face_col1 : source_color = vec3(1.0);
uniform vec3 face_col2 : source_color = vec3(1.0);
uniform vec3 face_col3 : source_color = vec3(1.0);
uniform vec4 face_modes = vec4(-1.0);
varying vec2 v_uv2;

#endif
varying flat vec4 v_frame;
varying flat vec2 v_range;

void vertex() {
	// (the horizon bend: drawn only)
	POSITION = PROJECTION_MATRIX * n64_bend(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), VIEW_MATRIX, PROJECTION_MATRIX);
	v_frame = CUSTOM0;
	v_range = CUSTOM1.xy;
#ifdef PX_FACEPAINT
	v_uv2 = UV2;
#endif
}

// Underground's dissolve (LevelData.pixel_underground; set by PixelRoomView): x the cut height
// (level y), y how far gone (0..1) - above the cut a 4 x 4 ordered dither of game pixels drops
// that share.
uniform vec2 layer_cut = vec2(0.0);

bool layer_cut_gone(vec3 p, vec2 block) {
	if (layer_cut.y <= 0.0 || p.y <= layer_cut.x) {
		return false;
	}
	ivec2 q = ivec2(mod(block, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[q.x + q.y * 4]) + 0.5) / 16.0 < layer_cut.y;
}

// 4 x 4 ordered dither (0..1) at texel `t`.
float bayer(vec2 t) {
	ivec2 q = ivec2(mod(t, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[q.x + q.y * 4]) + 0.5) / 16.0;
}

// Shade steps of the procedural pattern at texel `t`.
float pattern_steps(vec2 t) {
	if (pattern == 1 || pattern == 6) {
		vec2 sz = pattern == 1 ? vec2(6.0, 3.0) : vec2(8.0, 4.0);
		float row = floor(t.y / sz.y);
		float x = t.x + mod(row, 2.0) * floor(sz.x * 0.5);
		if (mod(t.y, sz.y) == 0.0 || mod(x, sz.x) == 0.0) {
			return -1.0;
		}
		float h = hash(vec2(floor(x / sz.x), row));
		return h < 0.12 ? -0.5 : (h > 0.88 ? 0.5 : 0.0);
	}
	if (pattern == 2) {
		float row = floor(t.y / 3.0);
		float len = 8.0 + floor(hash(vec2(row, 3.0)) * 5.0);
		float x = t.x + floor(hash(vec2(row, 7.0)) * len);
		if (mod(t.y, 3.0) == 0.0 || mod(x, len) == 0.0) {
			return -1.0;
		}
		return hash(vec2(floor(x / len), row)) > 0.75 ? 1.0 : 0.0;
	}
	if (pattern == 3) {
		float row = floor(t.y / 3.0);
		if (mod(t.y, 3.0) == 0.0) {
			return -1.0;
		}
		return hash(vec2(floor((t.x + mod(row, 2.0)) / 2.0), row)) > 0.8 ? 1.0 : 0.0;
	}
	if (pattern == 4) {
		float row = floor(t.y / 3.0);
		float x = t.x + mod(row, 2.0);
		if (mod(t.y, 3.0) == 0.0 || mod(x, 3.0) == 0.0) {
			return -1.0;
		}
		float h = hash(vec2(floor(x / 3.0), row));
		return h < 0.2 ? -1.0 : (h > 0.8 ? 1.0 : 0.0);
	}
	if (pattern == 5) {
		if (hash(t) < 0.045) {
			return 1.5;
		}
		return hash(t + vec2(0.0, 1.0)) < 0.045 ? -1.0 : 0.0;
	}
	return 0.0;
}

// An image's texel at pattern texel `t` (wrapping; image rows run down, t.y up).
// The room's texture contrast (LevelData.pixel_texture_contrast): each texel's lightness
// pulled towards a mid tone - mortar lines and cracks lifted out of black, lights kept.
uniform float tex_contrast = 1.0;

// N64 filtering (PixelRoom sets it for LevelData.pixel_n64_filter): images sampled per screen
// pixel - the RDP's 3-point bilinear, its mip level and blending (n64_sampling) - from the
// texel position's fraction and footprint (fr: xy the fraction in the texel, z the RDP level
// from the texel steps per pixel).
uniform bool n64_filter = false;

// The RDP's level (tclod) from the texel steps per screen pixel: the largest step's octave,
// blended linearly within it.
float rdp_lod(vec2 t_dx, vec2 t_dy) {
	float rho = max(max(abs(t_dx.x), abs(t_dx.y)), max(abs(t_dy.x), abs(t_dy.y)));
	if (rho <= 1.0) {
		return 0.0;
	}
	float level = floor(log2(rho));
	return level + rho / exp2(level) - 1.0;
}

// (n64_sampling's 3-point and brilinear blend, copied: its include brings globals this
// shader declares itself)
vec3 rdp_level(sampler2D t, vec2 uv, int level) {
	vec2 size = max(vec2(textureSize(t, 0) >> ivec2(level)), vec2(1.0));
	float l = float(level);
	vec2 p = uv * size - 0.5;
	vec2 f = fract(p);
	vec2 i = floor(p);
	vec3 a = textureLod(t, (i + vec2(0.5)) / size, l).rgb;
	vec3 b = textureLod(t, (i + vec2(1.5, 0.5)) / size, l).rgb;
	vec3 c = textureLod(t, (i + vec2(0.5, 1.5)) / size, l).rgb;
	vec3 d = textureLod(t, (i + vec2(1.5)) / size, l).rgb;
	if (f.x + f.y <= 1.0) {
		return a + f.x * (b - a) + f.y * (c - a);
	}
	return d + (1.0 - f.x) * (c - d) + (1.0 - f.y) * (b - d);
}

vec3 rdp_sample(sampler2D t, vec2 uv, float lod) {
	int l0 = int(floor(lod));
	float blend = clamp((lod - float(l0) - 0.5) / 0.3 + 0.5, 0.0, 1.0);
	if (blend <= 0.0) {
		return rdp_level(t, uv, l0);
	}
	if (blend >= 1.0) {
		return rdp_level(t, uv, l0 + 1);
	}
	return mix(rdp_level(t, uv, l0), rdp_level(t, uv, l0 + 1), blend);
}

vec3 image_at_f(sampler2D img, vec2 t, vec3 fr) {
	ivec2 sz = textureSize(img, 0);
	if (n64_filter) {
		vec2 uv = vec2((t.x + fr.x) / float(sz.x), -(t.y + fr.y) / float(sz.y));
		float top = floor(log2(float(max(sz.x, sz.y))));
		return rdp_sample(img, uv, min(fr.z, top));
	}
	ivec2 q = ivec2(int(mod(t.x, float(sz.x))), int(mod(-t.y - 1.0, float(sz.y))));
	return texelFetch(img, q, 0).rgb;
}

vec3 image_at(sampler2D img, vec2 t) {
	return image_at_f(img, t, vec3(0.5, 0.5, 0.0));
}

// The surface's own image at a texel, softened by tex_contrast (grass caps, moss, wear keep
// their full shading: the grass went one flat colour).
vec3 soft_c(vec3 c) {
	if (tex_contrast != 1.0) {
		float l = max(dot(c, vec3(0.2126, 0.7152, 0.0722)), 1e-4);
		float pivot = 0.32;
		float l2 = max(pivot + (l - pivot) * tex_contrast, 0.0);
		// (darks lifted more than lights are pulled down: the shadows of the texture open up)
		if (l < pivot) {
			l2 = pivot - (pivot - l) * tex_contrast * tex_contrast;
		}
		c *= l2 / l;
	}
	return c;
}

vec3 image_soft_f(sampler2D img, vec2 t, vec3 fr) {
	return soft_c(image_at_f(img, t, fr));
}

// The image halved along one axis (k: (1, 2) - its rows, (2, 1) - its columns): texel `t` of
// the squeezed copy, each the average of a pair (the room's images carry no mip levels).
vec3 image_half(sampler2D img, vec2 t, ivec2 k) {
	ivec2 sz = textureSize(img, 0);
	vec2 h = vec2(sz) / vec2(k);
	ivec2 q = ivec2(int(mod(t.x, h.x)), int(mod(-t.y - 1.0, h.y))) * k;
	vec3 c = texelFetch(img, q, 0).rgb + texelFetch(img, (q + k - ivec2(1)) % sz, 0).rgb;
	return soft_c(c * 0.5);
}

vec3 image_soft(sampler2D img, vec2 t) {
	return image_soft_f(img, t, vec3(0.5, 0.5, 0.0));
}

#if defined(PX_PAINT) || defined(PX_FACEPAINT)
// A layer over `col` where its mask beats the edge threshold.
vec3 paint_layer(vec3 col, float m, float thr, float mode, sampler2D img, vec3 c, vec2 t) {
	if (mode < 0.0 || m <= thr) {
		return col;
	}
	vec3 lc = mode >= 2.0 ? image_at(img, t) * c : c;
	return (mode == 1.0 || mode == 3.0) ? col * lc * 1.5 : lc;
}
#endif

#ifdef PX_LEAVES
// Whether a leaf texel at `q` stays at this facing (the canopy's ragged edge where it turns away).
bool leaf_kept(vec3 q, float facing) {
	return !(facing < 0.3 && vnoise(q.xz * 3.2 + vec2(q.y * 2.7, -q.y * 1.9)) < 0.5 + facing);
}
#endif

vec2 room_uv(vec2 xz) {
	return (xz - room_rect.xy) / room_rect.zw;
}

bool in_room(vec2 uv) {
	return uv.x >= 0.0 && uv.y >= 0.0 && uv.x <= 1.0 && uv.y <= 1.0;
}

// Solid at `q` (the two layers: below the floor, or inside the overhang).
bool solid(vec3 q) {
	vec2 uv = room_uv(q.xz);
	if (!in_room(uv)) {
		return false;
	}
	vec4 m = texture(room_height, uv);
	return q.y < m.g || (q.y >= m.b && q.y <= m.r);
}

// Hard shadow (1 lit, 0 shadowed) at `p0` towards the sun.
float hard_shadow(vec3 p0, vec3 sd, float jit) {
	float t = 0.05 + 0.05 * jit;
	for (int i = 0; i < 48; i++) {
		vec3 q = p0 + sd * t;
		if (q.y > 12.0 || !in_room(room_uv(q.xz))) {
			return 1.0;
		}
		if (solid(q)) {
			return 0.0;
		}
		t += max(0.05, t * 0.07);
	}
	return 1.0;
}

// (in fragment(): images read with this pixel's own fraction and level - tfr, below)
#define image_at(a, b) image_at_f(a, b, tfr)
#define image_soft(a, b) image_soft_f(a, b, tfr)

void fragment() {
	// This pixel-art pixel's centre on this triangle's plane (exact for the orthographic camera).
	// (the water's reflection camera - mirrored, its up axis pointing down - renders one pixel
	// per game pixel: blocks of `resolve` there paired its pixels two by two, the pairing
	// flipped each time it moved an odd pixel, and the reflected leaf clusters shimmered)
	float rsv = INV_VIEW_MATRIX[1].y < 0.0 || n64_filter ? 1.0 : resolve;
	vec2 blk = floor(FRAGCOORD.xy / rsv);
	vec2 d = (blk + 0.5) * rsv - FRAGCOORD.xy;
	vec3 vc = VERTEX + dFdx(VERTEX) * d.x + dFdy(VERTEX) * d.y;
	vec3 wp = (INV_VIEW_MATRIX * vec4(vc, 1.0)).xyz;
	if (!under_layer && layer_cut_gone(wp, blk)) {
		discard;
	}
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(normalize(NORMAL), 0.0)).xyz);
#ifdef PX_LEAVES
	vec3 blob_n = wn;  // (the blob's own facing: where its leafy edge is)
	// (the crown read as one shape: each blob's facing pulled towards the canopy's own, out
	// from its centre - its light, and the normals the pixel stage's creases read)
	wn = normalize(mix(wn, normalize(wp - canopy_center + vec3(0.0, 1e-3, 0.0)), canopy_blend));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
#endif
	// (the water's reflection camera - mirrored, its up axis pointing down - draws only what
	// stands above the water)
	if (INV_VIEW_MATRIX[1].y < 0.0 && wp.y < n64_water_clip) {
		discard;
	}
	bool wall = abs(wn.y) <= 0.7;
	// (the pattern's frame: the brush's own, turned back)
	mat3 binv = brush_inv;
	vec3 borg = brush_origin;
	float base_h = base_y;
	float top_h = top_y;
	if (vertex_frame) {
		float ca = cos(v_frame.w);
		float sa = sin(v_frame.w);
		binv = mat3(vec3(ca, 0.0, -sa), vec3(0.0, 1.0, 0.0), vec3(sa, 0.0, ca));
		borg = v_frame.xyz;
		base_h = v_range.x;
		top_h = v_range.y;
	}
	vec3 lp = binv * (wp - borg) + borg;
	vec3 ln = normalize(binv * wn);
	vec2 uv = wall ? vec2(dot(lp, normalize(vec3(-ln.z, 0.0, ln.x))), lp.y) : lp.xz;
	// (the texel lock: the pattern's axes in the world - a, b: u = a.p, v = b.p - and the step
	// along the face for one unit of each, Wu (v held) and Wv (u held); seen by the lock's
	// camera, each step's length on screen. Texels that long in u / v show a screen pixel each:
	// flat ground 1 / sin(pitch), a wall facing the camera 1 / cos(pitch) up, a roof between,
	// a brush turned a quarter or a slanted wall by its own angle.)
	vec2 lockm = vec2(1.0);
	int lk = int(n64_pixel_lock_r.w + 0.5);
	if (wall ? (lk == 1 || lk == 3) : lk >= 2) {
		mat3 bt = transpose(binv);
		vec3 ta = bt * (wall ? normalize(vec3(-ln.z, 0.0, ln.x)) : vec3(1.0, 0.0, 0.0));
		vec3 tb = bt * (wall ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
		vec3 cu = cross(tb, wn);
		vec3 cv = cross(wn, ta);
		vec3 wu = cu / (abs(dot(ta, cu)) > 1e-4 ? dot(ta, cu) : 1e-4);
		vec3 wv = cv / (abs(dot(tb, cv)) > 1e-4 ? dot(tb, cv) : 1e-4);
		vec2 su = vec2(dot(wu, n64_pixel_lock_r.xyz), dot(wu, n64_pixel_lock_u.xyz));
		vec2 sv = vec2(dot(wv, n64_pixel_lock_r.xyz), dot(wv, n64_pixel_lock_u.xyz));
		// (a face seen nearly edge-on would take huge texels: held to 4)
		lockm = clamp(vec2(1.0 / max(length(su), 1e-3), 1.0 / max(length(sv), 1e-3)), vec2(0.25), vec2(4.0));
	}
	// (a hair off the texel edges: the block centre sits exactly on them for whole numbers)
	vec2 tsz = texel * lockm;
	vec2 tx = floor(uv / tsz + 0.013);
	vec2 mc = (tx + 0.5) * tsz;
	// (N64 filtering: where in its texel this pixel falls, and the RDP level for its footprint)
	vec3 tfr = vec3(0.5, 0.5, 0.0);
	if (n64_filter) {
		vec2 tc = uv / tsz + 0.013;
		tfr = vec3(tc - tx, rdp_lod(dFdx(tc), dFdy(tc)));
	}

#ifdef PX_PATTERN
	float s = pattern_steps(tx);
#else
	float s = 0.0;
#endif
	vec3 col = base;
#ifdef PX_SIGN
	if (sign_card) {
		ivec2 sz = textureSize(pix_tex, 0);
		ivec2 q = ivec2(tx - tex_origin);
		if (q.x < 0 || q.y < 0 || q.x >= sz.x || q.y >= sz.y) {
			discard;
		}
		vec4 sc = texelFetch(pix_tex, ivec2(q.x, sz.y - 1 - q.y), 0);
		if (sc.a < 0.5) {
			discard;
		}
		col = sc.rgb * tint;
		s = 0.0;
	} else
#endif
	if (use_tex) {
		vec2 st = tx;
		vec3 sfr = tfr;
		// (flat ground's paving halved along the screen's depth only - the axis the lock
		// stretched most)
		bool half = ground_half && !wall && abs(wn.y) > 0.97 && max(lockm.x, lockm.y) > 1.5;
		ivec2 hk = lockm.x > lockm.y ? ivec2(2, 1) : ivec2(1, 2);
		if (anti_tile > 1.5) {
			// (aligned - a regular pattern, brick, planks: whole tiles of the grid mirrored at
			// random, across, and on floors also along - a tileable image stays seamless
			// mirrored, its courses and joints lined up)
			// (a whole column of tiles turns together, and a whole row: a seam running up a
			// plank wall or along a deck stays one line - mirrored per tile, it jumped sideways
			// at every tile's edge)
			// (only for long seams - planks, boards (anti_tile 3): stone paving, tiles and brick
			// stay mirrored per tile, or a whole row/column repeats and the grid shows again)
			vec2 ts = vec2(textureSize(pix_tex, 0)) / (half ? vec2(hk) : vec2(1.0));
			vec2 cell = floor(tx / ts);
			bool lines = anti_tile > 2.5;
			if (hash(lines ? vec2(cell.x, 0.0) + 9.3 : cell + 9.3) < 0.5) {
				st.x = -st.x - (n64_filter ? 1.0 : 0.0);
				sfr.x = 1.0 - sfr.x;
			}
			if (!wall && hash(lines ? vec2(0.0, cell.y) + 4.7 : cell + 4.7) < 0.5) {
				st.y = -st.y - (n64_filter ? 1.0 : 0.0);
				sfr.y = 1.0 - sfr.y;
			}
		} else if (anti_tile > 0.0) {
			vec2 ts = vec2(textureSize(pix_tex, 0)) / (half ? vec2(hk) : vec2(1.0));
			// (ragged cell borders: the lookup point pushed by clumpy noise before it's binned)
			vec2 wob = (vec2(vnoise(tx * 0.09), vnoise(tx * 0.09 + 31.7)) - 0.5) * ts * 0.6;
			vec2 cell = floor((tx + wob) / ts);
			st = tx + floor(vec2(hash(cell + 0.37), hash(cell + 5.11)) * ts);
			if (hash(cell + 9.3) < 0.5) {
				st.x = -st.x;  // (mirrored)
				// (filtered: the fraction runs the other way - one texel over, its complement)
				st.x -= n64_filter ? 1.0 : 0.0;
				sfr.x = 1.0 - sfr.x;
			}
		}
		col = (half ? image_half(pix_tex, st, hk) : image_soft_f(pix_tex, st, sfr)) * tint;
		if (wall && wall_blend > 0.0) {
			// (two scales of noise along the face: patches ~1.5 m with smaller bites out of
			// their edges; the threshold wanders per texel so the edge is ragged)
			float m = vnoise(mc / 1.4) * 0.6 + vnoise(mc / 0.5 + 23.0) * 0.3 + vnoise(mc / 0.17 + 41.0) * 0.1;
			float thr = 0.66 - wall_blend * 0.22 + 0.05 * (hash(tx + 3.1) - 0.5);
			// (earth where over the threshold; a band just under it half earth, a 2 x 2 dither -
			// the pixel-art blend)
			float bd = 0.035;
			bool earth = m > thr || (m > thr - bd && bayer(tx) > 0.5);
			if (earth) {
				vec2 ts = vec2(textureSize(wear_tex, 0));
				vec2 wob = (vec2(vnoise(tx * 0.09 + 7.0), vnoise(tx * 0.09 + 51.7)) - 0.5) * ts * 0.6;
				vec2 cell = floor((tx + wob) / ts);
				vec2 et = tx + floor(vec2(hash(cell + 2.37), hash(cell + 8.11)) * ts);
				col = image_soft(wear_tex, et) * mix(vec3(1.0), tint, 0.5);
			} else {
				// (the stone over a broad drift: lighter and darker stretches a few metres long)
				float dv = vnoise(mc / 2.6 + 5.0) * 0.7 + vnoise(mc / 0.9 + 19.0) * 0.3;
				col *= 1.0 + wall_blend * 0.14 * (dv > 0.6 ? 1.0 : (dv < 0.4 ? -1.0 : 0.0));
			}
		}
		if (tone_drift > 0.0) {
			// (patches ~4 m across, three tones: lighter, as is, darker)
			float dv = vnoise(tx * tsz / 4.0) * 0.7 + vnoise(tx * tsz / 1.6 + 13.0) * 0.3;
			col *= 1.0 + tone_drift * (dv > 0.62 ? 1.0 : (dv < 0.38 ? -1.0 : 0.0));
		}
		s = 0.0;
	}
#if defined(PX_GROUND) || defined(PX_SOIL)
	if (cap <= 0.0 && !wall && wn.y > 0.7 && grass_edge_rect.z > 0.0) {
		// The grass beside this dirt or path creeping over its edge: where the filtered grass
		// beats a ragged threshold (the paint layers' wander, on row pairs - flat ground averages
		// each pair of rows along the depth), the grass cap's own look - only from grass at this
		// ground's height (none up or down a step)
		vec2 guv = (wp.xz - grass_edge_rect.xy) / grass_edge_rect.zw;
		if (all(greaterThanEqual(guv, vec2(0.0))) && all(lessThanEqual(guv, vec2(1.0)))) {
			ivec2 gs = textureSize(grass_edge, 0);
			vec2 cell_m = grass_edge_rect.zw / vec2(gs);
			ivec2 gc = clamp(ivec2(guv * vec2(gs)), ivec2(0), gs - 1);
			// (how near grass at this ground's height is: from each grass cell round here, the
			// distance out of it - 1 at its edge, nothing GRASS_REACH metres on; none from grass
			// up or down a step)
			float cov = 0.0;
			for (int j = -1; j <= 1; j++) {
				for (int i = -1; i <= 1; i++) {
					ivec2 q = clamp(gc + ivec2(i, j), ivec2(0), gs - 1);
					vec2 g = texelFetch(grass_edge, q, 0).rg;
					if (g.x > 0.5 && abs(g.y - wp.y) < 0.15) {
						vec2 lo = grass_edge_rect.xy + vec2(q) * cell_m;
						vec2 dd = max(max(lo - wp.xz, wp.xz - (lo + cell_m)), vec2(0.0));
						cov = max(cov, 1.0 - length(dd) / GRASS_REACH);
					}
				}
			}
			bool level = cov > 0.0;
			vec2 tq = floor(wp.xz / texel);
			tq.y = floor(tq.y * 0.5);
			float thr = 0.3 + 0.4 * vnoise(tq * vec2(0.21, 0.42)) + 0.12 * (hash(tq) - 0.5);
			if (level && cov > thr) {
				col = (use_cap_tex ? image_at(cap_tex, tx) : cap_color) * cap_top_tint;
				s = 0.0;
			}
		}
	}
#endif
#ifdef PX_PAINT
	if (!wall && wn.y > 0.5) {
		vec2 puv = room_uv(wp.xz);
		if (in_room(puv)) {
			vec4 pm = texture(paint_map, puv);
			// (ragged pixel edges: the threshold wanders with clumpy noise over the texel grid)
			vec2 tq = floor(wp.xz / texel);
			float thr = 0.3 + 0.4 * vnoise(tq * 0.21) + 0.12 * (hash(tq) - 0.5);
			col = paint_layer(col, pm.r, thr, paint_modes.x, paint_tex0, paint_col0, tx);
			col = paint_layer(col, pm.g, thr, paint_modes.y, paint_tex1, paint_col1, tx);
			col = paint_layer(col, pm.b, thr, paint_modes.z, paint_tex2, paint_col2, tx);
			col = paint_layer(col, pm.a, thr, paint_modes.w, paint_tex3, paint_col3, tx);
		}
	}
#endif
#ifdef PX_FACEPAINT
	{
		// (the mask at this pixel-art pixel's centre, as the position is)
		vec2 u2 = v_uv2 + dFdx(v_uv2) * d.x + dFdy(v_uv2) * d.y;
		vec4 fm = vec4(texture(face_mask0, u2).r, texture(face_mask1, u2).r, texture(face_mask2, u2).r, texture(face_mask3, u2).r);
		// (built things - trim, plinths - keep crisp edges: barely any wander)
		float fthr = 0.5 + 0.06 * (hash(tx) - 0.5);
		col = paint_layer(col, fm.r, fthr, face_modes.x, face_tex0, face_col0, tx);
		col = paint_layer(col, fm.g, fthr, face_modes.y, face_tex1, face_col1, tx);
		col = paint_layer(col, fm.b, fthr, face_modes.z, face_tex2, face_col2, tx);
		col = paint_layer(col, fm.a, fthr, face_modes.w, face_tex3, face_col3, tx);
	}
#endif
#ifdef PX_LEAVES
	// leaves: clusters a few texels across, each a tone step; a ragged leafy silhouette where
	// the canopy turns away from the camera
	vec3 vdir = normalize(INV_VIEW_MATRIX[2].xyz);
	// (the blob's own facing, not the crown's: with the crown's, whole patches of leaves at
	// its back and top counted as "turned away" and were cut out - holes in the tree)
	float facing = dot(blob_n, vdir);
	vec3 lq = floor(wp / texel) * texel;
	// (the ragged edge decided with the neighbours on screen too: a leaf pixel with at most one
	// leaf beside it goes - it floated as a speck, outlined dark - and a gap with three or
	// more leaves round it is filled)
	vec3 rgt = INV_VIEW_MATRIX[0].xyz * texel;
	vec3 upv = INV_VIEW_MATRIX[1].xyz * texel;
	bool here = leaf_kept(lq, facing);
	int around = int(leaf_kept(floor((wp + rgt) / texel) * texel, facing)) + int(leaf_kept(floor((wp - rgt) / texel) * texel, facing))
		+ int(leaf_kept(floor((wp + upv) / texel) * texel, facing)) + int(leaf_kept(floor((wp - upv) / texel) * texel, facing));
	if ((here && around <= 1) || (!here && around < 3)) {
		discard;
	}
	// clusters: blobs ~0.25 m (cellular), lit on their sun-facing side, dark under
	vec3 cp = lq / 0.26;
	vec3 ci = floor(cp);
	float best = 9.0;
	vec3 bc = vec3(0.0);
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 g = ci + vec3(float(x), float(y), float(z));
				vec3 o = g + vec3(hash(g.xy + g.z * 7.0), hash(g.yz + g.x * 3.0), hash(g.zx + g.y * 5.0));
				float dd = distance(cp, o);
				if (dd < best) {
					best = dd;
					bc = cp - o;
				}
			}
		}
	}
	float side = dot(normalize(bc + vec3(1e-4)), normalize(sun));
	s = side > 0.35 ? 1.0 : (side < -0.35 ? -1.0 : 0.0);
	if (best > 0.62) {
		s = -1.5;  // (the gaps between clusters)
	}
#endif
#ifdef PX_MOSS
	float painted = 0.0;
	for (int i = 0; i < 32; i++) {
		if (i >= moss_spot_count) {
			break;
		}
		vec4 sp = moss_spots[i];
		painted = max(painted, 1.0 - smoothstep(sp.w * 0.5, sp.w, distance((floor(wp / texel) + 0.5) * texel, sp.xyz)));
	}
	if ((moss > 0.0 || painted > 0.0) && !sign_card) {
		float n = vnoise(mc / 0.7) * 0.6 + vnoise(mc / 0.23 + 17.0) * 0.4;
		float where = max(clamp(wn.y, 0.0, 1.0) * 0.85, 1.0 - clamp((wp.y - base_h) / max(moss_height, 0.01), 0.0, 1.0));
		float cov = max(moss * where, painted * 1.1) * (0.25 + 1.1 * n);
		if (cov + (bayer(tx) - 0.5) * 2.0 * moss_fringe > 0.5) {
			col = use_moss_tex ? image_at(moss_tex, tx) : moss_color;
			float h = hash(tx + 31.0);
			s = use_moss_tex ? 0.0 : (h < 0.12 ? 1.0 : (h < 0.22 ? -1.0 : 0.0));
		}
	}
#endif
#ifdef PX_WATERSIDE
	// the shore band (ground, inside a water footprint, just above the water)
	if (!wall && water_rect_count > 0 && wp.y > water_line - 0.02 && wp.y < water_line + shore_height * 1.6) {
		bool in_w = false;
		for (int i = 0; i < 4; i++) {
			if (i >= water_rect_count) {
				break;
			}
			vec4 r = water_rects[i];
			in_w = in_w || (wp.x > r.x - 1.0 && wp.x < r.z + 1.0 && wp.z > r.y - 1.0 && wp.z < r.w + 1.0);
		}
		if (in_w) {
			float above = wp.y - water_line;
			float rag = (vnoise(mc / 0.18) - 0.5) * shore_height * 0.9;
			if (above + rag < shore_height * 0.4) {
				col = mud_color * (0.9 + 0.2 * hash(tx));
				s = 0.0;
			} else if (above + rag < shore_height) {
				col = dirt_color * (0.88 + 0.24 * hash(tx + 7.0));
				s = 0.0;
			}
		}
	}
#endif
	float below = top_h - mc.y;  // (walls: metres under the brush's top, on the texel grid)
#ifdef PX_CAP
	if (cap > 0.0) {
		// (torn turf: the lip's depth swings along the edge - long tongues of grass hanging
		// down, bites where it's torn back to the rock - not an even fringe)
		float tear = vnoise(vec2(mc.x / 0.9, 11.0));
		float jag = (vnoise(vec2(mc.x / 0.35, 3.0)) * 0.6 + hash(vec2(tx.x, 5.0)) * 0.25 + tear * tear * 1.1) * cap_depth * 1.3;
		if (tear < 0.22) {
			jag *= 0.25;  // (torn back to the rock)
		}
		if (!wall && wn.y > cap_slope) {
			col = (use_cap_tex ? image_at(cap_tex, tx) : cap_color) * cap_top_tint;
			s = 0.0;
			// bites in the top: near a drop, the grass torn back in irregular triangles of rock
			if (room_rect.z > 0.0) {
				float drop_d = 99.0;
				for (int i = 0; i < 4; i++) {
					vec2 dir = vec2(i == 0 ? 1.0 : (i == 1 ? -1.0 : 0.0), i == 2 ? 1.0 : (i == 3 ? -1.0 : 0.0));
					for (int k = 1; k <= 14; k++) {
						vec2 quv = room_uv(wp.xz + dir * texel * float(k));
						if (!in_room(quv) || texture(room_height, quv).r < wp.y - 0.3) {
							drop_d = min(drop_d, float(k));
							break;
						}
					}
				}
				float along = vnoise(vec2((mc.x + mc.y) / 0.7, 2.0)) * 0.75 + vnoise(vec2((mc.x - mc.y) / 0.3, 8.0)) * 0.25;
				float bite = (along > 0.5 ? (along - 0.5) * 34.0 : 0.0) + (hash(tx + 7.0) - 0.5) * 1.5;
				if (drop_d < 99.0 && drop_d <= bite) {
					col = image_soft(pix_tex, tx) * tint;  // (the rock showing through)
				}
			}
			if (cap_wear > 0.0) {
				// (irregular blobs - two scales of noise, the edge ragged per texel)
				float wv = vnoise(mc.xy / 1.7 + 7.3) * 0.65 + vnoise(mc.xy / 0.55 + 2.1) * 0.35;
				if (wv + (hash(tx + 3.0) - 0.5) * 0.08 > 1.0 - cap_wear * 0.55) {
					col = image_at(wear_tex, tx);
				}
			}
		} else if (wall && below >= 0.0 && below < jag * cap) {
			col = (use_cap_tex ? image_at(cap_tex, tx) : cap_color) * cap_tint;
			s = 0.0;
			if (below > jag * cap - texel * 1.5) {
				col *= 0.72;  // (the lip's shaded underside)
			}
		} else if (wall && below >= 0.0) {
			// the grass's own shadow on the face below its lip: a scalloped, leafy band
			float leaf = vnoise(vec2(mc.x / 0.16, 9.0)) * 0.6 + vnoise(vec2(mc.x / 0.06, 4.0)) * 0.4;
			float band = jag * cap + (0.12 + 0.28 * leaf) * cap_depth / 0.3;
			if (below < band) {
				col *= 0.62;
			}
		}
	}
#endif

	// Sun (sh) and ambient occlusion (ao): baked for floors, worked out here for the rest.
	vec3 sd = normalize(sun);
	float sh = 1.0;
	float ao = 1.0;
	bool baked = false;
	if (room_rect.z > 0.0) {
		vec2 ruv = room_uv(wp.xz);
		if (!wall && wn.y > 0.7 && in_room(ruv)) {
			// bilinear over the four nearest cells, each counted only where its floor is
			// this one (a roof's cells beside the dark floor under it don't bleed into it)
			ivec2 sz = textureSize(room_light, 0);
			vec2 cpos = ruv * vec2(sz) - 0.5;
			ivec2 c0 = ivec2(floor(cpos));
			vec2 fr = cpos - vec2(c0);
			vec2 acc = vec2(0.0);
			float wsum = 0.0;
			for (int j = 0; j < 4; j++) {
				ivec2 o = ivec2(j & 1, j >> 1);
				ivec2 c = clamp(c0 + o, ivec2(0), sz - 1);
				float w = (o.x == 1 ? fr.x : 1.0 - fr.x) * (o.y == 1 ? fr.y : 1.0 - fr.y);
				vec4 hm = texelFetch(room_height, c, 0);
				vec4 lm = texelFetch(room_light, c, 0);
				if (abs(hm.g - wp.y) < 0.15) {
					acc += lm.rg * w;  // (the floor)
					wsum += w;
				} else if (abs(hm.r - wp.y) < 0.15) {
					acc += lm.ba * w;  // (the top over an overhang)
					wsum += w;
				}
			}
			if (wsum < 1e-4) {
				// (beside something narrow standing here - a trunk - the nearest cells are its
				// own: the floor's from two cells out)
				for (int j = 0; j < 8; j++) {
					float a = float(j) * 0.785398;
					ivec2 c = clamp(c0 + ivec2(round(vec2(cos(a), sin(a)) * 7.0)), ivec2(0), sz - 1);
					vec4 hm = texelFetch(room_height, c, 0);
					if (abs(hm.g - wp.y) < 0.15) {
						acc += texelFetch(room_light, c, 0).rg;
						wsum += 1.0;
					}
				}
			}
			if (wsum > 1e-4) {
				sh = acc.x / wsum;
				ao = acc.y / wsum;
				baked = true;
			}
		}
		if (!baked) {
#ifdef PX_WALLGRID
			// the sun from the baked grid, half a cell out from the face
			vec3 gp = (wp + wn * wall_grid_min.w * 0.5 - wall_grid_min.xyz) / wall_grid_min.w;
			sh = texture(wall_light, vec3(gp.x, gp.z, gp.y) / vec3(wall_grid_dims.x, wall_grid_dims.z, wall_grid_dims.y)).r;
#else
			vec3 ax = wall ? normalize(vec3(-wn.z, 0.0, wn.x)) : vec3(1.0, 0.0, 0.0);
			vec3 ay = wall ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
			// (16 rays in a fixed spiral - the same for every pixel: a per-pixel turn of the
			// pattern showed through the palette as a checker grain)
			float lit_sum = 0.0;
			for (int i = 0; i < 16; i++) {
				float r = blur_radius * sqrt((float(i) + 0.5) / 16.0);
				float a = float(i) * 2.3999632;
				lit_sum += hard_shadow(wp + wn * 0.08 + ax * (cos(a) * r) + ay * (sin(a) * r), sd, 0.5);
			}
			sh = clamp(1.0 - (1.0 - lit_sum / 16.0) * shadow_expand, 0.0, 1.0);
#endif
			// (upright faces probed from clear of their own cells - two height-map cells out: under
			// eaves the map fills a wall's cells up to the roof, and samples along the wall saw
			// the house standing over it - black walls under overhangs)
			vec3 p = wp + wn * (wall ? 0.2 : 0.08);
			float occ = 0.0;
			float cnt = 0.0;
#ifdef PX_WALLGRID
			if (wall_ao_on) {
				// baked: the four facings blended by this face's normal (a top - no facing - their mean)
				vec3 ga = (wp + wn * wall_grid_min.w * 0.5 - wall_grid_min.xyz) / wall_grid_min.w;
				vec4 a4 = texture(wall_ao, vec3(ga.x, ga.z, ga.y) / vec3(wall_grid_dims.x, wall_grid_dims.z, wall_grid_dims.y));
				vec4 wt = vec4(max(wn.x, 0.0), max(-wn.x, 0.0), max(wn.z, 0.0), max(-wn.z, 0.0));
				float ws = wt.x + wt.y + wt.z + wt.w;
				ao = ws > 0.05 ? dot(a4, wt) / ws : dot(a4, vec4(0.25));
				cnt = -1.0;  // (done: the live loop below skipped)
			}
#endif
			for (int i = 0; i < (cnt < 0.0 ? 0 : 8); i++) {
				float a = float(i) * 0.785398;
				vec2 dir = vec2(cos(a), sin(a));
				if (wall && dot(dir, normalize(wn.xz)) < -0.2) {
					continue;  // (behind a wall: its own body)
				}
				float hz = 0.0;
				for (int k = 1; k <= 7; k++) {
					float r = ao_radius * float(k * k) / 49.0 + 0.06;
					vec2 quv = room_uv(p.xz + dir * r);
					if (!in_room(quv)) {
						continue;
					}
					vec4 m = texture(room_height, quv);
					float y = (p.y >= m.g && p.y < m.b) ? m.g : m.r;  // (under an overhang: its floor)
					hz = max(hz, (y - p.y) / r);
				}
				occ += hz / sqrt(1.0 + hz * hz);
				cnt += 1.0;
			}
			if (cnt >= 0.0) {
				ao = 1.0 - ao_strength * occ / max(cnt, 1.0);
			}
		}
	}
	float contact = 1.0;
	if (!wall && wn.y > 0.7) {
		// actors' blobs: an ellipse under each, pushed a little along the sun, soft-edged
		vec4 cs[4] = vec4[](n64_pixel_caster0, n64_pixel_caster1, n64_pixel_caster2, n64_pixel_caster3);
		vec2 away = -sd.xz / max(sd.y, 0.3);
		for (int i = 0; i < 4; i++) {
			if (cs[i].w < 0.0) {
				// (a contact shadow - w is minus its radius: a small dark ellipse right under
				// the feet whatever the sun does - in shade, or with the sun's shadow cast away
				// behind, the feet still meet the ground; fades as the actor leaves it)
				float rad = -cs[i].w;
				float hgt = cs[i].y - wp.y;
				if (hgt < -0.15 || hgt > 0.8) {
					continue;
				}
				vec2 oc = (floor(wp.xz / texel) + 0.5) * texel - cs[i].xz;
				float rc = length(oc / vec2(rad * 1.2, rad));
				float k = 1.0 - smoothstep(0.05, 0.6, hgt);
				contact = min(contact, mix(1.0, mix(0.3, 1.0, smoothstep(0.75, 1.0, rc)), k));
				continue;
			}
			if (cs[i].w <= 0.0 || abs(wp.y - cs[i].y) > 0.6) {
				continue;
			}
			vec2 o = (floor(wp.xz / texel) + 0.5) * texel - (cs[i].xz + away * cs[i].w * 0.35);
			float r = length(o / vec2(cs[i].w * 1.15, cs[i].w));
			sh = min(sh, mix(0.12, 1.0, smoothstep(0.72, 0.95, r)));
		}
	}
	sh = mix(1.0, sh, shadow_alpha);
	// (the contact shadow as light, not colour - the pixel stage keeps lighting but flattens
	// small colour changes away: the sky's light and the sun's both dimmed under the feet)
	sh *= contact;
	ao *= contact;

	// soft factors: walls darker toward their base, lit along the top edge
	float f = 1.0;
	if (wall && soft > 0.0) {
		float hgt = max(mc.y - base_h, 0.0);
		f *= mix(1.0, mix(0.72, 1.0, smoothstep(0.0, 2.5, hgt)) * mix(0.8, 1.0, smoothstep(0.0, 0.35, hgt)), soft);
	}
	if (wall && edge_light > 0.0 && below >= 0.0 && below < tsz.y * 1.01) {
		f *= 1.0 + edge_light;
	}
	float ndl = max(dot(wn, sd), 0.0);
#ifdef PX_LEAVES
	ndl = ndl > 0.55 ? 1.0 : (ndl > 0.2 ? 0.55 : 0.18);  // (leaves: three light steps)
#endif
	float sky = ambient * (wn.y > 0.7 ? top_sky : 1.0) * ao;
	vec3 direct = sun_tint * sun_strength * (1.0 - ambient) * ndl * sh * mix(1.0, ao, 0.35);
	if (n64_mover_info.z > 0.5 && !under_layer) {
		// (a moving thing between here and the sun - an actor, an animal, a turning sail: its
		// shadow, hard-edged as the baked ones, the sky's light kept)
		vec3 mv = (n64_mover_view * vec4(wp + wn * 0.05, 1.0)).xyz;
		vec2 muv = mv.xy / n64_mover_info.x + 0.5;
		muv.y = 1.0 - muv.y;
		if (all(greaterThan(muv, vec2(0.0))) && all(lessThan(muv, vec2(1.0)))) {
			// (softened as the level's own shadows are: the same 16-ray spiral and expand as the
			// walls' worked-out sun, so a figure's shadow sits in the scene's soft light, not cut
			// hard into it - over at most MOVER_BLUR: the level's 0.6 m disc is wider than a
			// figure, and its shadow averaged away)
			float lit_m = 0.0;
			for (int i = 0; i < 16; i++) {
				float r = min(blur_radius, MOVER_BLUR) * sqrt((float(i) + 0.5) / 16.0);
				float a = float(i) * 2.3999632;
				vec2 o = vec2(cos(a), -sin(a)) * r / n64_mover_info.x;
				float md = texture(n64_mover_depth, muv + o).r;
				lit_m += md < -mv.z - n64_mover_info.w ? 0.0 : 1.0;
			}
			float msh = clamp(1.0 - (1.0 - lit_m / 16.0) * shadow_expand, 0.0, 1.0);
			direct *= msh;
		}
	}
	float lamp_on = under_layer ? 1.0 : lamp_gain.a;
	vec3 lamp_k = under_layer ? vec3(1.0) : lamp_gain.rgb * lamp_gain.a * LAMP_BOOST * LAMP_WARM;
	// (at night above ground the streets go dark between the lamps - the scene is drawn at noon
	// and only tinted after, so without this a pool barely showed against the lit rest)
	float night_dim = under_layer ? 1.0 : 1.0 - NIGHT_DIM * lamp_gain.a;
	// (the open sky's light dimmed most; the direct light - moonlight by now - less, so the baked
	// shadows keep their shapes: the night stays atmospheric, the pools sit inside it)
	sky *= night_dim;
	direct *= mix(1.0, night_dim, NIGHT_DIRECT);
	// Cloud shadows (cloudy weather - the pixel camera seldom sees the sky): big soft patches of
	// shade drifting over the ground with the wind, where the sun is cut off.
	if (cloud_shadow.x > 0.0 && !under_layer) {
		vec2 cp = wp.xz / 46.0 + cloud_shadow.zw;
		float cn = vnoise(cp) * 0.65 + vnoise(cp * 2.3 + 7.1) * 0.35;
		float cov = clamp(cloud_shadow.x, 0.0, 1.0);
		float shade = smoothstep(1.0 - cov - 0.08, 1.0 - cov + 0.08, cn);
		direct *= 1.0 - shade * cloud_shadow.y;
	}
	lamp_gain_k = lamp_k;
	// (the lamps' light kept apart from the sun's: upright faces dim the sun - wall_shade - but a
	// post or a wall under a lamp is lit by it as much as the ground, from above round its sides)
	vec3 lampd = vec3(0.0);
	if (lamp_on > 0.001 && !engine_lamps) {
		for (int i = 0; i < 24; i++) {
			if (lamps[i].w <= 0.0) {
				continue;
			}
			vec3 to = lamps[i].xyz - wp;
			float dist = length(to);
			if (dist >= lamps[i].w) {
				continue;
			}
			float fall = 1.0 - dist / lamps[i].w;
			fall = fall * fall;  // (smooth: the pixel stage bands it with the rest - banded and dithered here too, the two steppings broke the light into patches)
			if (wall) {
				// upright faces (a post, a wall, a stall's side) lit EXACTLY as characters are
				// (n64_actor's street-lamp term): by how far inside the lamp's pool they stand,
				// ~2 m round the post, a base warmth and more on the faces turned to it, in the
				// same steps - so a post and the figure beside it take the same light
				float hd = length(to.xz);
				float poolk = 1.0 - smoothstep(0.6, 2.0, hd);
				if (poolk > 0.0 && to.y > -0.2) {
					float fd = dot(wn, to / max(dist, 1e-3));
					float lt = fd > 0.45 ? 1.0 : (fd > 0.1 ? 0.62 : 0.32);
					lampd += lamp_cols[i].rgb * lamp_cols[i].a * poolk * lt * 0.75 * lamp_k;
				}
			} else {
				float facing = clamp(dot(wn, to / max(dist, 1e-3)) * 0.75 + 0.25, 0.0, 1.0);
				lampd += lamp_fade_tint(lamp_cols[i].rgb * lamp_cols[i].a, fall) * fall * facing * lamp_k;
			}
		}
	}
	direct += wall ? vec3(0.0) : lampd;
	// (roofs full, flat ground less - the lamps' pools keep their contrast)
	vec3 moon = under_layer ? vec3(0.0) : MOON_TINT * MOON * lamp_gain.a * smoothstep(0.25, 0.9, wn.y) * (wn.y > 0.95 ? 0.65 : 1.0);
	vec3 c = col * f * (1.0 + s * step_size) * (sky * sky_tint + direct + moon);
	if (wall) {
		// (the sun on upright faces dimmed - the sky's light kept, a little lifted: a face
		// away from the sun stays readable, not black)
		c = col * f * (1.0 + s * step_size) * (sky * sky_tint * mix(1.0, 1.3, 1.0 - wall_shade) + direct * wall_shade + lampd + moon
);
		if (grime > 0.0) {
			// dark streaks running down from the top, broken; a darker foot
			float streak = vnoise(vec2(floor(lp.x / texel + lp.z / texel) * texel / 0.45, mc.y / 2.4));
			float drip = step(0.62 - grime * 0.15, streak) * step(0.4, hash(vec2(floor((lp.x + lp.z) / texel), floor(mc.y / (texel * 3.0)))));
			float foot = 1.0 - clamp((mc.y - base_h) / 0.9, 0.0, 1.0);
			c *= 1.0 - grime * (0.22 * drip + 0.25 * floor(foot * 3.0 + bayer(tx)) / 3.0);
		}
	}
	// Lightning (n64_pixel_flash): cool light from the sky, strongest on what faces up, added on a
	// soft curve that nears but never passes full - added straight it clipped light walls and the
	// ground to the palette's top and the scene went one pale wash
	if (n64_pixel_flash > 0.0) {
		vec3 fl = col * f * vec3(0.8, 0.88, 1.0) * n64_pixel_flash * mix(0.35, 0.9, clamp(wn.y, 0.0, 1.0));
		c += fl * (vec3(1.0) - min(c, vec3(1.0)));
	}
	// (what the engine's lamps light here - light(): the surface before light, as the lamps[]
	// loop's term col * f * (1 + s * step) * direct, the wall shade on upright faces)
	// (no wall_shade: that dims the SUN on upright faces - the lamps light a post or a wall as
	// they light a figure beside it)
	lamp_albedo = col * f * (1.0 + s * step_size);
	lamp_wall = wall ? 1.0 : 0.0;
	if (fade.y > fade.x) {
		// (in a few dithered steps: the cliffs go down into the dark)
		// (by height: mc is the texture grid - on a top its y is the depth, not the height)
		float fv = clamp((floor(wp.y / texel) * texel - fade.x) / (fade.y - fade.x), 0.0, 1.0);
		c *= floor(fv * 5.0 + bayer(tx)) / 5.0;
	}
	// (under a roof, an awning, a stall's canopy: dry - something solid straight above)
	float rain_here = n64_pixel_rain;
	if (rain_here > 0.01 && !wall && wn.y > 0.7 && room_rect.z > 0.0 && in_room(room_uv(wp.xz))) {
		// (the room's height map: an overhang's underside (b) to its top (r) over this cell)
		vec4 hm = texture(room_height, room_uv(wp.xz));
		rain_here *= (hm.r > hm.b && hm.b > wp.y + 0.3) ? 0.0 : 1.0;
	}
	if (rain_here > 0.01 && !wall && wn.y > 0.7) {
		// rain on the ground: wet (darker) and splashing - in 0.6 m cells, now and
		// then a drop lands at a random texel: a dot, then a small crown, a fifth of a second
		c *= 1.0 - rain_here * WET_DARK;
		lamp_albedo *= 1.0 - rain_here * WET_DARK;
#ifdef PX_GROUND
		float stone = dot(col, vec3(0.299, 0.587, 0.114)) / max(dot(base, vec3(0.299, 0.587, 0.114)), 0.05) * 0.5;
		float pdep = under_layer ? -1.0 : puddle_at(wp.xz, texel, clamp(stone, 0.0, 1.0), clamp(1.0 - ao, 0.0, 1.0));
		// (more rain, more water: the waterline rises with it)
		pdep += (rain_here - 1.0) * 0.08;
		// (edge: a thin dithered band, so the pool fades into the wet ground)
		float pm = step(bayer(tx), clamp(pdep / 0.012 + 0.5, 0.0, 1.0));
		if (pm > 0.0) {
			// the light this texel gets, in its own colour (the same sky and direct light the
			// ground took: shadow, occlusion, a lamp's warmth, night) - the sheen is that light
			// mirrored, so a pool under a lamp shines warm, one in shadow stays dark
			vec3 lit_by = sky * sky_tint * vec3(0.82, 0.88, 0.96) + direct + (wall ? lampd : vec3(0.0));
			float light = clamp(dot(lit_by, vec3(0.3, 0.5, 0.2)), 0.0, 1.2);
			vec3 pool = c * 0.72 + lit_by * 0.3;
			// (rings where the drops land: pale, but no brighter than the light allows)
			vec2 gq = floor(wp.xz / texel);
			float u2 = n64_time / 0.9 + hash(floor(gq / 6.0));
			vec2 dc = floor(gq / 6.0) * 6.0 + 3.0;
			float ring = abs(length(gq - dc) - fract(u2) * 3.0);
			float rg = step(ring, 0.5) * step(fract(u2), 0.6) * step(0.5, hash(floor(gq / 6.0) + floor(u2)));
			pool = mix(pool, max(pool, vec3(0.92, 0.95, 1.0) * (0.25 + light * 0.6)), rg * step(0.03, pdep));
			// (the people round it, mirrored - on the player's floor only: the mirror is
			// across that height)
			if (wet_plane.y > 0.5 && abs(wp.y - wet_plane.x) < 0.12) {
				vec4 rc4 = wet_view_proj * vec4(wp, 1.0);
				vec2 ruv = rc4.xy / rc4.w * 0.5 + 0.5;
				ruv.y = 1.0 - ruv.y;
				// (rippled across: rows shift a pixel now and then, as rain breaks the surface)
				vec2 rsz = vec2(textureSize(wet_reflection, 0));
				ruv.x += (step(0.7, hash(vec2(floor(wp.z / texel), floor(n64_time * 6.0)))) - 0.5) * 2.0 / rsz.x;
				vec4 rf = texture(wet_reflection, ruv);
				if (rf.a > 0.5 && ruv.x > 0.0 && ruv.x < 1.0 && ruv.y > 0.0 && ruv.y < 1.0) {
					// (dim, and darkened toward the pool's own colour: a reflection, not a copy)
					pool = mix(pool, rf.rgb * 0.55 + pool * 0.25, 0.65);
				}
			}
			c = mix(c, pool, pm);
			lamp_albedo = mix(lamp_albedo, lamp_albedo * 0.72 + vec3(0.3), pm);  // (the pool's sheen catches the lamps)
		}
#endif
		vec2 gt = floor(wp.xz / texel);
		vec2 cs = vec2(floor(0.42 / texel));
		vec2 cell = floor(gt / cs);
		float per = 0.7 + hash(cell + 3.1) * 0.6;
		float u = n64_time / per + hash(cell);
		float k = floor(u);
		float lt = fract(u) * per;
		if (lt < 0.28 && hash(cell + k * 1.37) < rain_here * 1.1) {
			// (kept a texel inside its cell: the crown never crosses into the next)
			vec2 at = cell * cs + 1.0 + floor(vec2(hash(cell + k), hash(cell + k + 9.0)) * (cs - 2.0));
			vec2 dd = gt - at;
			bool hit = lt < 0.08 ? dd == vec2(0.0) : (lt < 0.18 ? ((abs(dd.x) == 1.0 && dd.y == 0.0) || dd == vec2(0.0, 1.0) || dd == vec2(0.0, -1.0)) : (abs(dd.x) == 2.0 && dd.y == 0.0) || (abs(dd.x) == 1.0 && abs(dd.y) == 1.0));
			if (hit) {
				// (the surface lifted, not a flat light colour: dim in shadow and at night,
				// never past what the open sky would light it)
				vec3 top = vec3(0.86, 0.9, 0.97) * (sky_tint * ambient * 1.8 + sun_tint * (1.0 - ambient) * 0.8);
				float lift = mix(splash_height.y, splash_lift, smoothstep(splash_height.z, splash_height.w, wp.y - splash_height.x));
				c = min(c * lift + top * 0.03, top);
			}
		}
	}
	if (harmony.x > 0.0) {
		// one temperature family: by brightness, shadows toward one tint, lights toward the
		// other; saturation eased off (glow parts are their own materials: the accent stays)
		float lum = dot(c, vec3(0.299, 0.587, 0.114));
		vec3 fam = mix(harmony_shadow, harmony_light, smoothstep(0.08, 0.6, lum));
		c = mix(c, c * fam, harmony.x);
		c = mix(vec3(lum), c, harmony.y);
		// (the engine's lamps light this colour: the same family and saturation, else the dark
		// joints under a lamp came out saturated red)
		float la = dot(lamp_albedo, vec3(0.299, 0.587, 0.114));
		lamp_albedo = mix(lamp_albedo, lamp_albedo * fam, harmony.x);
		lamp_albedo = mix(vec3(la), lamp_albedo, harmony.y);
	}
	float hazed = 0.0;  // (how far into the haze: 0..1 - past a third, no outlines - HAZE_CODE)
	if (haze.z > 0.0) {
		// past the play space: lighter, cooler, flatter - shapes cut from the air
		float past = dot(wp, haze_dir) - haze.w;
		hazed = clamp((past - haze.x) / max(haze.y - haze.x, 0.01), 0.0, 1.0);
		float f = hazed * haze.z;
		if (f > 0.0) {
			float lum2 = dot(c, vec3(0.299, 0.587, 0.114));
			vec3 air = haze_color * (sky_tint * 0.6 + sun_tint * 0.4) * night_dim;  // (the far air darkens with the night too)
			c = mix(mix(c, vec3(lum2), f * 0.5), air, f);
			lamp_albedo *= 1.0 - f;
		}
	}
	// (a lit window or sign: its glow once the lamps are on - above ground; down in the
	// underworks the lamps are always on, so these would be too)
	if (self_light > 0.0) {
		// (light through it: the colour as lit in the open, a floor for the shade - fungus
		// stalks under their caps stay pale)
		c = max(c, col * self_light);
	}
	bool night_lit = night_glow.a > 0.0 && !under_layer && lamp_gain.a > 0.5;
	if (night_lit) {
		// (a little of the face's own pattern kept: panes and glazing bars, not a flat card)
		float pat = dot(col, vec3(0.299, 0.587, 0.114)) / max(dot(base, vec3(0.299, 0.587, 0.114)), 0.05);
		c = night_glow.rgb * mix(1.0, clamp(pat, 0.6, 1.15), 0.5) * night_glow.a;
	}
	if (debug_view == 1) {
		c = vec3(sh);
	} else if (debug_view == 2) {
		c = vec3(ao);
	}
	// (emitted, not lit: no engine light reaches it - and unlike unshaded it still writes the
	// normals the pixel stage's edges read)
	// (foam where a face meets the water: the pixel stage draws it - n64_video_pixel - a
	// one-pixel line on the water, following the edge)
	if (n64_fog_sea.z > 0.0 && wp.x > n64_fog_sea_rect.x && wp.x < n64_fog_sea_rect.z && wp.z > n64_fog_sea_rect.y && wp.z < n64_fog_sea_rect.w) {
		// in a fog sea's reach: the faces go into the milk in dithered steps - wisping up from
		// its top, solid through it, paling up into its ceiling from under it
		float yy = floor(wp.y / texel) * texel;
		float fz = yy > n64_fog_sea.x ? 1.0 - clamp((yy - n64_fog_sea.x) / n64_fog_sea.z, 0.0, 1.0)
			: (yy > n64_fog_sea.y ? 1.0 : 1.0 - clamp((n64_fog_sea.y - yy) / max(n64_fog_sea.w, 0.01), 0.0, 1.0));
		fz = floor(fz * fz * 4.0 + bayer(tx)) / 4.0;
		c = mix(c, n64_fog_sea_color.rgb * (0.85 + 0.15 * max(wn.y, 0.0)), fz * 0.92);
		lamp_albedo *= 1.0 - fz;
	}
	ALBEDO = engine_lamps && !night_lit && debug_view == 0 ? lamp_albedo : vec3(0.0);
	EMISSION = c;
#if defined(PX_LEAVES) && defined(M3D3_COVERAGE) && CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	N64_TAG(N64_TRI, 1.0, hazed > HAZE_EDGELESS ? 54.0 : 59.0);  // (LEAF_CODE in the pixel stage: one crown; HAZE_CODE far off)
#else
#if defined(M3D3_COVERAGE) && CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	if (hazed > HAZE_EDGELESS) {
		// (deep in the haze: HAZE_CODE - no outlines or creases of its own, as distance in a
		// painting; what stands in front still outlines against it)
		N64_TAG(N64_TRI, 1.0, 54.0);
	} else if (night_lit) {
		N64_TAG(N64_TRI, 1.0, 55.0);  // (FX_CODE: a lit window keeps its glow)
	} else if (edgeless) {
		N64_TAG(N64_TRI, 1.0, 56.0);  // (no edges: GRASS_CODE in the pixel stage)
	} else {
#ifdef PX_OBJECT
		N64_TAG(N64_TRI, 1.0, 126.0);  // (keep_colour: a static object - no palette, an object's outline)
#else
		N64_COVERAGE_BRUSH(brush_id);
#endif
	}
#else
	N64_COVERAGE_BRUSH(brush_id);
#endif
#endif
}


// The engine's lights - the lamps (engine_lamps): each the lamps[] loop's term. Our falloff
// (1 - d/r)^2 from the engine's attenuation: decay 0 gives (1 - (d/r)^4)^2, so d/r comes back
// out of it. The sun and sky are the fragment's own (directional lights skipped).
void light() {
	if (engine_lamps && !LIGHT_IS_DIRECTIONAL) {
		float x = pow(max(1.0 - sqrt(max(ATTENUATION, 0.0)), 0.0), 0.25);
		float fall = (1.0 - x) * (1.0 - x);
		vec3 lc = LIGHT_COLOR / PI;  // (LIGHT_COLOR comes times pi)
		if (lamp_wall > 0.5) {
			// upright faces (a post, a wall, a stall's side) lit EXACTLY as characters are
			// (n64_actor's street-lamp term): by how far inside the lamp's pool they stand -
			// ~2 m round it - a base warmth and more on faces turned to it, in the same steps,
			// so a post and the figure beside it take the same light. (x: the distance over the
			// light's range; the lamps' range is LAMP_RANGE)
			vec3 lw = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
			float dist = x * LAMP_RANGE;
			float hd = dist * length(lw.xz);
			float poolk = 1.0 - smoothstep(0.6, 2.0, hd);
			if (poolk > 0.0 && lw.y * dist > -0.2) {
				// (the SAME terms as n64_actor's street-lamp light - change both together: side-on
				// direction counts most, faces looking straight at the lamp catch a hot highlight)
				vec3 nw = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
				float fd = dot(nw, normalize(vec3(lw.x, lw.y * 0.35, lw.z)));
				float lt = fd > 0.5 ? 1.0 : (fd > 0.15 ? 0.55 : 0.1);
				float hot = fd > 0.8 ? 0.7 : 0.0;
				// (right under the head - a post, a figure beneath it - the light scatters onto
				// every side: near full)
				float under = 1.0 - smoothstep(0.5, 0.9, hd);
				lt = max(lt, under);
				hot = max(hot, 0.5 * under);
				DIFFUSE_LIGHT += lc * poolk * (lt + hot) * 1.6 * lamp_gain_k;
			}
		} else {
			float facing = clamp(dot(NORMAL, LIGHT) * 0.75 + 0.25, 0.0, 1.0);
			DIFFUSE_LIGHT += lamp_fade_tint(lc, fall) * fall * facing * lamp_gain_k;
		}
	}
}
