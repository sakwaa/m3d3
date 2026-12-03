@tool
extends RefCounted
## The plan's objects for the Map screen: houses, walls, props, features, steps, exits and the
## spawn - each a dictionary in its plan list (the spawn: the plan's "spawn" [x, z]), referred to
## as [list, index]. Footprints, heights, boxes to draw and pick, moving, turning, new ones.
## Plan coordinates: x east, z south, metres; rects [x0, z0, x1, z1].

const LISTS := ["houses", "walls", "steps", "props", "features", "exits"]
const SNAP := 0.5
const STOREY := 2.2

## The height key each list stands on (props / features "y"; exits none - the ground's).
const Y_KEY := {"houses": "base_y", "walls": "y0", "steps": "from_y", "props": "y", "features": "y"}


## Every object in the plan, [list, index]; the spawn last (["spawn", 0]).
static func refs(plan: Dictionary) -> Array:
	var out := []
	for l in LISTS:
		var a: Array = plan.get(l, [])
		for i in a.size():
			out.append([l, i])
	if plan.has("spawn"):
		out.append(["spawn", 0])
	return out


static func get_obj(plan: Dictionary, ref: Array) -> Dictionary:
	if ref[0] == "spawn":
		return {"at": plan["spawn"]}
	return plan[ref[0]][ref[1]]


static func label(plan: Dictionary, ref: Array) -> String:
	if ref[0] == "spawn":
		return "spawn"
	var o := get_obj(plan, ref)
	match String(ref[0]):
		"houses":
			return "house (%s)" % o.get("look", "plaster")
		"walls":
			return "wall (%s)" % o.get("look", "stone")
		"steps":
			return "steps"
		"exits":
			return "exit to %s" % o.get("to", "?")
	return "%s %s" % [String(ref[0]).trim_suffix("s"), o.get("kind", "")]


## The footprint's middle.
static func centre(o: Dictionary) -> Vector2:
	if o.has("rect"):
		var r: Array = o["rect"]
		return Vector2((float(r[0]) + float(r[2])) * 0.5, (float(r[1]) + float(r[3])) * 0.5)
	var a: Array = o.get("at", [0, 0])
	return Vector2(float(a[0]), float(a[1]))


## The footprint (a point object: a metre square round it).
static func footprint(o: Dictionary) -> Rect2:
	if o.has("rect"):
		var r: Array = o["rect"]
		var lo := Vector2(minf(r[0], r[2]), minf(r[1], r[3]))
		return Rect2(lo, Vector2(absf(float(r[2]) - float(r[0])), absf(float(r[3]) - float(r[1]))))
	var c := centre(o)
	return Rect2(c - Vector2(0.5, 0.5), Vector2.ONE)


static func base_y(list: String, o: Dictionary, ground: float) -> float:
	if list in Y_KEY and o.has(Y_KEY[list]):
		var y := float(o[Y_KEY[list]])
		if list == "steps":
			y = minf(y, float(o.get("to_y", y)))
		return y
	return ground


## How tall the draft box stands.
static func height(list: String, o: Dictionary) -> float:
	match list:
		"houses":
			return float(o.get("storeys", 1)) * STOREY
		"walls":
			return float(o.get("h", 1.0))
		"steps":
			return maxf(absf(float(o.get("to_y", 0.0)) - float(o.get("from_y", 0.0))), 0.2)
		"exits":
			return 0.3
		"spawn":
			return 1.6
		"props":
			return 3.6 if String(o.get("kind", "")) in ["tree", "willow", "pine", "palm", "deadtree"] else 0.7
		"features":
			var k := String(o.get("kind", ""))
			if k in ["forest", "mist", "no_climb", "sand_flow"]:
				return 0.15
			if k == "hex_pillar":
				return float(o.get("h", 3.0))
			if k == "ladder":
				return float(o.get("height", 2.0))
			return 1.2 if o.has("at") else 0.6
	return 1.0


## The draft box (also what the mouse picks).
static func box(list: String, o: Dictionary, ground: float) -> AABB:
	var f := footprint(o)
	if list == "props" and o.has("at"):
		var tall := height(list, o) > 1.0
		var w := 2.2 if tall else 0.5
		f = Rect2(centre(o) - Vector2(w, w) * 0.5, Vector2(w, w))
	elif list in ["features", "exits", "spawn"] and o.has("at") and not o.has("rect"):
		var w := 0.6 if list == "spawn" else (1.0 if list == "exits" else 0.8)
		f = Rect2(centre(o) - Vector2(w, w) * 0.5, Vector2(w, w))
	var y := base_y(list, o, ground)
	return AABB(Vector3(f.position.x, y, f.position.y), Vector3(maxf(f.size.x, 0.1), height(list, o), maxf(f.size.y, 0.1)))


## Moves an object by `d` (plan metres; its door too). The spawn is written back to the plan.
static func move(plan: Dictionary, ref: Array, d: Vector2) -> void:
	if ref[0] == "spawn":
		var s: Array = plan["spawn"]
		plan["spawn"] = [_num(float(s[0]) + d.x), _num(float(s[1]) + d.y)]
		return
	var o := get_obj(plan, ref)
	if o.has("rect"):
		var r: Array = o["rect"]
		o["rect"] = [_num(float(r[0]) + d.x), _num(float(r[1]) + d.y), _num(float(r[2]) + d.x), _num(float(r[3]) + d.y)]
	if o.has("at"):
		var a: Array = o["at"]
		o["at"] = [_num(float(a[0]) + d.x), _num(float(a[1]) + d.y)]
	if o.has("door"):
		var dr: Array = o["door"]
		o["door"] = [_num(float(dr[0]) + d.x), _num(float(dr[1]) + d.y), dr[2]]


## Raises an object's standing height by `dy` (steps: both ends).
static func lift(list: String, o: Dictionary, dy: float) -> void:
	if not (list in Y_KEY):
		return
	var k: String = Y_KEY[list]
	o[k] = _num(float(o.get(k, 0.0)) + dy)
	if list == "steps":
		o["to_y"] = _num(float(o.get("to_y", 0.0)) + dy)


const TURN := {"n": "e", "e": "s", "s": "w", "w": "n", "ew": "ns", "ns": "ew"}


## A quarter turn clockwise (seen from above, north up) about the footprint's middle: the rect,
## the door, the direction.
static func turn(plan: Dictionary, ref: Array) -> void:
	if ref[0] == "spawn":
		return
	var o := get_obj(plan, ref)
	var c := centre(o)
	if o.has("rect"):
		var r: Array = o["rect"]
		var a := _rot(Vector2(r[0], r[1]), c)
		var b := _rot(Vector2(r[2], r[3]), c)
		var lo := a.min(b)
		var hi := a.max(b)
		# (odd sizes about a half-metre middle land off the grid: back onto it)
		var off := Vector2(snappedf(lo.x, SNAP) - lo.x, snappedf(lo.y, SNAP) - lo.y)
		o["rect"] = [_num(lo.x + off.x), _num(lo.y + off.y), _num(hi.x + off.x), _num(hi.y + off.y)]
	if o.has("door"):
		var dr: Array = o["door"]
		var p := _rot(Vector2(dr[0], dr[1]), c)
		o["door"] = [_num(p.x), _num(p.y), TURN.get(String(dr[2]), dr[2])]
	if o.has("dir"):
		o["dir"] = TURN.get(String(o["dir"]), o["dir"])


static func _rot(p: Vector2, c: Vector2) -> Vector2:
	var v := p - c
	return c + Vector2(-v.y, v.x)


## A new object for a palette entry ("prop:crate", "feature:bridge", "house:plaster", "wall:stone",
## "steps", "exit") standing on the tile whose middle is `at`, its ground `y`. `cat`: the catalog.
static func make(entry: String, at: Vector2, y: float, cat: Dictionary) -> Array:
	var parts := entry.split(":")
	var group := parts[0]
	var kind := parts[1] if parts.size() > 1 else ""
	var x := at.x
	var z := at.y
	match group:
		"prop":
			var o := {"kind": kind, "y": _num(y)}
			if kind in cat.get("rect_props", []):
				o["rect"] = [_num(x - 1.5), _num(z - 0.5), _num(x + 1.5), _num(z + 0.5)]
			else:
				o["at"] = [_num(x), _num(z)]
			return ["props", o]
		"feature":
			var o := {"kind": kind}
			var size: Variant = cat.get("feature_sizes", {}).get(kind)
			if size is Array:
				var hw := float(size[0]) * 0.5
				var hd := float(size[1]) * 0.5
				o["rect"] = [_num(snappedf(x - hw, SNAP)), _num(snappedf(z - hd, SNAP)), _num(snappedf(x - hw, SNAP) + float(size[0])), _num(snappedf(z - hd, SNAP) + float(size[1]))]
			else:
				o["at"] = [_num(x), _num(z)]
			o["y"] = _num(y)
			var defaults: Dictionary = cat.get("feature_defaults", {}).get(kind, {})
			o.merge(defaults.duplicate(true))
			return ["features", o]
		"house":
			var roof := {"adobe": "adobe", "ruin": "none", "bay": "terrace", "foundry": "terrace", "plank": "flat"}.get(kind, "gable")
			return ["houses", {"rect": [_num(x - 1.5), _num(z - 1.5), _num(x + 2.5), _num(z + 2.5)], "base_y": _num(y), "storeys": 1, "roof": roof,
				"door": [_num(x + 0.5), _num(z + 2.5), "s"], "look": kind}]
		"wall":
			return ["walls", {"rect": [_num(x - 2.0), _num(z - 0.1), _num(x + 2.0), _num(z + 0.1)], "y0": _num(y), "h": 1.0, "look": kind}]
		"steps":
			return ["steps", {"rect": [_num(x - 0.5), _num(z - 1.5), _num(x + 1.5), _num(z + 0.5)], "from_y": _num(y), "to_y": _num(y + 1.0), "dir": "n"}]
		"exit":
			return ["exits", {"at": [_num(x), _num(z)], "to": ""}]
	return []


static func _num(v: float) -> Variant:
	return int(v) if is_equal_approx(v, roundf(v)) else snappedf(v, 0.001)
