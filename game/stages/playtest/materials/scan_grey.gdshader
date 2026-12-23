shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Scanned props that hold no time: the scan's detail without its colour (style bible
// section 1: a photograph with the colour taken out, not a world painted grey). `tone` moves
// the whole object along the grey scale so neighbouring props separate.

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_map : hint_default_white, filter_linear_mipmap_anisotropic;
uniform float tone : hint_range(0.0, 3.0) = 1.0;
uniform float roughness_scale : hint_range(0.0, 2.0) = 1.0;
uniform float metallic_scale : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float luma = dot(texture(albedo_map, UV).rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 arm = texture(arm_map, UV).rgb;
	ALBEDO = clamp(vec3(luma) * tone, vec3(0.0), vec3(0.9));
	AO = arm.r;
	ROUGHNESS = clamp(arm.g * roughness_scale, 0.04, 1.0);
	METALLIC = arm.b * metallic_scale;
	NORMAL_MAP = texture(normal_map, UV).rgb;
}
