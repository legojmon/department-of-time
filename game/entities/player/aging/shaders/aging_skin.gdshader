// Department of Time - the protagonist's skin, which ages.
//
// Textures come from game/assets/characters/player_aging (built by
// tools/assets/dot_assets/character_aging.py):
//   albedo_young / albedo_mid / albedo_old   CC0 MakeHuman skins of the same phenotype
//   normal_young                             relief of the young skin
//   normal_old                               relief of the old skin plus authored furrows
//   age_mask   R = onset: how far into the 31..90 range a texel's relief starts to show
//              G = age spots (stronger spots appear earlier and grow)
//              B = cavity: how deep the texel lies in a crease
//   zone_mask  R = oily T-zone, G = lips, B = under-eye
//   face_mask  R = beard shadow
//   COLOR.r    scalp (where the hair grows), COLOR.g its recession rank (see
//              aging_hair_loss.gdshaderinc)
// PlayerAgingRig drives the `age` group and the per-instance `chroma`.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://entities/player/aging/shaders/aging_hair_loss.gdshaderinc"

uniform sampler2D albedo_young : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D albedo_mid : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D albedo_old : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_young : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_old : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D age_mask : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D zone_mask : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D face_mask : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;

group_uniforms age;
uniform float age : hint_range(0.0, 1.0) = 0.0;                  // 0 = 31 years, 1 = 90 years
uniform vec3 skin_weights = vec3(1.0, 0.0, 0.0);                 // young, middle-aged, old
uniform float hair_thin : hint_range(0.0, 1.0) = 0.0;
uniform float hair_recede : hint_range(0.0, 1.0) = 0.0;
uniform float hair_grey : hint_range(0.0, 1.0) = 0.0;
uniform float onset_fade : hint_range(0.01, 1.0) = 0.3;          // age span of a texel's fade-in
uniform float onset_scale : hint_range(0.1, 2.0) = 0.8;          // below 1: wrinkles come earlier
uniform float normal_depth_young : hint_range(0.0, 4.0) = 0.35;
uniform float normal_depth_old : hint_range(0.0, 4.0) = 0.55;
uniform float cavity_strength : hint_range(0.0, 1.0) = 0.3;
uniform float spot_strength : hint_range(0.0, 1.0) = 0.5;
uniform vec3 spot_tint : source_color = vec3(0.47, 0.31, 0.22);
uniform float pallor : hint_range(0.0, 1.0) = 0.12;              // greying of the skin at 90
uniform float old_saturation : hint_range(0.0, 1.0) = 0.75;      // of the old photograph's colour

group_uniforms surface;
uniform float exposure : hint_range(0.2, 1.5) = 0.86;            // scales the photographs
uniform float exposure_old : hint_range(0.2, 2.0) = 1.12;        // the old photograph is darker
uniform vec3 old_balance = vec3(0.94, 1.0, 1.12);
uniform float roughness_young : hint_range(0.0, 1.0) = 0.62;
uniform float roughness_old : hint_range(0.0, 1.0) = 0.74;
uniform float roughness_oily : hint_range(-0.5, 0.0) = -0.1;    // added on the T-zone
uniform float roughness_lips : hint_range(-0.5, 0.0) = -0.2;
uniform float specular_level : hint_range(0.0, 1.0) = 0.3;
uniform float subsurface : hint_range(0.0, 1.0) = 0.12;
uniform float lip_tone : hint_range(0.0, 1.0) = 0.3;             // darkening of the lips
uniform float under_eye_tone : hint_range(0.0, 1.0) = 0.16;      // darkening under the eyes
uniform float under_eye_tone_old : hint_range(0.0, 1.0) = 0.2;
uniform float beard_shadow : hint_range(0.0, 1.0) = 0.22;        // shaved stubble of the young face
uniform float scalp_shadow : hint_range(0.0, 1.0) = 0.6;         // hair roots seen on the scalp

group_uniforms pores;
uniform float pore_scale = 420.0;                                // cells per unit of UV
uniform float pore_depth : hint_range(0.0, 1.0) = 0.1;
uniform float pore_roughness : hint_range(0.0, 0.5) = 0.1;
group_uniforms;

instance uniform float chroma : hint_range(0.0, 1.5) = 0.0;      // 0 grey .. 1 authored colour

varying float v_scalp;
varying float v_scalp_rank;

// Height of the fine relief of skin, 0..1: two sizes of cell, so highlights break up.
float pore_height(vec2 uv) {
	return 0.6 * aging_value_noise(uv * pore_scale) + 0.4 * aging_value_noise(uv * pore_scale * 2.7);
}

void vertex() {
	v_scalp = COLOR.r;
	v_scalp_rank = COLOR.g;
}

void fragment() {
	vec3 young = texture(albedo_young, UV).rgb;
	vec3 mid = texture(albedo_mid, UV).rgb;
	vec3 old = texture(albedo_old, UV).rgb;
	// The old photograph is more orange than the other two: bring it to their hue.
	old *= old_balance;
	vec3 base = (young * skin_weights.x + mid * skin_weights.y + old * skin_weights.z)
			* mix(exposure, exposure_old, skin_weights.z);

	vec3 mask = texture(age_mask, UV).rgb;
	vec3 zone = texture(zone_mask, UV).rgb;
	// Relief comes in texel by texel: laugh lines early, lip lines late.
	float onset = mask.r * onset_scale;
	float relief = smoothstep(onset, onset + onset_fade, age * (1.0 + onset_fade));
	float crease = mask.b * relief;
	base *= 1.0 - cavity_strength * crease;

	// Lips are a tone darker than the skin; the skin under the eyes darkens with the years.
	base *= 1.0 - lip_tone * zone.g * (1.0 - 0.5 * age);
	base *= 1.0 - mix(under_eye_tone, under_eye_tone_old, age) * zone.b;

	// The shadow of a shaved beard: dark stubble under the skin, which greys away with the hair.
	float stubble = texture(face_mask, UV).r * (0.7 + 0.3 * aging_value_noise(UV * 1100.0));
	base *= 1.0 - beard_shadow * stubble * (1.0 - 0.75 * hair_grey);

	// Age spots: the threshold sinks with age, so the strongest appear first and then grow.
	float spot_gate = mix(1.1, 0.22, smoothstep(0.25, 1.0, age));
	float spot = smoothstep(spot_gate, spot_gate + 0.35, mask.g);
	base = mix(base, base * spot_tint * 1.5, spot * spot_strength);

	// Old skin loses a little of its colour.
	float luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
	base = mix(base, vec3(luma) * vec3(1.03, 1.0, 0.96), pallor * age);

	// The roots of the hair that is left shade the scalp, so the hairline is soft and a
	// thinning crown still shows where hair grows. They grey with the hair.
	float present = (1.0 - aging_hair_removed(v_scalp_rank, hair_thin, hair_recede))
			* smoothstep(0.15, 0.85, v_scalp);
	float roots = present * scalp_shadow * mix(1.0, 0.9, hair_grey)
			* (0.55 + 0.45 * aging_value_noise(UV * 1400.0));
	vec3 root_colour = mix(vec3(0.05), vec3(0.2), hair_grey);
	vec3 shaded = mix(base, root_colour, roots);

	luma = dot(shaded, vec3(0.2126, 0.7152, 0.0722));
	// Hair roots are grey at any `chroma`: only the skin takes colour.
	ALBEDO = mix(vec3(luma), shaded, chroma * mix(1.0, old_saturation, skin_weights.z));

	// Relief: the baked maps, plus fine pores that fade where the skin creases.
	vec3 n_young = texture(normal_young, UV).rgb;
	vec3 n_old = texture(normal_old, UV).rgb;
	vec3 normal_tex = mix(n_young, n_old, relief);
	float h = pore_height(UV);
	vec2 step_uv = vec2(0.6 / pore_scale, 0.0);
	vec2 slope = vec2(pore_height(UV + step_uv.xy) - h, pore_height(UV + step_uv.yx) - h);
	normal_tex.xy -= slope * pore_depth * (1.0 - zone.g);
	NORMAL_MAP = normal_tex;
	NORMAL_MAP_DEPTH = mix(normal_depth_young, normal_depth_old, relief);

	float rough = mix(roughness_young, roughness_old, age);
	rough += roughness_oily * zone.r * (1.0 - 0.6 * age) + roughness_lips * zone.g * (1.0 - age);
	rough += pore_roughness * (h - 0.5) + 0.14 * crease + 0.08 * spot + 0.06 * stubble;
	ROUGHNESS = clamp(rough, 0.2, 1.0);
	SPECULAR = specular_level * (1.0 - 0.6 * crease);
	AO = 1.0 - 0.35 * crease;
	AO_LIGHT_AFFECT = 0.6;
	SSS_STRENGTH = subsurface * (1.0 - 0.35 * age);
}
