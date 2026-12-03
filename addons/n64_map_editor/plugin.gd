@tool
extends EditorPlugin
## The Map main screen (beside 2D / 3D / Script / Paint): the tactics maps in 3D as the game's
## camera sees them, edited in place (map_view.gd). Editor only (stripped from exports like the
## other tool addons).

const View := preload("res://addons/n64_map_editor/map_view.gd")

var _view: Control
## In the 3D editor's toolbar while a map's built zone is open: back to that map in the Map tab.
var _edit_btn: Button


func _enter_tree() -> void:
	_view = View.new()
	EditorInterface.get_editor_main_screen().add_child(_view)
	_make_visible(false)
	_edit_btn = Button.new()
	_edit_btn.text = "Edit map"
	_edit_btn.tooltip_text = "Open this zone's plan in the Map tab"
	_edit_btn.flat = true
	_edit_btn.pressed.connect(_edit_map)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _edit_btn)
	scene_changed.connect(_scene_changed)
	_scene_changed(EditorInterface.get_edited_scene_root())


func _exit_tree() -> void:
	if _edit_btn:
		remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _edit_btn)
		_edit_btn.queue_free()
		_edit_btn = null
	if _view:
		_view.queue_free()
		_view = null


func _has_main_screen() -> bool:
	return true


func _get_plugin_name() -> String:
	return "Map"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon(&"GridMap", &"EditorIcons")


func _make_visible(visible: bool) -> void:
	if _view:
		_view.visible = visible


func _edited_map() -> String:
	var root := EditorInterface.get_edited_scene_root()
	return _view.map_of_scene(root.scene_file_path) if root and _view else ""


func _scene_changed(_root: Node) -> void:
	if _edit_btn:
		_edit_btn.visible = _edited_map() != ""


func _edit_map() -> void:
	var id := _edited_map()
	if id == "":
		return
	EditorInterface.set_main_screen_editor("Map")
	_view.open_map(id)
