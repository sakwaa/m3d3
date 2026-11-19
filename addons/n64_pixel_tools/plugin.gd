@tool
extends EditorPlugin
## Pixel Tools (editor only): pixel-art rooms (LevelData.pixel_mode).
## - Inspector: a thumbnail picker for PixelSurface.image (the converted library); a "Build
##   palette" button on LevelData (renders the saved zone in a child process -
##   room_palette.tscn - and assigns the result).
## - Moss brush (toolbar toggle in the 3D view): with a pixel-room LevelRoot selected, click /
##   drag paints moss spots (LevelData.pixel_moss_spots); Shift erases. Undoable.
## - Library upkeep: N64 surface textures under res://textures (SURFACE_DIRS) converted into
##   the pixel library (game/pixel/textures/<folder>/<name>.png, PixelTextureConvert) when
##   new or newer than their converted copy - on enable and whenever the file system changes.
## - Any edit to a pixel-room level, brush look, sign or setting rebuilds the room's preview.

const LIBRARY := "res://game/pixel/textures"
const SOURCES := "res://textures"
## Library folders: the surface materials (not plants, signs, effects, hi-res copies...).
const SURFACE_DIRS := ["brick", "concrete", "grass", "ground", "rock", "roof", "stairs", "tiles", "wood", "metal", "fabric"]

var _inspector: EditorInspectorPlugin
var _moss_button: Button
var _moss_radius := 0.6
var _painting := false
var _stroke_before := PackedVector4Array()
var _root: LevelRoot
var _converting := false


func _enter_tree() -> void:
	_inspector = preload("res://addons/n64_pixel_tools/pixel_inspector.gd").new()
	_inspector.plugin = self
	add_inspector_plugin(_inspector)
	_moss_button = Button.new()
	_moss_button.text = "Moss brush"
	_moss_button.toggle_mode = true
	_moss_button.tooltip_text = "Paint moss on a pixel-art room (LevelRoot selected): drag to paint, Shift to erase."
	_moss_button.flat = true
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _moss_button)
	EditorInterface.get_inspector().property_edited.connect(_on_property_edited)
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(_update_library)
	_update_library.call_deferred()


func _exit_tree() -> void:
	remove_inspector_plugin(_inspector)
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _moss_button)
	_moss_button.queue_free()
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

func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if not _moss_button.button_pressed or _root == null or _root.data == null or not _root.data.pixel_mode:
		return AFTER_GUI_INPUT_PASS
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_painting = true
			_stroke_before = _root.data.pixel_moss_spots.duplicate()
			_paint(camera, mb.position, mb.shift_pressed)
		else:
			_painting = false
			var after := _root.data.pixel_moss_spots.duplicate()
			var ur := get_undo_redo()
			ur.create_action("Paint moss")
			ur.add_do_property(_root.data, &"pixel_moss_spots", after)
			ur.add_undo_property(_root.data, &"pixel_moss_spots", _stroke_before)
			ur.add_do_method(_root, &"queue_pixel_room")
			ur.add_undo_method(_root, &"queue_pixel_room")
			ur.commit_action(false)
		return AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion and _painting:
		_paint(camera, (event as InputEventMouseMotion).position, (event as InputEventMouseMotion).shift_pressed)
		return AFTER_GUI_INPUT_STOP
	return AFTER_GUI_INPUT_PASS


func _paint(camera: Camera3D, at: Vector2, erase: bool) -> void:
	var hit := _root.raycast(camera.project_ray_origin(at), camera.project_ray_normal(at))
	if hit.is_empty():
		return
	var p: Vector3 = _root.global_transform.affine_inverse() * (hit.position as Vector3)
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
	_root.queue_pixel_room()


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
