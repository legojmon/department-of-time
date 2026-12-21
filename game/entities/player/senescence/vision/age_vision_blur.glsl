#[compute]
#version 450

// Passes 2 to 6: a four-tap tent filter that halves the resolution (or keeps it, to
// smooth). With boost on, bright sources are weighted up first: that image becomes the
// light scattered inside the eye.

#include "age_vision_params.inc"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 1) uniform sampler2D src;
layout(rgba16f, set = 0, binding = 2) uniform restrict writeonly image2D dst;

layout(push_constant, std430) uniform Pass {
	ivec2 dst_size;
	vec2 inv_dst_size;
	vec2 tap_offset; // in uv
	float boost; // 1 weights bright sources up
	float pad;
}
pass;

void main() {
	ivec2 xy = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(xy, pass.dst_size))) {
		return;
	}
	vec2 uv = (vec2(xy) + 0.5) * pass.inv_dst_size;
	vec4 sum = textureLod(src, uv + pass.tap_offset * vec2(-1.0, -1.0), 0.0);
	sum += textureLod(src, uv + pass.tap_offset * vec2(1.0, -1.0), 0.0);
	sum += textureLod(src, uv + pass.tap_offset * vec2(-1.0, 1.0), 0.0);
	sum += textureLod(src, uv + pass.tap_offset * vec2(1.0, 1.0), 0.0);
	sum *= 0.25;
	if (pass.boost > 0.5) {
		float luminance = dot(sum.rgb, LUMA);
		sum.rgb *= 1.0 + p.stray.z * max(luminance - p.stray.w, 0.0);
	}
	imageStore(dst, xy, sum);
}
