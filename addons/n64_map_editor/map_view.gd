@tool
extends HSplitContainer
## The Map screen: the tactics maps in 3D as the game's camera sees them (30 degrees down, four
## turns), edited in place - raise / lower / flatten tiles in 0.5 m steps, paint ground looks,
## cut holes, per layer (the surface, undercrofts under it). A draft of the ground and objects,
## redrawn as you paint; Save writes the map's plan, Build rebuilds it in the game (no light
## bake: the zone bakes its light when it loads), Play runs it.
##
## Mouse: left paints, right picks the tile's look and height (Stamp paints both), middle drags the view, wheel zooms.
## Keys: Q / E turn the camera, 1-7 tools, [ ] brush size, Ctrl+Z / Ctrl+Shift+Z, Ctrl+S save.

const MapDoc := preload("res://addons/n64_map_editor/map_doc.gd")
const CATALOG := "res://references/zones/ldtk/catalog.json"
const GROUND_PNG := "res://references/zones/ldtk/ground.png"
const PITCH := 30.0
const STOREY := 2.2
const ZONE_DIRS := {"town": "res://zones/market_tactics", "desert": "res://zones/desert_tactics", "bay": "res://zones/bay_tactics",
	"snow": "res://zones/snow_tactics", "forest": "res://zones/forest_tactics", "tiers": "res://zones/tiers"}
## Maps with their own builder (scene, the line it prints when built); the rest are
## setup_market_tactics MAP=<id> ("market tactics <id>: OK").
const BUILDERS := {"tiers": ["tests/pixel/setup_tiers.tscn", "tiers level: OK"]}

enum Tool { RAISE, LOWER, FLATTEN, PAINT, HOLE, PICK, STAMP }
const TOOL_NAMES := ["Raise", "Lower", "Flatten", "Paint", "Hole", "Pick", "Stamp"]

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
var _yaw := 45.0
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
	side.add_child(_label("Ground"))
	_look_list = ItemList.new()
	_look_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_look_list.max_columns = 2
	_look_list.same_column_width = true
	var sw := _swatches()
	for i in _looks.size():
		_look_list.add_item(_looks[i].name, sw[i] if i < sw.size() else null)
	_look_list.item_selected.connect(_look_selected)
	side.add_child(_look_list)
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
	_info.text = "Left paint · right pick · middle drag / two fingers pan · wheel / pinch / + − zoom · 0 reset view · Q/E turn · [ ] brush · 1-7 tools · Ctrl+Z / Ctrl+S"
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
	_place_camera()
	_compass.camera = _cam


## The game's own view: from the south-east (the plan's south to the camera), the whole map.
func _default_view() -> void:
	_yaw = 45.0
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


## The objects as simple shapes on the draft: houses as boxes (a roof band on top), props as
## posts (trees tall and green), set pieces as their footprint, exits red, the spawn white.
func _draw_objects() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plan: Dictionary = doc.plan
	var any := false
	if layer == 0:
		for h in plan.get("houses", []):
			var r: Array = h["rect"]
			var base := float(h.get("base_y", 0.0))
			var top := base + float(h["storeys"]) * STOREY
			var wall := Color(0.86, 0.82, 0.74) if String(h.get("look", "plaster")) in ["plaster", "lime", "adobe", "bay"] else Color(0.6, 0.6, 0.58)
			_box(st, Vector3(r[0], base, r[1]), Vector3(r[2], top, r[3]), wall)
			if String(h["roof"]) not in ["flat", "none", "terrace"]:
				_box(st, Vector3(float(r[0]) - 0.15, top, float(r[1]) - 0.15), Vector3(float(r[2]) + 0.15, top + 0.5, float(r[3]) + 0.15), Color(0.66, 0.33, 0.24))
			any = true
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
			walls = []
		for w in walls:
			var r: Array = w["rect"]
			var y0 := float(w.get("y0", 0.0))
			_box(st, Vector3(r[0], y0, r[1]), Vector3(r[2], y0 + float(w["h"]), r[3]), Color(0.55, 0.42, 0.3) if w.get("look") == "fence" else Color(0.62, 0.62, 0.64))
			any = true
		for p in plan.get("props", []):
			var at: Array = p["at"] if p.has("at") else [(float(p["rect"][0]) + float(p["rect"][2])) * 0.5, (float(p["rect"][1]) + float(p["rect"][3])) * 0.5]
			var pc: Vector2i = doc.tile_at(Vector2(float(at[0]), float(at[1])))
			var y := float(p.get("y", doc.height(0, pc) if doc.has(pc) else 0.0))
			var k := String(p["kind"])
			if k in ["tree", "willow", "pine", "palm", "deadtree"]:
				_box(st, Vector3(float(at[0]) - 0.15, y, float(at[1]) - 0.15), Vector3(float(at[0]) + 0.15, y + 1.6, float(at[1]) + 0.15), Color(0.4, 0.28, 0.18))
				_box(st, Vector3(float(at[0]) - 1.1, y + 1.6, float(at[1]) - 1.1), Vector3(float(at[0]) + 1.1, y + 3.6, float(at[1]) + 1.1), Color(0.25, 0.5, 0.25))
			else:
				_box(st, Vector3(float(at[0]) - 0.25, y, float(at[1]) - 0.25), Vector3(float(at[0]) + 0.25, y + 0.7, float(at[1]) + 0.25), Color(0.9, 0.75, 0.4))
			any = true
		for f in plan.get("features", []):
			var y := float(f.get("y", 0.0))
			if f.has("rect"):
				var r: Array = f["rect"]
				var hx: float = doc.size.x * 0.5 + 0.5
				var hz: float = doc.size.y * 0.5 + 0.5
				if absf(float(r[0])) > hx or absf(float(r[2])) > hx or absf(float(r[1])) > hz or absf(float(r[3])) > hz:
					continue  # (the forests out past the edge)
				_box(st, Vector3(r[0], y, r[1]), Vector3(r[2], y + 0.15, r[3]), Color(0.4, 0.65, 0.95, 1))
			elif f.has("at"):
				var at: Array = f["at"]
				_box(st, Vector3(float(at[0]) - 0.4, y, float(at[1]) - 0.4), Vector3(float(at[0]) + 0.4, y + 1.2, float(at[1]) + 0.4), Color(0.4, 0.65, 0.95))
			any = true
		for e in plan.get("exits", []):
			var at: Array = e["at"]
			var c: Vector2i = doc.tile_at(Vector2(float(at[0]), float(at[1])))
			var y: float = doc.height(0, c) if doc.has(c) else 0.0
			_box(st, Vector3(float(at[0]) - 0.5, y, float(at[1]) - 0.5), Vector3(float(at[0]) + 0.5, y + 0.3, float(at[1]) + 0.5), Color(0.95, 0.35, 0.25))
			any = true
		var sp: Array = plan.get("spawn", [0, 0])
		var sc: Vector2i = doc.tile_at(Vector2(float(sp[0]), float(sp[1])))
		var sy: float = doc.height(0, sc) if doc.has(sc) else 0.0
		_box(st, Vector3(float(sp[0]) - 0.3, sy, float(sp[1]) - 0.3), Vector3(float(sp[0]) + 0.3, sy + 1.6, float(sp[1]) + 0.3), Color(0.95, 0.95, 0.95))
		any = true
	if not any:
		_objects.mesh = null
		return
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _mat)
	_objects.mesh = mesh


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
		if _stroke:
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
				if mb.pressed:
					if tool == Tool.PICK:
						_pick_tile(_hover)
						return
					_undo.append(doc.snapshot())
					_redo.clear()
					if _undo.size() > 60:
						_undo.pop_front()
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
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7:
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


func _undo_step(redo: bool) -> void:
	var from := _redo if redo else _undo
	var to := _undo if redo else _redo
	if from.is_empty():
		return
	to.append(doc.snapshot())
	doc.restore(from.pop_back())
	_redraw()


# --- Save / build / play -----------------------------------------------------------------------

func _save() -> void:
	if doc == null:
		return
	var e: Error = doc.save()
	_status.text = "saved %s" % doc.path.get_file() if e == OK else "save failed: %s" % error_string(e)


func _build() -> void:
	if doc == null or _build_pid > 0:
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
