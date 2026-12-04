@tool
extends RefCounted
## Shared model assets (user, 2026-12-04: "a library of all 3d models in game, edit them in
## Blender and every in-world copy updates"). An asset is a small level of its own:
##   res://assets/<name>/<name>.res   its LevelData - the brushes, their paint and pixel looks
##   res://assets/<name>/<name>.tscn  a scene with a LevelRoot on it, to edit it like any level
##                                    (paint, pixel preview, Edit in Blender: the set piece's
##                                    .blend lands in res://assets/<name>/blend/)
## A placement is a prop brush (PropSpec ASSET, `asset` = the .res) where it stands; the level
## keeps copies of the asset's brushes there, each tagged with its marker (OWNER) and the asset
## version + place it was made from (STAMP). refresh() remakes stale copies: LevelRoot runs it
## as a level loads (game and editor) and when an open asset changes, ExportBake and the build
## store before every bake, the builder after it builds. So an asset edited and saved updates
## every zone: open ones at once, the rest the next time they load or build.

const OWNER := &"asset_owner"
const STAMP := &"asset_stamp"
const DIR := "res://assets"


static func path_of(asset_name: String) -> String:
	return "%s/%s/%s.res" % [DIR, asset_name, asset_name]


## The asset's version: what its brushes would bake to, and its paint.
static func version(asset: LevelData) -> int:
	var parts := [asset.paint_hash()]
	for b in asset.brushes:
		if b and not b.is_prop():
			parts.append(b.bake_hash())
	return hash(parts)


static func is_marker(b: LevelBrush) -> bool:
	return b != null and b.is_prop() and b.prop.kind == PropSpec.Kind.ASSET


## Remakes the copies of `data`'s placed assets that are missing or stale (the asset changed,
## the marker moved), and drops copies whose marker is gone. Returns whether anything changed.
static func refresh(data: LevelData) -> bool:
	if data == null:
		return false
	var markers := {}
	for b in data.brushes:
		if is_marker(b):
			markers[b.tag] = b
	var owned := {}
	var orphans := false
	for b in data.brushes:
		if b and b.has_meta(OWNER):
			var o: StringName = b.get_meta(OWNER)
			if markers.has(o):
				if not owned.has(o):
					owned[o] = []
				owned[o].append(b)
			else:
				orphans = true
	var redo := {}  # tag -> [marker, asset, stamp]
	var versions := {}
	for tag in markers:
		var m: LevelBrush = markers[tag]
		var path := String(m.prop.settings.get("asset", ""))
		if path == "" or not ResourceLoader.exists(path):
			continue
		var asset := ResourceLoader.load(path) as LevelData
		if asset == null:
			continue
		if not versions.has(path):
			versions[path] = version(asset)
		var stamp := hash([versions[path], var_to_str(m.transform), path])
		var have: Array = owned.get(tag, [])
		if not have.is_empty() and int((have[0] as LevelBrush).get_meta(STAMP, 0)) == stamp:
			continue
		redo[tag] = [m, asset, stamp]
	if redo.is_empty() and not orphans:
		return false
	var out: Array[LevelBrush] = []
	for b in data.brushes:
		if b == null:
			continue
		if b.has_meta(OWNER) and (redo.has(b.get_meta(OWNER)) or not markers.has(b.get_meta(OWNER))):
			continue
		out.append(b)
	for tag in redo:
		var m: LevelBrush = redo[tag][0]
		var asset: LevelData = redo[tag][1]
		for ab in asset.brushes:
			if ab == null or ab.is_prop():
				continue
			var c: LevelBrush = ab.duplicate(true)
			c.transform = m.transform * ab.transform
			# (a copy is shaped by the asset, not a set piece of this zone's own: no .blend link)
			c.blend_file = ""
			c.blend_object = ""
			c.blend_stamp = 0
			c.hand_edited = true
			c.set_meta(OWNER, tag)
			c.set_meta(STAMP, redo[tag][2])
			out.append(c)
	data.brushes = out
	return true


## The assets `data` places (their .res paths).
static func used(data: LevelData) -> PackedStringArray:
	var out := PackedStringArray()
	if data == null:
		return out
	for b in data.brushes:
		if is_marker(b):
			var p := String(b.prop.settings.get("asset", ""))
			if p != "" and not p in out:
				out.append(p)
	return out


## A unique marker tag in `data`.
static func new_tag(data: LevelData, asset_name: String) -> StringName:
	var taken := {}
	for b in data.brushes:
		if b:
			taken[b.tag] = true
	var i := 0
	while taken.has(StringName("asset_%s_%d" % [asset_name, i])):
		i += 1
	return StringName("asset_%s_%d" % [asset_name, i])


## Saves `asset` as a new asset `asset_name` (its .res and the .tscn to edit it in) - unless
## one is already there. Returns its .res path.
static func create(asset_name: String, asset: LevelData) -> String:
	var path := path_of(asset_name)
	if ResourceLoader.exists(path):
		return path
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	ResourceSaver.save(asset, path)
	var scene_root := Node3D.new()
	scene_root.name = asset_name.to_pascal_case()
	var lr := LevelRoot.new()
	lr.name = "Level"
	lr.data = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	scene_root.add_child(lr)
	lr.owner = scene_root
	var ps := PackedScene.new()
	ps.pack(scene_root)
	ResourceSaver.save(ps, path.get_basename() + ".tscn")
	scene_root.free()
	return path


## Every asset: [{name, path, scene}] sorted by name.
static func all() -> Array:
	var out := []
	for d in DirAccess.get_directories_at(DIR):
		var p := path_of(d)
		if ResourceLoader.exists(p):
			out.append({name = d, path = p, scene = p.get_basename() + ".tscn"})
	out.sort_custom(func(a, b): return a.name < b.name)
	return out


## The brushes `selected` (level space) as a new asset's level: moved so their bottom centre
## is its origin; the level's textures carried (faces index into them). Returns [asset, pivot].
static func from_brushes(selected: Array, source: LevelData) -> Array:
	var box := AABB()
	var first := true
	for b: LevelBrush in selected:
		b.ensure_geometry()
		for v in b.vertices:
			var w := b.transform * v
			box = AABB(w, Vector3.ZERO) if first else box.expand(w)
			first = false
	var pivot := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var asset := LevelData.new()
	asset.pixel_mode = source.pixel_mode
	asset.textures = source.textures.duplicate()
	var shift := Transform3D(Basis.IDENTITY, -pivot)
	var out: Array[LevelBrush] = []
	for b: LevelBrush in selected:
		var c: LevelBrush = b.duplicate(true)
		c.transform = shift * b.transform
		for k in [OWNER, STAMP]:
			if c.has_meta(k):
				c.remove_meta(k)
		out.append(c)
	asset.brushes = out
	return [asset, pivot]
