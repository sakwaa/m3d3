extends SceneTree
## Map editor: every map's plan opened as grids and written back - the same tiles (heights,
## looks) and everything else unchanged.  tools/godot_run.sh --headless --path . --script tests/map_editor/doc_roundtrip.gd
const MapDoc := preload("res://addons/n64_map_editor/map_doc.gd")

func _init() -> void:
	var bad := 0
	for m in MapDoc.maps():
		var d = MapDoc.open(m.id, m.path)
		var tmp := "user://doc_rt_%s.json" % m.id
		d.path = tmp
		d.save()
		var d2 = MapDoc.open(m.id, tmp)
		var same: bool = d.layers[0]["heights"] == d2.layers[0]["heights"] and d.layers[0]["looks"] == d2.layers[0]["looks"]
		var keys_ok := true
		for k in ["props", "features", "houses", "walls", "steps", "exits", "spawn", "title"]:
			if JSON.stringify(d.plan.get(k)) != JSON.stringify(d2.plan.get(k)):
				keys_ok = false
		if not same or not keys_ok:
			bad += 1
			print("DIFF ", m.id, " tiles ", same, " objects ", keys_ok)
	print("map docs round-trip: ", MapDoc.maps().size() - bad, "/", MapDoc.maps().size(), " same")
	quit()
