extends Node3D
## An umbrella held over a townsperson (pr1-pr4 references: in the rain the umbrella is the
## figure's shape - a dome wider than the body, often its one bright colour). Open only while it
## rains (GameState weather_now.rain); built in code: a shaft from the hand's height up past the
## head, a stepped dome canopy, a dark rim and tip. Parented under a chest-bone attachment.

const SHADER := preload("res://addons/n64_runtime/shaders/n64_actor.gdshader")

@export var colour := Color("c0392b")
## The canopy's radius (m) and how far over the chest bone its rim sits.
@export var radius := 0.42
@export var lift := 0.74

var _open := -1


func _ready() -> void:
	var dark := colour.darkened(0.45)
	_part(_shaft(), Color("2a2a2e"))
	for k in 4:
		var t := float(k) / 4.0
		var r := radius * (1.0 - t * t * 0.85)
		_part(_disc(r, 0.05, lift + 0.04 + t * 0.2), colour if k % 2 == 0 else colour.lightened(0.08))
	_part(_disc(radius * 1.02, 0.025, lift), dark)
	_part(_disc(0.03, 0.12, lift + 0.28), Color("2a2a2e"))
	_update()


func _process(_d: float) -> void:
	_update()


func _update() -> void:
	var gs := get_node_or_null(^"/root/GameState")
	var rain := 0.0
	if gs:
		rain = float((gs.get(&"weather_now") as Dictionary).get("rain", 0.0))
	var want := 1 if rain > 0.25 else 0
	if want != _open:
		_open = want
		visible = want == 1


func _part(mesh: Mesh, col: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter(&"untextured", true)
	m.set_shader_parameter(&"albedo_color", col)
	mi.material_override = m
	add_child(mi)


func _shaft() -> Mesh:
	var b := BoxMesh.new()
	b.size = Vector3(0.025, lift + 0.5, 0.025)
	var st := SurfaceTool.new()
	st.create_from(b, 0)
	var mesh := st.commit()
	# (from about the hand's height up through the canopy)
	var xf := Transform3D(Basis.IDENTITY, Vector3(0, (lift + 0.5) * 0.5 - 0.42, 0.02))
	var out := ArrayMesh.new()
	var arrays := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i] = xf * v[i]
	arrays[Mesh.ARRAY_VERTEX] = v
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## A flat octagonal slab, radius `r`, `h` thick, its bottom at `y`.
func _disc(r: float, h: float, y: float) -> Mesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 8
	c.rings = 1
	var arrays := c.get_mesh_arrays()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i].y += y + h * 0.5
	arrays[Mesh.ARRAY_VERTEX] = v
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out
