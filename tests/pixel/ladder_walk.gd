extends Node
# In the tiers undercroft, walks slowly past the shaft ladder; frames m_###.png every other frame.
func _press(a: StringName) -> void:
	for x in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
		Input.action_release(x)
	if a != &"":
		Input.action_press(a, 0.35)

func _ready() -> void:
	var out := OS.get_environment("OUT")
	for i in 300:
		await get_tree().process_frame
	ZoneManager.player.teleport(Transform3D(Basis.IDENTITY, Vector3(2.2, -9.4, 5.2)))
	for i in 200:
		await get_tree().process_frame
	if OS.get_environment("NOBEAM") != "":
		for n in get_tree().root.find_children("*", "Node3D", true, false):
			if n.get_script() and String(n.get_script().resource_path).ends_with("light_shaft.gd"):
				n.visible = false
	if OS.get_environment("NOLADDER") != "":
		for l in Ladder.all(get_tree()):
			(l as Node3D).visible = false
	_press(&"move_right")
	for i in 120:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if i % 2 == 1:
			get_viewport().get_texture().get_image().save_png(out.path_join("m_%03d.png" % i))
	get_tree().quit()
