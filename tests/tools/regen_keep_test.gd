extends Node
## RegenKeep: a generated level rebuilt after editor edits keeps them (an added brush, a moved
## one, a deleted one) and takes the rebuild's for the rest. Prints REGEN PASS / FAIL.
##   tools/godot_run.sh --headless --path . tests/tools/regen_keep_test.tscn

func _gen() -> LevelData:
	var d := LevelData.new()
	for i in 4:
		var b := LevelBrush.new()
		b.shape = BrushShapes.Shape.BLOCK
		b.size = Vector3.ONE
		b.tag = &"crate"
		b.transform = Transform3D(Basis.IDENTITY, Vector3(i * 2.0, 0, 0))
		b.ensure_geometry()
		d.brushes.append(b)
	return d


func _ready() -> void:
	var path := OS.get_user_data_dir().path_join("regen_test_level.res")
	var d := _gen()
	RegenKeep.rebuild(d, path)  # (first build: stamps)
	ResourceSaver.save(d, path)
	# editor: move crate#1, delete crate#2, add a brush
	var e := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as LevelData
	var list := e.brushes.duplicate()
	list[1].transform.origin.y = 3.0
	list.remove_at(2)
	var added := LevelBrush.new()
	added.tag = &"mine"
	added.shape = BrushShapes.Shape.BLOCK
	added.size = Vector3(2, 2, 2)
	added.ensure_geometry()
	list.append(added)
	e.brushes = list
	ResourceSaver.save(e, path)
	# rebuild
	var r := _gen()
	var rep := RegenKeep.rebuild(r, path)
	var tags := []
	var moved_ok := false
	for b in r.brushes:
		tags.append(String(b.tag))
		if b.get_meta(RegenKeep.KEY, "") == "crate#1" and is_equal_approx(b.transform.origin.y, 3.0):
			moved_ok = true
	print("report ", rep, " tags ", tags)
	var ok: bool = rep.kept == 1 and rep.edited == 1 and rep.deleted == 1 and r.brushes.size() == 4 and moved_ok and "mine" in tags
	# and a second rebuild with nothing changed keeps the same
	ResourceSaver.save(r, path)
	var r2 := _gen()
	var rep2 := RegenKeep.rebuild(r2, path)
	print("again ", rep2, " ", r2.brushes.size())
	ok = ok and r2.brushes.size() == 4
	print("REGEN %s" % ("PASS" if ok else "FAIL"))
	DirAccess.remove_absolute(path)
	get_tree().quit(0 if ok else 1)
