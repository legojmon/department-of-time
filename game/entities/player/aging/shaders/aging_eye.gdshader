// Department of Time - the protagonist's eyes.
//
// The eyeball of the CC0 MakeHuman eye with its transparent cornea shell cut away. The key
// light rarely reaches an eye under a brow, so the catchlight is drawn here: a small
// highlight where the eyeball would mirror a lamp at `catchlight_direction` (view space).
// With age the iris clouds over, the whites dull and the lower lid glistens.
// PlayerAgingRig drives `age` and the per-instance `chroma`.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

group_uniforms age;
uniform float age : hint_range(0.0, 1.0) = 0.0;                  // 0 = 31 years, 1 = 90 years
uniform float clouding : hint_range(0.0, 1.0) = 0.14;            // milkiness of the iris at 90
uniform vec3 cloud_tint : source_color = vec3(0.5, 0.52, 0.54);
uniform vec3 old_white_tint : source_color = vec3(0.9, 0.84, 0.74);
uniform float wet_lid : hint_range(0.0, 1.0) = 0.06;             // glisten on the lower lid at 90

group_uniforms surface;
uniform float lift : hint_range(0.5, 3.0) = 0.95;                 // brightens the photograph
uniform float gamma : hint_range(0.3, 1.5) = 0.8;               // below 1 opens up the iris
uniform float roughness : hint_range(0.0, 1.0) = 0.3;
uniform float specular_level : hint_range(0.0, 1.0) = 0.2;
uniform float catchlight : hint_range(0.0, 4.0) = 1.4;
uniform vec3 catchlight_direction = vec3(-0.45, 0.6, 0.7);       // towards the lamp, view space
uniform float catchlight_sharpness : hint_range(20.0, 4000.0) = 700.0;
group_uniforms;

instance uniform float chroma : hint_range(0.0, 1.5) = 0.0;      // 0 grey .. 1 authored colour

void fragment() {
	vec4 tex = texture(albedo, UV);
	if (tex.a < 0.5) {
		discard;
	}
	float tex_luma = dot(tex.rgb, vec3(0.2126, 0.7152, 0.0722));
	// The whites of the photograph are light, iris and pupil dark.
	float white = smoothstep(0.3, 0.55, tex_luma);
	vec3 base = pow(tex.rgb, vec3(gamma)) * lift;
	base = mix(base, base * old_white_tint * 0.85, age * white);
	base = mix(base, cloud_tint, clouding * age * age * (1.0 - white));
	float luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = mix(vec3(luma), base, chroma);
	ROUGHNESS = roughness;
	SPECULAR = specular_level;

	vec3 half_vector = normalize(normalize(catchlight_direction) + VIEW);
	// Held at 1: to the power of 700 the least bit more burns the pixel out.
	float facing = clamp(dot(normalize(NORMAL), half_vector), 0.0, 1.0);
	float glint = pow(facing, catchlight_sharpness);
	// A thin line of moisture where the eyeball meets the lower lid.
	float low = smoothstep(-0.2, -0.42, NORMAL.y) * smoothstep(0.5, 0.85, NORMAL.z);
	EMISSION = vec3(glint * catchlight * (1.0 - 0.45 * age) + low * wet_lid * age);
}
