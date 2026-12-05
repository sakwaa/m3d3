#[compute]
#version 450
// MoverShadow's sun camera: its depth buffer (only moving things drawn) as distance along the
// sun from the camera, metres (far where nothing stands) - read by pixel_surface.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform sampler2D depth_tex;
layout(r32f, set = 0, binding = 1) uniform restrict writeonly image2D dist_out;
layout(push_constant, std430) uniform Params {
	vec2 size;
	float near;
	float far;
} p;

void main() {
	ivec2 xy = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(xy, ivec2(p.size)))) {
		return;
	}
	// (reversed Z, orthographic: 1 at the near plane, 0 at the far - linear between)
	float d = texelFetch(depth_tex, xy, 0).r;
	imageStore(dist_out, xy, vec4(p.near + (1.0 - d) * (p.far - p.near)));
}
