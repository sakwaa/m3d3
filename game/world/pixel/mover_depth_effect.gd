@tool
class_name MoverDepthEffect
extends CompositorEffect
## MoverShadow's sun camera: after its opaque pass, the depth copied into `target` as distance
## along the sun (n64_mover_depth.glsl).

var target: RID
var near := 0.05
var far := 120.0
var _rd: RenderingDevice
var _shader: RID
var _pipe: RID
var _sampler: RID


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_OPAQUE
	_rd = RenderingServer.get_rendering_device()
	RenderingServer.call_on_render_thread(_setup)


func _setup() -> void:
	if _rd == null:
		return
	_shader = _rd.shader_create_from_spirv(preload("res://addons/n64_runtime/post/n64_mover_depth.glsl").get_spirv())
	_pipe = _rd.compute_pipeline_create(_shader)
	var ss := RDSamplerState.new()
	_sampler = _rd.sampler_create(ss)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd and _shader.is_valid():
		_rd.free_rid(_sampler)
		_rd.free_rid(_shader)


func _render_callback(_type: int, render_data: RenderData) -> void:
	if not _pipe.is_valid() or not target.is_valid():
		return
	var buffers := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	if buffers == null:
		return
	var size := buffers.get_internal_size()
	var u_d := RDUniform.new()
	u_d.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	u_d.binding = 0
	u_d.add_id(_sampler)
	u_d.add_id(buffers.get_depth_layer(0, false))
	var u_o := RDUniform.new()
	u_o.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u_o.binding = 1
	u_o.add_id(target)
	var set := UniformSetCacheRD.get_cache(_shader, 0, [u_d, u_o])
	var params := PackedFloat32Array([size.x, size.y, near, far]).to_byte_array()
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipe)
	_rd.compute_list_bind_uniform_set(list, set, 0)
	_rd.compute_list_set_push_constant(list, params, params.size())
	_rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	_rd.compute_list_end()
