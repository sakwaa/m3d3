extends SceneTree
# Writes characters/wanderer_preview.tscn: the player model (its own copy of the data) shown
# in the wanderer style, T-posed - for the actor (animation) editor.
func _init() -> void:
	var src: Node = (load("res://characters/player_model.tscn") as PackedScene).instantiate()
	var model := ActorModel.new()
	model.name = OS.get_environment("PNAME") if OS.get_environment("PNAME") != "" else "WandererPreview"
	model.data = (src.get("data") as Resource).duplicate(true)
	model.preview_style = OS.get_environment("PSTYLE") if OS.get_environment("PSTYLE") != "" else "wanderer"
	root.add_child(model)
	await process_frame
	model.rebuild()
	var step: float = model.data.angle_step
	model.data.angle_step = 0.0
	# T-pose: upper arms and forearms straight out to the sides
	for pair in [[&"upper_arm_L", Vector3.LEFT], [&"forearm_L", Vector3.LEFT], [&"hand_L", Vector3.LEFT],
			[&"upper_arm_R", Vector3.RIGHT], [&"forearm_R", Vector3.RIGHT], [&"hand_R", Vector3.RIGHT]]:
		var i := model.bone_index(pair[0])
		if i >= 0:
			model.aim_bone(i, pair[1])
	model.data.angle_step = step
	model.data.root_offset = Vector3.ZERO
	print("POSE ", model.data.pose)
	var ps := PackedScene.new()
	ps.pack(model)
	print("SAVE ", ResourceSaver.save(ps, OS.get_environment("POUT") if OS.get_environment("POUT") != "" else "res://characters/wanderer_preview.tscn"))
	quit()
