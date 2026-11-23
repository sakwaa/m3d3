class_name Minimap
extends Control
## The HUD's corner map (bottom right): MapView following the player, turned with the camera.
## Hidden when the zone has no map, in talk / cutscenes and while the map screen is open.

const SIZE := Vector2(264, 216)
const MARGIN := Vector2(36, 36)

var view: MapView
var _frame: Panel


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1.0
	anchor_top = 1.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = -SIZE.x - MARGIN.x
	offset_top = -SIZE.y - MARGIN.y
	offset_right = -MARGIN.x
	offset_bottom = -MARGIN.y
	_frame = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.07, 0.55)
	sb.border_color = Color(0.85, 0.78, 0.6, 0.8)
	sb.set_border_width_all(3)
	_frame.add_theme_stylebox_override(&"panel", sb)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_frame)
	view = MapView.new(3)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.offset_left = 6
	view.offset_top = 6
	view.offset_right = -6
	view.offset_bottom = -6
	view.span = 30.0
	view.pitch = 62.0
	add_child(view)


func _process(_delta: float) -> void:
	var busy: bool = Talk.active or Cutscenes.is_playing() or MapScreen.is_open
	visible = view.has_map() and not busy  # (MapView still processes hidden: it keeps its binding)
