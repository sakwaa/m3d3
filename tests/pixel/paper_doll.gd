extends Node3D
## Keeps a paper doll's parts facing the right way: mirrored when the figure faces left on
## screen (the sprite is drawn facing right).
var parts: Array[GeometryInstance3D] = []
var skel: Skeleton3D

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or skel == null:
		return
	var fwd := skel.global_basis * Vector3(0, 0, -1)  # (models face -Z)
	var f := 1.0 if fwd.dot(cam.global_basis.x) < -0.05 else 0.0
	for g in parts:
		g.set_instance_shader_parameter(&"flip", f)
