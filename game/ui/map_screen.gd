class_name MapScreen
extends Control
## The full map (the `map` action: M / Start): pauses the game and shows the zone's map big, to
## look around and plan a route.
##   pan:     left stick / WASD / drag with the left mouse button
##   turn:    right stick left-right / Z, C / drag with the right mouse button
##   tilt:    right stick up-down (flat overhead .. low oblique)
##   zoom:    LB / RB (guard, target) / mouse wheel / Q, E
##   centre:  A / interact (back on the player)
##   floors:  d-pad up / down (slice the map above a height, for stacked floors)
##   close:   M / Start / B / Esc

static var is_open := false

const ZOOM_MIN := 12.0
const ZOOM_MAX := 400.0

var view: MapView
var _title: Label
var _hint: Label
var _shade: ColorRect
var _drag := 0  # mouse button held
var _slice := INF  # metres above the player kept (INF = no slice)
var _mouse_was := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_shade = ColorRect.new()
	_shade.color = Color(0.07, 0.06, 0.05, 0.86)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	view = MapView.new(3)
	view.follow = false
	view.arrow_scale = 1.0 / 45.0
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.offset_left = 120
	view.offset_right = -120
	view.offset_top = 110
	view.offset_bottom = -90
	add_child(view)
	_title = _label(36, Vector2(120, 40))
	_hint = _label(20, Vector2(120, 0))
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_top = -66
	_hint.offset_bottom = -36
	_hint.text = "Move: pan   Right stick / Z C: turn   LB RB / wheel: zoom   D-pad: floors   A: centre   B: close"
	visible = false


func _label(px: int, pos: Vector2) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override(&"font_size", px)
	l.add_theme_color_override(&"font_color", Color(0.93, 0.87, 0.7))
	l.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override(&"shadow_offset_x", 2)
	l.add_theme_constant_override(&"shadow_offset_y", 2)
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _process(delta: float) -> void:
	if not visible:
		if Input.is_action_just_pressed(&"map") and _can_open():
			open()
		return
	if Input.is_action_just_pressed(&"map") or Input.is_action_just_pressed(&"ui_cancel"):
		close()
		return
	var mv := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var pan := Basis(Vector3.UP, view.yaw) * Vector3(mv.x, 0.0, mv.y)
	view.target += pan * view.span * 0.7 * delta
	var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if absf(rx) > 0.2:
		view.yaw -= rx * 2.0 * delta
	if absf(ry) > 0.2:
		view.pitch = clampf(view.pitch + ry * 50.0 * delta, 30.0, 90.0)
	if Input.is_action_just_pressed(&"camera_rotate_cw"):
		view.yaw -= PI / 4.0
	if Input.is_action_just_pressed(&"camera_rotate_ccw"):
		view.yaw += PI / 4.0
	var z := 0.0
	if Input.is_action_pressed(&"guard") or Input.is_key_pressed(KEY_E):
		z += 1.0
	if Input.is_action_pressed(&"target") or Input.is_key_pressed(KEY_Q):
		z -= 1.0
	view.span = clampf(view.span * exp(z * 1.4 * delta), ZOOM_MIN, ZOOM_MAX)
	if Input.is_action_just_pressed(&"interact"):
		_centre()
	if Input.is_action_just_pressed(&"ui_up") and not Input.is_key_pressed(KEY_UP):
		_slice = INF if _slice == INF else _slice + 3.0
		if _slice > 30.0:
			_slice = INF
	if Input.is_action_just_pressed(&"ui_down") and not Input.is_key_pressed(KEY_DOWN):
		_slice = 3.0 if _slice == INF else maxf(_slice - 3.0, 1.5)
	var player := ZoneManager.player as Node3D
	view.cut_y = (player.global_position.y + _slice) if player and _slice != INF else 100000.0
	var m := ZoneMap.current
	if m:
		var name_: String = ZoneManager.zone.get(&"display_name") if ZoneManager.zone and ZoneManager.zone.get(&"display_name") else m.area.capitalize()
		_title.text = "%s   %d%%%s" % [name_, roundi(m.explored_fraction() * 100.0), "   (floor slice %.0f m)" % _slice if _slice != INF else ""]


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			view.span = clampf(view.span / 1.15, ZOOM_MIN, ZOOM_MAX)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			view.span = clampf(view.span * 1.15, ZOOM_MIN, ZOOM_MAX)
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_drag = mb.button_index if mb.pressed else 0
	elif event is InputEventMouseMotion and _drag != 0:
		var d := (event as InputEventMouseMotion).relative
		if _drag == MOUSE_BUTTON_LEFT:
			var mpp := view.span / maxf(view.size.y, 1.0)
			view.target -= Basis(Vector3.UP, view.yaw) * Vector3(d.x, 0.0, d.y / sin(deg_to_rad(view.pitch))) * mpp
		else:
			view.yaw -= d.x * 0.008
			view.pitch = clampf(view.pitch + d.y * 0.25, 30.0, 90.0)


func _can_open() -> bool:
	return ZoneMap.current != null and ZoneMap.current.mesh != null and not Talk.active \
		and not Cutscenes.is_playing() and not get_tree().paused


func open() -> void:
	visible = true
	is_open = true
	get_tree().paused = true
	view.yaw = 0.0
	var gc := get_viewport().get_camera_3d()
	if gc:
		var f := -gc.global_basis.z
		view.yaw = atan2(-f.x, -f.z)
	view.pitch = 65.0
	view.span = 60.0
	_slice = INF
	_centre()
	_mouse_was = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false
	is_open = false
	_drag = 0
	get_tree().paused = false
	Input.mouse_mode = _mouse_was


func _centre() -> void:
	var player := ZoneManager.player as Node3D
	if player:
		view.target = player.global_position
