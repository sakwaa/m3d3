@tool
class_name PixelArt
extends Resource
## N64VideoOut's 3D pixel-art stage (n64_video_pixel.glsl), on the coverage tags (patched
## Godot + MSAA): every pixel knows its front surface - an object by ID, level geometry by
## facing axis (view space) and brush - and its depth, so edges come from geometry, not from
## colour guesses:
##  - Outline: a pixel whose neighbour lies well behind it (a silhouette against what's
##    further away, or another object) is darkened - the near side's rim, one pixel.
##  - Highlight: a face looking up (in view: tops, ledges) right above a face turned towards
##    the camera at the same depth - a convex lip - is brightened, one pixel (the light
##    catching wall tops, steps, stones).
##  - Bands: lightness quantised into a few tones (OKLab L), chroma kept; the darker tones
##    turned towards shadow_tint (cool, purple shadows) and saturation lifted.
## Rendered at low resolution, shown as nearest blocks (RenderScale: edge_upscale +
## upscale_mode 0) with an orthographic camera snapped to the pixel grid (CameraDirector).

## Outline darkness (0 off .. 1 black).
@export_range(0.0, 1.0, 0.05) var outline := 0.3
## How far behind (metres) a neighbour must be for an outline.
@export_range(0.05, 5.0, 0.05, "suffix:m") var outline_depth := 0.6
## Outline width in pixels: the silhouette line grown into the nearer surface (1: one pixel;
## wider reads better when the picture is near the window's own resolution).
@export_range(1, 4) var outline_width := 1
## An object code drawn with no outline (64 + an actor's object_id; -1: none) - its lit and dark
## corner lines stay. Set at run time (RenderScale: the player, n64/pixel_art/outline_player).
var no_outline_code := -1
## Outline between different objects (trees, actors) even at small depth steps.
@export var outline_objects := true
## Objects' inner lines - lit-edge highlights, creases, bevels - over the room's (1 the same,
## 0 none: characters drawn as flat colour blocks inside their outline).
@export_range(0.0, 1.0, 0.05) var object_detail := 1.0
## Outline strength on objects (actors, props): stronger than the room's own outline, so a
## character reads against any ground.
@export_range(0.0, 1.0, 0.05) var object_outline := 0.55
## Bright line on convex creases (the face turned towards the light; 0 off).
@export_range(0.0, 1.0, 0.05) var highlight := 0.8
## Dark line on concave creases (the less lit face; 0 off).
@export_range(0.0, 1.0, 0.05) var crease := 0.25
## How far apart two faces' normals must be for a crease (1 - cos: 0.13 ~ 30 degrees).
@export_range(0.01, 1.0, 0.01) var crease_threshold := 0.13
## A silhouette line goes on the near surface's pixel only where its RDP coverage holds at
## least this much of the pixel (slivers don't take it: cleaner steps).
@export_range(0.0, 1.0, 0.05) var coverage_own := 0.5
## Direction to the light (world) for which crease gets the bright line.
@export var light_dir := Vector3(-0.45, 0.8, 0.35)
## Light fixed to the view (pixel-art convention: from the top left of the screen, towards
## the viewer) - every turn of the camera lit the same way, two visible sides of a box always
## different tones. Off: light_dir / the sun, in the world.
@export var light_in_view := true
@export var light_view := Vector3(-0.55, 0.65, 0.5)
## Brightness before the tones (OKLab lightness gain; pixel art reads lighter than the N64 look).
@export_range(0.5, 2.0, 0.05) var exposure := 1.2
## Lightness tones (0: off).
@export_range(0, 16) var bands := 7
## 0: hard steps .. 1: unquantised.
@export_range(0.0, 1.0, 0.05) var band_soft := 0.15
## Shadow colour the dark tones turn towards (hue), and how much.
@export var shadow_tint := Color(0.36, 0.32, 0.58)
@export_range(0.0, 1.0, 0.05) var shadow_amount := 0.35
@export_range(0.0, 2.0, 0.05) var saturation := 1.15
## Same-surface smoothing: each pixel-art pixel averaged with its neighbours on the same
## surface (same tag, same depth) out to flatten_radius (0 off; textures keep their detail
## through n64_flat_texture / texture_detail instead).
@export_range(0.0, 1.0, 0.05) var flatten := 0.0
@export_range(1, 8) var flatten_radius := 1
## Coverage-majority resolve: rendered at this many times the pixel-art size, each pixel-art
## pixel the surface holding most of its block by RDP coverage (1: off, render = pixel size).
## RenderScale renders target_lines x this; CameraDirector snaps to the block grid.
@export_range(1, 4) var resolve := 2
## Facet light: each face lit by its depth-rebuilt normal against the sun in facet_steps
## steps (dithered at the step edges), multiplied over the baked light (0 off).
@export_range(0.0, 1.0, 0.05) var facet := 0.85
@export_range(1, 8) var facet_steps := 3
@export_range(0.0, 1.0, 0.05) var facet_ambient := 0.45
## Ordered-dither width (in steps) at tone and facet step boundaries: the RDP's 4 x 4 magic
## square blends one step into the next over a narrow band (0: hard steps).
@export_range(0.0, 1.0, 0.05) var dither := 0.0
## Warm shift of the highlights (as shadow_tint cools the darks), and how much.
@export var highlight_tint := Color(1.0, 0.86, 0.55)
@export_range(0.0, 1.0, 0.05) var highlight_shift := 0.3
## Pattern clean-up: lone pixels unlike their (agreeing) same-surface neighbours take their
## colour - no orphan specks.
@export var cleanup := true
## A limited palette (an image: each pixel one colour, up to 32 used): every final pixel the
## nearest of its colours (OKLab). null: off.
@export var palette: Texture2D
## Tone ramp (AdamCYounis, "Lighting & Shading Basics"): band widths follow a bell - mid
## tones cover most of a form, the darkest and the highlight bands are narrow. 0: even bands,
## 1: the full bell.
@export_range(0.0, 1.0, 0.05) var ramp_bell := 0.7
## Edge bevel: the pixel just inside a silhouette's outline, lighter where that edge faces the
## light (screen space), darker where it faces away (0 off).
@export_range(0.0, 1.0, 0.05) var bevel := 0.5
## Temporal stabiliser: on a surface that hasn't moved (same tag and depth where it was last
## frame), a colour change shows only after holding this many frames - flicker never does,
## real changes a frame or two late (0 off). Moving things redraw at once.
@export_range(0, 6) var stabilise_frames := 2
## Debug: held-back pixels magenta, pixels without history cyan.
@export var show_stabilise := false
## Thin-feature rescue: a thin surface in front (pole, rail, wire) takes its pixel even with
## minority coverage - every shape at least one pixel wide, never broken into gaps.
@export var thin_rescue := true
## Form rules (pixel-art shading): core shadow past the terminator, reflected light on the
## far shadow side, a small highlight on curved forms, selective outlines (the object's own
## darker shade, lighter on lit edges, always darker than what's behind).
@export var form_rules := true
## Debug: outlines red, bright creases yellow, dark creases blue.
@export var show_edges := false

## The sun's direction (to the light, world), set by the sky each frame; zero: light_dir.
static var sun := Vector3.ZERO
## Follow the sky's sun for facets and crease highlights (off: light_dir always - a fixed
## art-direction light, so faces keep their tones as the hours pass).
@export var follow_sun := false
## Time of day as a palette shift (CameraDirector sets it from the world / weather tints): the
## picture is brought back to day brightness before the tones and palette, then tinted by
## the hour's light after them - readable at any hour. Darkest it gets (night).
static var time_tint := Color.WHITE
static var world_tint := Color.WHITE
static var weather_tint := Color.WHITE
## Debug: ignore the hour.
static var no_time_tint := false
## Debug (shadow audits): the baked light as the N64 look shows it - the hour's keys, no steps.
static var audit_unlocked := false


## The lightning flash (0..1, DynamicSky): the hour's darkening lifted towards a cold white.
static var flash := 0.0


static func _tint() -> Color:
	var t := Color.WHITE if no_time_tint else time_tint
	return t.lerp(Color(1.1, 1.12, 1.25), clampf(flash, 0.0, 1.0))


## The pixel-art camera's view height (metres): the current zone's pixel_view_height, else
## the project's n64/pixel_art/view_height.
static func view_height(tree: SceneTree, zone: Node = null) -> float:
	# (n64/pixel_art/view_height_force > 0: every zone at this height - trials of a new framing)
	var force := float(ProjectSettings.get_setting("n64/pixel_art/view_height_force", 0.0))
	if force > 0.0:
		return force
	if zone == null and tree:
		zone = tree.current_scene
	var zh = zone.get(&"pixel_view_height") if zone else null
	if zh != null and float(zh) > 0.0:
		return float(zh)
	return float(ProjectSettings.get_setting("n64/pixel_art/view_height", 20.0))


## A pixel-camera setting with a per-zone override: the current zone's `zone_key` when set
## (>= 0, or `zone_on`'s rule), else the project's n64/pixel_art/`project_key`. The side-on test
## zones turn the camera their own way (Zone: pixel_yaw, pixel_pitch).
static func zone_setting(tree: SceneTree, zone_key: StringName, project_key: String, fallback: float) -> float:
	var zone: Node = tree.current_scene if tree else null
	var zv = zone.get(zone_key) if zone else null
	if zv != null and float(zv) >= 0.0:
		return float(zv)
	return float(ProjectSettings.get_setting("n64/pixel_art/" + project_key, fallback))


## The pixel camera's pitch (degrees): the zone's pixel_pitch (> 0), else n64/pixel_art/pitch.
static func pitch(tree: SceneTree) -> float:
	var zone: Node = tree.current_scene if tree else null
	var zv = zone.get(&"pixel_pitch") if zone else null
	if zv != null and float(zv) > 0.0:
		return float(zv)
	return float(ProjectSettings.get_setting("n64/pixel_art/pitch", 30.0))


## Whether the player can turn the pixel camera here: off when the zone's pixel_turns is, or the
## project's n64/pixel_art/turns (off since 2026-12-03: every zone front-on, the camera held).
static func turns(tree: SceneTree) -> bool:
	var zone: Node = tree.current_scene if tree else null
	var zv = zone.get(&"pixel_turns") if zone else null
	if zv != null and not bool(zv):
		return false
	return bool(ProjectSettings.get_setting("n64/pixel_art/turns", true))


## A game pixel's size (metres) at that view height (n64/render/target_lines rows).
static func pixel_size(tree: SceneTree, zone: Node = null) -> float:
	return view_height(tree, zone) / maxf(float(ProjectSettings.get_setting("n64/render/target_lines", 360)), 1.0)


## A room's grade (PixelRoomView sets it per room): saturation, exposure (negative: the
## stage's own), vignette strength.
static var room_grade := Vector3(-1.0, -1.0, 0.0)
## A room's glow and texture softening (PixelRoomView sets them): bloom, soften.
static var room_fx := Vector2.ZERO


## The pixel-art camera is on (project n64/pixel_art/camera).
static func active() -> bool:
	return bool(ProjectSettings.get_setting("n64/pixel_art/camera", false))
@export_range(0.2, 1.0, 0.05) var night_floor := 0.55


## The shader's uniform block (n64_video_pixel.glsl Px: 8 vec4s). `light_view`: the light's
## direction in view space; `has_depth`: the resolved depth is bound.
func ubo(light_view: Vector3, has_depth: bool, view_up := Vector3.UP) -> PackedFloat32Array:
	var t := shadow_tint.srgb_to_linear()
	return PackedFloat32Array([outline, outline_depth, maxf(object_outline, 0.01) if outline_objects else 0.0, highlight,
		float(bands), band_soft, shadow_amount, saturation if room_grade.x < 0.0 else room_grade.x,
		t.r, t.g, t.b, 1.0 if show_edges else 0.0,
		flatten, float(flatten_radius), exposure if room_grade.y < 0.0 else room_grade.y, float(resolve),
		light_view.x, light_view.y, light_view.z, crease,
		crease_threshold, coverage_own, 1.0 if has_depth else 0.0, dither,
		facet, float(facet_steps), facet_ambient, float(_palette_lab().size()),
		_lin(highlight_tint).r, _lin(highlight_tint).g, _lin(highlight_tint).b, highlight_shift,
		1.0 if cleanup else 0.0, night_floor, view_up.x, view_up.y,
		_lin(_tint()).r, _lin(_tint()).g, _lin(_tint()).b, view_up.z,
		ramp_bell, bevel, 1.0 if thin_rescue else 0.0, 1.0 if form_rules else 0.0,
		object_detail, room_grade.z, room_fx.x, room_fx.y]) + _palette_block()


var _pal_src: Texture2D
var _pal_lab: Array[Vector3] = []


static func _lin(c: Color) -> Color:
	return c.srgb_to_linear()


## The palette's colours in OKLab (cached; up to 32).
func _palette_lab() -> Array[Vector3]:
	if not bool(ProjectSettings.get_setting("n64/pixel_art/use_palette", true)):
		_pal_src = null
		_pal_lab.clear()
		return _pal_lab  # (project n64/pixel_art/use_palette off: no palette mapping)
	if palette != _pal_src:
		_pal_src = palette
		_pal_lab.clear()
		if palette:
			var img := palette.get_image()
			if img:
				if img.is_compressed():
					img.decompress()
				var seen := {}
				for y in img.get_height():
					for x in img.get_width():
						var c := img.get_pixel(x, y)
						if c.a < 0.5 or seen.has(c) or _pal_lab.size() >= 32:
							continue
						seen[c] = true
						_pal_lab.append(oklab(c.srgb_to_linear()))
	return _pal_lab


func _palette_block() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(32 * 4)
	var lab := _palette_lab()
	for i in lab.size():
		out[i * 4] = lab[i].x
		out[i * 4 + 1] = lab[i].y
		out[i * 4 + 2] = lab[i].z
		# (w: a water slot - clearly teal / blue: only water pixels map to it, the rest of the
		# room never picks up teal flecks)
		var ch := Vector2(lab[i].y, lab[i].z).length()
		out[i * 4 + 3] = 1.0 if lab[i].y < -0.02 and lab[i].z < 0.015 and ch >= 0.065 else 0.0
	return out


static func oklab(c: Color) -> Vector3:
	var l := pow(maxf(0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b, 0.0), 1.0 / 3.0)
	var m := pow(maxf(0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b, 0.0), 1.0 / 3.0)
	var s := pow(maxf(0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b, 0.0), 1.0 / 3.0)
	return Vector3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


## The light direction in world space: the sky's sun when it's up, else light_dir.
func light_world() -> Vector3:
	return sun.normalized() if follow_sun and sun.y > 0.05 else light_dir.normalized()
