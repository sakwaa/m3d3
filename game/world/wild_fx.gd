class_name WildFx
extends Node3D
## The wild's live bits (references/style/nausicaa_study.md; the builder writes this node into a
## zone with a wild patch):
##   puffs - puffball heads (x, y, z, radius): brushed past, one bursts - a puff of pale spores
##           thrown out round it, drifting up and fading over a few seconds (n64_spore_burst);
##           it fills again before it can burst again
##   dust  - dust-bank puffs (x, y, z, radius) where the wild meets open sand: soft lit billows,
##           breathing and drifting a little on the wind (n64_dust_puff)

const BURST := preload("res://addons/n64_runtime/shaders/n64_spore_burst.gdshader")
const DUST := preload("res://addons/n64_runtime/shaders/n64_dust_puff.gdshader")
const MOTES := 40
const LIFE := 3.6
const REFILL := 6.0

@export var puffs := PackedVector4Array()
@export var dust := PackedVector4Array()

var _ready_at := PackedFloat32Array()
var _player: Node3D
var _clock := 0.0
var _last := Vector3.INF


func _ready() -> void:
	_ready_at.resize(puffs.size())
	if not dust.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		var q := QuadMesh.new()
		q.size = Vector2(2, 2)
		mm.mesh = q
		mm.instance_count = dust.size()
		for i in dust.size():
			var d := dust[i]
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(d.x, d.y, d.z)))
			mm.set_instance_custom_data(i, Color(d.w, randf(), randf(), 0.0))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		var m := ShaderMaterial.new()
		m.shader = DUST
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi, false, Node.INTERNAL_MODE_BACK)


func _process(delta: float) -> void:
	_clock += delta
	if puffs.is_empty():
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		if _player == null:
			return
	var p := _player.global_position
	var moving := _last != Vector3.INF and _last.distance_to(p) > 0.002
	_last = p
	if not moving:
		return
	for i in puffs.size():
		var c := puffs[i]
		if _clock < _ready_at[i]:
			continue
		# (the player's body: a segment from the feet up 1.7 m, half a metre round)
		var head := Vector3(c.x, c.y, c.z)
		var on := Vector3(p.x, clampf(head.y, p.y, p.y + 1.7), p.z)
		if on.distance_to(head) < c.w + 0.45:
			_ready_at[i] = _clock + REFILL
			burst(head, c.w)


## A puff of spores thrown out from `at` (a head `r` across).
func burst(at: Vector3, r: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mm.mesh = box
	mm.instance_count = MOTES
	for i in MOTES:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		var d := Vector3(randf_range(-1, 1), randf_range(-0.2, 1.0), randf_range(-1, 1)).normalized()
		mm.set_instance_custom_data(i, Color(d.x * 0.5 + 0.5, d.y * 0.5 + 0.5, d.z * 0.5 + 0.5, randf()))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = BURST
	m.set_shader_parameter(&"origin", at)
	m.set_shader_parameter(&"radius", r)
	m.set_shader_parameter(&"born", fmod(Time.get_ticks_msec() * 0.001, 3600.0))  # (GameState's n64_time clock)
	m.set_shader_parameter(&"life", LIFE)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(at - Vector3.ONE * 4.0, Vector3.ONE * 8.0)
	mi.top_level = true
	add_child(mi, false, Node.INTERNAL_MODE_BACK)
	get_tree().create_timer(LIFE + 0.2).timeout.connect(mi.queue_free)
