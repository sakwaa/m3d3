extends Node
## Rounds an actor-tool model (ActorModel data): tube pieces under 8 sides re-sampled to 8
## (ActorPieceOps.set_sides), box pieces turned into lathed tubes - rings along the bone with a
## rounded profile (torso: eased edges; head: a head's taper; hands, feet: softened). Paint and
## vertex colours follow by nearest (ActorPiece.paint_snapshot / restore_paint). Saves the scene.
##   MODEL=res://characters/player_model.tscn tools/godot_run.sh --headless --path . tests/pixel/round_actor.tscn

const SIDES := 8
## Box -> tube profiles by bone: [heights along the box 0..1, radius scale].
const PROFILES := {
	"head": [[0.0, 0.62], [0.12, 0.9], [0.4, 1.0], [0.72, 0.96], [0.9, 0.74], [1.0, 0.36]],
	"hips": [[0.0, 0.84], [0.2, 1.0], [0.8, 1.0], [1.0, 0.9]],
	"chest": [[0.0, 0.88], [0.25, 1.0], [0.75, 1.0], [1.0, 0.8]],
	"hand": [[0.0, 0.82], [0.25, 1.0], [0.75, 0.96], [1.0, 0.66]],
	"foot": [[0.0, 0.78], [0.2, 1.0], [0.8, 0.96], [1.0, 0.7]],
}


func _ready() -> void:
	var path := OS.get_environment("MODEL")
	var root: Node = (load(path) as PackedScene).instantiate()
	add_child(root)
	var d = root.get(&"data")
	var tubes := 0
	var boxes := 0
	for p in d.pieces:
		var snap: Dictionary = p.paint_snapshot()
		if p.is_tube():
			if p.sides() < SIDES:
				ActorPieceOps.set_sides(p, SIDES)
				p.restore_paint(snap)
				tubes += 1
			continue
		var prof := _profile(String(p.bone))
		if prof.is_empty() or p.vertices.is_empty():
			continue
		var bb := AABB(p.vertices[0], Vector3.ZERO)
		for v in p.vertices:
			bb = bb.expand(v)
		var c := bb.get_center()
		var rx := bb.size.x * 0.5 * 1.08  # (an ellipse through the box's sides, a little out: near its corners' reach)
		var rz := bb.size.z * 0.5 * 1.08
		var n := 10 if String(p.bone) == "head" else SIDES
		var verts := PackedVector3Array()
		var rings: Array[PackedInt32Array] = []
		for q in prof:
			var ring := PackedInt32Array()
			var y: float = bb.position.y + bb.size.y * float(q[0])
			for k in n:
				var a := TAU * (k + 0.5) / n
				ring.append(verts.size())
				verts.append(Vector3(c.x + cos(a) * rx * float(q[1]), y, c.z + sin(a) * rz * float(q[1])))
			rings.append(ring)
		p.vertices = verts
		p.face_indices = PackedInt32Array()
		p.face_counts = PackedInt32Array()
		p.rings = rings
		p.cap_start = true
		p.cap_end = true
		p.rebuild_tube_faces()
		p.restore_paint(snap)
		boxes += 1
	var ps := PackedScene.new()
	var err := ps.pack(root)
	if err == OK:
		err = ResourceSaver.save(ps, path)
	print("ROUND %s: %d tubes to %d sides, %d boxes lathed, %s" % [path, tubes, SIDES, boxes, error_string(err)])
	get_tree().quit()


static func _profile(bone: String) -> Array:
	for k in PROFILES:
		if bone.begins_with(k):
			return PROFILES[k]
	return []
