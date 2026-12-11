extends Node
## pixel_shot INJECT probe: signs with existing faces (textures/signs) beside the player's spot
## (PROP_AT="x,z", PROP_Y), sized to their faces, for checking how the script reads in the
## pixel view. Prints SIGNS <n> and each face's pixel size.

func _ready() -> void:
	for i in 3:
		await get_tree().process_frame
	var scene := get_tree().current_scene
	var at := Vector3.ZERO
	if OS.get_environment("PROP_AT") != "":
		var two := OS.get_environment("PROP_AT").split(",")
		at = Vector3(float(two[0]), 0, float(two[1]))
	at.y = float(OS.get_environment("PROP_Y")) if OS.get_environment("PROP_Y") != "" else 1.0
	var faces := []
	for f in DirAccess.get_files_at("res://textures/signs"):
		if f.ends_with(".res"):
			faces.append("res://textures/signs/" + f)
	faces.sort()
	var kinds := [Signpost.Kind.POST, Signpost.Kind.WALL, Signpost.Kind.NOBORI, Signpost.Kind.POST]
	var n := 0
	for i in kinds.size():
		var tex: Texture2D = load(faces[(i * 7) % faces.size()])
		var asp := float(tex.get_width()) / float(tex.get_height())
		var s := Signpost.new()
		s.kind = kinds[i]
		var h := 0.6 if kinds[i] != Signpost.Kind.NOBORI else 1.6
		if asp < 1.0 and kinds[i] != Signpost.Kind.NOBORI:
			h = 1.0
		s.board_size = Vector2(h * asp, h)
		s.face_texture = tex
		s.text = "x"
		s.position = at + Vector3((i - 1.5) * 2.4, 0, 0)
		if kinds[i] == Signpost.Kind.WALL:
			s.position.y += 1.2
		scene.add_child(s)
		print("SIGN %s face %dx%d board %s" % [faces[(i * 7) % faces.size()].get_file(), tex.get_width(), tex.get_height(), s.board_size])
		n += 1
	print("SIGNS %d" % n)
