extends Node
# The analog gait's final pose (after MotionPose): bone positions (skeleton space) each physics
# frame at stick STRENGTH (default 0.3; 0 stands) -> OUT/bones.txt, one line per frame. JUMP=1 jumps, FALL=<m> drops.
var out := ""
var log_f: FileAccess
var skel: Skeleton3D
var rec := false
const B := ["hips", "spine", "chest", "neck", "head", "thigh_L", "shin_L", "foot_L", "thigh_R", "shin_R", "foot_R", "upper_arm_L", "forearm_L", "hand_L", "upper_arm_R", "forearm_R", "hand_R"]
func _dump() -> void:
	if not rec:
		return
	var p = ZoneManager.player
	var ap: AnimationPlayer = p._anim
	var s := "ph %.3f gait %.2f v %.2f vy %.2f %s" % [fposmod(ap.current_animation_position / maxf(ap.current_animation_length, 0.01), 1.0), p.gait, Vector2(p.velocity.x, p.velocity.z).length(), p.velocity.y, ap.current_animation]
	for b in B:
		var o := skel.get_bone_global_pose(skel.find_bone(b)).origin
		s += " %s %.4f %.4f %.4f" % [b, o.x, o.y, o.z]
	log_f.store_line(s)
func _ready() -> void:
	out = OS.get_environment("OUT")
	log_f = FileAccess.open(out.path_join("bones.txt"), FileAccess.WRITE)
	for i in 300:
		await get_tree().process_frame
	var p = ZoneManager.player
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(-3.0, 1.1, -5.2)))
	skel = p.find_children("*", "Skeleton3D", true, false)[0]
	skel.skeleton_updated.connect(_dump)
	for i in 30:
		await get_tree().process_frame
	var st := float(OS.get_environment("STRENGTH")) if OS.get_environment("STRENGTH") != "" else 0.3
	if st > 0.0:
		Input.action_press(&"move_right", st)
	for i in 60:
		await get_tree().physics_frame
	rec = true
	# FALL=12: dropped from that high (a cushioned landing) and recorded through the fall
	if OS.get_environment("FALL") != "":
		p.cushion_landing = true
		p.teleport(Transform3D(Basis.IDENTITY, Vector3(-3.0, 1.1 + float(OS.get_environment("FALL")), -5.2)))
	# JUMP=1: jumps at once and records through the air and the landing
	if OS.get_environment("JUMP") == "1":
		Input.action_press(&"jump")
		await get_tree().physics_frame
		await get_tree().physics_frame
		Input.action_release(&"jump")
	for i in 90:
		await get_tree().physics_frame
	log_f.close()
	get_tree().quit()
