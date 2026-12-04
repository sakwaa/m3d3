@tool
extends Node3D
## Where a shared model asset stands (PropSpec ASSET; addons/n64_level_tools/assets/asset_sync.gd).
## The level keeps the asset's brushes here as copies, remade when the asset changes; this
## node only names it.

## The asset (res://assets/<name>/<name>.res).
@export_file("*.res", "*.tres") var asset := ""


## The pick box: the asset's own bounds.
func prop_bounds() -> AABB:
	if asset == "" or not ResourceLoader.exists(asset):
		return AABB(Vector3(-0.3, 0, -0.3), Vector3(0.6, 0.6, 0.6))
	var d := ResourceLoader.load(asset) as LevelData
	var box := AABB()
	var first := true
	for b in d.brushes:
		if b == null or b.is_prop():
			continue
		b.ensure_geometry()
		for v in b.vertices:
			var p := b.transform * v
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	return box if not first else AABB(Vector3(-0.3, 0, -0.3), Vector3(0.6, 0.6, 0.6))
