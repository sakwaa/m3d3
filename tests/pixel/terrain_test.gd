extends Node
## Tile terrain edits (PixelEdit.tile_edit): raise / lower / level / paint on the tactics
## room's terrain, the brush's polygons rebuilt; then the room built and its collision hit on
## the changed tiles. PASS / FAIL lines.

var _fails := 0


func _ready() -> void:
	var data: LevelData = ResourceLoader.load("res://zones/tactics/tactics_level.res", "", ResourceLoader.CACHE_MODE_IGNORE)
	var b := PixelEdit.terrain_brush(data)
	_check("terrain brush found", b != null)
	var tt: TileTerrain = b.pixel.terrain
	var c := Vector2i(5, 11)
	var at := b.transform * Vector3((c.x + 0.5) * tt.tile, 0.0, (c.y + 0.5) * tt.tile)
	var h0 := tt.height_at(c)
	var faces0 := b.face_counts.size()
	PixelEdit.tile_edit(b, at, 0.0, PixelEdit.Tile.RAISE, 2)
	_check("raise 2 (%d -> %d)" % [h0, tt.height_at(c)], tt.height_at(c) == h0 + 2)
	_check("polygons rebuilt (%d -> %d faces)" % [faces0, b.face_counts.size()], b.face_counts.size() != faces0)
	var done := {}
	PixelEdit.tile_edit(b, at, 0.0, PixelEdit.Tile.RAISE, 1, 0, 0, done)
	PixelEdit.tile_edit(b, at, 0.0, PixelEdit.Tile.RAISE, 1, 0, 0, done)
	_check("a stroke raises a tile once", tt.height_at(c) == h0 + 3)
	PixelEdit.tile_edit(b, at, tt.tile * 1.1, PixelEdit.Tile.LEVEL, 1, 0)
	_check("level (radius 1 tile) to 0: flooded", tt.flooded(c) and tt.flooded(c + Vector2i(1, 0)) and not tt.flooded(c + Vector2i(2, 0)))
	PixelEdit.tile_edit(b, b.transform * Vector3((c.x + 2.5) * tt.tile, 0.0, (c.y + 0.5) * tt.tile), 0.0, PixelEdit.Tile.PAINT, 1, 0, TileTerrain.Kind.SAND)
	_check("paint sand", tt.kind_at(c + Vector2i(2, 0)) == TileTerrain.Kind.SAND)
	# the room with the edits: collision on the raised and painted tiles
	var lr := LevelRoot.new()
	lr.data = data
	add_child(lr)
	var result := LevelBaker.bake(data, false)
	data.baked_mesh = result.mesh
	data.baked_chunks = result.chunks
	data.set_baked_collision(result)
	lr._apply_bake()
	for i in 4:
		await get_tree().physics_frame
	var space := get_viewport().find_world_3d().direct_space_state
	var top := b.transform * Vector3((c.x + 2.5) * tt.tile, tt.top_y(c + Vector2i(2, 0)), (c.y + 0.5) * tt.tile)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top + Vector3.UP * 5.0, top + Vector3.DOWN * 5.0))
	_check("collision on the painted tile at y %.2f (hit %s)" % [top.y, str(hit.get("position", "none"))], not hit.is_empty() and absf(hit.position.y - top.y) < 0.02)
	print("TERRAIN %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit()


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1
