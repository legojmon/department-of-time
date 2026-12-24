// Department of Time - shared by the protagonist's scalp hair (aging_hair.gdshader) and his
// brows and lashes (aging_fine_hair.gdshader): greying and thinning strand by strand.
//
//   albedo     RGBA hair photograph (CC0 MakeHuman)
//   age_mask   R = order in which the painted strands are lost, G = order in which they turn
//              grey, both spread evenly over 0..1 (built by character_aging.py). Without it
//              (`use_age_mask` off) the order is a fine noise stretched along the hairs.
//   COLOR.r    recession rank on the scalp hair: 0 goes first (forehead, crown), 1 stays
//              longest (the horseshoe above the ears). Only read when `use_rank` is set.
// PlayerAgingRig drives `grey`, `thin` and `recede`.

#include "res://entities/player/aging/shaders/aging_hair_loss.gdshaderinc"

uniform sampler2D albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D age_mask : hint_default_transparent, filter_linear_mipmap, repeat_disable;

group_uniforms age;
uniform float grey : hint_range(0.0, 1.0) = 0.0;
uniform float thin : hint_range(0.0, 1.0) = 0.0;
uniform float recede : hint_range(0.0, 1.0) = 0.0;
uniform bool use_rank = true;
uniform bool use_age_mask = true;
uniform vec2 noise_scale = vec2(160.0, 900.0);                   // strand noise without a mask
uniform float strand_softness : hint_range(0.02, 0.6) = 0.35;    // how gradually a strand goes
uniform vec3 grey_tint : source_color = vec3(0.82, 0.82, 0.81);

group_uniforms surface;
uniform float alpha_gain : hint_range(0.0, 8.0) = 1.0;           // lifts faint photographs
uniform float darkness : hint_range(0.0, 2.0) = 1.0;             // scales the photograph
uniform float lift : hint_range(0.0, 0.5) = 0.0;                 // added to it: dark grey, not black
uniform float roughness : hint_range(0.0, 1.0) = 0.78;
uniform float roughness_grey : hint_range(0.0, 1.0) = 0.92;      // white hair is dull, not wet
uniform float specular_level : hint_range(0.0, 1.0) = 0.25;
group_uniforms;

instance uniform float chroma : hint_range(0.0, 1.5) = 0.0;      // 0 grey .. 1 authored colour

varying float v_rank;

// Colour (rgb) and coverage (a) of the hair at `uv` for the current age; `turned` is the
// share of grey at this strand.
vec4 aging_hair(vec2 uv, out float turned) {
	vec4 tex = texture(albedo, uv);
	vec2 order;
	if (use_age_mask) {
		order = texture(age_mask, uv).rg;
	} else {
		order = vec2(aging_value_noise(uv * noise_scale),
				aging_value_noise(uv * noise_scale + vec2(37.0, 11.0)));
	}

	// Greying strand by strand, in the albedo: a wide band of strands is on its way at any
	// time, so the head reads as salt and pepper, not as black hair with white flecks.
	turned = smoothstep(order.g - 0.3, order.g + 0.3, mix(-0.3, 1.3, grey));
	float luma = dot(tex.rgb, vec3(0.2126, 0.7152, 0.0722));
	// White hair keeps a little of the light and dark of the photograph, so it still reads as
	// strands, and the strands differ: some silver, some a darker iron grey.
	float strand = clamp(luma * 5.0, 0.0, 1.0);
	vec3 white = grey_tint * (0.68 + 0.32 * strand) * mix(0.8, 1.0, order.r);
	vec3 base = mix(tex.rgb * darkness + lift, white, turned);
	luma = dot(base, vec3(0.2126, 0.7152, 0.0722));

	// Thinning: the strand order decides which strands of the removed share go, softly, so
	// sparse hair is see-through instead of punched with holes.
	float removed = aging_hair_removed(v_rank, thin, recede);
	float threshold = removed * (1.0 + strand_softness);
	float kept = smoothstep(threshold - strand_softness, threshold, order.r);
	return vec4(mix(vec3(luma), base, chroma), clamp(tex.a * alpha_gain, 0.0, 1.0) * kept);
}
