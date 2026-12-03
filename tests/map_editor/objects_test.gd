extends Node
## Map editor objects: on a copy of a map's plan (MAP, default green) - place a crate, drag it
## (follows the ground), turn a house, copy, delete, undo / redo, inspector edit, save; checks
## each and prints "objects: N/N ok". OUT=<png>: a shot with a selection.
const View := preload("res://addons/n64_map_editor/map_view.gd")
const Objects := preload("res://addons/n64_map_editor/map_objects.gd")

var ok := 0
var n := 0


func check(what: String, cond: bool) -> void:
	n += 1
	if cond:
		ok += 1
	else:
		print("FAIL ", what)


func _ready() -> void:
	var v: Control = View.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(v)
	await get_tree().process_frame
	var want := OS.get_environment("MAP") if OS.get_environment("MAP") != "" else "green"
	for i in v._maps.size():
		if v._maps[i].id == want:
			v._map_pick.select(i)
			v._open(i)
	var doc: RefCounted = v.doc
	# (work on a copy: never write the real plan)
	doc.path = OS.get_cache_dir().path_join("map_objects_test.json") if OS.get_environment("SAVE_TO") == "" else OS.get_environment("SAVE_TO")
	var plan: Dictionary = doc.plan
	var props0: int = plan["props"].size()
	v._set_tool(v.Tool.PLACE)
	v._palette.select(v._palette_entries.find("prop:crate"))
	var c := Vector2i(doc.size.x / 2, doc.size.y / 2)
	v._hover = c
	v._obj_press(Vector2.ZERO)
	check("placed", plan["props"].size() == props0 + 1)
	var ref: Array = v._sel
	var o: Dictionary = Objects.get_obj(plan, ref)
	check("placed at tile middle", Objects.centre(o) == doc.centre(c))
	check("placed on ground", is_equal_approx(float(o["y"]), doc.height(0, c)))
	# move (as a drag does) across tiles: height follows the ground
	v._drag_follow = true
	v._move_sel(Vector2(3, 0))
	var c2: Vector2i = doc.tile_at(Objects.centre(o))
	check("moved", Objects.centre(o) == doc.centre(c) + Vector2(3, 0))
	check("follows ground", is_equal_approx(float(o["y"]), doc.height(0, c2)))
	# undo the move, redo
	v._push_undo()
	v._move_sel(Vector2(0, 2))
	v._undo_step(false)
	check("undo move", Objects.centre(Objects.get_obj(plan, ref)) == doc.centre(c) + Vector2(3, 0))
	v._undo_step(true)
	check("redo move", Objects.centre(Objects.get_obj(plan, ref)) == doc.centre(c) + Vector2(3, 2))
	# copy + delete
	v._obj_copy()
	check("copied", plan["props"].size() == props0 + 2)
	var k := InputEventKey.new()
	k.keycode = KEY_DELETE
	v._obj_key(k)
	check("deleted", plan["props"].size() == props0 + 1 and v._sel.is_empty())
	# a house: turn four times = where it was; door turned
	if plan["houses"].size() > 0:
		v._select(["houses", 0])
		var h: Dictionary = plan["houses"][0]
		var r0: Array = (h["rect"] as Array).duplicate()
		var d0: Array = (h["door"] as Array).duplicate()
		k.keycode = KEY_R
		v._obj_key(k)
		check("turned door side", String(h["door"][2]) != String(d0[2]))
		for i in 3:
			v._obj_key(k)
		var same := true
		for i in 4:
			same = same and is_equal_approx(float(h["rect"][i]), float(r0[i]))
		for i in 2:
			same = same and is_equal_approx(float(h["door"][i]), float(d0[i]))
		check("four turns home %s %s / %s %s" % [h["rect"], h["door"], r0, d0], same and h["door"][2] == d0[2])
		v._obj_edited("storeys", 2)
		check("inspector edit", int(h["storeys"]) == 2)
		v._undo_step(false)
		h = plan["houses"][0]  # (undo restores copies)
		check("inspector undo", int(h["storeys"]) == int(JSON.parse_string(FileAccess.get_file_as_string(v._maps[v._map_pick.selected].path))["houses"][0]["storeys"]))
	# pick by ray: the crate under the camera's view of its middle
	v._select([])
	var bx: AABB = v._obj_box(ref)
	var sp: Vector2 = v._cam.unproject_position(bx.get_center())
	var got: Array = v._pick_object(sp)
	check("ray picks something", not got.is_empty())
	v._select(ref)
	check("save", doc.save() == OK)
	var back: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(doc.path))
	check("saved crate", back["props"].size() == props0 + 1)
	if OS.get_environment("OUT") != "":
		for i in 20:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT"))
	print("objects: %d/%d ok" % [ok, n])
	get_tree().quit()
