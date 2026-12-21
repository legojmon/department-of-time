#[compute]
#version 450

// Pass 8, at an eighth of the resolution: the light scattered inside the eye. A narrow, a
// medium and a wide blur of the boosted scene make the halo and the veil; three lines of
// samples through each bright source make the starburst.

#include "age_vision_params.inc"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 1) uniform sampler2D stray_8;
layout(set = 0, binding = 2) uniform sampler2D stray_16;
layout(set = 0, binding = 3) uniform sampler2D stray_32;
layout(rgba16f, set = 0, binding = 4) uniform restrict writeonly image2D dst;

layout(push_constant, std430) uniform Pass {
	ivec2 dst_size;
	vec2 inv_dst_size;
}
pass;

const int STEPS = 12;
// Spike directions fixed to the eye, a little uneven like a real lens.
const vec2 SPIKES[3] = vec2[](vec2(0.966, 0.259), vec2(-0.342, 0.940), vec2(-0.707, -0.707));

vec3 bright(vec2 uv) {
	vec3 color = textureLod(stray_8, uv, 0.0).rgb;
	float luminance = dot(color, LUMA);
	return color * max(luminance - p.burst.w, 0.0) / max(luminance, 0.0001);
}

void main() {
	ivec2 xy = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(xy, pass.dst_size))) {
		return;
	}
	vec2 uv = (vec2(xy) + 0.5) * pass.inv_dst_size;
	vec3 veil = textureLod(stray_8, uv, 0.0).rgb * 0.45;
	veil += textureLod(stray_16, uv, 0.0).rgb * 0.3;
	veil += textureLod(stray_32, uv, 0.0).rgb * 0.25;
	vec3 result = veil * p.stray.x;
	if (p.burst.x > 0.0) {
		vec3 spikes = vec3(0.0);
		float weight_sum = 0.0;
		for (int axis = 0; axis < 3; axis++) {
			vec2 along = SPIKES[axis] * vec2(1.0 / p.burst.z, 1.0) * p.burst.y;
			for (int i = 1; i <= STEPS; i++) {
				float t = float(i) / float(STEPS);
				float weight = (1.0 - t) * (1.0 - t);
				spikes += weight * (bright(uv + along * t) + bright(uv - along * t));
				weight_sum += weight;
			}
		}
		result += spikes / weight_sum * p.burst.x;
	}
	imageStore(dst, xy, vec4(result, 1.0));
}
