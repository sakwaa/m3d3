class_name SmoothSettings
extends RefCounted
## The player's smooth motion depends on two project settings (user-confirmed fix, 2026-11-30;
## it came back 2026-12-03 when it had lived only in preview overrides): no frame cap
## (application/run/max_fps 0 - a 60 cap on a 120 Hz display held frames for 1 or 3 refreshes)
## and no stepped animation (n64/pixel_art/anim_fps 0 - 24 fps steps held unevenly). Checked at
## start (RenderScale: a loud error) and by tests/pixel/smooth_settings_check.gd (exit 1).


## What's wrong ([] when both are right).
static func problems() -> PackedStringArray:
	var out := PackedStringArray()
	if int(ProjectSettings.get_setting("application/run/max_fps", 0)) != 0:
		out.append("application/run/max_fps is %s (must be 0)" % ProjectSettings.get_setting("application/run/max_fps"))
	if float(ProjectSettings.get_setting("n64/pixel_art/anim_fps", 0.0)) != 0.0:
		out.append("n64/pixel_art/anim_fps is %s (must be 0)" % ProjectSettings.get_setting("n64/pixel_art/anim_fps"))
	return out
