@tool
extends EditorInspectorPlugin
## Pixel Tools' inspector parts: PixelSurface.image as a thumbnail picker over the pixel
## library; a "Build palette" button at the top of LevelData's Pixel art group.

var plugin: EditorPlugin


func _can_handle(object: Object) -> bool:
	return object is PixelSurface or object is LevelData


func _parse_property(object: Object, _type: Variant.Type, name: String, _hint: PropertyHint, _hint_string: String,
		_usage: int, _wide: bool) -> bool:
	if object is PixelSurface and (name == "image" or name == "moss_image"):
		add_property_editor(name, ImagePicker.new())
		return true
	if object is LevelData and name == "pixel_mode":
		var b := Button.new()
		b.text = "Build palette (from the saved zone)"
		b.tooltip_text = "Renders the room as the game draws it (a separate run, ~10 s) and builds its 32-colour palette."
		b.pressed.connect(func(): plugin.build_palette(object))
		add_custom_control(b)
	return false


## A library image picker: the current image's thumbnail and id; click for a grid of all.
class ImagePicker extends EditorProperty:
	var _button := Button.new()
	var _popup: PopupPanel
	var _list: ItemList

	func _init() -> void:
		_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_button.expand_icon = false
		_button.clip_text = true
		_button.pressed.connect(_open)
		add_child(_button)
		add_focusable(_button)

	func _update_property() -> void:
		var id: String = get_edited_object().get(get_edited_property())
		_button.text = id if id != "" else "(none: pattern on the colour)"
		_button.icon = _thumb(id, 32)

	static func _thumb(id: String, size: int) -> Texture2D:
		var tex := PixelSurface.load_image(id)
		if tex == null:
			return null
		var img := tex.get_image()
		if img == null:
			return null
		img = img.duplicate()
		if img.is_compressed():
			img.decompress()
		img.resize(size, size, Image.INTERPOLATE_NEAREST)
		return ImageTexture.create_from_image(img)

	func _open() -> void:
		if _popup == null:
			_popup = PopupPanel.new()
			_list = ItemList.new()
			_list.max_columns = 0
			_list.icon_mode = ItemList.ICON_MODE_TOP
			_list.fixed_icon_size = Vector2i(64, 64)
			_list.fixed_column_width = 96
			_list.custom_minimum_size = Vector2(720, 480)
			_list.item_activated.connect(_pick)
			_list.item_selected.connect(_pick)
			_popup.add_child(_list)
			add_child(_popup)
		_list.clear()
		_list.add_item("(none)")
		_list.set_item_metadata(0, "")
		for id in _library():
			var i := _list.add_item(id.get_file(), _thumb(id, 64))
			_list.set_item_metadata(i, id)
			_list.set_item_tooltip(i, id)
		_popup.popup_centered()

	func _pick(index: int) -> void:
		emit_changed(get_edited_property(), _list.get_item_metadata(index))
		_popup.hide()

	static func _library() -> PackedStringArray:
		var out := PackedStringArray()
		var root := DirAccess.open(PixelSurface.LIBRARY)
		if root == null:
			return out
		for folder in root.get_directories():
			var d := DirAccess.open(PixelSurface.LIBRARY.path_join(folder))
			for f in d.get_files():
				if f.ends_with(".png"):
					out.append(folder + "/" + f.get_basename())
		out.sort()
		return out
