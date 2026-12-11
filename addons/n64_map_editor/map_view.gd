@tool
extends HSplitContainer
## The Map screen: the tactics maps in 3D as the game's camera sees them (30 degrees down, four
## turns), edited in place - raise / lower / flatten tiles in 0.5 m steps, paint ground looks,
## cut holes, per layer (the surface, undercrofts under it). A draft of the ground and objects,
## redrawn as you paint; Save writes the map's plan, Build rebuilds it in the game (no light
## bake: the zone bakes its light when it loads), Play runs it.
##
## Mouse: left paints, right picks the tile's look and height (Stamp paints both), middle drags the view, wheel zooms.
## Keys: Q / E turn the camera, 1-9 tools, [ ] brush size, Ctrl+Z / Ctrl+Shift+Z, Ctrl+S save.
## Objects (Select, Place): click picks, drag moves (0.5 m; standing on the ground follows it),
## R turns, Delete removes, Ctrl+D copies, arrows nudge, Page Up / Down lift; the inspector
## edits the rest.

const MapDoc := preload("res://addons/n64_map_editor/map_doc.gd")
const Objects := preload("res://addons/n64_map_editor/map_objects.gd")
const Inspector := preload("res://addons/n64_map_editor/inspector.gd")
const ICONS_PNG := "res://references/zones/ldtk/icons.png"
const CATALOG := "res://references/zones/ldtk/catalog.json"
const GROUND_PNG := "res://references/zones/ldtk/ground.png"
const PITCH := 30.0
const STOREY := 2.2
const ZONE_DIRS := {"town": "res://zones/market_tactics", "desert": "res://zones/desert_tactics", "bay": "res://zones/bay_tactics",
	"snow": "res://zones/snow_tactics", "forest": "res://zones/forest_tactics", "tiers": "res://zones/tiers"}
## Maps with their own builder (scene, the line it prints when built); the rest are
## setup_market_tactics MAP=<id> ("market tactics <id>: OK").
const BUILDERS := {"tiers": ["tests/pixel/setup_tiers.tscn", "tiers level: OK"]}

enum Tool { RAISE, LOWER, FLATTEN, PAINT, HOLE, PICK, STAMP, SELECT, PLACE }
const TOOL_NAMES := ["Raise", "Lower", "Flatten", "Paint", "Hole", "Pick", "Stamp", "Select", "Place"]

var doc: RefCounted  # MapDoc
var layer := 0
var tool := Tool.PAINT
var brush := 1
var look_name := "grass"
var flat_height := 0.0

var _maps: Array = []
var _build_ok := ""
var _looks: Array = []  # [{name, colour: Color}]
var _look_colour := {}
var _water := []
var _yaw := 0.0
var _zoom := 30.0
var _target := Vector3.ZERO
var _undo: Array = []
var _redo: Array = []
var _stroke := false
var _stroke_done := {}
var _panning := false
var _hover := Vector2i(-1, -1)
var _build_pid := -1
var _build_map := ""
var _build_log := ""

# UI
var _map_pick: OptionButton
var _layer_pick: OptionButton
var _tool_buttons: Array[Button] = []
var _look_list: ItemList
var _height: SpinBox
var _brush: SpinBox
var _status: Label
var _info: Label
# 3D
var _vp: SubViewport
var _vpc: SubViewportContainer
var _compass: Control
var _cam: Camera3D
var _terrain: MeshInstance3D
var _objects: MeshInstance3D
var _cursor: MeshInstance3D
var _mat: StandardMaterial3D  # (objects: vertex colour)
var _tex_mat: StandardMaterial3D  # (ground: the looks' swatches, shaded by vertex colour)
var _grey_mat: ShaderMaterial  # (neighbours: the same swatches, washed out to grey)
var _atlas_size := Vector2.ONE
var _look_tile := {}
var _cat: Dictionary = {}
# objects
var _palette: ItemList
var _list_label: Label
var _palette_entries: PackedStringArray = []
var _inspector: VBoxContainer
var _sel_mesh: MeshInstance3D
var _sel: Array = []  # [list, index] or []
var _drag := false
var _drag_start := Vector2.ZERO  # (plan point grabbed)
var _drag_moved := Vector2.ZERO  # (snapped, applied so far)
var _drag_follow := false
var _drag_undo := false  # (standing on the ground: its height follows the ground)


func _ready() -> void:
	name = "MapView"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split_offset = 260
	_load_catalog()
	_build_ui()
	_build_world()
	_maps = MapDoc.maps()
	for m in _maps:
		_map_pick.add_item("%s  (%s)" % [m.id, m.set])
	if not _maps.is_empty():
		_open(0)


# --- Catalog ---------------------------------------------------------------------------------

func _load_catalog() -> void:
	_looks.clear()
	if not FileAccess.file_exists(CATALOG):
		_looks = [{name = "grass", colour = Color(0.4, 0.6, 0.2)}]
		return
	var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	_cat = c
	for l in c["looks"]:
		var col := Color8(int(l["colour"][0]), int(l["colour"][1]), int(l["colour"][2]))
		_looks.append({name = l["name"], colour = col, tile = int(l["tile"])})
		_look_colour[l["name"]] = col
	_water = c.get("water", [])


func _swatches() -> Array:
	var out := []
	var img := Image.load_from_file(ProjectSettings.globalize_path(GROUND_PNG))
	for l in _looks:
		if img == null:
			out.append(null)
			continue
		var t := int(l.get("tile", 0))
		var sub := img.get_region(Rect2i((t % 8) * 40, (t / 8) * 40, 40, 40))
		sub.resize(28, 28, Image.INTERPOLATE_NEAREST)
		out.append(ImageTexture.create_from_image(sub))
	return out


# --- UI ----------------------------------------------------------------------------------------

func _build_ui() -> void:
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(240, 0)
	add_child(side)
	_map_pick = OptionButton.new()
	_map_pick.item_selected.connect(_open)
	side.add_child(_label("Map"))
	side.add_child(_map_pick)
	var lrow := HBoxContainer.new()
	_layer_pick = OptionButton.new()
	_layer_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_layer_pick.item_selected.connect(_layer_selected)
	var add := Button.new()
	add.text = "+"
	add.tooltip_text = "Add an underground layer"
	add.pressed.connect(_add_layer)
	lrow.add_child(_layer_pick)
	lrow.add_child(add)
	side.add_child(_label("Layer"))
	side.add_child(lrow)
	side.add_child(_label("Tool"))
	var grid := GridContainer.new()
	grid.columns = 3
	var group := ButtonGroup.new()
	for i in TOOL_NAMES.size():
		var b := Button.new()
		b.text = "%d %s" % [i + 1, TOOL_NAMES[i]]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == tool
		b.pressed.connect(_set_tool.bind(i))
		grid.add_child(b)
		_tool_buttons.append(b)
	side.add_child(grid)
	var hrow := HBoxContainer.new()
	_height = SpinBox.new()
	_height.step = 0.5
	_height.min_value = -2.0
	_height.max_value = 14.0
	_height.update_on_text_changed = true  # (no Enter needed)
	_height.value_changed.connect(_height_set)
	_brush = SpinBox.new()
	_brush.min_value = 1
	_brush.max_value = 9
	_brush.value = 1
	_brush.value_changed.connect(_brush_set)
	hrow.add_child(_label("Height"))
	hrow.add_child(_height)
	hrow.add_child(_label("Brush"))
	hrow.add_child(_brush)
	side.add_child(hrow)
	_list_label = _label("Ground")
	side.add_child(_list_label)
	_look_list = ItemList.new()
	_look_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_look_list.max_columns = 2
	_look_list.same_column_width = true
	var sw := _swatches()
	for i in _looks.size():
		_look_list.add_item(_looks[i].name, sw[i] if i < sw.size() else null)
	_look_list.item_selected.connect(_look_selected)
	side.add_child(_look_list)
	_palette = ItemList.new()
	_palette.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_palette.max_columns = 2
	_palette.same_column_width = true
	_palette.fixed_icon_size = Vector2i(28, 28)
	_palette.item_selected.connect(_palette_selected)
	_palette.visible = false
	_fill_palette()
	side.add_child(_palette)
	var isc := ScrollContainer.new()
	isc.custom_minimum_size = Vector2(0, 190)
	isc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_inspector = Inspector.new()
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector.edited.connect(_obj_edited)
	_inspector.removed.connect(_obj_key_removed)
	isc.add_child(_inspector)
	side.add_child(isc)
	var trow := HBoxContainer.new()
	for spec in [["⟲", _turn.bind(90.0)], ["⟳", _turn.bind(-90.0)], ["−", _zoom_by.bind(1.25)], ["+", _zoom_by.bind(0.8)], ["Reset view", _fit]]:
		var tb := Button.new()
		tb.text = spec[0]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.pressed.connect(spec[1])
		trow.add_child(tb)
	side.add_child(_label("View"))
	side.add_child(trow)
	var nb := CheckBox.new()
	nb.text = "Show neighbouring maps"
	nb.button_pressed = true
	nb.toggled.connect(_toggle_neighbours)
	side.add_child(nb)
	var brow := HBoxContainer.new()
	for spec in [["Save", _save], ["Build", _build], ["Play", _play], ["Open scene", _open_scene]]:
		var b := Button.new()
		b.text = spec[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(spec[1])
		brow.add_child(b)
	side.add_child(brow)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_status)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 11)
	_info.modulate = Color(1, 1, 1, 0.6)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.text = "Left paint · right pick · middle drag / two fingers pan · wheel / pinch / + − zoom · 0 reset view · Q/E turn · [ ] brush · 1-9 tools · Ctrl+Z / Ctrl+S · objects: R turn, Del, Ctrl+D, arrows, PgUp/PgDn"
	side.add_child(_info)


func _label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l


# (named methods, not lambdas: the editor reloads this script in place while the screen is open,
# and connections to lambdas went stale - the tool stuck)
func _layer_selected(i: int) -> void:
	layer = i
	_redraw()
	_draw_neighbours()
	_fit()


func _brush_set(v: float) -> void:
	brush = int(v)


func _look_selected(i: int) -> void:
	look_name = _looks[i].name
	_set_tool(Tool.PAINT)


func _mouse_left() -> void:
	_hover = Vector2i(-1, -1)
	_draw_cursor()


func _set_tool(t: int) -> void:
	tool = t
	for i in _tool_buttons.size():
		_tool_buttons[i].button_pressed = i == t
	var objs := t in [Tool.SELECT, Tool.PLACE]
	_palette.visible = t == Tool.PLACE
	_look_list.visible = t != Tool.PLACE
	_list_label.text = "Objects" if t == Tool.PLACE else "Ground"
	if objs and doc and not _objects_ok():
		_status.text = "this map's objects aren't editable here yet (its own plan format)"
	if not objs:
		_select([])


# --- The 3D view -----------------------------------------------------------------------------

func _build_world() -> void:
	_vpc = SubViewportContainer.new()
	_vpc.stretch = true
	_vpc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vpc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vpc.focus_mode = Control.FOCUS_ALL
	_vpc.gui_input.connect(_view_input)
	_vpc.mouse_exited.connect(_mouse_left)
	# (the view and, over its top right corner, the compass)
	var holder := Control.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(holder)
	_vpc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(_vpc)
	_compass = preload("res://addons/n64_map_editor/compass.gd").new()
	_compass.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_compass.offset_left = -116
	_compass.offset_top = 10
	_compass.offset_right = -12
	_compass.offset_bottom = 114
	_compass.reset_view.connect(_default_view)
	holder.add_child(_compass)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vpc.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.1, 0.12, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.57, 0.6)
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 0.9
	_vp.add_child(sun)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.near = 0.1
	_cam.far = 400.0
	_vp.add_child(_cam)
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.roughness = 1.0
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tex_mat = _mat.duplicate()
	var img := Image.load_from_file(ProjectSettings.globalize_path(GROUND_PNG))
	if img:
		_tex_mat.albedo_texture = ImageTexture.create_from_image(img)
		_tex_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_atlas_size = Vector2(img.get_width(), img.get_height())
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D atlas : filter_nearest;
void fragment() {
	vec3 c = texture(atlas, UV).rgb * COLOR.rgb;
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	ALBEDO = mix(vec3(g), c, 0.18) * 0.8;
	ROUGHNESS = 1.0;
}"""
	_grey_mat = ShaderMaterial.new()
	_grey_mat.shader = sh
	_grey_mat.set_shader_parameter(&"atlas", _tex_mat.albedo_texture)
	_terrain = MeshInstance3D.new()
	_vp.add_child(_terrain)
	_objects = MeshInstance3D.new()
	_vp.add_child(_objects)
	_cursor = MeshInstance3D.new()
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = Color(1, 0.9, 0.3, 0.55)
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.no_depth_test = true
	_cursor.material_override = cm
	_vp.add_child(_cursor)
	_sel_mesh = MeshInstance3D.new()
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(1, 0.85, 0.2, 0.35)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.no_depth_test = true
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sel_mesh.material_override = sm
	_vp.add_child(_sel_mesh)
	_place_camera()
	_compass.camera = _cam


## The game's own view: front-on from the south (the plan's south to the camera), the whole map.
func _default_view() -> void:
	_yaw = 0.0
	_fit()


func _place_camera() -> void:
	var p := deg_to_rad(PITCH)
	var y := deg_to_rad(_yaw)
	var back := Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p))
	_cam.size = _zoom
	_cam.look_at_from_position(_target + back * 120.0, _target, Vector3.UP)


## Zoom in (< 1) or out (> 1).
func _zoom_by(f: float) -> void:
	_zoom = clampf(_zoom * f, 6.0, 260.0)
	_place_camera()


func _turn(deg: float) -> void:
	_yaw = fposmod(_yaw + deg, 360.0)
	_place_camera()


## The whole map in view again.
func _fit() -> void:
	if doc == null:
		return
	_target = _middle()
	_zoom = maxf(doc.size.x, doc.size.y) * 1.15
	_place_camera()


## The active layer's middle: the grid's centre (the origin may not be centred) at its tiles' mean
## height (an underground layer sits far below the surface).
func _middle() -> Vector3:
	var hs: PackedFloat32Array = doc.layers[layer]["heights"]
	var holes: PackedByteArray = doc.layers[layer]["holes"]
	var sum := 0.0
	var n := 0
	for k in hs.size():
		if holes[k] == 0:
			sum += hs[k]
			n += 1
	var c: Vector2 = doc.origin + Vector2(doc.size) * 0.5
	return Vector3(c.x, (sum / n if n > 0 else 0.0) + 1.0, c.y)


func _open(i: int) -> void:
	if doc and doc.dirty:
		doc.save()
	var m: Dictionary = _maps[i]
	doc = MapDoc.open(m.id, m.path)
	layer = 0
	_undo.clear()
	_redo.clear()
	_sel = []
	_inspector.show_obj({}, [], _cat)
	_layer_pick.clear()
	for L in doc.layers:
		_layer_pick.add_item("%s (%s)" % [L["name"], L["kind"]])
	_target = _middle()
	_zoom = maxf(doc.size.x, doc.size.y) * 1.15
	_place_camera()
	_redraw()
	_draw_neighbours()
	_status.text = "%s - %d x %d m" % [doc.plan.get("title", m.id), doc.size.x, doc.size.y]


func _add_layer() -> void:
	if doc == null:
		return
	var n: int = doc.add_layer("under%d" % doc.layers.size(), "underground")
	_layer_pick.add_item("%s (underground)" % doc.layers[n]["name"])
	_layer_pick.select(n)
	layer = n
	_redraw()


# --- Drawing -----------------------------------------------------------------------------------

## A look's swatch in the ground atlas (references/zones/ldtk/ground.png: 40 px tiles, 8 across),
## half a texel in from its edges.
func _swatch_uv(lk: String) -> Rect2:
	var t := -1
	for l in _looks:
		if l.name == lk:
			t = int(l.get("tile", 0))
	if t < 0:
		t = 0
	var px := Vector2((t % 8) * 40 + 0.5, (t / 8) * 40 + 0.5)
	return Rect2(px / _atlas_size, Vector2(39.0, 39.0) / _atlas_size)


func _colour(lk: String, h: float) -> Color:
	var c: Color = _look_colour.get(lk, Color(0.5, 0.5, 0.5))
	if lk in _water:
		c = c.lerp(Color(0.2, 0.45, 0.75), 0.4)
	return c.lightened(clampf(h * 0.025, 0.0, 0.25))


func _visible_layers() -> Array:
	# (on an underground layer the surface is cut away, as in the game)
	if layer == 0:
		return [0]
	return range(1, doc.layers.size())


func _redraw() -> void:
	if doc == null:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for li in _visible_layers():
		_draw_layer(st, li, li == layer)
	st.generate_normals()
	var mesh := st.commit()
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, _tex_mat)
	_terrain.mesh = mesh
	_draw_objects()
	_draw_cursor()


func _draw_layer(st: SurfaceTool, li: int, active: bool, md: RefCounted = null, off := Vector3.ZERO, grey := false) -> void:
	if md == null:
		md = doc
	var sz: Vector2i = md.size
	var L: Dictionary = md.layers[li]
	var hs: PackedFloat32Array = L["heights"]
	var ls: PackedStringArray = L["looks"]
	var holes: PackedByteArray = L["holes"]
	var lo := 1e9
	for k in hs.size():
		if holes[k] == 0:
			lo = minf(lo, hs[k])
	var floor_y := lo - 1.0
	var dim := 1.0 if active else 0.55
	for j in sz.y:
		for i in sz.x:
			var k: int = j * sz.x + i
			if holes[k] == 1:
				continue
			var h := hs[k]
			# (the look's swatch; the colour shades it - lighter up high, dimmed off the active layer,
			# a neighbour's greyed - and a faint checker shows the tiles)
			var uv := _swatch_uv(ls[k])
			var c := Color(1, 1, 1).lightened(clampf(h * 0.02, 0.0, 0.2)) * dim
			if grey:
				c = Color(1, 1, 1)
			if (i + j) % 2 == 1:
				c = c.darkened(0.07)
			c.a = 1.0
			var x0: float = md.origin.x + i + off.x
			var z0: float = md.origin.y + j + off.z
			_quad(st, Vector3(x0, h, z0), Vector3(x0 + 1, h, z0), Vector3(x0 + 1, h, z0 + 1), Vector3(x0, h, z0 + 1), c, uv)
			# the sides down to each lower neighbour (or the layer's floor at its edge / over a hole)
			for dd in [[Vector2i(1, 0), Vector3(x0 + 1, 0, z0 + 1), Vector3(x0 + 1, 0, z0)], [Vector2i(-1, 0), Vector3(x0, 0, z0), Vector3(x0, 0, z0 + 1)],
					[Vector2i(0, 1), Vector3(x0, 0, z0 + 1), Vector3(x0 + 1, 0, z0 + 1)], [Vector2i(0, -1), Vector3(x0 + 1, 0, z0), Vector3(x0, 0, z0)]]:
				var nc: Vector2i = Vector2i(i, j) + dd[0]
				var nh := floor_y
				if md.has(nc) and holes[md.index(nc)] == 0:
					nh = hs[md.index(nc)]
				if nh >= h - 0.001:
					continue
				var a: Vector3 = dd[1]
				var b: Vector3 = dd[2]
				var sc := c.darkened(0.3)
				var su := Rect2(uv.position, Vector2(uv.size.x, uv.size.y * minf(h - nh, 1.0)))
				_quad(st, Vector3(a.x, nh, a.z), Vector3(b.x, nh, b.z), Vector3(b.x, h, b.z), Vector3(a.x, h, a.z), sc, su)


## The maps round this one (within NEIGHBOUR_REACH of its edge, where they lie in the world),
## greyed out: read-only context for what joins up - roads, rivers, heights at the edges.
const NEIGHBOUR_REACH := 40.0
var _neighbours_on := true
var _neigh: MeshInstance3D


func _draw_neighbours() -> void:
	if _neigh == null:
		_neigh = MeshInstance3D.new()
		_vp.add_child(_neigh)
	if doc == null or not _neighbours_on or layer != 0:
		_neigh.mesh = null
		return
	var me: Dictionary = _maps[_map_pick.selected]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for m in _maps:
		if m.id == me.id:
			continue
		if m.set != me.set and (String(m.set).begins_with("graybox") or String(me.set).begins_with("graybox")):
			continue  # (a graybox world has its own coordinates: only its own zones are neighbours)
		var o: Vector2 = m.centre - me.centre
		var other: RefCounted = MapDoc.open(m.id, m.path)
		var gap := Vector2(absf(o.x) - (doc.size.x + other.size.x) * 0.5, absf(o.y) - (doc.size.y + other.size.y) * 0.5)
		if gap.x > NEIGHBOUR_REACH or gap.y > NEIGHBOUR_REACH:
			continue
		_draw_layer(st, 0, false, other, Vector3(o.x, 0, o.y), true)
		any = true
	if not any:
		_neigh.mesh = null
		return
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _grey_mat)
	_neigh.mesh = mesh


func _toggle_neighbours(on: bool) -> void:
	_neighbours_on = on
	_draw_neighbours()


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, uv := Rect2()) -> void:
	st.set_color(col)
	var ua := uv.position
	var ub := uv.position + Vector2(uv.size.x, 0)
	var uc := uv.end
	var ud := uv.position + Vector2(0, uv.size.y)
	for pv in [[a, ua], [c, uc], [b, ub], [a, ua], [d, ud], [c, uc]]:
		st.set_uv(pv[1])
		st.add_vertex(pv[0])


func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, col: Color) -> void:
	var p := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(lo.x, lo.y, hi.z),
		Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
	_quad(st, p[4], p[5], p[6], p[7], col)
	_quad(st, p[0], p[3], p[2], p[1], col.darkened(0.4))
	_quad(st, p[3], p[7], p[6], p[2], col.darkened(0.15))
	_quad(st, p[1], p[2], p[6], p[5], col.darkened(0.25))
	_quad(st, p[0], p[1], p[5], p[4], col.darkened(0.2))
	_quad(st, p[0], p[4], p[7], p[3], col.darkened(0.3))


## The objects as simple shapes on the draft (map_objects.gd boxes): houses (a roof band on
## top), walls, steps, props (trees tall and green), set pieces, exits red, the spawn white; the
## selected one lit over them.
func _draw_objects() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plan: Dictionary = doc.plan
	var any := false
	if layer == 0:
		var walls: Variant = plan.get("walls", [])
		if walls is Dictionary:
			# (the Tiers plan: named wall runs [[x, z], [x, z]] standing on the terrace)
			var wd: Dictionary = walls
			var t := float(wd.get("thickness", 0.5)) * 0.5
			for k in wd:
				if wd[k] is Array:
					var a: Array = wd[k][0]
					var b: Array = wd[k][1]
					_box(st, Vector3(minf(a[0], b[0]) - t, 4.0, minf(a[1], b[1]) - t), Vector3(maxf(a[0], b[0]) + t, 4.0 + float(wd.get("height", 3.0)), maxf(a[1], b[1]) + t), Color(0.62, 0.62, 0.64))
					any = true
		if _objects_ok():
			for ref in Objects.refs(plan):
				var o := Objects.get_obj(plan, ref)
				if not _in_map(o):
					continue  # (the forests out past the edge)
				var bx := _obj_box(ref)
				var list := String(ref[0])
				var col := _obj_colour(list, o)
				if list == "props" and Objects.height(list, o) > 1.0:
					var c := Objects.centre(o)
					_box(st, Vector3(c.x - 0.15, bx.position.y, c.y - 0.15), Vector3(c.x + 0.15, bx.position.y + 1.6, c.y + 0.15), Color(0.4, 0.28, 0.18))
					_box(st, Vector3(c.x - 1.1, bx.position.y + 1.6, c.y - 1.1), Vector3(c.x + 1.1, bx.end.y, c.y + 1.1), col)
				else:
					_box(st, bx.position, bx.end, col)
				if list == "houses" and String(o.get("roof", "gable")) not in ["flat", "none", "terrace"]:
					_box(st, Vector3(bx.position.x - 0.15, bx.end.y, bx.position.z - 0.15), Vector3(bx.end.x + 0.15, bx.end.y + 0.5, bx.end.z + 0.15), Color(0.66, 0.33, 0.24))
				if list == "houses" and o.has("door"):
					var dr: Array = o["door"]
					_box(st, Vector3(float(dr[0]) - 0.45, bx.position.y, float(dr[1]) - 0.45), Vector3(float(dr[0]) + 0.45, bx.position.y + 1.6, float(dr[1]) + 0.45), Color(0.35, 0.22, 0.14))
				any = true
	if not any:
		_objects.mesh = null
	else:
		st.generate_normals()
		var mesh := st.commit()
		mesh.surface_set_material(0, _mat)
		_objects.mesh = mesh
	_draw_selection()


func _obj_colour(list: String, o: Dictionary) -> Color:
	match list:
		"houses":
			return Color(0.86, 0.82, 0.74) if String(o.get("look", "plaster")) in ["plaster", "lime", "adobe", "bay"] else Color(0.6, 0.6, 0.58)
		"walls":
			return Color(0.55, 0.42, 0.3) if o.get("look") == "fence" else Color(0.62, 0.62, 0.64)
		"steps":
			return Color(0.78, 0.74, 0.66)
		"props":
			return Color(0.25, 0.5, 0.25) if Objects.height(list, o) > 1.0 else Color(0.9, 0.75, 0.4)
		"features":
			return Color(0.4, 0.65, 0.95)
		"exits":
			return Color(0.95, 0.35, 0.25)
	return Color(0.95, 0.95, 0.95)


## Within the map (plus a metre): the outskirts' forests and mist lie past it.
func _in_map(o: Dictionary) -> bool:
	var f := Objects.footprint(o)
	var m := Rect2(doc.origin - Vector2.ONE, Vector2(doc.size) + Vector2(2, 2))
	return m.encloses(f)


## The ground height under a plan point (the surface; 0 off the map).
func _ground_at(p: Vector2) -> float:
	var c: Vector2i = doc.tile_at(p)
	return doc.height(0, c) if doc.has(c) else 0.0


func _obj_box(ref: Array) -> AABB:
	var o := Objects.get_obj(doc.plan, ref)
	return Objects.box(String(ref[0]), o, _ground_at(Objects.centre(o)))


func _draw_selection() -> void:
	if _sel.is_empty() or layer != 0:
		_sel_mesh.mesh = null
		return
	var bx := _obj_box(_sel).grow(0.06)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, bx.position, bx.end, Color(1, 1, 1))
	_sel_mesh.mesh = st.commit()


func _draw_cursor() -> void:
	if doc == null or not doc.has(_hover):
		_cursor.mesh = null
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := brush / 2
	for dj in range(-r, brush - r):
		for di in range(-r, brush - r):
			var c := _hover + Vector2i(di, dj)
			if not doc.has(c):
				continue
			var x0: float = doc.origin.x + c.x
			var z0: float = doc.origin.y + c.y
			var h: float = doc.height(layer, c) + 0.03
			_quad(st, Vector3(x0, h, z0), Vector3(x0 + 1, h, z0), Vector3(x0 + 1, h, z0 + 1), Vector3(x0, h, z0 + 1), Color(1, 1, 1))
	_cursor.mesh = st.commit()
	var c0: Vector2i = _hover
	_info.text = "tile %d,%d  height %s  %s  ·  layer %s" % [c0.x, c0.y, doc.height(layer, c0), doc.look(layer, c0), doc.layers[layer]["name"]]


# --- Input -------------------------------------------------------------------------------------

## The tile under the mouse on the active layer: march the camera ray until it drops under a
## tile's top.
func _pick(mouse: Vector2) -> Vector2i:
	if doc == null:
		return Vector2i(-1, -1)
	var o := _cam.project_ray_origin(mouse)
	var d := _cam.project_ray_normal(mouse)
	var t := 0.0
	while t < 400.0:
		var p := o + d * t
		var c: Vector2i = doc.tile_at(Vector2(p.x, p.z))
		if doc.has(c):
			var k: int = doc.index(c)
			var L: Dictionary = doc.layers[layer]
			if (L["holes"] as PackedByteArray)[k] == 0 and p.y <= (L["heights"] as PackedFloat32Array)[k] + 0.001:
				return c
		t += 0.05
	return Vector2i(-1, -1)


func _view_input(ev: InputEvent) -> void:
	if doc == null:
		return
	# (Mac trackpad: pinch zooms, two-finger drag pans)
	if ev is InputEventMagnifyGesture:
		_zoom_by(1.0 / maxf((ev as InputEventMagnifyGesture).factor, 0.01))
		return
	if ev is InputEventPanGesture:
		var right := _cam.global_transform.basis.x
		var fwd := Vector3(-_cam.global_transform.basis.z.x, 0, -_cam.global_transform.basis.z.z).normalized()
		var pd := (ev as InputEventPanGesture).delta * _zoom * 0.02
		_target += right * pd.x - fwd * pd.y / sin(deg_to_rad(PITCH))
		_place_camera()
		return
	if ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _panning:
			var right := _cam.global_transform.basis.x
			var fwd := Vector3(-_cam.global_transform.basis.z.x, 0, -_cam.global_transform.basis.z.z).normalized()
			var k := _zoom / maxf(_vpc.size.y, 1.0)
			_target += (-right * mm.relative.x + fwd * mm.relative.y / sin(deg_to_rad(PITCH))) * k
			_place_camera()
		_hover = _pick(mm.position)
		if _drag:
			_obj_drag(mm.position)
		elif _stroke:
			_apply(_hover)
		_draw_cursor()
	elif ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		_vpc.grab_focus()
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_zoom_by(0.9)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom_by(1.1)
			MOUSE_BUTTON_MIDDLE:
				_panning = mb.pressed
			MOUSE_BUTTON_RIGHT:
				if mb.pressed and doc.has(_hover):
					_pick_tile(_hover)
			MOUSE_BUTTON_LEFT:
				if tool in [Tool.SELECT, Tool.PLACE]:
					if mb.pressed:
						_obj_press(mb.position)
					else:
						_drag = false
					return
				if mb.pressed:
					if tool == Tool.PICK:
						_pick_tile(_hover)
						return
					_push_undo()
					_stroke = true
					_stroke_done.clear()
					if tool == Tool.FLATTEN and mb.shift_pressed and doc.has(_hover):
						_height.value = doc.height(layer, _hover)
					_apply(_hover)
				else:
					_stroke = false
	elif ev is InputEventKey and ev.pressed:
		var k := ev as InputEventKey
		if k.ctrl_pressed or k.meta_pressed:
			if k.keycode == KEY_Z:
				_undo_step(k.shift_pressed)
				accept_event()
			elif k.keycode == KEY_S:
				_save()
				accept_event()
			elif k.keycode == KEY_D and not _sel.is_empty():
				_obj_copy()
				accept_event()
			return
		if not _sel.is_empty() and _obj_key(k):
			accept_event()
			return
		match k.keycode:
			KEY_Q:
				_turn(90.0)
			KEY_E:
				_turn(-90.0)
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				_zoom_by(0.8)
			KEY_MINUS, KEY_KP_SUBTRACT:
				_zoom_by(1.25)
			KEY_0, KEY_HOME:
				_fit()
			KEY_BRACKETLEFT:
				_brush.value = maxi(brush - 1, 1)
			KEY_BRACKETRIGHT:
				_brush.value = mini(brush + 1, 9)
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				_set_tool(k.keycode - KEY_1)
		accept_event()


## The Height box edited: paint at that height (Flatten) - unless a pick set it (Stamp then).
func _height_set(v: float) -> void:
	flat_height = v
	if not _picking and tool not in [Tool.FLATTEN, Tool.STAMP]:
		_set_tool(Tool.FLATTEN)


var _picking := false


func _pick_tile(c: Vector2i) -> void:
	if not doc.has(c):
		return
	var lk: String = doc.look(layer, c)
	_picking = true
	_height.value = doc.height(layer, c)
	_picking = false
	for i in _looks.size():
		if _looks[i].name == lk:
			_look_list.select(i)
			look_name = lk
	flat_height = doc.height(layer, c)
	_set_tool(Tool.STAMP)
	_status.text = "picked %s at %s - Stamp paints copies" % [lk, flat_height]


func _apply(centre: Vector2i) -> void:
	if not doc.has(centre):
		return
	var r := brush / 2
	var changed := false
	for dj in range(-r, brush - r):
		for di in range(-r, brush - r):
			var c := centre + Vector2i(di, dj)
			if not doc.has(c) or _stroke_done.has(c) and tool in [Tool.RAISE, Tool.LOWER]:
				continue
			_stroke_done[c] = true
			var h: float = doc.height(layer, c)
			var lk: String = doc.look(layer, c)
			match tool:
				Tool.RAISE:
					h += 0.5
					if lk == "":
						lk = look_name
				Tool.LOWER:
					h -= 0.5
				Tool.FLATTEN:
					h = flat_height
					if lk == "":
						lk = look_name
				Tool.PAINT:
					lk = look_name
				Tool.HOLE:
					lk = ""
				Tool.STAMP:
					# (the picked tile copied: its look and its height)
					h = flat_height
					lk = look_name
			doc.set_tile(layer, c, h, lk)
			changed = true
	if changed:
		_redraw()


func _push_undo() -> void:
	_undo.append(doc.snapshot())
	_redo.clear()
	if _undo.size() > 60:
		_undo.pop_front()


func _undo_step(redo: bool) -> void:
	var from := _redo if redo else _undo
	var to := _undo if redo else _redo
	if from.is_empty():
		return
	to.append(doc.snapshot())
	doc.restore(from.pop_back())
	if not _sel.is_empty() and _sel[0] != "spawn" and int(_sel[1]) >= (doc.plan.get(_sel[0], []) as Array).size():
		_sel = []
	_redraw()
	_inspector.show_obj(doc.plan, _sel, _cat)


# --- Objects -----------------------------------------------------------------------------------

## The plan holds objects the town builder's way (Tiers keeps its own).
func _objects_ok() -> bool:
	return doc != null and doc.plan.get("walls", []) is Array and doc.plan.has("props")


func _fill_palette() -> void:
	_palette.clear()
	_palette_entries.clear()
	var img := Image.load_from_file(ProjectSettings.globalize_path(ICONS_PNG))
	var names: Array = _cat.get("icons", [])
	var size := int(_cat.get("icon", 64))
	var entries := []
	for k in _cat.get("house_looks", []):
		entries.append(["house:" + k, "house:" + k, "house " + k])
	for k in _cat.get("wall_looks", []):
		entries.append(["wall:" + k, "wall:" + k, "wall " + k])
	entries.append(["steps", "mark:steps", "steps"])
	entries.append(["exit", "mark:exit", "exit"])
	for k in _cat.get("props", []):
		entries.append(["prop:" + k, "prop:" + k, k])
	for k in _cat.get("features", []):
		entries.append(["feature:" + k, "feature:" + k, k])
	for e in entries:
		var tex: Texture2D = null
		var i := names.find(e[1])
		if img and i >= 0:
			var sub := img.get_region(Rect2i((i % 8) * size, (i / 8) * size, size, size))
			sub.resize(28, 28, Image.INTERPOLATE_BILINEAR)
			tex = ImageTexture.create_from_image(sub)
		_palette.add_item(e[2], tex)
		_palette_entries.append(e[0])
	_palette.select(0)


func _palette_selected(_i: int) -> void:
	_set_tool(Tool.PLACE)


func _select(ref: Array) -> void:
	_sel = ref
	if doc:
		_draw_selection()
	_inspector.show_obj(doc.plan if doc else {}, _sel, _cat)
	if not ref.is_empty():
		_status.text = Objects.label(doc.plan, ref)


## The object whose draft box the mouse ray meets first (a flat footprint - a forest, the mist -
## loses to anything standing on it).
func _pick_object(mouse: Vector2) -> Array:
	var o := _cam.project_ray_origin(mouse)
	var d := _cam.project_ray_normal(mouse)
	var best := []
	var best_t := INF
	for ref in Objects.refs(doc.plan):
		if not _in_map(Objects.get_obj(doc.plan, ref)):
			continue
		var bx := _obj_box(ref)
		var hit: Variant = bx.intersects_ray(o, d)
		if hit != null:
			var t := ((hit as Vector3) - o).length()
			if bx.size.y < 0.3:
				t += 1000.0
			if t < best_t:
				best_t = t
				best = ref
	return best


## The plan point under the mouse on the level `y`.
func _plane_point(mouse: Vector2, y: float) -> Vector2:
	var o := _cam.project_ray_origin(mouse)
	var d := _cam.project_ray_normal(mouse)
	if absf(d.y) < 0.0001:
		return Vector2(o.x, o.z)
	var p := o + d * ((y - o.y) / d.y)
	return Vector2(p.x, p.z)


func _obj_press(mouse: Vector2) -> void:
	if not _objects_ok():
		_status.text = "this map's objects aren't editable here yet (its own plan format)"
		return
	if tool == Tool.PLACE:
		if not doc.has(_hover) or _palette.get_selected_items().is_empty():
			return
		var entry: String = _palette_entries[_palette.get_selected_items()[0]]
		var made := Objects.make(entry, doc.centre(_hover), doc.height(0, _hover), _cat)
		if made.is_empty():
			return
		_push_undo()
		var list: Array = doc.plan.get(made[0], [])
		list.append(made[1])
		doc.plan[made[0]] = list
		doc.dirty = true
		_select([made[0], list.size() - 1])
		_draw_objects()
		return
	var ref := _pick_object(mouse)
	_select(ref)
	if ref.is_empty():
		return
	# (grabbed: dragging moves it on its own level)
	var bx := _obj_box(ref)
	_drag_undo = true  # (pushed with the first move: a click alone changes nothing)
	_drag = true
	_drag_start = _plane_point(mouse, bx.position.y)
	_drag_moved = Vector2.ZERO
	var c := Objects.centre(Objects.get_obj(doc.plan, ref))
	_drag_follow = String(ref[0]) in Objects.Y_KEY and is_equal_approx(bx.position.y, _ground_at(c))


func _obj_drag(mouse: Vector2) -> void:
	var p := _plane_point(mouse, _obj_box(_sel).position.y)
	var want := ((p - _drag_start) / Objects.SNAP).round() * Objects.SNAP
	var d := want - _drag_moved
	if d == Vector2.ZERO:
		return
	if _drag_undo:
		_push_undo()
		_drag_undo = false
	_drag_moved = want
	_move_sel(d)
	# (its level moved with the ground: grab again from where the mouse is now)
	_drag_start = _plane_point(mouse, _obj_box(_sel).position.y) - _drag_moved


func _move_sel(d: Vector2) -> void:
	Objects.move(doc.plan, _sel, d)
	var o := Objects.get_obj(doc.plan, _sel)
	if _drag_follow and _sel[0] != "spawn":
		var list := String(_sel[0])
		Objects.lift(list, o, _ground_at(Objects.centre(o)) - Objects.base_y(list, o, 0.0))
	doc.dirty = true
	_draw_objects()
	_inspector.show_obj(doc.plan, _sel, _cat)


## Object keys: R turn, Delete, arrows nudge (the screen's directions on the nearest plan axis),
## Page Up / Down lift.
func _obj_key(k: InputEventKey) -> bool:
	match k.keycode:
		KEY_R:
			_push_undo()
			Objects.turn(doc.plan, _sel)
			doc.dirty = true
			_draw_objects()
			_inspector.show_obj(doc.plan, _sel, _cat)
		KEY_DELETE, KEY_BACKSPACE:
			if _sel[0] == "spawn":
				return true
			_push_undo()
			(doc.plan[_sel[0]] as Array).remove_at(int(_sel[1]))
			doc.dirty = true
			_select([])
			_draw_objects()
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			var right := Vector2(_cam.global_transform.basis.x.x, _cam.global_transform.basis.x.z)
			var fwd := Vector2(-_cam.global_transform.basis.z.x, -_cam.global_transform.basis.z.z)
			var v: Vector2 = {KEY_LEFT: -right, KEY_RIGHT: right, KEY_UP: fwd, KEY_DOWN: -fwd}[k.keycode]
			v = Vector2(signf(v.x), 0) if absf(v.x) > absf(v.y) else Vector2(0, signf(v.y))
			_push_undo()
			_drag_follow = false
			_move_sel(v * Objects.SNAP)
		KEY_PAGEUP, KEY_PAGEDOWN:
			if _sel[0] == "spawn":
				return true
			_push_undo()
			Objects.lift(String(_sel[0]), Objects.get_obj(doc.plan, _sel), Objects.SNAP if k.keycode == KEY_PAGEUP else -Objects.SNAP)
			doc.dirty = true
			_draw_objects()
			_inspector.show_obj(doc.plan, _sel, _cat)
		_:
			return false
	return true


func _obj_copy() -> void:
	if _sel[0] == "spawn":
		return
	_push_undo()
	var list: Array = doc.plan[_sel[0]]
	list.append((Objects.get_obj(doc.plan, _sel) as Dictionary).duplicate(true))
	var ref := [_sel[0], list.size() - 1]
	Objects.move(doc.plan, ref, Vector2(1, 1))
	doc.dirty = true
	_select(ref)
	_draw_objects()


## The inspector changed a setting (the same value again - a field left - does nothing).
func _obj_edited(key: String, value: Variant) -> void:
	if _sel.is_empty():
		return
	if _sel[0] == "spawn":
		if key == "at" and value is Array and (value as Array).size() == 2:
			_push_undo()
			doc.plan["spawn"] = value
			doc.dirty = true
			_draw_objects()
		return
	var o := Objects.get_obj(doc.plan, _sel)
	if o.has(key) and str(o[key]) == str(value):
		return
	_push_undo()
	o[key] = value
	doc.dirty = true
	_draw_objects()
	# (numbers typed in place: the boxes stay; the rest redraws the rows)
	if value is float or value is int:
		_status.text = Objects.label(doc.plan, _sel)
	else:
		_inspector.show_obj(doc.plan, _sel, _cat)


func _obj_key_removed(key: String) -> void:
	if _sel.is_empty() or _sel[0] == "spawn":
		return
	_push_undo()
	Objects.get_obj(doc.plan, _sel).erase(key)
	doc.dirty = true
	_draw_objects()
	_inspector.show_obj(doc.plan, _sel, _cat)


# --- Save / build / play -----------------------------------------------------------------------

func _save() -> void:
	if doc == null:
		return
	var e: Error = doc.save()
	_status.text = "saved %s" % doc.path.get_file() if e == OK else "save failed: %s" % error_string(e)


func _build() -> void:
	if doc == null or _build_pid > 0:
		return
	if String(_maps[_map_pick.selected].set).begins_with("graybox"):
		_status.text = "graybox zone: the builder doesn't take these yet (edit the .vox, re-import)"
		return
	_save()
	var root := ProjectSettings.globalize_path("res://")
	_build_log = ProjectSettings.globalize_path("user://map_build_%s.log" % doc.id)
	_build_map = doc.id
	var builder: Array = BUILDERS.get(doc.id, ["tests/pixel/setup_market_tactics.tscn", "market tactics %s: OK" % doc.id])
	_build_ok = builder[1]
	var cmd := "cd '%s' && MAP=%s TIMEOUT=600 tools/godot_run.sh --headless --path . %s > '%s' 2>&1" % [root, doc.id, builder[0], _build_log]
	_build_pid = OS.create_process("/bin/zsh", ["-c", cmd])
	_status.text = "building %s..." % doc.id


func _process(_delta: float) -> void:
	if _build_pid > 0 and not OS.is_process_running(_build_pid):
		_build_pid = -1
		var log := FileAccess.get_file_as_string(_build_log)
		var ok := log.contains(_build_ok)
		_status.text = ("built %s - Play to see it (its light bakes as it loads)" % _build_map) if ok else ("build failed - see %s" % _build_log)
		if ok:
			EditorInterface.get_resource_filesystem().scan()


## The built zone scene of a map (catalog entry).
static func zone_scene(m: Dictionary) -> String:
	return "%s/%s.tscn" % [ZONE_DIRS.get(m.set, ZONE_DIRS["town"]), m.id]


## The map whose built zone is `scene` ("" when none).
func map_of_scene(scene: String) -> String:
	for m in _maps:
		if zone_scene(m) == scene:
			return m.id
	return ""


## Opens a map by id (from the 3D editor's "Edit map" button).
func open_map(id: String) -> void:
	if doc and doc.id == id:
		return
	for i in _maps.size():
		if _maps[i].id == id:
			_map_pick.select(i)
			_open(i)
			return


## The built zone in the 3D editor (Build first; the plan stays the source - a Build overwrites
## hand edits made in the scene).
func _open_scene() -> void:
	if doc == null:
		return
	var zone := zone_scene(_maps[_map_pick.selected])
	if not ResourceLoader.exists(zone):
		_status.text = "no zone yet: Build first"
		return
	if doc.dirty:
		_save()
	EditorInterface.open_scene_from_path(zone)
	EditorInterface.set_main_screen_editor("3D")


func _play() -> void:
	if doc == null:
		return
	var m: Dictionary = _maps[_map_pick.selected]
	var zone := zone_scene(m)
	if not ResourceLoader.exists(zone):
		_status.text = "no zone yet: Build first"
		return
	# (as the previews run: the game window on the patched engine, the wanderer, through
	# play_override - the zone scene alone has the old stand-in player)
	var root := ProjectSettings.globalize_path("res://")
	var cmd := "cd '%s' && MAX_FPS=0 ZONE=%s STYLE=wanderer TIMEOUT=7200 tools/godot_run.sh --path . --resolution 1280x960 tests/pixel/play_override.tscn > '%s' 2>&1" % [
		root, zone, ProjectSettings.globalize_path("user://map_play.log")]
	OS.create_process("/bin/zsh", ["-c", cmd])
	_status.text = "playing %s (a game window opens)" % m.id
