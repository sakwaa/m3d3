extends Node
## Sentinels (KINDS=watcher,lantern,... - default two watchers) spawned by the player on Mossbridge's lane; logs their brain / action states and
## the player's health, frames to OUT. Run through play_override:
##   OUT=dir ZONE=res://zones/forest_tactics/hamlet.tscn STYLE=wanderer INJECT=res://tests/combat/sentinel_test.gd tools/godot_run.sh --path . tests/pixel/play_override.tscn
var sents := []
var t := 0.0
var shots := 0
var p
func _ready() -> void:
	await get_tree().create_timer(5.0).timeout
	p = ZoneManager.player
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(0, 5.2, 4.6)))
	await get_tree().create_timer(0.5).timeout
	var kinds := (OS.get_environment("KINDS") if OS.get_environment("KINDS") != "" else "watcher,watcher").split(",")
	var offs := [Vector3(-5, 0, 1.5), Vector3(4.5, 0, -1.0), Vector3(-3, 0, -1.5), Vector3(3, 0, 0.8), Vector3(-1.5, 0, 1.5)]
	for i in kinds.size():
		var o: Vector3 = offs[i % offs.size()]
		var s := Sentinel.new()
		s.kind = kinds[i]
		# (on the ground under the spot - a spawn over a gap fell for ever)
		var at: Vector3 = p.global_position + o
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 4.0, at - Vector3.UP * 10.0)
		q.exclude = [p.get_rid()]
		var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(q)
		s.position = (hit.position if not hit.is_empty() else at) + Vector3.UP * 0.1
		p.get_parent().add_child(s)
		sents.append(s)
	set_process(true)
func _process(delta: float) -> void:
	if sents.is_empty():
		return
	t += delta
	if int(t * 2.0) != int((t - delta) * 2.0):
		var line := "%.1f" % t
		for s in sents:
			if is_instance_valid(s):
				var b = s.state_of(&"Brain")
				var a = s.state_of(&"Action")
				line += "  [%s/%s d=%.1f]" % [b.name if b else "?", a.name if a else "?", s.global_position.distance_to(p.global_position)]
		line += " player hp %s" % p.get(&"health")
		print("SENT ", line)
	for ts in [1.0, 3.0, 5.0, 6.5, 8.0, 9.5]:
		if t - delta < ts and t >= ts and OS.get_environment("OUT") != "":
			shots += 1
			get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT").path_join("s_%d.png" % shots))
	if t > 11.0:
		get_tree().quit()
