@tool
extends VBoxContainer
## The Assets dock: every shared model asset (AssetSync, res://assets/<name>/) with a thumbnail -
## search, place one where the view looks, open one to edit it (paint, Blender), make one from
## the selected brushes. Thumbnails are drawn here from the asset's brushes (their colours, a key
## light) and kept as res://assets/<name>/thumb.png, made again when the asset's version changes.

const AssetSync := preload("res://addons/n64_level_tools/assets/asset_sync.gd")
const THUMB := 96

## The level tools plugin (set by it): placing and making assets go through it, with undo.
var plugin: EditorPlugin

var _search: LineEdit
var _list: ItemList
var _name: LineEdit
var _status: Label
var _assets: Array = []
var _rendering := false


func _ready() -> void:
	name = "Assets"
	custom_minimum_size = Vector2(220, 300)
	_search = LineEdit.new()
	_search.placeholder_text = "Search assets"
	_search.clear_button_enabled = true
	_search.text_changed.connect(_on_search)
	add_child(_search)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.max_columns = 0
	_list.icon_mode = ItemList.ICON_MODE_TOP
	_list.fixed_icon_size = Vector2i(THUMB, THUMB)
	_list.fixed_column_width = THUMB + 8
	_list.same_column_width = true
	_list.item_activated.connect(_on_activated)
	add_child(_list)
	var row := HBoxContainer.new()
	add_child(row)
	for b: Array in [["Place", &"_place"], ["Edit", &"_edit"], ["Refresh", &"refresh"]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(Callable(self, b[1]))
		row.add_child(btn)
	add_child(HSeparator.new())
	var make := HBoxContainer.new()
	add_child(make)
	_name = LineEdit.new()
	_name.placeholder_text = "new_asset_name"
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	make.add_child(_name)
	var mk := Button.new()
	mk.text = "Make from selection"
	mk.pressed.connect(_make)
	make.add_child(mk)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	refresh()


## Reloads the list (and draws missing or stale thumbnails).
func refresh() -> void:
	_assets = AssetSync.all()
	_fill()
	_draw_thumbs()


func _fill() -> void:
	_list.clear()
	var q := _search.text.strip_edges().to_lower() if _search else ""
	for a in _assets:
		if q != "" and not String(a.name).to_lower().contains(q):
			continue
		var i := _list.add_item(String(a.name).replace("_", " "), _thumb_texture(a))
		_list.set_item_metadata(i, a)
		_list.set_item_tooltip(i, a.path)


func _on_search(_t: String) -> void:
	_fill()


func _selected() -> Dictionary:
	var s := _list.get_selected_items()
	return _list.get_item_metadata(s[0]) if not s.is_empty() else {}


func _on_activated(_i: int) -> void:
	_place()


func _place() -> void:
	var a := _selected()
	if a.is_empty() or plugin == null:
		_say("Pick an asset first.")
		return
	plugin.call(&"place_asset", a.path)
	_say("Placed %s where the view looks." % a.name)


func _edit() -> void:
	var a := _selected()
	if a.is_empty():
		_say("Pick an asset first.")
		return
	EditorInterface.open_scene_from_path(a.scene)
	_say("Editing %s: save it and every placement follows." % a.name)


func _make() -> void:
	var n := _name.text.strip_edges().to_snake_case().validate_filename()
	if n == "" or plugin == null:
		_say("Name the new asset first.")
		return
	if ResourceLoader.exists(AssetSync.path_of(n)):
		_say("There's already an asset called %s." % n)
		return
	var msg: String = plugin.call(&"make_asset_from_selection", n)
	_say(msg)
	refresh()


func _say(t: String) -> void:
	if _status:
		_status.text = t


# --- Thumbnails ------------------------------------------------------------------------------

func _thumb_path(a: Dictionary) -> String:
	return String(a.path).get_base_dir().path_join("thumb.png")


func _thumb_texture(a: Dictionary) -> Texture2D:
	var p := _thumb_path(a)
	if FileAccess.file_exists(p):
		var img := Image.load_from_file(ProjectSettings.globalize_path(p))
		if img:
			return ImageTexture.create_from_image(img)
	return null


## Draws each thumbnail missing or older than its asset (one at a time, a few frames each).
func _draw_thumbs() -> void:
	if _rendering or not is_inside_tree():
		return
	_rendering = true
	for a in _assets:
		var p := _thumb_path(a)
		var stale := not FileAccess.file_exists(p) or FileAccess.get_modified_time(p) < FileAccess.get_modified_time(a.path)
		if stale:
			var img: Image = await render_thumb(a.path, self)
			if img:
				img.save_png(ProjectSettings.globalize_path(p))
	_rendering = false
	_fill()


## A thumbnail of the asset at `path`: its brushes in their colours, seen from the front and
## above (as the game's camera sees them), on a clear background. `host`: a node in the tree.
static func render_thumb(path: String, host: Node) -> Image:
	var d := ResourceLoader.load(path) as LevelData
	if d == null:
		return null
	var vp := SubViewport.new()
	vp.size = Vector2i(THUMB, THUMB)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var box := AABB()
	var first := true
	for b in d.brushes:
		if b == null or b.is_prop():
			continue
		b.ensure_geometry()
		var tris := b.get_triangle_positions()
		if tris.is_empty():
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v in tris:
			var w := b.transform * v
			st.add_vertex(w)
			box = AABB(w, Vector3.ZERO) if first else box.expand(w)
			first = false
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var m := StandardMaterial3D.new()
		m.albedo_color = b.pixel.color if b.pixel else Color(0.75, 0.75, 0.75)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		vp.add_child(mi)
	if first:
		vp.free()
		return null
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var c := box.get_center()
	var r := maxf(box.size.length() * 0.5, 0.2)
	cam.size = r * 2.1
	cam.position = c + Vector3(0, r * 0.9, r * 1.6)
	vp.add_child(cam)
	cam.look_at_from_position(cam.position, c, Vector3.UP)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	vp.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.6)
	vp.add_child(env)
	host.add_child(vp)
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img
