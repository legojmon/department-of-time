// Department of Time - registered objects ("chroma objects").
//
// The surface of world_mono plus five per-instance uniforms driven by ChromaDriver through
// GeometryInstance3D.set_instance_shader_parameter(), so every prop shares one material per
// texture set and still batches (docs/tech/adr/0004-chroma-master-shader.md):
//   chroma       saturation = time level (0 grey .. 1 authored .. 1.5 over-saturated)
//   chroma_next  saturation on the side the flow front has passed
//   flow_plane   xyz = world direction the front travels, w = front offset along it
//   flow_color   colour of the front's rim (the object's own colour)
//   flow_amount  strength of the rim and trail (0 = no flow visible)
// plus `struck` for an object struck off the register: grey, dry and ashy.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://rendering/shaders/surface.gdshaderinc"

group_uniforms flow;
uniform float flow_softness : hint_range(0.001, 0.5) = 0.06;      // metres of the colour blend
uniform float flow_wobble : hint_range(0.0, 0.5) = 0.05;          // metres the front meanders
uniform float flow_wobble_scale : hint_range(0.1, 40.0) = 7.0;    // 1/m
uniform float flow_wobble_speed : hint_range(0.0, 8.0) = 1.3;
uniform float flow_rim_width : hint_range(0.001, 0.2) = 0.018;    // metres
uniform float flow_rim_energy : hint_range(0.0, 32.0) = 5.0;
uniform float flow_trail_length : hint_range(0.001, 1.0) = 0.16;  // metres behind the front
uniform float flow_trail_energy : hint_range(0.0, 8.0) = 0.6;
uniform float flow_fresnel_energy : hint_range(0.0, 8.0) = 0.35;

group_uniforms struck_off;
uniform float ash_albedo : hint_range(0.0, 1.0) = 0.82;     // albedo multiplier when struck off
uniform float ash_roughness : hint_range(0.0, 1.0) = 0.97;
uniform float ash_speck_scale : hint_range(1.0, 400.0) = 140.0;  // 1/m
group_uniforms;

instance uniform float chroma : hint_range(0.0, 1.5) = 0.0;
instance uniform float chroma_next : hint_range(0.0, 1.5) = 0.0;
instance uniform vec4 flow_plane = vec4(0.0, 1.0, 0.0, -100000.0);
instance uniform vec4 flow_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform float flow_amount : hint_range(0.0, 1.0) = 0.0;
instance uniform float struck : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_obj_pos;
varying vec3 v_obj_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_obj_pos = VERTEX * scale;   // object space in metres: textures stick to a moving prop
	v_obj_normal = NORMAL;
}

void fragment() {
	vec3 n_obj = normalize(v_obj_normal);
	DotSurface s = dot_sample_surface(UV, v_obj_pos, n_obj, v_world_pos.y - grime_floor);

	// Colour flow: the front sweeps along flow_plane.xyz; the side it has passed shows
	// chroma_next. Noise makes the edge meander like a liquid boundary.
	float front = dot(v_world_pos, flow_plane.xyz) - flow_plane.w;
	float wobble = dot_noise2(v_world_pos * flow_wobble_scale + vec3(0.0, -TIME * flow_wobble_speed, TIME * 0.37)) - 0.5;
	front += wobble * flow_wobble * 2.0;
	float passed = 1.0 - smoothstep(-flow_softness, flow_softness, front);
	float k = max(mix(chroma, chroma_next, passed), world_chroma) * (1.0 - struck);

	// Struck off the register: dry, ashy grey with pale specks.
	float speck = smoothstep(0.7, 0.95, dot_value_noise(v_obj_pos * ash_speck_scale));
	vec3 base = s.albedo * mix(1.0, ash_albedo, struck) + vec3(speck * 0.08 * struck);

	ALBEDO = dot_chroma_albedo(base, k);
	AO = s.ao;
	AO_LIGHT_AFFECT = ao_light_affect;
	ROUGHNESS = mix(s.roughness, ash_roughness, struck);
	METALLIC = s.metallic * (1.0 - struck);
	SPECULAR = mix(specular_level, 0.25, struck);

	float rim = exp(-(front * front) / (flow_rim_width * flow_rim_width));
	float trail = front < 0.0 ? exp(front / flow_trail_length) : 0.0;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 flow = flow_color.rgb * flow_amount * (rim * flow_rim_energy + trail * flow_trail_energy + fresnel * flow_fresnel_energy);
	EMISSION = dot_chroma_emission(s.emission, k) * (1.0 - struck) + flow * (1.0 - struck);

	if (triplanar) {
		vec3 n_world = MODEL_NORMAL_MATRIX * s.normal;
		NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
		NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	} else {
		NORMAL_MAP = texture(normal_tex, UV * uv_scale + uv_offset).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
}
