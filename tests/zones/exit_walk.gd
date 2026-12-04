extends Node
## Walks out of every exit of every tactics zone and back (user, 2026-12-04: "why do we keep
## having issues with linking zones?"). For each Passage: arrive through it (ZoneManager.travel
## to its spawn_id), turn round and walk out through it, check the zone reached is its
## target, then walk back through the passage there that leads home. Prints TRIP OK / FAIL per
## passage and a summary; quits with code 1 if any failed.
##   tools/godot_run.sh --path . tests/pixel/play_override.tscn \
##     ZONE=res://zones/market_tactics/plaza.tscn INJECT=res://tests/zones/exit_walk.gd
## [ONLY=plaza,mill: those zones only (scene names)]
## Rebuild zones first; tools/zone_plan/audit_passages.py is the quick static check.

func _walk_out(pass_node: Node3D) -> Node:
	var p: Actor = ZoneManager.player
	var start: Node = get_tree().current_scene
	p.scripted = true
	var stuck := 0
	var last := p.global_position
	for i in 900:
		if get_tree().current_scene != start or not is_instance_valid(pass_node) or ZoneManager.busy:
			break
		var to := pass_node.global_position - pass_node.global_basis.z * 6.0 - p.global_position
		to.y = 0
		p.intent.move = to.normalized()
		await get_tree().physics_frame
		if i % 60 == 59:
			if p.global_position.distance_to(last) < 0.2:
				stuck += 1
				if stuck > 2:
					break
			last = p.global_position
	p.intent.move = Vector3.ZERO
	while ZoneManager.busy or Cutscenes.is_playing():
		await get_tree().process_frame
	for i in 60:
		await get_tree().physics_frame
	return get_tree().current_scene


func _zones() -> Array[String]:
	var only := OS.get_environment("ONLY").split(",", false)
	var out: Array[String] = []
	for dir in DirAccess.get_directories_at("res://zones"):
		if not dir.ends_with("_tactics"):
			continue
		for f in DirAccess.get_files_at("res://zones/" + dir):
			if f.ends_with(".tscn") and (only.is_empty() or f.get_basename() in only):
				out.append("res://zones/%s/%s" % [dir, f])
	out.sort()
	return out


func _ready() -> void:
	for i in 40:
		await get_tree().process_frame
	var ok_n := 0
	var fails: Array[String] = []
	for path in _zones():
		var scene := (load(path) as PackedScene).instantiate()
		var names := []
		for n in scene.find_children("*", "Node3D", true, false):
			if n is Passage and n.target_zone != "":
				names.append([n.name, n.spawn_id, n.target_zone])
		scene.free()
		for e in names:
			ZoneManager.travel(path, e[1])
			for i in 5:
				await get_tree().process_frame
			while ZoneManager.busy or Cutscenes.is_playing():
				await get_tree().process_frame
			var zp0 := String(get_tree().current_scene.scene_file_path)
			var pn := get_tree().current_scene.find_child(e[0], true, false) as Node3D
			await _walk_out(pn)
			var zp1 := String(get_tree().current_scene.scene_file_path)
			var back: Node3D = null
			for n in get_tree().current_scene.find_children("*", "", true, false):
				if n is Passage and n.target_zone == zp0:
					back = n
			var zp2 := zp1
			var back_name := String(back.name) if back else "-"  # (freed once it's walked through)
			if back and zp1 != zp0:
				await _walk_out(back)
				zp2 = String(get_tree().current_scene.scene_file_path)
			var ok := zp1 == String(e[2]) and zp2 == zp0
			var line := "%s.%s: went to %s, back via %s to %s" % [zp0.get_file(), e[0], zp1.get_file(), back_name, zp2.get_file()]
			print("TRIP %s %s" % ["OK" if ok else "FAIL", line])
			if ok:
				ok_n += 1
			else:
				fails.append(line)
	print("EXIT WALK: %d ok, %d failed" % [ok_n, fails.size()])
	for f in fails:
		print("  FAIL ", f)
	get_tree().quit(1 if not fails.is_empty() else 0)
