extends SceneTree
## Fails (exit 1) if the settings the player's smooth motion depends on have drifted: no frame
## cap, no stepped animation (game/smooth_settings.gd). Run before committing project.godot:
##   tools/godot_run.sh --headless --path . -s tests/pixel/smooth_settings_check.gd


func _init() -> void:
	var problems: PackedStringArray = (load("res://game/smooth_settings.gd") as GDScript).call("problems")
	for p in problems:
		printerr("SMOOTH FAIL: ", p)
	print("smooth settings: ", "ok" if problems.is_empty() else "FAIL")
	quit(1 if not problems.is_empty() else 0)
