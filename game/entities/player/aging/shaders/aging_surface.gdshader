// Department of Time - the protagonist's suit, shoes and teeth: a textured surface that takes
// the same per-instance `chroma` as the skin and hair, so the clone's clothes stay
// black-and-white. `weave_scale` above zero adds a fine twill to cloth.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float normal_depth : hint_range(0.0, 4.0) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
uniform float specular_level : hint_range(0.0, 1.0) = 0.5;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.0;         // 0 = opaque

group_uniforms weave;
uniform float weave_scale = 0.0;                                 // threads per unit of UV; 0 = none
uniform float weave_depth : hint_range(0.0, 1.0) = 0.07;
uniform float weave_contrast : hint_range(0.0, 1.0) = 0.03;      // light and dark of the threads
// Texels lighter than this are not cloth of the suit (the shirt) and get no weave.
uniform float weave_luma_limit : hint_range(0.0, 1.0) = 0.35;
group_uniforms;

instance uniform float chroma : hint_range(0.0, 1.5) = 0.0;      // 0 grey .. 1 authored colour

void fragment() {
	vec4 tex = texture(albedo, UV);
	if (alpha_cutoff > 0.0 && tex.a < alpha_cutoff) {
		discard;
	}
	vec3 base = tex.rgb * tint;
	float luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
	vec3 normal_tex = texture(normal_map, UV).rgb;
	float rough = roughness;
	if (weave_scale > 0.0) {
		// A 2/1 twill: diagonal ribs crossed by the single threads.
		float cloth = 1.0 - smoothstep(weave_luma_limit, weave_luma_limit + 0.15, luma);
		// Fade the pattern out before it gets finer than a pixel, so it never shimmers.
		float fine = max(length(dFdx(UV)), length(dFdy(UV))) * weave_scale;
		cloth *= 1.0 - smoothstep(0.15, 0.4, fine);
		vec2 p = UV * weave_scale * TAU;
		float rib = sin(p.x + p.y);
		float thread = sin(p.x - p.y * 0.5);
		normal_tex.xy += vec2(cos(p.x + p.y), cos(p.x + p.y)) * 0.5 * weave_depth * cloth;
		base *= 1.0 + weave_contrast * rib * thread * cloth;
		rough = clamp(rough + 0.06 * rib * cloth, 0.0, 1.0);
		luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
	}
	ALBEDO = mix(vec3(luma), base, chroma);
	NORMAL_MAP = normal_tex;
	NORMAL_MAP_DEPTH = normal_depth;
	ROUGHNESS = rough;
	SPECULAR = specular_level;
}
