extends Node
## Plays a zone live with another level data file in place of its own (a build_bake copy -
## e.g. a finer lighting grid) without touching the zone. Normal control.
##   godot --path . tests/pixel/play_override.tscn  ZONE=res://...tscn LEVEL_OVERRIDE=/abs/or/res/path.res

func _ready() -> void:
	var zone: Node = (load(OS.get_environment("ZONE")) as PackedScene).instantiate()
	var lo := OS.get_environment("LEVEL_OVERRIDE")
	if lo != "":
		for lr in zone.find_children("*", "Node3D", true, false):
			if lr is LevelRoot:
				lr.set(&"data", ResourceLoader.load(lo, "", ResourceLoader.CACHE_MODE_IGNORE))
				break
	get_tree().root.add_child.call_deferred(zone)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = zone
	ZoneManager._adopt_current_scene(&"")
	queue_free()
