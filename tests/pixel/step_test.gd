extends Node
# Actor step up (Actor._step_up): on the tiers meadow, walks the player into a 0.25 m block
# (steps up), a 0.6 m block (stays below) and a 0.18 m lip with a 0.4 m-deep top (steps over).
# INJECT for tests/pixel/play_override (ZONE=res://zones/tiers/tiers.tscn).
func _block(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	b.add_child(mi)
	get_tree().current_scene.add_child(b)
	b.global_position = at + Vector3.UP * size.y * 0.5


func _walk(p, from: Vector3, dir: StringName, frames: int) -> float:
	p.teleport(Transform3D(Basis.IDENTITY, from))
	for i in 30:
		await get_tree().process_frame
	Input.action_press(dir)
	var top := -INF
	for i in frames:
		await get_tree().process_frame
		top = maxf(top, p.global_position.y)
	Input.action_release(dir)
	for i in 20:
		await get_tree().process_frame
	print("STEP walk from ", from, " to ", p.global_position.snapped(Vector3.ONE * 0.01), " top ", top)
	return p.global_position.y


func _ready() -> void:
	for i in 300:
		await get_tree().process_frame
	var p = ZoneManager.player
	var g := 2.5  # (the meadow's top)
	# (the way "right" walks in the tiers zone's default view)
	var right := Vector3(-1, 0, 1).normalized()
	print("STEP right ", right)
	_block(Vector3(0, g, 0) + right * 1.5, Vector3(1.2, 0.25, 1.2))
	_block(Vector3(2, g, -3) + right * 1.5, Vector3(1.2, 0.6, 1.2))
	_block(Vector3(0, g, -4) + right * 1.5, Vector3(0.4, 0.18, 0.4))
	await get_tree().process_frame
	for t in [["low 0.25", Vector3(0, g + 0.1, 0)], ["high 0.6", Vector3(2, g + 0.1, -3)], ["lip 0.18", Vector3(0, g + 0.1, -4)]]:
		var y: float = await _walk(p, t[1], &"move_right", 50)
		print("STEP %s: end y %.2f (rise %.2f)" % [t[0], y, y - g])
	get_tree().quit()
