// Department of Time - the protagonist's scalp hair, which greys, thins and recedes.
//
// Alpha-blended with a depth pre-pass: full hair is solid and writes depth, the hairline and
// thinning hair are soft and see-through, so neither the edge of the hair nor the gaps
// between sparse strands are cut out hard. See aging_hair.gdshaderinc for the uniforms.
shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://entities/player/aging/shaders/aging_hair.gdshaderinc"

varying float v_removed;

void vertex() {
	v_rank = use_rank ? COLOR.r : 1.0;
	v_removed = aging_hair_removed(v_rank, thin, recede);
}

void fragment() {
	float turned;
	vec4 hair = aging_hair(UV, turned);
	ALBEDO = hair.rgb;
	// Thinned hair seen edge-on would stand on the outline of the skull as a row of teeth or
	// a flat card: the more of it is gone, the more it fades towards the silhouette.
	float facing = smoothstep(0.05, 0.45, abs(dot(NORMAL, VIEW)));
	ALPHA = hair.a * mix(1.0, facing, max(smoothstep(0.1, 0.5, v_removed), thin));
	ROUGHNESS = mix(roughness, roughness_grey, turned);
	SPECULAR = specular_level * (1.0 - 0.4 * turned);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
