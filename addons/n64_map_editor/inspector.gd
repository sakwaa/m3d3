@tool
extends VBoxContainer
## The selected object's settings, one row per key of its plan dictionary: numbers as spin
## boxes, known choices (look, roof, dir, kind) as menus, true / false as checks, lists (rect,
## at, door, radii) and the rest as text (JSON for lists). `edited(key, value)` on each change;
## the Map screen applies it (with undo). Named methods only (the editor reloads in place).

signal edited(key: String, value: Variant)
signal removed(key: String)

const Objects := preload("res://addons/n64_map_editor/map_objects.gd")
const INT_KEYS := ["storeys", "n"]

var _title: Label
var _rows: GridContainer
var _add_key: LineEdit
var _cat: Dictionary = {}


func _ready() -> void:
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 13)
	add_child(_title)
	_rows = GridContainer.new()
	_rows.columns = 3
	add_child(_rows)
	var add := HBoxContainer.new()
	_add_key = LineEdit.new()
	_add_key.placeholder_text = "new setting: key=value"
	_add_key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_key.text_submitted.connect(_add_submitted)
	add.add_child(_add_key)
	add_child(add)
	show_obj({}, [], {})


func show_obj(plan: Dictionary, ref: Array, cat: Dictionary) -> void:
	_cat = cat
	for c in _rows.get_children():
		c.queue_free()
	if ref.is_empty():
		_title.text = "Nothing selected"
		_add_key.visible = false
		return
	_title.text = Objects.label(plan, ref)
	_add_key.visible = ref[0] != "spawn"
	var o := Objects.get_obj(plan, ref)
	# (what and where first, then the rest as the plan has them)
	var lead := []
	for k in ["kind", "rect", "at"]:
		if o.has(k):
			lead.append(k)
	var rest := []
	for k in o.keys():
		if not (k in lead):
			rest.append(k)
	for k in lead + rest:
		_row(String(ref[0]), String(k), o[k])


func _row(list: String, key: String, v: Variant) -> void:
	var l := Label.new()
	l.text = key
	l.custom_minimum_size.x = 56
	_rows.add_child(l)
	var choices := _choices(list, key)
	var w: Control
	if not choices.is_empty() and (v is String or v is StringName):
		var ob := OptionButton.new()
		for c in choices:
			ob.add_item(c)
		var i := choices.find(String(v))
		if i < 0:
			ob.add_item(String(v))
			i = ob.item_count - 1
		ob.select(i)
		ob.item_selected.connect(_choice_set.bind(key, ob))
		w = ob
	elif v is bool:
		var cb := CheckBox.new()
		cb.button_pressed = v
		cb.toggled.connect(_bool_set.bind(key))
		w = cb
	elif v is float or v is int:
		var sb := SpinBox.new()
		var whole := key in INT_KEYS
		sb.step = 1.0 if whole else 0.1
		sb.min_value = -100
		sb.max_value = 100
		sb.allow_greater = true
		sb.allow_lesser = true
		sb.value = float(v)
		sb.update_on_text_changed = true
		sb.value_changed.connect(_num_set.bind(key, whole))
		w = sb
	else:
		var le := LineEdit.new()
		le.text = JSON.stringify(v) if (v is Array or v is Dictionary) else String(v)
		le.text_submitted.connect(_text_set.bind(key, v is Array or v is Dictionary))
		le.focus_exited.connect(_text_left.bind(key, le, v is Array or v is Dictionary))
		w = le
	w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.custom_minimum_size.x = 120
	_rows.add_child(w)
	var x := Button.new()
	x.text = "×"
	x.flat = true
	x.tooltip_text = "Remove this setting"
	x.disabled = key in ["kind", "rect", "at"] or list == "spawn"
	x.pressed.connect(_remove.bind(key))
	_rows.add_child(x)


func _choices(list: String, key: String) -> Array:
	match key:
		"look":
			if list == "houses":
				return _cat.get("house_looks", [])
			if list == "walls":
				return _cat.get("wall_looks", [])
		"roof":
			return _cat.get("roofs", [])
		"dir":
			return _cat.get("dirs", []) if list == "steps" else _cat.get("feature_dirs", [])
		"kind":
			if list == "props":
				return _cat.get("props", [])
			if list == "features":
				return _cat.get("features", [])
	return []


func _choice_set(i: int, key: String, ob: OptionButton) -> void:
	edited.emit(key, ob.get_item_text(i))


func _bool_set(on: bool, key: String) -> void:
	edited.emit(key, on)


func _num_set(v: float, key: String, whole: bool) -> void:
	edited.emit(key, int(v) if whole or is_equal_approx(v, roundf(v)) else snappedf(v, 0.001))


func _text_set(t: String, key: String, json: bool) -> void:
	if json:
		var p: Variant = JSON.parse_string(t)
		if p == null:
			return
		edited.emit(key, p)
	else:
		edited.emit(key, t)


func _text_left(key: String, le: LineEdit, json: bool) -> void:
	if is_instance_valid(le):
		_text_set(le.text, key, json)


func _remove(key: String) -> void:
	removed.emit(key)


func _add_submitted(t: String) -> void:
	var i := t.find("=")
	if i <= 0:
		return
	var key := t.substr(0, i).strip_edges()
	var raw := t.substr(i + 1).strip_edges()
	var v: Variant = JSON.parse_string(raw)
	edited.emit(key, raw if v == null else v)
	_add_key.text = ""
