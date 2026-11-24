@tool
class_name NeighbourPreview
extends RefCounted
## The near part of each neighbouring zone drawn past this level's passages as real scenery
## (brushes, visual only): what the loading lane looks out on, in the neighbour's own look -
## as the tactics market's previews, for any level. Each passage here (a passage brush or a
## Passage node) whose zone has the passage leading back (spawns paired: ZonePairing) places
## that zone so the two corridors' far ends meet (NeighbourBackdrop's lining up), and the
## neighbour's brushes within `reach` metres of its doorway are copied in (tile terrain
## cropped to that reach; props, doors, passages, ropes and its own previews left out), tagged
## "neighbour_preview". Refreshing replaces the last ones. Level tools > Props > Neighbours.

const TAG := &"neighbour_preview"
const REACH := 8.0


## Replaces `root`'s preview brushes; returns {added: brushes, zones: names, missing: lines}.
static func refresh(root: LevelRoot, scene_root: Node, reach := REACH) -> Dictionary:
	var keep: Array[LevelBrush] = []
	for b in root.data.brushes:
		if b and b.tag != TAG:
			keep.append(b)
	var added: Array[LevelBrush] = []
	var zones := PackedStringArray()
	var missing := PackedStringArray()
	var to_level := root.global_transform.affine_inverse() if root.is_inside_tree() else Transform3D.IDENTITY
	for here in _doorways(scene_root, root, to_level):
		if here.target == "" or not ResourceLoader.exists(here.target):
			continue
		var levels := NeighbourBackdrop._zone_levels(here.target)
		if levels.is_empty():
			continue
		var scene: Node = levels[0].scene
		var there := {}
		var there_lv := {}
		for lv in levels:
			for d in _doorways(scene, null, (lv.scene_xf as Transform3D).affine_inverse(), lv.data):
				if d.spawn == here.target_spawn:
					there = d
					there_lv = lv
					break
			if not there.is_empty():
				break
		if there.is_empty():
			missing.append("%s: no passage in %s with spawn %s (Link Passages first)" % [here.name, here.target.get_file(), here.target_spawn])
			scene.free()
			continue
		# Passage brushes are corridors of their own (their far ends meet); Passage nodes span one
		# shared loading lane from either side (each one's far end is the other's mouth).
		var meet: Transform3D
		if here.node and there.node:
			meet = (here.xf as Transform3D) * Transform3D(Basis(), Vector3(0, 0, -(here.depth + there.depth) * 0.5)) \
				* Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * (there.xf as Transform3D).affine_inverse()
		else:
			meet = (here.xf as Transform3D) * Transform3D(Basis(), Vector3(0, 0, -here.depth)) \
				* Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) \
				* Transform3D(Basis(), Vector3(0, 0, there.depth)) * (there.xf as Transform3D).affine_inverse()
		# (the doorway in the neighbour's level space: where its corridor leaves its level)
		var door: Vector3 = (there.xf as Transform3D) * Vector3(0, 0, 0.0 if there.node else -there.depth * 0.5)
		for nb: LevelBrush in there_lv.data.brushes:
			if nb == null or nb.tag == TAG or nb.is_prop() or nb.is_door() or nb.is_window() or nb.is_passage() \
					or nb.is_rope() or nb.is_fence() or nb.is_house():
				continue
			nb.ensure_geometry()
			var copy: LevelBrush
			if nb.pixel and nb.pixel.terrain:
				copy = _crop_terrain(nb, door, reach)
				if copy == null:
					continue
			else:
				if _distance(nb, door) > reach:
					continue
				copy = nb.duplicate(true)
			copy.transform = meet * copy.transform
			copy.tag = TAG
			copy.bake_mode = LevelBrush.BakeMode.VISUAL_ONLY
			copy.set_meta(&"preview_of", here.target)
			added.append(copy)
		zones.append(here.target.get_file().get_basename())
		scene.free()
	keep.append_array(added)
	root.data.brushes = keep
	return {added = added, zones = zones, missing = missing}


## Passages in `scene` (brushes of `only` or every level, and Passage nodes), each {name,
## target, spawn, target_spawn, depth, xf: level space (via `to_level`)}.
static func _doorways(scene: Node, root: LevelRoot, to_level: Transform3D, only: LevelData = null) -> Array:
	var out := []
	for n in [scene] + scene.find_children("*", "", true, false):
		if n is LevelRoot and (n as LevelRoot).data and (root == null or n == root):
			var d := (n as LevelRoot).data
			if only and d != only:
				continue
			for b in d.brushes:
				if b and b.passage:
					out.append({name = String(b.tag), target = b.passage.target_zone, spawn = b.passage.spawn_id,
						target_spawn = b.passage.target_spawn, depth = b.passage.depth, xf = b.transform, node = false})
		elif n is Passage:
			var p := n as Passage
			out.append({name = String(p.name), target = p.target_zone, spawn = p.spawn_id, target_spawn = p.target_spawn,
				depth = p.depth, xf = to_level * NeighbourBackdrop._scene_xf(p, scene), node = true})
	return out


static func _distance(b: LevelBrush, p: Vector3) -> float:
	var best := INF
	var bb := AABB()
	var first := true
	for v in b.vertices:
		var w := b.transform * v
		if first:
			bb = AABB(w, Vector3.ZERO)
			first = false
		else:
			bb = bb.expand(w)
	if first:
		return INF
	var q := p.clamp(bb.position, bb.end)
	best = Vector2(q.x - p.x, q.z - p.z).length()
	return best


## A tile terrain brush cut down to the tiles within `reach` of `p` (level space), or null.
static func _crop_terrain(b: LevelBrush, p: Vector3, reach: float) -> LevelBrush:
	var tt: TileTerrain = b.pixel.terrain
	var local := b.transform.affine_inverse() * p
	var lo := Vector2i(floori((local.x - reach) / tt.tile), floori((local.z - reach) / tt.tile)).clamp(Vector2i.ZERO, tt.size)
	var hi := Vector2i(ceili((local.x + reach) / tt.tile), ceili((local.z + reach) / tt.tile)).clamp(Vector2i.ZERO, tt.size)
	var sz := hi - lo
	if sz.x <= 0 or sz.y <= 0:
		return null
	var nt: TileTerrain = tt.duplicate(true)
	nt.size = sz
	var hs := PackedInt32Array()
	var ks := PackedByteArray()
	hs.resize(sz.x * sz.y)
	ks.resize(sz.x * sz.y)
	for z in sz.y:
		for x in sz.x:
			var c := Vector2i(lo.x + x, lo.y + z)
			hs[z * sz.x + x] = tt.height_at(c)
			ks[z * sz.x + x] = tt.kind_at(c)
	nt.heights = hs
	nt.kinds = ks
	var copy: LevelBrush = b.duplicate(true)
	copy.pixel = b.pixel.duplicate(true)
	copy.pixel.terrain = nt
	copy.transform = b.transform * Transform3D(Basis(), Vector3(lo.x * tt.tile, 0, lo.y * tt.tile))
	nt.build_into(copy)
	return copy
