shader_type spatial;
// The wearer's skin from 31 to 90 (docs/DECISIONS.md C24, P33, P36): the young, middle-aged
// and old CC0 skin photographs blended by age, the wrinkle relief of the age normal map
// appearing texel by texel at the onset the age mask stores, age spots, darker creases, and
// colour that comes into a grey face as the clone lives (P36: lived time is colour).
//
// age_mask: R = onset of the relief (0..1 of the 31..90 range), G = age spots (larger values
// appear earlier), B = cavity. Vertex COLOR.r = scalp, where the painted stubble fades as the
// hair goes.

uniform sampler2D albedo_young : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D albedo_mid : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D albedo_old : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_young : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_age : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D age_mask : hint_default_black, filter_linear_mipmap;
// Shares of the three photographs (sum 1).
uniform vec3 skin_weights = vec3(1.0, 0.0, 0.0);
// 0 at the print age, 1 at 90.
uniform float age_fraction : hint_range(0.0, 1.0) = 0.0;
// Share of the hair that is gone: the scalp loses its stubble with it.
uniform float hair_loss : hint_range(0.0, 1.0) = 0.0;
// Saturation, 0 (the grey of an unlived clone) .. 1.
uniform float chroma : hint_range(0.0, 1.0) = 0.0;
// A pale flush while time flows through the wrist (0..1).
uniform float flow_glow : hint_range(0.0, 1.0) = 0.0;
uniform vec3 flow_color : source_color = vec3(1.0, 0.65, 0.35);

void fragment() {
	vec3 young = texture(albedo_young, UV).rgb;
	vec3 mid = texture(albedo_mid, UV).rgb;
	vec3 old = texture(albedo_old, UV).rgb;
	vec3 colour = young * skin_weights.x + mid * skin_weights.y + old * skin_weights.z;
	vec3 mask = texture(age_mask, UV).rgb;
	float relief = smoothstep(mask.r - 0.06, mask.r + 0.06, age_fraction);
	float spot_onset = 1.0 - mask.g;
	float spots = step(0.04, mask.g) * smoothstep(spot_onset, spot_onset + 0.18, age_fraction);
	colour = mix(colour, colour * vec3(0.66, 0.54, 0.44), spots * 0.55);
	colour *= 1.0 - mask.b * relief * 0.32;
	// Bald scalp: the stubble of the young photograph gives way to skin.
	colour = mix(colour, mix(colour, old, 0.6) * 1.06, pow(clamp(COLOR.r, 0.0, 1.0), 0.4545) * hair_loss);
	float luma = dot(colour, vec3(0.2126, 0.7152, 0.0722));
	colour = mix(vec3(luma), colour, clamp(chroma, 0.0, 1.0));
	ALBEDO = colour;
	vec3 smooth_normal = texture(normal_young, UV).xyz;
	vec3 aged_normal = texture(normal_age, UV).xyz;
	NORMAL_MAP = normalize(mix(smooth_normal, aged_normal, relief) * 2.0 - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0 + relief * 0.8;
	ROUGHNESS = mix(0.5, 0.68, age_fraction) + mask.b * 0.1;
	SPECULAR = mix(0.45, 0.3, age_fraction);
	SSS_STRENGTH = 0.18 * (1.0 - age_fraction * 0.5);
	EMISSION = flow_color * flow_glow * 0.35 * (0.4 + relief);
}
