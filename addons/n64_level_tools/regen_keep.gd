@tool
class_name RegenKeep
extends RefCounted
## Rebuilding a generated level (a setup script from a plan) without losing what was done to
## it in the editor since. Each generated brush is stamped with a key (its tag and which of
## that tag it is) and a fingerprint of how it was made; the level remembers every key it
## generated. On the next rebuild, from the level as it was saved:
##  - brushes with no key (added in the editor) are kept as they are;
##  - generated brushes whose fingerprint no longer matches (moved, reshaped, repainted, a look
##    changed) are kept as edited, and the rebuild's own brush with that key is dropped;
##  - keys that were generated but are gone (deleted in the editor) stay gone;
##  - everything else is the rebuild's.
## The level's own settings (LevelData's pixel_* and so on) are the rebuild's.
##   RegenKeep.rebuild(new_data, saved_level_path)   (before saving new_data there)

const KEY := &"regen_key"
const PRINT := &"regen_print"
## PixelSurface properties added after levels were stamped: left out of a fingerprint while at
## their default, so adding one doesn't make every brush read as edited (append new ones here).
const LATE := {&"night_glow": Color(1.0, 0.75, 0.4, 0.0), &"keep_colour": false, &"self_light": 0.0}
const KEYS := &"regen_keys"


## Stamps `data`'s brushes with keys and fingerprints, and keeps `old`'s edits (the level saved
## at `old_path`, if it was stamped). Returns {kept: added in the editor, edited, deleted}.
static func rebuild(data: LevelData, old_path: String) -> Dictionary:
	stamp(data)
	var report := {kept = 0, edited = 0, deleted = 0}
	if not ResourceLoader.exists(old_path):
		return report
	var old := ResourceLoader.load(old_path, "", ResourceLoader.CACHE_MODE_IGNORE) as LevelData
	if old == null or not old.has_meta(KEYS):
		return report  # (never stamped: a plain rebuild)
	var made: Dictionary = {}
	for k in old.get_meta(KEYS):
		made[k] = true
	var present := {}
	var keep: Array[LevelBrush] = []
	var drop := {}
	for b in old.brushes:
		if b == null:
			continue
		if not b.has_meta(KEY):
			keep.append(b)
			report.kept += 1
			continue
		var k: String = b.get_meta(KEY)
		present[k] = true
		if fingerprint(b) != String(b.get_meta(PRINT, "")):
			keep.append(b)
			drop[k] = true
			report.edited += 1
	for k in made:
		if not present.has(k):
			drop[k] = true
			report.deleted += 1
	var out: Array[LevelBrush] = []
	for b in data.brushes:
		if b and not drop.has(String(b.get_meta(KEY, ""))):
			out.append(b)
	out.append_array(keep)
	data.brushes = out
	return report


## Keys and fingerprints for every brush, and the level's list of keys.
static func stamp(data: LevelData) -> void:
	var count := {}
	var keys := PackedStringArray()
	for b in data.brushes:
		if b == null:
			continue
		var n: int = count.get(b.tag, 0)
		count[b.tag] = n + 1
		var k := "%s#%d" % [b.tag, n]
		b.set_meta(KEY, k)
		b.set_meta(PRINT, fingerprint(b))
		keys.append(k)
	data.set_meta(KEYS, keys)


## How a brush is made, as a short string: its place, shape, geometry and look.
static func fingerprint(b: LevelBrush) -> String:
	var parts := [b.transform, b.shape, b.size, b.segments, b.bake_mode, b.vertices.size(), b.face_counts.size()]
	var sum := Vector3.ZERO
	for v in b.vertices:
		sum += v
	parts.append(sum.snappedf(0.001))
	if b.pixel:
		var look := []
		for p in b.pixel.get_property_list():
			if p.usage & PROPERTY_USAGE_STORAGE and not p.name in ["resource_path", "resource_name", "resource_local_to_scene", "script", "terrain"]:
				if LATE.has(StringName(p.name)) and b.pixel.get(p.name) == LATE[StringName(p.name)]:
					continue
				look.append(b.pixel.get(p.name))
		parts.append(look)
		if b.pixel.terrain:
			parts.append([b.pixel.terrain.heights, b.pixel.terrain.kinds])
	if b.prop:
		parts.append([b.prop.kind, b.prop.settings])
	return str(var_to_str(parts).hash())
