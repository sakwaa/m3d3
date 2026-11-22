extends Node
# Down the tiers shaft ladder and back up: mounts from the top, holds down, saves frames as the
# island dissolves (d_###), then up (u_###). OUT=dir.
var out := ""
var _saved := {}

func _shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(tag + ".png"))

func _press(a: StringName) -> void:
	for x in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
		Input.action_release(x)
	if a != &"":
		Input.action_press(a)

func _ready() -> void:
	out = OS.get_environment("OUT")
	for i in 900:
		await get_tree().process_frame
	var p = ZoneManager.player
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(4.0, 4.6, 7.25)))
	for i in 30:
		await get_tree().process_frame
	var ll: Node = null
	for n in p.find_children("*", "", true, false):
		if n is LocoLadder:
			ll = n
	print("SHAFT ladder state ", ll, " pos ", p.global_position)
	var ok: bool = ll.try_mount(Vector3(0, 0, -1))
	print("SHAFT mount ", ok)
	for i in 60:
		await get_tree().process_frame
	await _shot("d_top")
	_press(&"move_back")
	var marks := [3.0, 0.0, -1.5, -2.5, -4.0, -7.0]
	var k := 0
	var fk := 0
	for i in 2400:
		await get_tree().process_frame
		var y: float = p.global_position.y
		if RenderScale.under_amount > 0.0 and RenderScale.under_amount < 1.0 and fk < 8 and i % 4 == 0:
			await _shot("fd_%02d" % fk)
			fk += 1
		if i % 120 == 0:
			print("SHAFT down f%d y %.2f state %s under %.2f" % [i, y, p.get(&"state_name") if p.get(&"state_name") else "", RenderScale.under_amount])
		if k < marks.size() and y < marks[k]:
			await _shot("d_%02d" % k)
			k += 1
		if y < -9.2 and i > 60:
			break
	_press(&"")
	for i in 60:
		await get_tree().process_frame
	await _shot("d_bottom")
	print("SHAFT bottom y %.2f under %.2f" % [p.global_position.y, RenderScale.under_amount])
	# walk a little into the undercroft
	_press(&"move_back")
	for i in 40:
		await get_tree().process_frame
	_press(&"")
	for i in 30:
		await get_tree().process_frame
	await _shot("cave")
	print("SHAFT cave at ", p.global_position)
	# back up: on at the bottom, hold up
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(4.0, -9.45, 6.3)))
	for i in 20:
		await get_tree().process_frame
	print("SHAFT remount ", ll.try_mount(Vector3(0, 0, 1)))
	for i in 40:
		await get_tree().process_frame
	_press(&"move_forward")
	fk = 0
	k = 0
	var umarks := [-6.0, -2.0, 1.0, 2.5, 3.5]
	for i in 2600:
		await get_tree().process_frame
		var y: float = p.global_position.y
		if i % 120 == 0:
			print("SHAFT up f%d y %.2f under %.2f" % [i, y, RenderScale.under_amount])
		if RenderScale.under_amount > 0.0 and RenderScale.under_amount < 1.0 and fk < 8 and i % 4 == 0:
			await _shot("fu_%02d" % fk)
			fk += 1
		if k < umarks.size() and y > umarks[k]:
			await _shot("u_%02d" % k)
			k += 1
		if y > 4.4 and i > 60:
			break
	for i in 90:
		await get_tree().process_frame
	_press(&"")
	await _shot("u_top")
	print("SHAFT top again y %.2f under %.2f at %s" % [p.global_position.y, RenderScale.under_amount, p.global_position])
	get_tree().quit()
