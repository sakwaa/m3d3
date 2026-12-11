extends Node
## Renders the 3D scene at about the same number of lines on every screen (project setting
## n64/render/target_lines: 900 matches MSAA 2x at 0.5 on a Retina MacBook; 540 is softer,
## 360 close to the N64's own), stretched to the window with bilinear filtering: the
## soft, low-resolution N64 picture looks the same on a laptop, a Retina display or a 4K TV
## instead of depending on the window's pixel count. The HUD stays at full resolution.
## Re-applied whenever the window changes size.
## Edge-aware upscale (project setting n64/render/edge_upscale, default off): instead of the
## bilinear stretch, the picture is enlarged by N64VideoOut's edge-aware upscale (texels as
## blocks, polygon silhouettes redrawn where the coverage says they run) and shown on a
## full-window layer under every other canvas layer. Off, or without the video output: bilinear.
## Also puts the N64 video output (N64VideoOut, settings in VIDEO_OUT) on whichever camera is
## current (player, cutscenes), unless that camera has a compositor of its own.

const SETTING := "n64/render/target_lines"
const DEFAULT_LINES := 720
const UPSCALE_SETTING := "n64/render/edge_upscale"
## Round the render to a whole number of window pixels per line (target_lines the nearest).
const INTEGER_SETTING := "n64/render/integer_scale"
## The video output preset (n64/render/video_out; the pixel-art branch: video_out_pixel.tres).
var VIDEO_OUT: String = ProjectSettings.get_setting("n64/render/video_out", "res://game/video_out.tres")

var _compositor: Compositor
var _screen_tween: Tween
var _scene_mix := {}  # ScreenLook -> weight: the place's (Zone sets it each frame)
var _forced_look: ScreenLook  # a cutscene's
var _forced := false
var _look_mix := {}  # ScreenLook -> weight shown now (eases towards the target)
var _override_secs := -1.0  # a force / release's own blend time, while it runs
var _override_left := 0.0
## The HUD through the N64 video output (video_hud()): drawn at the 3D render's size into the
## framebuffer, so it's dithered and VI-softened with the picture, as on the N64. Off (or
## with the video output off) layers draw normally, sharp at full resolution.
## Light shafts over the picture (pixel art's screen layer): strength, angle, time, dust -
## set each frame by a pixel-art room (PixelRoom), 0 strength off.
## Underground (PixelRoomView._update_cut): how far the room over the cut has dissolved (0..1).
static var under_amount := 0.0
## A rain splash: the wet surface under it times this (pixel rooms: pixel_surface) -
## splash_ground_lift at the player's level, rising to splash_lift from splash_rise.x to
## splash_rise.y metres above it (rooftops: brighter, the ground subtler).
static var splash_lift := 1.8
static var splash_ground_lift := 1.4
static var splash_rise := Vector2(1.5, 4.0)
## The player's feet height (PixelRoomView, each frame): where splash heights count from.
static var splash_floor := 0.0
var screen_shafts := Vector4.ZERO
## Rain over the picture (amount, slant, time): set by a pixel-art room from the weather.
var screen_rain := Vector4.ZERO
## The lit lamps the rain passes (world xyz, w reach; up to 8) and how far they're on - set by
## the pixel room (PixelRoomView): drops near one catch its light.
var rain_lamps := PackedVector4Array()
var rain_lamp_on := 0.0
var hud_through_video := true:
	set(v):
		hud_through_video = v
		_route_hud()
var _hud_vp: SubViewport
var _up_layer: CanvasLayer
var _up_rect: TextureRect
var _up_tex: Texture2DRD
var _up_info: Texture2DRD
var _up_mat: ShaderMaterial
var _hud_layers: Array[CanvasLayer] = []
var _up_bars: ColorRect
## Pixel art: window pixels per pixel-art pixel (a whole number; 0 = not letterboxed). The
## picture is exactly target_lines pixel-art lines on every screen: the largest whole multiple
## that fits, centred, black bars round it (a 1834-line window: 5 x 360 = 1800, 17 each side).
var _art_factor := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # (the pause backdrop follows the pause)
	# Last in the frame: the screen layer takes this frame's picture slide (the pixel-art
	# camera sets it in its _process) - a frame late, the picture jumped back and forth a
	# pixel every time the snapped camera stepped.
	process_priority = 1000
	_check_smooth()
	# (characters in a pixel room's underground: how far underground, and the nearest lamps -
	# PixelRoomView._update_actor_light)
	if not ProjectSettings.has_setting("shader_globals/n64_actor_under"):
		RenderingServer.global_shader_parameter_add(&"n64_actor_under", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	for i in 4:
		for nm in ["n64_actor_lamp%d" % i, "n64_actor_lamp_col%d" % i]:
			if not ProjectSettings.has_setting("shader_globals/" + nm):
				RenderingServer.global_shader_parameter_add(StringName(nm), RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4.ZERO)
	# (ScreenDistortion's global, in case project.godot lost it: listing the globals is
	# editor-only, so check the setting)
	if not ProjectSettings.has_setting("shader_globals/n64_distort"):
		RenderingServer.global_shader_parameter_add(&"n64_distort", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(1, 0, 0, 1))
	var effect := load(VIDEO_OUT) as CompositorEffect if ResourceLoader.exists(VIDEO_OUT) else null
	if effect:
		_compositor = Compositor.new()
		_compositor.compositor_effects = [effect]
	get_window().size_changed.connect(_apply)
	_apply()


## Majora's Mask style screen filters, blended over `seconds`: `grade` towards grey x `tint`
## (white = grey, warm = sepia), `echo` the share of last frame kept (its cutscene blur, ~0.7).
## Back to normal: screen_to(0, Color.WHITE, 0, seconds), or screen_clear().
func screen_to(grade: float, tint: Color, echo: float, seconds: float) -> void:
	var e := video_out()
	if e == null:
		return
	if _screen_tween:
		_screen_tween.kill()
	if seconds <= 0.0:
		e.set(&"grade", grade)
		e.set(&"grade_tint", tint)
		e.set(&"echo", echo)
		return
	_screen_tween = create_tween().set_parallel()
	_screen_tween.tween_property(e, ^"grade", grade, seconds)
	_screen_tween.tween_property(e, ^"grade_tint", tint, seconds)
	_screen_tween.tween_property(e, ^"echo", echo, seconds)


func screen_clear(seconds := 0.5) -> void:
	screen_to(0.0, Color.WHITE, 0.0, seconds)


var _frame_tween: Tween


## A framebuffer transition (OoT / MM): the picture now is copied, then carried away by
## `warp` (N64VideoOut.Warp: 0 crossfade, 1 spin-zoom, 2 ripple) over `seconds` while the
## new view shows through. Call it, then change the scene / camera.
func transition(warp: int, seconds := 1.0) -> void:
	var e := video_out()
	if e == null:
		return
	if _frame_tween:
		_frame_tween.kill()
	e.call(&"take_snapshot")
	e.set(&"snapshot_soften", 0)
	e.set(&"snapshot_dim", 0.0)
	e.set(&"snapshot_warp", warp)
	e.set(&"snapshot_warp_amount", 0.0)
	e.set(&"snapshot_show", 1.0)
	_frame_tween = create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_frame_tween.tween_property(e, ^"snapshot_warp_amount", 1.0, seconds)
	_frame_tween.tween_property(e, ^"snapshot_show", 0.0, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


## Warps between places (ZoneManager.travel's `warp`): hold_snapshot() freezes the picture
## now (the old place stays on screen while the next loads); release_snapshot() carries it
## away (`warp`: N64VideoOut.Warp) over `seconds`, the new place showing through.
func hold_snapshot() -> void:
	var e := video_out()
	if e == null:
		return
	if _frame_tween:
		_frame_tween.kill()
	e.set(&"snapshot_soften", 0)
	e.set(&"snapshot_dim", 0.0)
	e.set(&"snapshot_warp", 0)
	e.set(&"snapshot_warp_amount", 0.0)
	e.call(&"take_snapshot")
	e.set(&"snapshot_show", 1.0)


func release_snapshot(warp: int, seconds := 1.0) -> void:
	var e := video_out()
	if e == null:
		return
	if _frame_tween:
		_frame_tween.kill()
	e.set(&"snapshot_warp", warp)
	_frame_tween = create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_frame_tween.tween_property(e, ^"snapshot_warp_amount", 1.0, seconds)
	_frame_tween.tween_property(e, ^"snapshot_show", 0.0, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


## Holds a softened, dimmed copy of the picture (OoT's pause background) while `on`; the
## live 3D picture is hidden behind it (pause the game tree while held).
func freeze_frame(on: bool, soften := 4, dim := 0.35, seconds := 0.2) -> void:
	var e := video_out()
	if e == null:
		return
	if _frame_tween:
		_frame_tween.kill()
	if on:
		e.set(&"snapshot_soften", soften)
		e.set(&"snapshot_dim", dim)
		e.set(&"snapshot_warp", 0)
		e.call(&"take_snapshot")
	_frame_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_frame_tween.tween_property(e, ^"snapshot_show", 1.0 if on else 0.0, seconds)


## The place's screen looks (Zone, every frame): {ScreenLook: weight} (weights sum to at
## most 1; less = the plain picture shows through). Changes ease in over each look's
## blend_time, so time-of-day keys, weather changes and walking between rooms crossfade.
func set_scene_mix(mix: Dictionary) -> void:
	_scene_mix = mix


func set_scene_look(look: ScreenLook) -> void:
	set_scene_mix({look: 1.0} if look else {})


## A cutscene's look, over the place's until release_look().
func force_look(look: ScreenLook, seconds := -1.0) -> void:
	_forced = true
	_forced_look = look
	_override(seconds if seconds >= 0.0 else (look.blend_time if look else 1.0))


func release_look(seconds := -1.0) -> void:
	if not _forced:
		return
	_forced = false
	_forced_look = null
	_override(seconds if seconds >= 0.0 else 1.0)


func _override(seconds: float) -> void:
	_override_secs = seconds
	_override_left = seconds


func _ease_looks(delta: float) -> void:
	var target := ({_forced_look: 1.0} if _forced_look else {}) if _forced else _scene_mix
	var keys := {}
	for k in target:
		keys[k] = true
	for k in _look_mix:
		keys[k] = true
	if _override_left > 0.0:
		_override_left -= delta
	for look: ScreenLook in keys:
		if look == null:
			continue
		var secs := _override_secs if _override_left > 0.0 else look.blend_time
		var step := delta / maxf(secs, 0.001)
		var w := move_toward(float(_look_mix.get(look, 0.0)), float(target.get(look, 0.0)), step)
		if w <= 0.0005 and not target.has(look):
			_look_mix.erase(look)
		else:
			_look_mix[look] = w
	var e := video_out()
	if e:
		var entries := []
		for look: ScreenLook in _look_mix:
			entries.append([look, _look_mix[look] * look.strength])
		entries.sort_custom(func(a, b): return a[1] > b[1])
		e.call(&"set_looks", entries.slice(0, 4))


## The N64VideoOut on the cameras (null without one).
func video_out() -> CompositorEffect:
	return _compositor.compositor_effects[0] if _compositor and not _compositor.compositor_effects.is_empty() else null


## Debug (F1 in the debug HUD): steps off -> greyscale -> 3 value groups -> 5 -> off, to
## judge how a place reads by light and dark.
var _value_mode := 0


func toggle_value_view() -> void:
	var e := video_out()
	if e == null:
		return
	_value_mode = (_value_mode + 1) % 4
	var steps: int = [0, 0, 3, 5][_value_mode]
	screen_to(1.0 if _value_mode > 0 else 0.0, Color.WHITE, float(e.get(&"echo")), 0.0)
	e.set(&"value_steps", steps)
	print("[RenderScale] value view ", ["off", "greyscale", "3 value groups", "5 value groups"][_value_mode])


## Debug (F12 in the debug HUD): the video output on / off, to compare in game.
func toggle_video_out() -> void:
	if _compositor == null:
		return
	for e: CompositorEffect in _compositor.compositor_effects:
		e.enabled = not e.enabled
		print("[RenderScale] N64 video output ", "on" if e.enabled else "off")
	_route_hud()


## Draws `layer` (the game HUD: meters, target marks, dialogue) through the N64 video output.
## Debug overlays and full-screen fades stay out (sharp, on top).
func video_hud(layer: CanvasLayer) -> void:
	for i in range(_hud_layers.size() - 1, -1, -1):
		if not is_instance_valid(_hud_layers[i]):
			_hud_layers.remove_at(i)
	if not layer in _hud_layers:
		_hud_layers.append(layer)
	_route_hud()


func _route_hud() -> void:
	var e := video_out()
	# (not with the pixel-art stage: its screen layer reads one render pixel per block and
	# slides the picture by the camera's sub-pixel remainder - the HUD lost half its pixels and
	# wobbled as the camera glided; it draws sharp over the picture instead)
	var on := hud_through_video and e != null and e.enabled and e.get(&"pixel_art") == null
	if on and _hud_vp == null:
		_hud_vp = SubViewport.new()
		_hud_vp.name = "VideoHud"
		_hud_vp.transparent_bg = true
		_hud_vp.disable_3d = true
		_hud_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_hud_vp.size_2d_override_stretch = true
		# Pixel-exact 2D like the RDP's copy mode (HUD sprites blitted, never filtered).
		_hud_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		add_child(_hud_vp)
		_size_hud()
	var target: Viewport = _hud_vp if on else null
	for l in _hud_layers:
		if is_instance_valid(l) and l.custom_viewport != target:
			# Set out of the tree: changing it on a layer inside the tree trips an engine error
			# (it disconnects a parent signal it never connected).
			var parent := l.get_parent()
			var at := l.get_index()
			if parent:
				parent.remove_child(l)
			l.custom_viewport = target
			if parent:
				parent.add_child(l)
				parent.move_child(l, at)
	if e:
		e.set(&"hud_texture", _hud_vp.get_texture().get_rid() if on else RID())


## The HUD viewport: the 3D render's pixel size, laid out in the window's canvas size.
func _size_hud() -> void:
	if _hud_vp == null:
		return
	var vp := get_viewport()
	var px := Vector2(get_window().size) * vp.scaling_3d_scale
	_hud_vp.size = Vector2i(maxi(int(px.x), 1), maxi(int(px.y), 1))
	_hud_vp.size_2d_override = Vector2i(vp.get_visible_rect().size)


## While the game is paused (get_tree().paused), the picture is held as OoT's pause
## background: softened and dimmed (freeze_frame). Off: plain pause.
var pause_backdrop := true
var _was_paused := false


func _process(delta: float) -> void:
	var paused := get_tree().paused
	if paused != _was_paused and pause_backdrop:
		_was_paused = paused
		freeze_frame(paused)
	_ease_looks(delta)
	_show_upscale()
	_player_outline()
	if not paused:
		var vs := get_viewport().get_visible_rect().size
		ScreenDistortion.update(delta, vs.x / maxf(vs.y, 1.0))
	var cam := get_viewport().get_camera_3d()
	if cam and cam.compositor == null and _compositor:
		cam.compositor = _compositor


func _apply() -> void:
	var vp := get_viewport()
	# Pixel art: its own MSAA (n64/pixel_art/msaa: 0 off, 1 2x, 2 4x; -1 the project's - the
	# default, except with screen lines: off). Off, the stage takes each pixel's surface from
	# its one sample (the coverage pass's single-sample resolve): at 720 lines with screen
	# lines 1.30% of the picture changed per frame on a pan against 1.73% with 4x, and 14.7 ms
	# a frame against 15.75. Without screen lines the stage's own outlines need the coverage
	# (off, most went). (A run's MSAA= override sets the viewport's meta msaa_forced.)
	if PixelArt.active() and not vp.has_meta(&"msaa_forced"):
		var lines_on := bool(ProjectSettings.get_setting("n64/pixel_art/screen_lines", false))
		var m := int(ProjectSettings.get_setting("n64/pixel_art/msaa", 0 if lines_on else -1))
		if m >= 0:
			vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(m, 0, 2)]
	# Apple GPUs (Metal): MSAA 8x isn't real there (4x samples) and Godot's resolved depth
	# breaks at 8x - depth-reading effects (the passages' darkness) cover their surroundings.
	# 4x gives the same coverage AA.
	if vp.msaa_3d == Viewport.MSAA_8X and RenderingServer.get_video_adapter_vendor().contains("Apple"):
		vp.msaa_3d = Viewport.MSAA_4X
		push_warning("RenderScale: MSAA 8x isn't supported on this GPU; using 4x.")
	var lines := float(ProjectSettings.get_setting(SETTING, DEFAULT_LINES)) * float(pixel_resolve())
	var height := float(get_window().size.y)
	if lines <= 0.0 or height <= 0.0:
		vp.scaling_3d_scale = 1.0
		return
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	if bool(ProjectSettings.get_setting(INTEGER_SETTING, false)):
		# A whole number of window pixels per rendered line (the nearest to the target): a
		# fractional stretch spreads lines unevenly, and they crawl as the camera moves.
		# With the pixel-art stage, the whole number is window pixels per *pixel-art* pixel
		# (resolve render pixels across): rounding the render lines instead (1834 / 540 -> 3,
		# so 6 per pixel) drew 305 lines for a target of 270.
		var resolve := float(pixel_resolve())
		if resolve > 1.0:
			# (exactly lines render rows: + a quarter so the engine's rounding can't drop one)
			_art_factor = maxf(floorf(height / (lines / resolve)), 1.0)
			vp.scaling_3d_scale = clampf((roundf(lines / resolve) * resolve + 0.25) / height, 0.1, 1.0)
		else:
			_art_factor = 0.0
			var factor := maxf(roundf(height / (lines / resolve)), 1.0)
			vp.scaling_3d_scale = clampf(resolve / factor, 0.1, 1.0)
	else:
		_art_factor = 0.0
		vp.scaling_3d_scale = clampf(lines / height, 0.1, 1.0)
	_size_hud()


## The screen layer's picture: the whole window, or (pixel art, letterboxed) the render at a
## whole number of window pixels per pixel-art pixel, centred, the bars black.
func _place_picture(screen: bool, f: float) -> void:
	var boxed := screen and _art_factor > 0.0
	_up_bars.visible = boxed
	if not boxed:
		if _up_rect.size != get_viewport().get_visible_rect().size or _up_rect.position != Vector2.ZERO:
			_up_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		return
	var win := Vector2(get_window().size)
	var shown := (_up_tex.get_size() * f).round()
	var at := ((win - shown) * 0.5).floor()
	var k := get_viewport().get_visible_rect().size / win  # (window px -> canvas units)
	_up_rect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_up_rect.position = at * k
	_up_rect.size = shown * k


## Window position -> where it shows on screen (identity unless letterboxed): for HUD marks
## placed from Camera3D.unproject_position.
func screen_point(p: Vector2) -> Vector2:
	if _art_factor <= 0.0 or _up_rect == null or not _up_rect.visible:
		return p
	var vs := get_viewport().get_visible_rect().size
	return _up_rect.position + p / vs * _up_rect.size


## Pixel art: the player drawn without the dark outline (n64/pixel_art/outline_player, off by
## default - thin running legs outlined both sides read as doubled lines); lit / dark corner
## lines stay.
func _player_outline() -> void:
	var e := video_out()
	var px = e.get(&"pixel_art") if e else null
	if px == null:
		return
	var p := ZoneManager.player as Actor
	var code := -1
	if p and p.object_id > 0 and not bool(ProjectSettings.get_setting("n64/pixel_art/outline_player", false)):
		code = 64 + p.object_id
	if px.no_outline_code != code:
		px.no_outline_code = code


## The pixel-art stage's coverage-majority resolve factor (render lines per pixel-art line;
## 1 without the stage): target_lines counts pixel-art lines.
func pixel_resolve() -> int:
	var e := video_out()
	var px = e.get(&"pixel_art") if e else null
	return maxi(int(px.resolve), 1) if px else 1


## Shows N64VideoOut's upscaled picture over Godot's bilinear stretch (a full-window layer
## under every other canvas layer: debug overlays and fades stay on top). Hidden whenever the
## video output or the upscale is off, so the plain stretch shows.
func _show_upscale() -> void:
	var e := video_out()
	if e:
		# Render size -> window size exactly (any factor; from the scale in use now).
		var vp := get_viewport()
		var height := float(get_window().size.y)
		var up_on := bool(ProjectSettings.get_setting(UPSCALE_SETTING, false)) and vp.scaling_3d_scale < 0.999
		var rows := maxi(roundi(height * vp.scaling_3d_scale), 1)
		var f := (height / float(rows) if _art_factor <= 0.0 else _art_factor / float(pixel_resolve())) if up_on else 0.0
		if not is_equal_approx(float(e.get(&"edge_upscale")), f):
			e.set(&"edge_upscale", f)
	# On screen (N64VideoOut.upscale_screen): the render-size picture + edge info, enlarged by
	# the layer's shader; otherwise the full-size upscaled picture, copied.
	var screen: bool = e != null and bool(e.get(&"upscale_screen"))
	var rid: RID = (e.get(&"upscale_src_rid") if screen else e.get(&"upscaled_rid")) if e else RID()
	var on := e != null and e.enabled and float(e.get(&"edge_upscale")) > 1.0 and rid.is_valid() \
		and get_viewport().get_camera_3d() != null
	if not on:
		if _up_layer:
			_up_layer.visible = false
		return
	if _up_layer == null:
		_up_layer = CanvasLayer.new()
		_up_layer.name = "EdgeUpscale"
		_up_layer.layer = -128
		_up_bars = ColorRect.new()
		_up_bars.color = Color.BLACK
		_up_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
		_up_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_up_layer.add_child(_up_bars)
		_up_rect = TextureRect.new()
		_up_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_up_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_up_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_up_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_up_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_up_mat = ShaderMaterial.new()
		_up_mat.shader = preload("res://addons/n64_runtime/post/n64_upscale_layer.gdshader")
		_up_rect.material = _up_mat
		_up_tex = Texture2DRD.new()
		_up_info = Texture2DRD.new()
		_up_rect.texture = _up_tex
		_up_mat.set_shader_parameter(&"info_tex", _up_info)
		_up_layer.add_child(_up_rect)
		add_child(_up_layer)
	if _up_tex.texture_rd_rid != rid:
		_up_tex.texture_rd_rid = rid
	_place_picture(screen, float(e.get(&"edge_upscale")))
	if screen:
		var info: RID = e.get(&"upscale_info_rid")
		if _up_info.texture_rd_rid != info:
			_up_info.texture_rd_rid = info
		# (pixel art: the sharp anti-aliased block upscale)
		var px_on: bool = e.get(&"pixel_art") != null and bool(ProjectSettings.get_setting("n64/pixel_art/sharp_filter", true))
		# ("coverage": pixel art with coverage anti-aliasing - blocks inside, silhouettes
		# redrawn where the polygons run, at window resolution; the layer's mode 4)
		var slide_set := String(ProjectSettings.get_setting("n64/pixel_art/slide", "window"))
		var slide_mode := 3 if slide_set == "window" else (4 if slide_set == "coverage" else 2)
		# (n64/pixel_art/crt: the CRT beam upscale - mode 5 - in place of the block slide)
		var crt := e.get(&"pixel_art") != null and bool(ProjectSettings.get_setting("n64/pixel_art/crt", false))
		if crt:
			slide_mode = 5
			_up_mat.set_shader_parameter(&"crt_beam", Vector4(float(ProjectSettings.get_setting("n64/pixel_art/crt_beam_dark", 0.30)),
				float(ProjectSettings.get_setting("n64/pixel_art/crt_beam_bright", 0.52)),
				float(ProjectSettings.get_setting("n64/pixel_art/crt_sharpness", 0.55)),
				float(ProjectSettings.get_setting("n64/pixel_art/crt_brightness", 1.25))))
			_up_mat.set_shader_parameter(&"crt_mask", Vector4(float(ProjectSettings.get_setting("n64/pixel_art/crt_mask", 0.12)),
				float(ProjectSettings.get_setting("n64/pixel_art/crt_curve", 0.0)),
				float(ProjectSettings.get_setting("n64/pixel_art/crt_vignette", 0.18)), 0.0))
		_up_mat.set_shader_parameter(&"mode", slide_mode if px_on or crt else (1 if bool(e.get(&"upscale_edge_live")) else 0))
		_up_mat.set_shader_parameter(&"block", float(pixel_resolve()))
		_up_mat.set_shader_parameter(&"screen_lines", bool(ProjectSettings.get_setting("n64/pixel_art/screen_lines", false)))
		var pxa = e.get(&"pixel_art")
		if pxa:
			_up_mat.set_shader_parameter(&"line_outline", float(pxa.outline))
			_up_mat.set_shader_parameter(&"line_outline_objects", float(pxa.object_outline) if pxa.outline_objects else 0.0)
		_up_mat.set_shader_parameter(&"src_size", Vector2(_up_tex.get_size()))
		_up_mat.set_shader_parameter(&"factor", float(e.get(&"edge_upscale")))
		_up_mat.set_shader_parameter(&"show_edges", bool(e.get(&"upscale_show")))
		_up_mat.set_shader_parameter(&"pixel_offset", e.get(&"pixel_offset"))
		_up_mat.set_shader_parameter(&"held_code", e.get(&"held_code"))
		_up_mat.set_shader_parameter(&"held_offset", e.get(&"held_offset"))
		_up_mat.set_shader_parameter(&"held_rect", _held_rect(float(e.get(&"held_code"))))
		_up_mat.set_shader_parameter(&"under_amount", under_amount)
		_up_mat.set_shader_parameter(&"shafts", screen_shafts)
		var vc := get_viewport().get_camera_3d()
		if vc and vc.projection == Camera3D.PROJECTION_ORTHOGONAL and _up_tex:
			var vm := vc.size / maxf(floor(float(_up_tex.get_size().y) / float(pixel_resolve())), 1.0)
			_up_mat.set_shader_parameter(&"view_px", Vector2(roundf(vc.global_position.dot(vc.global_basis.x) / vm), roundf(vc.global_position.dot(vc.global_basis.y) / vm)))
		_update_rain_pass(px_on)
	else:
		_up_mat.set_shader_parameter(&"mode", -1)
	# (n64/render/phosphor: the CRT phosphor mask over the finished picture - RGB triads at
	# window pixels, glow growing with brightness; the layer's phosphor_mask)
	var ph := bool(ProjectSettings.get_setting("n64/render/phosphor", false))
	_up_mat.set_shader_parameter(&"phosphor", Vector4(
		float(ProjectSettings.get_setting("n64/render/phosphor_strength", 1.0)) if ph else 0.0,
		float(ProjectSettings.get_setting("n64/render/phosphor_triad", 6.0)),
		float(ProjectSettings.get_setting("n64/render/phosphor_slot", 9.0)),
		float(ProjectSettings.get_setting("n64/render/phosphor_brightness", 2.3))))
	_up_mat.set_shader_parameter(&"phosphor_glow", Vector2(
		float(ProjectSettings.get_setting("n64/render/phosphor_growth", 0.6)),
		float(ProjectSettings.get_setting("n64/render/phosphor_halo", 0.12))))
	_up_layer.visible = true


## Where on the screen layer (UV) the held object - the player - can show: its box (with room
## for what it holds or swings) projected through the camera, padded by a few art pixels. The
## layer's held branch (several block_code loops a window pixel) runs only inside it: run
## everywhere it was ~2 ms a frame at 3024 x 1834. Whole layer when unsure.
func _held_rect(code: float) -> Vector4:
	var all := Vector4(0.0, 0.0, 1.0, 1.0)
	var zm := get_tree().root.get_node_or_null(^"ZoneManager")
	var pl: Node3D = zm.get(&"player") if zm and code >= 0.0 else null
	var cam := get_viewport().get_camera_3d()
	if pl == null or cam == null or _up_rect == null or _up_rect.size.x <= 0.0:
		return all
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var c := pl.global_position
	for x in [-1.6, 1.6]:
		for y in [-0.3, 3.0]:
			for z in [-1.6, 1.6]:
				var w := c + Vector3(x, y, z)
				if cam.is_position_behind(w):
					return all
				var sp := cam.unproject_position(w)
				lo = lo.min(sp)
				hi = hi.max(sp)
	var vs := get_viewport().get_visible_rect().size
	var r := _up_rect.get_global_rect()
	var pad := Vector2(4.0, 4.0) * float(pixel_resolve()) * (vs.y / maxf(r.size.y, 1.0))
	lo = (lo - pad) * (r.size / vs)
	hi = (hi + pad) * (r.size / vs)
	return Vector4((lo.x) / r.size.x, (lo.y) / r.size.y, (hi.x) / r.size.x, (hi.y) / r.size.y)


## The player's smooth motion settings (SmoothSettings): a loud error at start if they drifted.
func _check_smooth() -> void:
	for p in SmoothSettings.problems():
		push_error("Player will vibrate / double: " + p + " - see game/smooth_settings.gd")


# --- The pixel-art rain's pass ----------------------------------------------------------------

## Worked out once per art pixel (n64_rain_pass.gdshader) in a SubViewport the size of the
## pixel-art picture, only while it rains; the screen layer reads one texel per window pixel.
## (In the screen layer itself the 16-sheet loop ran per window pixel: ~1.2 ms a frame.)
var _rain_vp: SubViewport
var _rain_mat: ShaderMaterial
var _rain_prev_cam := Vector3.ZERO
var _rain_prev_ok := false
## (JITTER_NO_REPROJECT=1: the last frame's reads left unaligned - the jitter check's control run)
var _no_reproject := OS.get_environment("JITTER_NO_REPROJECT") != ""


func _update_rain_pass(px_on: bool) -> void:
	var rc := get_viewport().get_camera_3d()
	# (and at night for the lamps' glow, rain or not)
	var on := px_on and (screen_rain.x > 0.0 or (rain_lamp_on > 0.0 and not rain_lamps.is_empty())) and rc != null and rc.projection == Camera3D.PROJECTION_ORTHOGONAL and _up_tex != null
	_up_mat.set_shader_parameter(&"rain_streaks", on)
	if not on:
		_rain_prev_ok = false
		if _rain_vp:
			_rain_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var blk := float(pixel_resolve())
	var art := Vector2i((Vector2(_up_tex.get_size()) / blk).floor()).max(Vector2i.ONE)
	if _rain_vp == null:
		_rain_vp = SubViewport.new()
		_rain_vp.name = "RainPass"
		_rain_vp.disable_3d = true
		_rain_vp.transparent_bg = false
		var r := ColorRect.new()
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		_rain_mat = ShaderMaterial.new()
		_rain_mat.shader = preload("res://addons/n64_runtime/post/n64_rain_pass.gdshader")
		r.material = _rain_mat
		_rain_vp.add_child(r)
		add_child(_rain_vp)
		_up_mat.set_shader_parameter(&"rain_tex", _rain_vp.get_texture())
	if _rain_vp.size != art:
		_rain_vp.size = art
	_rain_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# (the projection the depth was RENDERED with - reversed Z, 0..1: the camera's own is GL-style
	# and turned the depth into wrong distances - where rain stopped, what hid the glow)
	var pj := Projection.create_depth_correction(false) * rc.get_camera_projection()
	var b := rc.global_basis
	_rain_mat.set_shader_parameter(&"info_tex", _up_info)
	_rain_mat.set_shader_parameter(&"pic_tex", _up_tex)
	_rain_mat.set_shader_parameter(&"held_code", float(e_held_code()))
	_rain_mat.set_shader_parameter(&"block", blk)
	_rain_mat.set_shader_parameter(&"under_amount", under_amount)
	_rain_mat.set_shader_parameter(&"rain", screen_rain)
	var rl := rain_lamps.duplicate()
	rl.resize(24)
	_rain_mat.set_shader_parameter(&"rain_lamps", rl)
	_rain_mat.set_shader_parameter(&"rain_lamp_on", rain_lamp_on)
	_rain_mat.set_shader_parameter(&"rain_cam", Vector4(rc.global_position.x, rc.global_position.y, rc.global_position.z, rc.size / float(art.y)))
	_rain_mat.set_shader_parameter(&"rain_right", b.x)
	_rain_mat.set_shader_parameter(&"rain_up", b.y)
	_rain_mat.set_shader_parameter(&"rain_fwd", -b.z)
	_rain_mat.set_shader_parameter(&"rain_proj", Vector2(pj.z.z, pj.w.z))
	# (the camera's step since last frame, for the last frame's picture and depth the pass reads)
	var m := rc.size / float(art.y)
	var step := rc.global_position - _rain_prev_cam
	var ps := Vector3(roundf(step.dot(b.x) / m), roundf(step.dot(b.y) / m), step.dot(-b.z))
	if not _rain_prev_ok or absf(ps.x) > 64.0 or absf(ps.y) > 64.0 or _no_reproject:
		ps = Vector3.ZERO  # (a cut, a warp, the first frame: nothing to line up)
	_rain_prev_cam = rc.global_position
	_rain_prev_ok = true
	_rain_mat.set_shader_parameter(&"prev_step", ps)
	_send_drips(rc)


## The roof drips (RainDrip edges) nearest the middle of the view, for the rain pass.
var _drip_a := PackedVector4Array()
var _drip_b := PackedVector4Array()


## The held player's coverage code (N64VideoOut.held_code, -1 none).
func e_held_code() -> float:
	var vo = video_out()
	return float(vo.get(&"held_code")) if vo and vo.get(&"held_code") != null else -1.0


func _send_drips(rc: Camera3D) -> void:
	var mid := rc.global_position
	var fwd := -rc.global_basis.z
	var reach := rc.size * 1.2
	var found: Array = []
	for mi: Node in get_tree().get_nodes_in_group(RainDrip.SETS):
		if not (mi as Node3D).is_visible_in_tree():
			continue
		var segs: PackedVector4Array = mi.get_meta(&"drip_segments", PackedVector4Array())
		for i in range(0, segs.size() - 1, 2):
			var c := (Vector3(segs[i].x, segs[i].y, segs[i].z) + Vector3(segs[i + 1].x, segs[i + 1].y, segs[i + 1].z)) * 0.5
			var off := c - mid
			off -= fwd * off.dot(fwd)  # (across the view: how far from its middle on screen)
			var dd := off.length()
			if dd < reach:
				found.append([dd, segs[i], segs[i + 1]])
	found.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	_drip_a.resize(32)
	_drip_b.resize(32)
	var n := mini(found.size(), 32)
	for i in n:
		_drip_a[i] = found[i][1]
		_drip_b[i] = found[i][2]
	_rain_mat.set_shader_parameter(&"drip_a", _drip_a)
	_rain_mat.set_shader_parameter(&"drip_b", _drip_b)
	_rain_mat.set_shader_parameter(&"drip_n", n)
