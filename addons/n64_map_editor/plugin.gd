@tool
extends EditorPlugin
## The Map main screen (beside 2D / 3D / Script / Paint): the tactics maps in 3D as the game's
## camera sees them, edited in place (map_view.gd). Editor only (stripped from exports like the
## other tool addons).

const View := preload("res://addons/n64_map_editor/map_view.gd")

var _view: Control


func _enter_tree() -> void:
	_view = View.new()
	EditorInterface.get_editor_main_screen().add_child(_view)
	_make_visible(false)


func _exit_tree() -> void:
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
