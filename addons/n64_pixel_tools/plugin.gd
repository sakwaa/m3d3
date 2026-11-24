@tool
extends EditorPlugin
## Pixel Tools (editor only): pixel-art rooms (LevelData.pixel_mode).
## - Inspector: a thumbnail picker for PixelSurface.image (the converted library); a "Build
##   palette" button on LevelData (renders the saved zone in a child process -
##   room_palette.tscn - and assigns the result).
## - Pixel brushes (a menu in the 3D view's toolbar), with a pixel-room LevelRoot selected:
##   moss (Shift erases), raise / lower / smooth / flatten the ground grid, grass in / out,
##   pond (a click places one: water brush + the bowl sculpted). [ / ] radius. Undoable.
## - Library upkeep: N64 surface textures under res://textures (SURFACE_DIRS) converted into
##   the pixel library (game/pixel/textures/<folder>/<name>.png, PixelTextureConvert) when
##   new or newer than their converted copy - on enable and whenever the file system changes.
## - Any edit to a pixel-room level, brush look, sign or setting rebuilds the room's preview.

const LIBRARY := "res://game/pixel/textures"
const SOURCES := "res://textures"
## Library folders: the surface materials (not plants, signs, effects, hi-res copies...).
const SURFACE_DIRS := ["brick", "concrete", "grass", "ground", "rock", "roof", "stairs", "tiles", "wood", "metal", "fabric"]

var _inspector: EditorInspectorPlugin
var _moss_button: OptionButton
var _moss_radius := 0.6
## Brush modes (the 3D view's toolbar menu).
enum Mode { OFF, MOSS, RAISE, LOWER, SMOOTH, FLATTEN, GRASS, ERASE_GRASS, POND, TILE_NEW, TILE_RAISE, TILE_LOWER, TILE_LEVEL, TILE_PAINT, TREES }
var _radius := {Mode.MOSS: 0.6, Mode.RAISE: 1.5, Mode.LOWER: 1.5, Mode.SMOOTH: 1.5, Mode.FLATTEN: 1.5, Mode.GRASS: 1.0, Mode.ERASE_GRASS: 1.0, Mode.POND: 4.0,
	Mode.TILE_RAISE: 0.0, Mode.TILE_LOWER: 0.0, Mode.TILE_LEVEL: 0.0, Mode.TILE_PAINT: 0.0, Mode.TREES: 3.0}
## Tree scatter: metres kept between trees, and their heights.
const TREE_SPACING := 2.4
const TREE_HEIGHT := Vector2(3.6, 6.0)
const TILE_MODES := [Mode.TILE_NEW, Mode.TILE_RAISE, Mode.TILE_LOWER, Mode.TILE_LEVEL, Mode.TILE_PAINT]
var _kind_button: OptionButton
var _tiles_done := {}  # (this stroke's tiles: a drag raises each once)
var _level_to := 0
var _flatten_at := Vector3.ZERO
var _before := {}  # (stroke undo: property -> value before)
var _painting := false
var _stroke_before := PackedVector4Array()
var _root: LevelRoot
var _converting := false


func _enter_tree() -> void:
	_inspector = preload("res://addons/n64_pixel_tools/pixel_inspector.gd").new()
	_inspector.plugin = self
	add_inspector_plugin(_inspector)
	_moss_button = OptionButton.new()
	for label in ["Pixel brush: off", "Moss (Shift erases)", "Raise ground", "Lower ground", "Smooth ground", "Flatten ground",
			"Grass in", "Grass out", "Pond (click)", "New tile terrain (click)", "Tile raise (Shift: 2)", "Tile lower (Shift: 2)",
			"Tile level (to the first)", "Tile paint kind", "Trees (scatter; Shift clears)"]:
		_moss_button.add_item(label)
	_moss_button.tooltip_text = "Pixel-art room brushes (LevelRoot selected). Drag to paint / sculpt; the ground is the grid brush under the cursor. Pond: click to place one. [ / ] change the radius."
	_moss_button.flat = true
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _moss_button)
	_kind_button = OptionButton.new()
	for k in TileTerrain.KIND_NAMES:
		_kind_button.add_item(k)
	_kind_button.tooltip_text = "Tile paint: the kind of tile painted."
	_kind_button.flat = true
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _kind_button)
	EditorInterface.get_inspector().property_edited.connect(_on_property_edited)
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(_update_library)
	_update_library.call_deferred()


func _exit_tree() -> void:
	remove_inspector_plugin(_inspector)
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _moss_button)
	_moss_button.queue_free()
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _kind_button)
	_kind_button.queue_free()
	if EditorInterface.get_inspector().property_edited.is_connected(_on_property_edited):
		EditorInterface.get_inspector().property_edited.disconnect(_on_property_edited)
	var fs := EditorInterface.get_resource_filesystem()
	if fs.filesystem_changed.is_connected(_update_library):
		fs.filesystem_changed.disconnect(_update_library)


func _handles(object: Object) -> bool:
	return object is LevelRoot


func _edit(object: Object) -> void:
	_root = object as LevelRoot


## Edits in the inspector: the pixel room's preview rebuilt.
func _on_property_edited(_property: String) -> void:
	var obj := EditorInterface.get_inspector().get_edited_object()
	if obj is LevelRoot or obj is LevelData or obj is LevelBrush or obj is PixelSurface or obj is PixelSign:
		refresh_rooms()


## Every pixel-room LevelRoot in the edited scene rebuilt (a moment later).
func refresh_rooms() -> void:
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null:
		return
	for lr in ([scene] if scene is LevelRoot else []) + scene.find_children("*", "Node3D", true, false):
		if lr is LevelRoot:
			(lr as LevelRoot).queue_pixel_room()


# --- moss brush ---------------------------------------------------------------------------

func _mode() -> Mode:
	return _moss_button.selected as Mode


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	var mode := _mode()
	if mode == Mode.OFF or _root == null or _root.data == null or not _root.data.pixel_mode:
		return AFTER_GUI_INPUT_PASS
	if event is InputEventKey and (event as InputEventKey).pressed and ((event as InputEventKey).keycode in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT]):
		if mode in TILE_MODES:
			# (tiles: whole tiles round the one under the cursor)
			_radius[mode] = maxf(0.0, _radius.get(mode, 0.0) + (-1.2 if (event as InputEventKey).keycode == KEY_BRACKETLEFT else 1.2))
		else:
			_radius[mode] = maxf(0.2, _radius[mode] * (0.8 if (event as InputEventKey).keycode == KEY_BRACKETLEFT else 1.25))
		print("Pixel Tools: radius %.2f m" % _radius[mode])
		return AFTER_GUI_INPUT_STOP
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_painting = true
			_begin_stroke(mode)
			var hit := _hit(camera, mb.position)
			if not hit.is_empty():
				_flatten_at = hit.p
				_apply(mode, hit, mb.shift_pressed)
		else:
			_painting = false
			_end_stroke(mode)
		return AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion and _painting and mode != Mode.POND and mode != Mode.TILE_NEW:
		var hit := _hit(camera, (event as InputEventMouseMotion).position)
		if not hit.is_empty():
			_apply(mode, hit, (event as InputEventMouseMotion).shift_pressed)
		return AFTER_GUI_INPUT_STOP
	return AFTER_GUI_INPUT_PASS


## The level under the cursor: point (level space) and brush.
func _hit(camera: Camera3D, at: Vector2) -> Dictionary:
	var hit := _root.raycast(camera.project_ray_origin(at), camera.project_ray_normal(at))
	if hit.is_empty():
		return {}
	return {p = _root.global_transform.affine_inverse() * (hit.position as Vector3), brush = hit.brush}


## The ground grid under a point: the hit brush if it's a grid, else the first grid brush.
func _ground(hit: Dictionary) -> LevelBrush:
	var b: LevelBrush = hit.brush
	if b and b.shape == BrushShapes.Shape.GRID:
		return b
	for gb in _root.data.brushes:
		if gb and gb.shape == BrushShapes.Shape.GRID and gb.segments > 8:
			return gb
	return null


func _begin_stroke(mode: Mode) -> void:
	_before.clear()
	match mode:
		Mode.MOSS:
			_before[[_root.data, &"pixel_moss_spots"]] = _root.data.pixel_moss_spots.duplicate()
		Mode.GRASS, Mode.ERASE_GRASS:
			_before[[_root.data, &"pixel_grass_spots"]] = _root.data.pixel_grass_spots.duplicate()
		Mode.POND, Mode.TILE_NEW, Mode.TREES:
			_before[[_root.data, &"brushes"]] = _root.data.brushes.duplicate()
	if mode in [Mode.RAISE, Mode.LOWER, Mode.SMOOTH, Mode.FLATTEN, Mode.POND]:
		for b in _root.data.brushes:
			if b and b.shape == BrushShapes.Shape.GRID:
				_before[[b, &"vertices"]] = b.vertices.duplicate()
	_tiles_done = {}
	if mode in TILE_MODES and mode != Mode.TILE_NEW:
		for b in _root.data.brushes:
			if b and b.pixel and b.pixel.terrain:
				var tt: TileTerrain = b.pixel.terrain
				_before[[tt, &"heights"]] = tt.heights.duplicate()
				_before[[tt, &"kinds"]] = tt.kinds.duplicate()
				for prop in [&"vertices", &"face_indices", &"face_counts"]:
					_before[[b, prop]] = (b.get(prop) as Variant).duplicate()


func _apply(mode: Mode, hit: Dictionary, shift: bool) -> void:
	var p: Vector3 = hit.p
	var r: float = _radius.get(mode, 1.0)
	match mode:
		Mode.MOSS:
			_paint_moss(p, shift)
		Mode.GRASS:
			PixelEdit.paint_grass(_root.data, p, r, shift)
		Mode.ERASE_GRASS:
			PixelEdit.paint_grass(_root.data, p, r, true)
		Mode.RAISE, Mode.LOWER, Mode.SMOOTH, Mode.FLATTEN:
			var g := _ground(hit)
			var kind: PixelEdit.Sculpt = {Mode.RAISE: PixelEdit.Sculpt.RAISE, Mode.LOWER: PixelEdit.Sculpt.LOWER,
				Mode.SMOOTH: PixelEdit.Sculpt.SMOOTH, Mode.FLATTEN: PixelEdit.Sculpt.FLATTEN}[mode]
			var at := Vector3(p.x, _flatten_at.y, p.z) if mode == Mode.FLATTEN else p
			if g and PixelEdit.sculpt(g, at, r, 0.05, kind):
				_root.call(&"_mark_dirty", g) if _root.has_method(&"_mark_dirty") else null
		Mode.POND:
			var g := _ground(hit)
			if g:
				PixelEdit.add_pond(_root.data, g, Vector2(p.x, p.z), r)
				_root.call(&"_mark_dirty", g) if _root.has_method(&"_mark_dirty") else null
		Mode.TREES:
			_scatter_trees(p, r, shift)
		Mode.TILE_NEW:
			var nb := PixelEdit.add_terrain(_root.data, p)
			_root.call(&"_mark_dirty", nb) if _root.has_method(&"_mark_dirty") else null
		Mode.TILE_RAISE, Mode.TILE_LOWER, Mode.TILE_LEVEL, Mode.TILE_PAINT:
			var tb := PixelEdit.terrain_brush(_root.data, hit.brush)
			if tb == null:
				return
			var tt: TileTerrain = tb.pixel.terrain
			if _tiles_done.is_empty():
				_level_to = tt.height_at(tt.tile_at(tb.transform.affine_inverse() * p))
			var tm: PixelEdit.Tile = {Mode.TILE_RAISE: PixelEdit.Tile.RAISE, Mode.TILE_LOWER: PixelEdit.Tile.LOWER,
				Mode.TILE_LEVEL: PixelEdit.Tile.LEVEL, Mode.TILE_PAINT: PixelEdit.Tile.PAINT}[mode]
			if PixelEdit.tile_edit(tb, p, r, tm, 2 if shift else 1, _level_to, _kind_button.selected, _tiles_done):
				_root.call(&"_mark_dirty", tb) if _root.has_method(&"_mark_dirty") else null
	_root.queue_pixel_room()


## Trees: a few tries at a spot within `r` of `p` that's clear of other trees, each stood on
## the ground straight below it (not on water, a roof or a steep face); Shift clears them.
func _scatter_trees(p: Vector3, r: float, clear: bool) -> void:
	if clear:
		for b in PixelEdit.trees_near(_root.data, p, r):
			_root.data.remove_brush(b)
		return
	var to_world := _root.global_transform
	for i in 3:
		var a := randf() * TAU
		var d := sqrt(randf()) * r
		var at := p + Vector3(cos(a) * d, 0.0, sin(a) * d)
		if not PixelEdit.trees_near(_root.data, at, TREE_SPACING).is_empty():
			continue
		var from := to_world * (at + Vector3.UP * 30.0)
		var hit := _root.raycast(from, (to_world.basis * Vector3.DOWN).normalized())
		if hit.is_empty() or (hit.normal as Vector3).y < 0.8:
			continue
		var hb: LevelBrush = hit.brush
		if hb and hb.pixel and (hb.pixel.water or hb.pixel.tree):
			continue
		var foot := to_world.affine_inverse() * (hit.position as Vector3)
		PixelEdit.add_tree(_root.data, foot, randf_range(TREE_HEIGHT.x, TREE_HEIGHT.y))


func _end_stroke(mode: Mode) -> void:
	if _before.is_empty():
		return
	var ur := get_undo_redo()
	ur.create_action("Pixel brush: %s" % _moss_button.get_item_text(mode))
	for key in _before:
		var obj: Object = key[0]
		var prop: StringName = key[1]
		var now = obj.get(prop)
		ur.add_do_property(obj, prop, now.duplicate() if now is Array or now is PackedVector3Array or now is PackedVector4Array or now is PackedInt32Array or now is PackedByteArray else now)
		ur.add_undo_property(obj, prop, _before[key])
	ur.add_do_method(_root, &"queue_pixel_room")
	ur.add_undo_method(_root, &"queue_pixel_room")
	ur.commit_action(false)
	_before.clear()


func _paint_moss(p: Vector3, erase: bool) -> void:
	var spots := _root.data.pixel_moss_spots
	if erase:
		var kept := PackedVector4Array()
		for s in spots:
			if Vector3(s.x, s.y, s.z).distance_to(p) > maxf(s.w, _moss_radius):
				kept.append(s)
		_root.data.pixel_moss_spots = kept
	else:
		for s in spots:
			if Vector3(s.x, s.y, s.z).distance_to(p) < _moss_radius * 0.5:
				return  # (close to one already: a drag doesn't pile spots up)
		spots.append(Vector4(p.x, p.y, p.z, _moss_radius))
		_root.data.pixel_moss_spots = spots


# --- palette ------------------------------------------------------------------------------

## Renders the saved zone in a child process and assigns the palette it builds.
func build_palette(data: LevelData) -> void:
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null or scene.scene_file_path == "":
		push_warning("Pixel Tools: save the zone first (the palette is made from the saved scene).")
		return
	var path := scene.scene_file_path
	var out := path.get_basename() + "_palette.png"
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--resolution", "1280x960",
		"res://addons/n64_pixel_tools/room_palette.tscn", "--", path, out])
	var output := []
	print("Pixel Tools: building the palette for %s ..." % path)
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	if code != 0 or not FileAccess.file_exists(out):
		push_warning("Pixel Tools: palette build failed (%d): %s" % [code, "\n".join(output).right(800)])
		return
	EditorInterface.get_resource_filesystem().update_file(out)
	var img := Image.load_from_file(ProjectSettings.globalize_path(out))
	var tex := ImageTexture.create_from_image(img)
	if ResourceLoader.exists(out):
		tex = load(out) as Texture2D
	var ur := get_undo_redo()
	ur.create_action("Build pixel palette")
	ur.add_do_property(data, &"pixel_palette", tex)
	ur.add_undo_property(data, &"pixel_palette", data.pixel_palette)
	ur.commit_action()
	print("Pixel Tools: palette %s assigned." % out)


# --- library ------------------------------------------------------------------------------

## N64 textures -> the pixel library, where missing or out of date.
func _update_library() -> void:
	if _converting:
		return
	_converting = true
	var conv = load("res://addons/n64_pixel_tools/PixelTextureConvert.cs").new()
	var done := 0
	for src in _sources(SOURCES):
		var folder := src.get_base_dir().get_file()
		var tex_name := src.get_file().get_basename()
		var dst := LIBRARY.path_join(folder).path_join(tex_name + ".png")
		var dst_abs := ProjectSettings.globalize_path(dst)
		if FileAccess.file_exists(dst_abs) and FileAccess.get_modified_time(dst_abs) >= FileAccess.get_modified_time(ProjectSettings.globalize_path(src)):
			continue
		var tex := load(src) as Texture2D
		var img := tex.get_image() if tex else null
		if img == null:
			continue
		DirAccess.make_dir_recursive_absolute(dst_abs.get_base_dir())
		var out: Image = conv.Convert(img, conv.KindOf(tex_name))
		if out.save_png(dst_abs) == OK:
			done += 1
	_converting = false
	if done > 0:
		print("Pixel Tools: %d texture(s) converted into the pixel library." % done)
		EditorInterface.get_resource_filesystem().scan.call_deferred()
	_keep_lossless.call_deferred()


## Pixel images keep their exact texels: lossless, no mipmaps, 3D detection off. Godot's
## "detect 3D" turns a texture first used on a 3D surface into VRAM-compressed with mipmaps
## (the palette's colours shift, texels smear); any pixel image found that way is set back
## and reimported. (tools/pixel/fix_imports.py does the same outside the editor.)
func _keep_lossless() -> void:
	var fix := PackedStringArray()
	for imp in _imports(LIBRARY.get_base_dir()):
		var text := FileAccess.get_file_as_string(imp)
		if not (text.contains("compress/mode=1") or text.contains("compress/mode=2") or text.contains("mipmaps/generate=true") or text.contains("detect_3d/compress_to=1")):
			continue
		var cf := ConfigFile.new()
		if cf.load(imp) != OK:
			continue
		cf.set_value("params", "compress/mode", 0)
		cf.set_value("params", "mipmaps/generate", false)
		cf.set_value("params", "detect_3d/compress_to", 0)
		cf.save(imp)
		fix.append(imp.trim_suffix(".import"))
	if not fix.is_empty():
		print("Pixel Tools: %d pixel image(s) set back to lossless (no mipmaps, no 3D detection)." % fix.size())
		EditorInterface.get_resource_filesystem().reimport_files(fix)


static func _imports(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for sub in d.get_directories():
		out.append_array(_imports(dir.path_join(sub)))
	for f in d.get_files():
		if f.ends_with(".png.import"):
			out.append(dir.path_join(f))
	return out


static func _sources(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for sub in d.get_directories():
		if dir == SOURCES and not sub in SURFACE_DIRS:
			continue
		out.append_array(_sources(dir.path_join(sub)))
	for f in d.get_files():
		if f.ends_with(".res"):
			out.append(dir.path_join(f))
	return out
