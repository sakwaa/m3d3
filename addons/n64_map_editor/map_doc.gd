@tool
extends RefCounted
## One map being edited: its plan JSON (what tests/pixel/setup_market_tactics.gd builds) opened
## as grids - per layer, a height and a ground look per 1 m tile - with everything else in the
## plan (objects, notes, exits, the ground past the edge) kept as it is and written back.
## Layer 0 is the surface (the plan's "ground"); further layers (undercrofts, caves, decks) live in
## the plan's "layers" list, each with its own ground rows and depth range.

const STEP := 0.5

var id := ""
var path := ""
var plan: Dictionary = {}
var size := Vector2i.ZERO
## The grid's north-west corner in plan metres: the plan's "origin", else the map centred on 0.
var origin := Vector2.ZERO
## [{name, kind, heights: PackedFloat32Array, looks: PackedStringArray, holes: PackedByteArray}]
var layers: Array[Dictionary] = []
var dirty := false


## Every map: [{id, set, path, centre}] (references/zones/ldtk/catalog.json - tools/ldtk/catalog.py
## MAPS, made by tools/ldtk/assets.py).
static func maps() -> Array:
	var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://references/zones/ldtk/catalog.json"))
	var out := []
	for m in c.get("maps", []):
		out.append({id = m["id"], set = m["set"], path = m["path"], centre = Vector2(m["centre"][0], m["centre"][1])})
	# (graybox worlds imported from MagicaVoxel: tools/graybox/vox_import.py writes
	# references/zones/graybox/<world>/index.json - each world its own set and coordinates)
	var gb := DirAccess.open("res://references/zones/graybox")
	if gb:
		for w in gb.get_directories():
			var ip := "res://references/zones/graybox/%s/index.json" % w
			if not FileAccess.file_exists(ip):
				continue
			var idx: Variant = JSON.parse_string(FileAccess.get_file_as_string(ip))
			if not idx is Dictionary:
				continue
			for z in idx.get("zones", []):
				out.append({id = z["id"], set = "graybox:" + w, path = z["path"], centre = Vector2(z["centre"][0], z["centre"][1])})
	return out


static func plan_path(m: String, set: String) -> String:
	match set:
		"desert":
			return "res://references/zones/desert/desert_%s.json" % m
		"bay":
			return "res://references/zones/bay/bay_%s.json" % m
		"snow":
			return "res://references/zones/snow/snow_%s.json" % m
		"forest":
			return "res://references/zones/forest/forest_%s.json" % m
		"fog":
			return "res://references/zones/fog/%s.json" % m
	return "res://references/zones/market_tactics_%s.json" % m


static func open(map_id: String, map_path: String) -> RefCounted:
	var d = load("res://addons/n64_map_editor/map_doc.gd").new()
	d.id = map_id
	d.path = map_path
	d.plan = JSON.parse_string(FileAccess.get_file_as_string(map_path))
	d.size = Vector2i(int(d.plan["size"][0]), int(d.plan["size"][1]))
	var o: Array = d.plan.get("origin", [-d.size.x * 0.5, -d.size.y * 0.5])
	d.origin = Vector2(float(o[0]), float(o[1]))
	d.layers.append(d._grids(d.plan["ground"], d.plan.get("steps", []), "surface", "surface"))
	for l in d.plan.get("layers", []):
		d.layers.append(d._grids(l.get("ground", []), l.get("steps", []), String(l.get("name", "layer")), String(l.get("kind", "underground"))))
	return d


func _in(r: Array, x: float, z: float) -> bool:
	return x >= float(r[0]) and x <= float(r[2]) and z >= float(r[1]) and z <= float(r[3])


## A layer's grids from ground rects (the top rect holding a tile's middle wins; stairs' tiles at
## their foot - as the builder reads them).
func _grids(ground: Array, steps: Array, name: String, kind: String) -> Dictionary:
	var n := size.x * size.y
	var hs := PackedFloat32Array()
	hs.resize(n)
	var ls := PackedStringArray()
	ls.resize(n)
	var holes := PackedByteArray()
	holes.resize(n)
	for j in size.y:
		for i in size.x:
			var x := origin.x + i + 0.5
			var z := origin.y + j + 0.5
			var y := 0.0
			var lk := "grass" if kind == "surface" else ""
			for g in ground:
				if _in(g["rect"], x, z):
					y = float(g["y"])
					lk = String(g["look"])
			for s in steps:
				if _in(s["rect"], x, z):
					y = float(s["from_y"])
			var k := j * size.x + i
			hs[k] = y
			ls[k] = lk
			holes[k] = 1 if lk == "" else 0
	return {name = name, kind = kind, heights = hs, looks = ls, holes = holes}


func index(c: Vector2i) -> int:
	return c.y * size.x + c.x


func has(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < size.x and c.y < size.y


## A tile's middle in plan metres.
func centre(c: Vector2i) -> Vector2:
	return Vector2(origin.x + c.x + 0.5, origin.y + c.y + 0.5)


func tile_at(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x - origin.x), floori(p.y - origin.y))


func height(layer: int, c: Vector2i) -> float:
	return layers[layer]["heights"][index(c)]


func look(layer: int, c: Vector2i) -> String:
	return layers[layer]["looks"][index(c)]


func set_tile(layer: int, c: Vector2i, h: float, lk: String) -> void:
	var L: Dictionary = layers[layer]
	var k := index(c)
	var hs: PackedFloat32Array = L["heights"]
	var ls: PackedStringArray = L["looks"]
	var holes: PackedByteArray = L["holes"]
	hs[k] = snappedf(h, STEP)
	ls[k] = lk
	holes[k] = 1 if lk == "" else 0
	L["heights"] = hs
	L["looks"] = ls
	L["holes"] = holes
	dirty = true


const OBJECT_KEYS := ["houses", "walls", "steps", "props", "features", "exits", "spawn"]


## A copy of every layer's grids and the plan's objects (for undo).
func snapshot() -> Dictionary:
	var out := []
	for L in layers:
		out.append({heights = (L["heights"] as PackedFloat32Array).duplicate(), looks = (L["looks"] as PackedStringArray).duplicate(),
			holes = (L["holes"] as PackedByteArray).duplicate()})
	var objs := {}
	for k in OBJECT_KEYS:
		if plan.has(k):
			objs[k] = (plan[k] as Variant).duplicate(true)
	return {grids = out, objects = objs}


func restore(snap: Dictionary) -> void:
	var g: Array = snap["grids"]
	for i in mini(g.size(), layers.size()):
		layers[i]["heights"] = g[i]["heights"].duplicate()
		layers[i]["looks"] = g[i]["looks"].duplicate()
		layers[i]["holes"] = g[i]["holes"].duplicate()
	var objs: Dictionary = snap["objects"]
	for k in objs:
		plan[k] = (objs[k] as Variant).duplicate(true)
	dirty = true


## A layer's tiles as ground rects: runs of the same height and look along x, stacked down z
## while the next row has the same run. The surface's holes written as "hole" (it has ground
## everywhere else); other layers leave theirs out.
func rows(layer: int) -> Array:
	var out := []
	var open := {}  # "x0,x1,y,look" -> its rect (still growing down z)
	for j in size.y:
		var z0 := origin.y + j
		var now := {}
		var i := 0
		while i < size.x:
			var c := Vector2i(i, j)
			var lk := look(layer, c)
			var h := height(layer, c)
			var e := i + 1
			while e < size.x and look(layer, Vector2i(e, j)) == lk and is_equal_approx(height(layer, Vector2i(e, j)), h):
				e += 1
			if lk == "" and layer == 0:
				lk = "hole"
			if lk != "":
				var key := "%d,%d,%s,%s" % [i, e, h, lk]
				if open.has(key):
					open[key]["rect"][3] = _num(z0 + 1)
					now[key] = open[key]
				else:
					var g := {rect = [_num(origin.x + i), _num(z0), _num(origin.x + e), _num(z0 + 1)], y = _num(h), look = lk}
					out.append(g)
					now[key] = g
			i = e
		open = now
	return out


static func _num(v: float) -> Variant:
	return int(v) if is_equal_approx(v, roundf(v)) else snappedf(v, 0.001)


## Back to the plan: the ground past the edge ("beyond" rects) kept first, then each layer's rows.
func save() -> Error:
	var ground := []
	for g in plan["ground"]:
		if g.get("beyond", false):
			ground.append(g)
	ground.append_array(rows(0))
	plan["ground"] = ground
	if layers.size() > 1:
		var ls: Array = plan.get("layers", [])
		for i in range(1, layers.size()):
			while ls.size() < i:
				ls.append({})
			var L: Dictionary = ls[i - 1]
			L["name"] = layers[i]["name"]
			L["kind"] = layers[i]["kind"]
			L["ground"] = rows(i)
			ls[i - 1] = L
		plan["layers"] = ls
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(plan, " ", false))
	f.close()
	dirty = false
	return OK


## A new layer under (or over) the surface: `base` its floor height, empty (holes) until painted.
func add_layer(name: String, kind: String) -> int:
	var n := size.x * size.y
	var hs := PackedFloat32Array()
	hs.resize(n)
	var ls := PackedStringArray()
	ls.resize(n)
	var holes := PackedByteArray()
	holes.resize(n)
	holes.fill(1)
	layers.append({name = name, kind = kind, heights = hs, looks = ls, holes = holes})
	dirty = true
	return layers.size() - 1
