class_name ItemTargetMarks
extends Control
## ItemTargeting's arrows: one over every target inside the dome (its Targetable colour),
## pointing down at it; the selected one bigger, solid and bobbing, the rest small and faint.

const SIZE := 9.0
const SELECTED_SIZE := 15.0
## Above the target's focus (metres) and the selected arrow's bob (pixels, cycles per second).
const LIFT := 0.55
const BOB := 4.0
const BOB_RATE := 2.2

var targeting: ItemTargeting
var _t := 0.0


func _init(p_targeting: ItemTargeting = null) -> void:
	targeting = p_targeting
	name = "ItemTargetMarks"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	_t += delta / maxf(Engine.time_scale, 0.001)  # (real time: the bob doesn't slow)
	queue_redraw()


func _draw() -> void:
	if targeting == null or not targeting.active:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var k := 1.0
	for t in targeting.targets:
		if not is_instance_valid(t):
			continue
		var at := t.global_position + Vector3.UP * LIFT
		if cam.is_position_behind(at):
			continue
		var p := RenderScale.screen_point(cam.unproject_position(at))
		var sel := t == targeting.selected
		var s := (SELECTED_SIZE if sel else SIZE) * k
		if sel:
			p.y -= (0.5 + 0.5 * sin(_t * TAU * BOB_RATE)) * BOB * k
		var c := t.color()
		c.a = 1.0 if sel else 0.55
		var pts := PackedVector2Array([p + Vector2(-s, -s * 1.4), p + Vector2(s, -s * 1.4), p])
		draw_colored_polygon(pts, c)
		var edge := Color(0.05, 0.05, 0.08, c.a)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), edge, 1.5 * k if sel else 1.0 * k, true)
