extends Node
## ZonePairing: two zones (scenes in user://) with Passage nodes leading to each other get
## matching spawns both ways; a passage with no way back is reported. ZONEPAIR PASS / FAIL.
##   tools/godot_run.sh --headless --path . tests/tools/zone_pairing_test.tscn

func _zone(path: String, targets: Array) -> void:
	var root := Node3D.new()
	root.name = path.get_file().get_basename()
	for t in targets:
		var p := Passage.new()
		p.name = "To" + String(t).get_file().get_basename()
		p.target_zone = t
		root.add_child(p)
		p.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, path)
	root.free()


func _ready() -> void:
	var a := "user://pair_a.tscn"
	var b := "user://pair_b.tscn"
	var c := "user://pair_c.tscn"
	_zone(a, [b, c])
	_zone(b, [a])
	_zone(c, [])
	var ra := (load(a) as PackedScene).instantiate()
	var res := ZonePairing.pair_all(ra, a)
	for l in res.lines:
		print("  ", l)
	var pa: Passage = ra.get_node("Topair_b")
	var rb := (ResourceLoader.load(b, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var pb: Passage = rb.get_node("Topair_a")
	print("a->b spawn %s target %s | b->a spawn %s target %s" % [pa.spawn_id, pa.target_spawn, pb.spawn_id, pb.target_spawn])
	var ok: bool = pa.target_spawn == pb.spawn_id and pb.target_spawn == pa.spawn_id and pa.spawn_id == &"from_pair_b" and not res.ok
	print("ZONEPAIR %s" % ("PASS" if ok else "FAIL"))
	ra.free()
	rb.free()
	get_tree().quit(0 if ok else 1)
