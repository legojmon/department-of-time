#[compute]
#version 450

// Pass 1: the scene at half resolution, with the near blur level of each pixel in alpha.

#include "age_vision_params.inc"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 1) uniform sampler2D src_color;
layout(set = 0, binding = 2) uniform sampler2D src_depth;
layout(rgba16f, set = 0, binding = 3) uniform restrict writeonly image2D dst;

layout(push_constant, std430) uniform Pass {
	ivec2 dst_size;
	vec2 inv_dst_size;
	ivec2 src_size;
	ivec2 pad;
}
pass;

void main() {
	ivec2 xy = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(xy, pass.dst_size))) {
		return;
	}
	vec2 uv = (vec2(xy) + 0.5) * pass.inv_dst_size;
	vec3 color = textureLod(src_color, uv, 0.0).rgb;
	// Reversed Z: the largest of the four depths is the nearest surface, and the nearest
	// surface decides how blurred this block is.
	// Four fetches, not textureGather: on the target driver (AMD, Vulkan 1.2.133) a gather
	// from the depth attachment did not return the depths and every pixel came out blurred.
	ivec2 corner = min(xy * 2, pass.src_size - 2);
	float nearest = max(
			max(texelFetch(src_depth, corner, 0).r, texelFetch(src_depth, corner + ivec2(1, 0), 0).r),
			max(texelFetch(src_depth, corner + ivec2(0, 1), 0).r, texelFetch(src_depth, corner + ivec2(1, 1), 0).r));
	imageStore(dst, xy, vec4(color, near_blur(nearest)));
}
