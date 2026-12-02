@tool
extends Control
## The Map screen's compass (top right of the view): which way the camera looks, the world map's
## north / east / south / west turned as the view turns (N in red). Click: back to the game's
## default view.

signal reset_view

var camera: Camera3D


func _ready() -> void:
	custom_minimum_size = Vector2(104, 104)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Which way the camera looks (the world map's directions). Click: the game's default view."


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		reset_view.emit()
		accept_event()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 4.0
	draw_circle(c, r, Color(0.08, 0.09, 0.1, 0.75))
	draw_arc(c, r, 0.0, TAU, 40, Color(1, 1, 1, 0.35), 1.5, true)
	if camera == null:
		return
	var font := get_theme_default_font()
	var b := camera.global_transform.basis
	# (plan north is -Z; on the dial a ground direction points along the camera's right and its
	# level forward - a flat compass, not foreshortened by the view's tilt)
	var fwd := Vector3(-b.z.x, 0, -b.z.z).normalized()
	for d in [[Vector3(0, 0, -1), "N", Color(1.0, 0.35, 0.3)], [Vector3(1, 0, 0), "E", Color(0.9, 0.9, 0.9)],
			[Vector3(0, 0, 1), "S", Color(0.9, 0.9, 0.9)], [Vector3(-1, 0, 0), "W", Color(0.9, 0.9, 0.9)]]:
		var v: Vector3 = d[0]
		var s := Vector2(v.dot(b.x), -v.dot(fwd)).normalized()
		var tip := c + s * (r - 13.0)
		draw_line(c, c + s * (r - 22.0), Color(d[2], 0.8), 3.0 if d[1] == "N" else 1.5, true)
		draw_string(font, tip - Vector2(5, -5), d[1], HORIZONTAL_ALIGNMENT_CENTER, -1, 14, d[2])
	draw_circle(c, 3.0, Color(1, 1, 1, 0.8))
