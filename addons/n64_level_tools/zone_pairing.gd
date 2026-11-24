@tool
class_name ZonePairing
extends RefCounted
## Links this zone's passages with the zones they lead to, both ways: every passage here (a
## passage brush or a Passage node) that names a target zone is paired with a passage there
## that leads back here (in name order, when there are several between the same two zones),
## and their spawns are named to match - this one's spawn_id "from_<there>" and target_spawn
## "from_<here>", the other the other way round - so walking through either arrives at the
## other. The other zone is saved (its level file, or its scene for Passage nodes); one open
## in the editor is left alone (it would be saved over). A passage with no way back is
## reported: place one there leading here, then run it again. Project > Tools > M3D World >
## Link Passages.

## Pairs `scene_root`'s passages (the scene saved at `path`). Returns report lines; ok = every
## passage paired.
static func pair_all(scene_root: Node, path: String) -> Dictionary:
	var lines := PackedStringArray()
	var mine := _passages(scene_root)
	var by_target := {}
	for p in mine:
		var t: String = p.target
		if t == "" or t == path:
			continue
		if not by_target.has(t):
			by_target[t] = []
		by_target[t].append(p)
	var open := EditorInterface.get_open_scenes() if Engine.is_editor_hint() else PackedStringArray()
	var ok := true
	var here := path.get_file().get_basename()
	for t: String in by_target:
		var there := t.get_file().get_basename()
		if not ResourceLoader.exists(t):
			lines.append("%s: no such zone" % t)
			ok = false
			continue
		if t in open:
			lines.append("%s is open in the editor: close it and run again (it would be saved over)" % t)
			ok = false
			continue
		var packed := load(t) as PackedScene
		var other := packed.instantiate()
		var back: Array = _passages(other).filter(func(p): return p.target == path)
		var ours: Array = by_target[t]
		ours.sort_custom(func(a, b): return a.name < b.name)
		back.sort_custom(func(a, b): return a.name < b.name)
		var touched_data := {}
		var touched_nodes := false
		for i in ours.size():
			var a: Dictionary = ours[i]
			if i >= back.size():
				lines.append("%s -> %s: no passage there leads back here - place one, then run again" % [a.name, there])
				ok = false
				continue
			var b: Dictionary = back[i]
			var n := "" if ours.size() == 1 else "_%d" % (i + 1)
			_name_spawns(a, StringName("from_" + there + n), StringName("from_" + here + n))
			_name_spawns(b, StringName("from_" + here + n), StringName("from_" + there + n))
			if b.has("data"):
				touched_data[b.data] = true
			else:
				touched_nodes = true
			lines.append("%s <-> %s:%s  (spawns from_%s%s / from_%s%s)" % [a.name, there, b.name, there, n, here, n])
		for d: LevelData in touched_data:
			if d.resource_path != "" and not d.resource_path.contains("::"):
				ResourceSaver.save(d, d.resource_path)
			else:
				touched_nodes = true  # (the level lives in the scene: save the scene)
		if touched_nodes:
			var re := PackedScene.new()
			if re.pack(other) == OK:
				ResourceSaver.save(re, t)
		other.free()
	if mine.filter(func(p): return p.target != "").is_empty():
		lines.append("No passages here lead anywhere yet.")
	return {ok = ok, lines = lines}


## Every passage in `root`: brushes of its levels and Passage nodes. Each {name, target,
## brush | node, data}.
static func _passages(root: Node) -> Array:
	var out := []
	for n in [root] + root.find_children("*", "", true, false):
		if n is LevelRoot and (n as LevelRoot).data:
			for b in (n as LevelRoot).data.brushes:
				if b and b.passage:
					out.append({name = String(b.tag), target = b.passage.target_zone, brush = b, data = (n as LevelRoot).data})
		elif n is Passage:
			out.append({name = String(n.name), target = (n as Passage).target_zone, node = n})
	return out


static func _name_spawns(p: Dictionary, spawn_id: StringName, target_spawn: StringName) -> void:
	if p.has("brush"):
		p.brush.passage.spawn_id = spawn_id
		p.brush.passage.target_spawn = target_spawn
	else:
		p.node.spawn_id = spawn_id
		p.node.target_spawn = target_spawn
