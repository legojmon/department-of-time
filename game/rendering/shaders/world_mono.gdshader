// Department of Time - static world surface (walls, floors, ceilings, pipes, furniture).
//
// Full PBR through the engine (lightmaps, probes, shadows, SSR) with the albedo and emission
// desaturated: the world is monochrome. Optional panel joints (clean wall panels, floor slabs
// with brass strips) are drawn procedurally in world space. There are no instance uniforms here on purpose, so
// thousands of kit pieces never use the per-instance uniform buffer
// (docs/tech/research/rendering.md section 5.1). The material-level chroma is read by the
// lightmapper, so a deliberately coloured static surface also bounces its colour.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://rendering/shaders/surface.gdshaderinc"

group_uniforms panels;
// Cast or clad panels (walls, floor slabs, ceiling tiles): a grid of joints in the plane of
// the surface, in world space, so neighbouring pieces line up. panel_size = 0 turns it off.
uniform vec2 panel_size = vec2(0.0);                                // metres: along, up
uniform vec2 panel_offset = vec2(0.0);                              // metres
uniform float panel_joint_width : hint_range(0.001, 0.1) = 0.012;   // metres
uniform vec4 panel_joint_color : source_color = vec4(0.04, 0.04, 0.04, 1.0);
uniform float panel_joint_roughness : hint_range(0.0, 1.0) = 0.9;
uniform float panel_joint_metallic : hint_range(0.0, 1.0) = 0.0;
uniform float panel_bevel : hint_range(0.0, 2.0) = 0.6;             // tilt of the edge normal
uniform float panel_bevel_width : hint_range(0.001, 0.1) = 0.01;    // metres
uniform float panel_tone : hint_range(0.0, 0.5) = 0.05;             // tone step between panels
uniform float panel_roughness_tone : hint_range(0.0, 0.5) = 0.0;    // gloss step between panels

group_uniforms chroma;
uniform float chroma : hint_range(0.0, 1.5) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	DotSurface s = dot_sample_surface(UV, v_world_pos, n, v_world_pos.y - grime_floor);
	vec3 shading_normal = s.normal;
	if (!triplanar) {
		vec2 uv = UV * uv_scale + uv_offset;
		shading_normal = dot_uv_normal(texture(normal_tex, uv), normal_scale, v_world_pos, n, uv);
	}
	if (panel_size.x > 0.0 && panel_size.y > 0.0) {
		vec3 axis_u;
		vec3 axis_v;
		vec2 q = dot_panel_plane(v_world_pos, n, axis_u, axis_v) - panel_offset;
		DotPanel panel = dot_panel(q, panel_size, panel_joint_width, panel_bevel_width);
		s.albedo = mix(s.albedo * (1.0 + panel.tone * panel_tone), panel_joint_color.rgb, panel.joint);
		s.roughness = mix(clamp(s.roughness * (1.0 + panel.tone * panel_roughness_tone), 0.0, 1.0), panel_joint_roughness, panel.joint);
		s.metallic = mix(s.metallic, panel_joint_metallic, panel.joint);
		s.ao *= 1.0 - 0.5 * panel.joint * (1.0 - panel_joint_metallic);
		shading_normal = normalize(shading_normal + (axis_u * panel.tilt.x + axis_v * panel.tilt.y) * panel_bevel);
	}
	float k = max(chroma, world_chroma);
	ALBEDO = dot_chroma_albedo(s.albedo, k);
	AO = s.ao;
	AO_LIGHT_AFFECT = ao_light_affect;
	ROUGHNESS = s.roughness;
	METALLIC = s.metallic;
	SPECULAR = specular_level;
	EMISSION = dot_chroma_emission(s.emission, k);
	// Not NORMAL_MAP: see dot_uv_normal() in chroma.gdshaderinc.
	NORMAL = normalize((VIEW_MATRIX * vec4(shading_normal, 0.0)).xyz);
}
