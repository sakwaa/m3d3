class_name HealthHud
extends Control
## Aspect's hearts, top left: two health a heart (a claw takes half). Drawn, not textured:
## pixel-chunky little hearts, full / half / empty; the one just lost flashes white. Hidden
## while talking, in cutscenes and on the map screen.

const HEART := 2  # health per heart
const SIZE := 42.0  # px, one heart
const GAP := 10.0
const C_FULL := Color(0.86, 0.18, 0.2)
const C_EMPTY := Color(0.18, 0.1, 0.1, 0.7)
const C_EDGE := Color(0.08, 0.04, 0.04)
## The heart shape on an 7x6 grid (1 = filled).
const SHAPE := [
	"0110110",
	"1111111",
	"1111111",
	"0111110",
	"0011100",
	"0001000",
]

var actor: Actor
var _shown := -1
var _lost_flash := 0.0
var _lost_at := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2(24, 24)
	size = Vector2(400, 40)


func _process(delta: float) -> void:
	if actor == null:
		actor = ZoneManager.player as Actor
	visible = actor != null and not (Talk.active or Cutscenes.is_playing() or MapScreen.is_open)
	if actor == null:
		return
	if _shown >= 0 and actor.health < _shown:
		_lost_flash = 0.35
		_lost_at = int(ceil(float(actor.health + 1) / HEART)) - 1
	_shown = actor.health
	_lost_flash = maxf(_lost_flash - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	if actor == null:
		return
	var hearts := int(ceil(float(actor.max_health) / HEART))
	var px := SIZE / 7.0
	for i in hearts:
		var fill := clampf(float(actor.health - i * HEART) / HEART, 0.0, 1.0)
		var o := Vector2(i * (SIZE + GAP), 0)
		var flash := _lost_flash > 0.0 and i == _lost_at and int(_lost_flash * 20.0) % 2 == 0
		for y in SHAPE.size():
			for x in 7:
				if SHAPE[y][x] != "1":
					continue
				var r := Rect2(o + Vector2(x, y) * px, Vector2(px, px))
				draw_rect(r.grow(1.0), C_EDGE)
		for y in SHAPE.size():
			for x in 7:
				if SHAPE[y][x] != "1":
					continue
				var r := Rect2(o + Vector2(x, y) * px, Vector2(px, px))
				# (half a heart: its left side)
				var c := C_FULL if (fill >= 1.0 or (fill > 0.0 and x < 4)) else C_EMPTY
				if flash:
					c = Color.WHITE
				draw_rect(r, c)
