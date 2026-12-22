// Department of Time - the pilot lens of a port fitting (entities/components/port_fitting.gd).
//
// A small glass dome over a lamp: dark smoked glass when the vessel is empty or struck off,
// glowing in the object's own colour as its time level rises. The colour is already graded
// by PortFitting (grey at level 0), so nothing is desaturated here.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 glass_color : source_color = vec3(0.03, 0.03, 0.03);
uniform float glass_roughness : hint_range(0.0, 1.0) = 0.06;
uniform float filament_size : hint_range(0.05, 1.0) = 0.45;

instance uniform vec4 lens_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform float lens_energy : hint_range(0.0, 16.0) = 0.0;

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// The lamp behind the glass reads brighter through the middle of the dome.
	float core = smoothstep(1.0 - filament_size, 1.0, facing);
	float lit = clamp(lens_energy, 0.0, 1.0);
	ALBEDO = mix(glass_color, lens_color.rgb * 0.3, lit * 0.6);
	ROUGHNESS = glass_roughness;
	METALLIC = 0.0;
	SPECULAR = 0.7;
	EMISSION = lens_color.rgb * lens_energy * (0.35 + 0.65 * core);
}
