extends Node
## Solves the Sokoban test level (zones/puzzle/push_puzzle.tscn) by shoving its block along the
## route, checking each step: east from the start is walled by the pillar after one cell; the
## gate stays shut until the block rests on the switch, then lifts; pushing the block off the
## switch shuts it again. PASS / FAIL lines; OUT=dir saves the start and the solved view.
##   godot --path . --resolution 1280x960 tests/puzzle/push_puzzle_test.tscn OUT=dir

var _fails := 0


func _ready() -> void:
	var zone: Node = (load("res://zones/puzzle/push_puzzle.tscn") as PackedScene).instantiate()
	zone.set(&"intro", false)
	get_tree().root.add_child.call_deferred(zone)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = zone
	ZoneManager._adopt_current_scene(&"")
	GameState.set_time(12.0)
	GameState.set_weather(&"sunny", 0.0)
	var p: Actor = ZoneManager.player
	p.scripted = true
	for i in 60:
		await get_tree().physics_frame
	var block: PushBlock = get_tree().get_first_node_in_group(PushBlock.GROUP)
	var sw: FloorSwitch = zone.find_children("*", "FloorSwitch", true, false)[0]
	var gate: MachineDoor = zone.find_children("*", "MachineDoor", true, false)[0]
	_check("block at its start cell", block.pos.distance_to(Vector3(-3.6, 0.0, 1.2)) < 0.05)
	await _shot("start")
	# one east, then the pillar (3,3) walls the next
	_check("east from the start moves", await _push(block, Vector3.RIGHT))
	_check("east again is walled by the pillar", not await _push(block, Vector3.RIGHT))
	_check("west back to the start", await _push(block, Vector3.LEFT))
	# the route: north one, east three, north one
	_check("north to (1,2)", await _push(block, Vector3.FORWARD))
	for i in 3:
		_check("east %d" % (i + 1), await _push(block, Vector3.RIGHT))
	_check("gate shut before the switch", gate.moved < 0.01 and not sw.pressed)
	_check("north onto the switch", await _push(block, Vector3.FORWARD))
	await _settle(30)
	_check("switch pressed", sw.pressed and MachineBus.value(&"gate") > 0.5)
	await _settle(200)
	_check("gate lifted (moved %.2f)" % gate.moved, gate.moved > 0.99)
	# the player through the gate's opening: the gap is clear above the floor
	var space := (zone as Node3D).get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(0.0, 1.0, -4.0), Vector3(0.0, 1.0, -11.0))
	q.exclude = [p.get_rid()]
	_check("the way north is open", space.intersect_ray(q).is_empty())
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(1.6, 0.3, -1.2)))
	await _settle(60)
	await _shot("solved")
	# off the switch again (north, into the corner) shuts it
	_check("north off the switch", await _push(block, Vector3.FORWARD))
	await _settle(200)
	_check("gate shut again (moved %.2f)" % gate.moved, gate.moved < 0.01 and not sw.pressed)
	print("PUZZLE %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit()


## One shove; waits for the block to come to rest. True if it moved.
func _push(block: PushBlock, dir: Vector3) -> bool:
	for i in 120:
		if block.ready_to_move():
			break
		await get_tree().physics_frame
	var from := block.pos
	if not block.shove(dir):
		return false
	for i in 400:
		await get_tree().physics_frame
		if block.ready_to_move():
			break
	return block.pos.distance_to(from) > 0.5


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _shot(n: String) -> void:
	var out := OS.get_environment("OUT")
	if out == "":
		return
	for i in 4:
		await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(out)
	get_viewport().get_texture().get_image().save_png(out.path_join(n + ".png"))
