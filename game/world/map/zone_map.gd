class_name ZoneMap
extends Node3D
## The current zone's map: the mesh (ZoneMapBuilder) and what of it the player has found.
##
## Explored: line of sight - every physics frame a fan of rays from the player's eyes (turning
## round them, mostly looking down and out) marks the grid cells round where they land; new
## cells fade in over FADE_TIME. Charted: owning the area's map item (MAP_ITEM_PREFIX + area,
## Zone.map_area) draws the whole zone faintly, as a drawn map, until it's explored (Hollow
## Knight's buy-the-map, walk-to-fill-in).
## The grid is an XZ image over the map (R explored, G charted) the map shader samples, so a big
## floor triangle reveals in parts. Kept per zone in GameState.maps (saved with the game).
## MapView draws it (the HUD minimap and the map screen).

const CELL_MIN := 1.0  # metres; bigger zones get coarser cells (GRID_MAX cells a side at most)
const GRID_MAX := 256
const FADE_TIME := 0.6
const RAYS_PER_FRAME := 40
const RAY_RANGE := 48.0
const EYE := 1.5
const NEAR_RADIUS := 3.0  # always found round the player's feet
const MAP_ITEM_PREFIX := "map_"

static var current: ZoneMap

signal changed

var mesh: ArrayMesh
var aabb := AABB()
var triangles := 0
var area := ""
var reveal_texture: ImageTexture
var origin := Vector2.ZERO  # world XZ of the grid's corner
var cell := CELL_MIN
var size := Vector2i.ONE
var build_ms := 0.0

var _img: Image
var _data := PackedByteArray()  # RG8
var _fading := {}  # cell index -> true
var _dirty := false
var _ray_i := 0
var _charted := false
var _saved_dirty := false
var _shades := PackedFloat32Array()
var _mask := PackedByteArray()  # 1 = the map has something in this cell
var _mask_count := 0
var _found := 0  # explored cells in the mask


static func for_zone(zone: Node) -> ZoneMap:
	if zone == null:
		return null
	var m := zone.get_node_or_null(^"ZoneMap") as ZoneMap
	if m == null:
		m = ZoneMap.new()
		m.name = "ZoneMap"
		zone.add_child(m)
	return m


func _ready() -> void:
	var zone := get_parent()
	var t0 := Time.get_ticks_usec()
	var built := ZoneMapBuilder.build(zone)
	mesh = built.mesh
	_shades = built.get("shades", PackedFloat32Array())
	aabb = built.aabb
	triangles = built.triangles
	area = zone.scene_file_path.get_file().get_basename()
	for key in [&"zone_id", &"map_area"]:
		var a = zone.get(key)
		if a != null and String(a) != "":
			area = String(a)
	if zone.get(&"has_map") == false:
		mesh = null
	var ext := Vector2(aabb.size.x, aabb.size.z) + Vector2(4, 4)
	cell = maxf(CELL_MIN, maxf(ext.x, ext.y) / GRID_MAX)
	size = Vector2i(maxi(1, ceili(ext.x / cell)), maxi(1, ceili(ext.y / cell)))
	origin = Vector2(aabb.position.x, aabb.position.z) - Vector2(2, 2)
	_data.resize(size.x * size.y * 2)
	_data.fill(0)
	_build_mask()
	_load()
	_charted = GameState.has_item(StringName(MAP_ITEM_PREFIX + area))
	if _charted:
		_chart_all()
	_img = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RG8, _data)
	reveal_texture = ImageTexture.create_from_image(_img)
	GameState.item_changed.connect(_on_item)
	current = self
	if mesh:
		_capture_colours.call_deferred()
	build_ms = (Time.get_ticks_usec() - t0) / 1000.0
	print_verbose("ZoneMap %s: %d tris, grid %dx%d @ %.1f m, %.1f ms" % [area, triangles, size.x, size.y, cell, (Time.get_ticks_usec() - t0) / 1000.0])


func _exit_tree() -> void:
	_save()
	if current == self:
		current = null


## Takes the map's colours from the zone itself: top-down renders of the level (its layers,
## plain light, no fog) at 2 px a metre, in TILE-metre tiles all rendered in one frame, each
## camera just above the level (the level's far-detail cut-offs go by distance), averaged down
## to 1 px a metre and handed to ZoneMapBuilder.recolour.
const TILE := 24.0
const TILE_PX := 48

func _capture_colours() -> void:
	var layers := 0
	for lr: LevelRoot in get_parent().find_children("*", "LevelRoot", true, false):
		layers |= lr.level_layers()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var tiles := Vector2i(ceili(aabb.size.x / TILE), ceili(aabb.size.z / TILE))
	var vps := []
	for ty in tiles.y:
		for tx in tiles.x:
			var vp := SubViewport.new()
			vp.size = Vector2i(TILE_PX, TILE_PX)
			vp.transparent_bg = true
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			var cam := Camera3D.new()
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = TILE
			cam.near = 0.05
			cam.far = aabb.size.y + 4.0
			cam.cull_mask = (layers if layers != 0 else 1) | PixelRoomView.ROOM_LAYER | PixelRoomView.WATER_LAYER
			cam.environment = env
			cam.current = true
			vp.add_child(cam)
			add_child(vp)
			var c := Vector3(aabb.position.x + (tx + 0.5) * TILE, aabb.end.y + 2.0, aabb.position.z + (ty + 0.5) * TILE)
			cam.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), c)
			vps.append(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var img := Image.create(tiles.x * TILE_PX, tiles.y * TILE_PX, false, Image.FORMAT_RGBA8)
	for k in vps.size():
		var vp: SubViewport = vps[k]
		var ti := vp.get_texture().get_image()
		if ti:
			ti.convert(Image.FORMAT_RGBA8)
			if OS.get_environment("MAP_CAPTURE") != "" and k == vps.size() / 2:
				ti.save_png(OS.get_environment("MAP_CAPTURE").replace(".png", "_tile.png"))
			img.blit_rect(ti, Rect2i(Vector2i.ZERO, ti.get_size()), Vector2i(k % tiles.x, k / tiles.x) * TILE_PX)
		vp.queue_free()
	var per_m := float(TILE_PX) / TILE
	img.resize(maxi(int(img.get_width() / per_m), 8), maxi(int(img.get_height() / per_m), 8), Image.INTERPOLATE_TRILINEAR)
	if OS.get_environment("MAP_CAPTURE") != "":
		img.save_png(OS.get_environment("MAP_CAPTURE"))
	ZoneMapBuilder.recolour(mesh, _shades, img, Rect2(aabb.position.x, aabb.position.z, tiles.x * TILE, tiles.y * TILE))
	changed.emit()


## Grid cell coordinates of a world position (may be outside the grid).
func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - origin.x) / cell), floori((p.z - origin.y) / cell))


## How explored (0..1) the cell under a world position is.
func explored_at(p: Vector3) -> float:
	var c := cell_of(p)
	if c.x < 0 or c.y < 0 or c.x >= size.x or c.y >= size.y:
		return 0.0
	return _data[(c.y * size.x + c.x) * 2] / 255.0


## Fraction of the map explored (cells with map geometry in them).
func explored_fraction() -> float:
	return float(_found) / float(maxi(_mask_count, 1))


## Marks the cells the map's triangles cover (sampled across each at cell spacing).
func _build_mask() -> void:
	_mask.resize(size.x * size.y)
	_mask.fill(0)
	if mesh == null:
		return
	var v: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for t in range(0, v.size(), 3):
		var a := v[t]
		var b := v[t + 1]
		var c := v[t + 2]
		var n := ceili(maxf(maxf(a.distance_to(b), b.distance_to(c)), c.distance_to(a)) / cell) + 1
		for i in n + 1:
			for j in n + 1 - i:
				var p := a + (b - a) * (float(i) / n) + (c - a) * (float(j) / n)
				var cc := cell_of(p)
				if cc.x >= 0 and cc.y >= 0 and cc.x < size.x and cc.y < size.y:
					_mask[cc.y * size.x + cc.x] = 1
	_mask_count = _mask.count(1)


func _count_found() -> void:
	_found = 0
	for i in size.x * size.y:
		if _mask[i] and _data[i * 2] > 0:
			_found += 1


## Marks a disc of cells explored (fading in).
func reveal(p: Vector3, radius: float) -> void:
	var c0 := cell_of(p - Vector3(radius, 0, radius))
	var c1 := cell_of(p + Vector3(radius, 0, radius))
	var r2 := (radius / cell + 0.5) * (radius / cell + 0.5)
	var cc := Vector2((p.x - origin.x) / cell, (p.z - origin.y) / cell)
	for y in range(maxi(c0.y, 0), mini(c1.y, size.y - 1) + 1):
		for x in range(maxi(c0.x, 0), mini(c1.x, size.x - 1) + 1):
			if (Vector2(x + 0.5, y + 0.5) - cc).length_squared() > r2:
				continue
			var i := (y * size.x + x) * 2
			if _data[i] == 0:
				_data[i] = 1
				_fading[i] = true
				_dirty = true
				_found += _mask[i >> 1]


## Reveals everything at once (debug / a cutscene's map reveal).
func reveal_all() -> void:
	for i in size.x * size.y:
		_data[i * 2] = 255
	_fading.clear()
	_dirty = true
	_count_found()


func _chart_all() -> void:
	for i in size.x * size.y:
		_data[i * 2 + 1] = 255
	_dirty = true


func _on_item(id: StringName, count: int) -> void:
	if String(id) == MAP_ITEM_PREFIX + area and count > 0 and not _charted:
		_charted = true
		_chart_all()


func _physics_process(_delta: float) -> void:
	var player := ZoneManager.player as Node3D
	if player == null or mesh == null or not player.is_inside_tree():
		return
	var feet := player.global_position
	reveal(feet, NEAR_RADIUS)
	var eye := feet + Vector3.UP * EYE
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = Surface.SOLID_LAYER
	q.exclude = [player.get_rid()] if player is CollisionObject3D else []
	for k in RAYS_PER_FRAME:
		_ray_i += 1
		# An R2 low-discrepancy sequence over (turn, pitch): even cover round the player, pitch
		# spread mostly down and out (the ground near and far), some level, a few up.
		var yaw := fposmod(_ray_i * 0.7548777, 1.0) * TAU
		var u := fposmod(_ray_i * 0.5698403, 1.0)
		var pitch := lerpf(-1.25, 0.3, sqrt(u))
		var dir := Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
		q.from = eye
		q.to = eye + dir * RAY_RANGE
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var d := eye.distance_to(hit.position)
		reveal(hit.position, clampf(0.8 + d * 0.04, 0.8, 2.5))


func _process(delta: float) -> void:
	if not _fading.is_empty():
		var step := maxi(1, int(255.0 * delta / FADE_TIME))
		for i in _fading.keys():
			var v := mini(int(_data[i]) + step, 255)
			_data[i] = v
			if v >= 255:
				_fading.erase(i)
		_dirty = true
	if _dirty:
		_dirty = false
		_saved_dirty = true
		_img.set_data(size.x, size.y, false, Image.FORMAT_RG8, _data)
		reveal_texture.update(_img)
		changed.emit()


# --- Saving (GameState.maps[zone path] = {o: [x, z], c: cell, w, h, d: base64 explored bits}) ---

func _key() -> String:
	return get_parent().scene_file_path


func _save() -> void:
	if not _saved_dirty or mesh == null:
		return
	_saved_dirty = false
	var bits := PackedByteArray()
	bits.resize((size.x * size.y + 7) / 8)
	for i in size.x * size.y:
		if _data[i * 2] > 0:
			bits[i >> 3] |= 1 << (i & 7)
	GameState.maps[_key()] = {o = [origin.x, origin.y], c = cell, w = size.x, h = size.y,
		d = Marshalls.raw_to_base64(bits.compress(FileAccess.COMPRESSION_DEFLATE)), n = bits.size()}


## Restores the saved cells, re-placed by world position if the grid has changed since (a rebuilt level).
func _load() -> void:
	var s = GameState.maps.get(_key())
	if not s is Dictionary:
		return
	var bits := Marshalls.base64_to_raw(String(s.get("d", ""))).decompress(int(s.get("n", 0)), FileAccess.COMPRESSION_DEFLATE)
	var w := int(s.get("w", 0))
	var h := int(s.get("h", 0))
	var o: Array = s.get("o", [0, 0])
	var oc := float(s.get("c", cell))
	if bits.size() < (w * h + 7) / 8:
		return
	for i in w * h:
		if bits[i >> 3] & (1 << (i & 7)):
			var p := Vector3(float(o[0]) + (i % w + 0.5) * oc, 0.0, float(o[1]) + (i / w + 0.5) * oc)
			var c := cell_of(p)
			if c.x >= 0 and c.y >= 0 and c.x < size.x and c.y < size.y:
				_data[(c.y * size.x + c.x) * 2] = 255
	_count_found()


## Saves into GameState now (GameState.to_dict calls this for the open zone).
func flush() -> void:
	_saved_dirty = true
	_save()
