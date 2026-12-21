#[compute]
#version 450

// Pass 9, at full resolution: writes the aged view back into the scene colour.

#include "age_vision_params.inc"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rgba16f, set = 0, binding = 1) uniform restrict image2D color;
layout(set = 0, binding = 2) uniform sampler2D depth;
layout(set = 0, binding = 3) uniform sampler2D half_res;
layout(set = 0, binding = 4) uniform sampler2D quarter_res;
layout(set = 0, binding = 5) uniform sampler2D stray;
layout(set = 0, binding = 6) uniform sampler2D adapt_state;

layout(push_constant, std430) uniform Pass {
	ivec2 size;
	vec2 inv_size;
}
pass;

void main() {
	ivec2 xy = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(xy, pass.size))) {
		return;
	}
	vec2 uv = (vec2(xy) + 0.5) * pass.inv_size;
	vec4 scene = imageLoad(color, xy);
	vec3 result = scene.rgb;

	// Presbyopia and lost acuity: near things blur first, then everything a little.
	float level = 0.0;
	if (p.blur.z > 0.5) {
		vec4 soft = textureLod(half_res, uv, 0.0);
		vec4 softer = textureLod(quarter_res, uv, 0.0);
		// The blurred level lets a near object smear over the sharp things behind its edge.
		level = max(near_blur(texelFetch(depth, xy, 0).r), softer.a);
		level = clamp(level + p.blur.x, 0.0, 1.0);
		result = level < 0.5
				? mix(result, soft.rgb, level * 2.0)
				: mix(soft.rgb, softer.rgb, level * 2.0 - 1.0);
	}

	// Light scattered in the lens: halo, spikes and a veil that lifts the blacks.
	vec2 state = texelFetch(adapt_state, ivec2(0), 0).rg;
	result = result * (1.0 - p.stray.x) + textureLod(stray, uv, 0.0).rgb;
	result += vec3(exp2(state.g)) * p.stray.y;

	// Yellowed lens: coloured things lose their blue, greys get a breath of sepia.
	float high = max(result.r, max(result.g, result.b));
	float low = min(result.r, min(result.g, result.b));
	float coloured = smoothstep(0.08, 0.35, (high - low) / max(high, 0.0001));
	result = mix(result, result * p.tint.rgb, coloured);
	float luminance = dot(result, LUMA);
	result = mix(result, luminance * p.sepia.rgb, p.sepia.a * (1.0 - coloured));

	// Eyes still used to the light see the dark darker.
	float lag = clamp(state.r - state.g, 0.0, 3.0);
	result *= max(exp2(-p.adapt.z * 0.6 * lag), p.adapt.w);

	// Narrowed field.
	vec2 centred = (uv - 0.5) * vec2(p.burst.z, 1.0);
	result *= 1.0 - p.field.x * smoothstep(p.field.y, p.field.z, length(centred));

	// Floaters: faint rings that drift across the view.
	if (p.field.w > 0.0) {
		float shade = 0.0;
		for (int i = 0; i < 4; i++) {
			vec2 delta = (uv - p.floater[i].xy) * vec2(p.burst.z, 1.0);
			float d = length(delta) / p.floater[i].z;
			float ring = smoothstep(1.0, 0.55, d) * (0.5 + 0.5 * smoothstep(0.15, 0.85, d));
			shade += ring * p.floater[i].w;
		}
		result *= 1.0 - min(shade * p.field.w, 0.5);
	}

	if (p.blur.w > 0.5) {
		// Debug view: blur level in red, distance in green (dark under 1 m, mid to 3 m,
		// bright beyond), raw depth in blue.
		float raw = texelFetch(depth, xy, 0).r;
		float metres = linear_depth(raw);
		result = vec3(level, metres < 1.0 ? 0.02 : (metres < 3.0 ? 0.2 : 1.5), raw > 0.5 ? 1.0 : 0.0);
	}
	imageStore(color, xy, vec4(result, scene.a));
}
