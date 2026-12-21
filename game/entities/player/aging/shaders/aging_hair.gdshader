shader_type spatial;
render_mode cull_disabled;
// Hair, brows and lashes of the wearer (C24, P33): grey comes in with age and, on the scalp,
// the hair recedes in the order vertex COLOR.r gives (0 goes first: temples and crown).
// Meshes without vertex colours read COLOR as white and never lose a strand. The importer
// turns vertex colours from sRGB into linear, so the rank is converted back first.

uniform sampler2D albedo : source_color, filter_linear_mipmap_anisotropic;
// 0 = the hair's own colour, 1 = white.
uniform float grey : hint_range(0.0, 1.0) = 0.0;
// Share of the hair that is gone (compared with COLOR.r).
uniform float loss : hint_range(0.0, 1.0) = 0.0;
uniform float chroma : hint_range(0.0, 1.0) = 0.0;
uniform float cutoff : hint_range(0.0, 1.0) = 0.5;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.72;

void fragment() {
	vec4 texel = texture(albedo, UV);
	float luma = dot(texel.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 white = vec3(0.8, 0.79, 0.77) * clamp(0.55 + luma * 4.0, 0.0, 1.05);
	vec3 colour = mix(texel.rgb, white, grey);
	float shade = dot(colour, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = mix(vec3(shade), colour, clamp(chroma, 0.0, 1.0));
	float rank = pow(clamp(COLOR.r, 0.0, 1.0), 1.0 / 2.2);
	float keep = smoothstep(loss - 0.04, loss + 0.04, rank + 0.001);
	ALPHA = texel.a * (loss <= 0.0 ? 1.0 : keep);
	ALPHA_SCISSOR_THRESHOLD = cutoff;
	ROUGHNESS = roughness_value;
}
