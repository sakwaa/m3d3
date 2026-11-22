extends Node
func _ready() -> void:
	for i in 300:
		await get_tree().process_frame
	var p = ZoneManager.player
	for spot in [["spawn shore", p.global_position], ["meadow", Vector3(0, 2.7, 0)], ["shore west", Vector3(15, 0.7, 5)], ["undercroft", Vector3(1.8, -9.4, 4.1)], ["back to meadow", Vector3(-2, 2.7, -4)]]:
		p.teleport(Transform3D(Basis.IDENTITY, spot[1]))
		for i in 90:
			await get_tree().process_frame
		print("UNDER %s at %s -> %.2f" % [spot[0], p.global_position.snapped(Vector3.ONE * 0.1), RenderScale.under_amount])
	get_tree().quit()
