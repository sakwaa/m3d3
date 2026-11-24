extends Node
## pixel_shot INJECT probe: every TownProp item as a prop brush in the loaded zone, laid out
## in rows in front of the player's first spot (PROP_AT="x,z" world, default the player).
## Prints TOWN PROPS <n> nodes.
##   ZONE=... SPOTS="x,z" INJECT=res://tests/props/town_props_inject.gd OUT=dir tests/pixel/pixel_shot.tscn

func _ready() -> void:
	for i in 3:
		await get_tree().process_frame
	var root: LevelRoot = _find(get_tree().current_scene)
	if root == null:
		print("TOWN PROPS: no level")
		return
	var at := Vector3.ZERO
	if OS.get_environment("PROP_AT") != "":
		var two := OS.get_environment("PROP_AT").split(",")
		at = Vector3(float(two[0]), 0, float(two[1]))
	var y := float(OS.get_environment("PROP_Y")) if OS.get_environment("PROP_Y") != "" else 1.0
	var per_row := 6
	var n := TownProp.Item.size()
	for i in n:
		var settings := {item = i, seed = 7 + i}
		match i:
			TownProp.Item.WASHING_LINE, TownProp.Item.DRYING_RACK: settings.length = 3.0
			TownProp.Item.BENCH: settings.length = 1.8
			TownProp.Item.CART: settings.length = 1.6
			TownProp.Item.GATEWAY: settings.length = 3.0
		var spec := PropSpec.new()
		spec.kind = PropSpec.Kind.TOWN_PROP
		spec.settings = settings
		var b := LevelBrush.new()
		b.tag = StringName("tp_%d" % i)
		b.prop = spec
		var col := i % per_row
		var row := i / per_row
		var p := at + Vector3((col - (per_row - 1) * 0.5) * 3.6, y, row * 4.5)
		b.transform = root.global_transform.affine_inverse() * Transform3D(Basis.IDENTITY, p)
		root.data.add_brush(b)
	root._sync_props()
	await get_tree().process_frame
	var count := 0
	for c in get_tree().current_scene.find_children("*", "", true, false):
		if c is TownProp:
			count += 1
	print("TOWN PROPS %d nodes" % count)


func _find(n: Node) -> LevelRoot:
	if n is LevelRoot:
		return n
	for c in n.get_children():
		var r := _find(c)
		if r:
			return r
	return null
