#[compute]
#version 450

// Pass 7: one pixel of memory. r holds the brightness the eye is used to (log2), which
// follows the brightness in view quickly upwards and slowly downwards; g holds the
// brightness in view now.

#include "age_vision_params.inc"

layout(local_size_x = 1, local_size_y = 1, local_size_z = 1) in;

layout(set = 0, binding = 1) uniform sampler2D src;
layout(rgba16f, set = 0, binding = 2) uniform restrict image2D state;

layout(push_constant, std430) uniform Pass {
	float reset; // 1 on the first frame: start adapted
	float pad0;
	float pad1;
	float pad2;
}
pass;

void main() {
	// What the eye looks at counts most: weight the middle of the view.
	vec3 sum = vec3(0.0);
	float weight_sum = 0.0;
	for (int y = 0; y < 6; y++) {
		for (int x = 0; x < 8; x++) {
			vec2 uv = (vec2(x, y) + 0.5) / vec2(8.0, 6.0);
			vec2 off = (uv - 0.5) * 2.0;
			float weight = 1.0 / (1.0 + 3.0 * dot(off, off));
			sum += textureLod(src, uv, 0.0).rgb * weight;
			weight_sum += weight;
		}
	}
	float now = log2(max(dot(sum / weight_sum, LUMA), 0.0005));
	float used_to = imageLoad(state, ivec2(0)).r;
	if (pass.reset > 0.5) {
		used_to = now;
	}
	used_to = mix(used_to, now, now > used_to ? p.adapt.x : p.adapt.y);
	imageStore(state, ivec2(0), vec4(used_to, now, 0.0, 1.0));
}
