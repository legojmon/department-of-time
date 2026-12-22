// Department of Time - a time conduit: a glass-walled pipe with colour flowing inside.
//
// Lay the pipe mesh out with UV.y running along its length (Godot's CylinderMesh does) and give
// the pipe's length in metres: per pipe through the instance uniform conduit_length (pipes of
// any length then share one material), or per material through uv_length. A dead conduit
// (conduit_flow = 0) is dark smoked glass; a live one carries slow pulses of colour in the
// direction of flow. Conduits and the reservoir are the only sources of coloured light in the
// world (docs/art/style-bible.md).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://rendering/shaders/chroma.gdshaderinc"

uniform float uv_length = 1.0;                                    // metres along UV.y (x conduit_length)
uniform vec3 glass_color : source_color = vec3(0.05, 0.05, 0.05);
uniform float glass_roughness : hint_range(0.0, 1.0) = 0.08;
uniform float pulse_length : hint_range(0.05, 4.0) = 0.6;         // metres between pulses
uniform float base_glow : hint_range(0.0, 1.0) = 0.35;            // glow between pulses
uniform float energy : hint_range(0.0, 32.0) = 3.0;

instance uniform vec4 conduit_color : source_color = vec4(0.404, 0.729, 1.0, 1.0);
instance uniform float conduit_flow : hint_range(0.0, 1.0) = 1.0;
instance uniform float conduit_speed = 0.5;    // metres per second, negative runs backwards
instance uniform float conduit_length = 1.0;   // metres of this pipe along UV.y

void fragment() {
	float s = UV.y * uv_length * conduit_length;
	float phase = fract((s - TIME * conduit_speed) / pulse_length);
	float pulse = smoothstep(0.0, 0.15, phase) * (1.0 - smoothstep(0.35, 0.9, phase));
	float churn = dot_noise2(vec3(UV.x * 6.0, s * 3.0 - TIME * conduit_speed * 3.0, TIME * 0.2));
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float inner = mix(0.4, 1.0, facing);
	ALBEDO = glass_color;
	ROUGHNESS = glass_roughness;
	METALLIC = 0.0;
	SPECULAR = 0.6;
	float glow = (base_glow + (1.0 - base_glow) * pulse) * (0.75 + 0.5 * churn) * inner;
	EMISSION = conduit_color.rgb * energy * conduit_flow * glow;
}
