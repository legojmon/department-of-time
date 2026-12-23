// Department of Time - the PBR surface inputs shared by world_mono, chroma_object and ghost.
//
// Both PBR shaders expose exactly these uniform names (docs/tech/CONTRACTS.md section 7), so
// the asset converter and level tools set one parameter list on either shader.
// ORM packing follows glTF: R = ambient occlusion, G = roughness, B = metallic.

#ifndef DOT_SURFACE_INC
#define DOT_SURFACE_INC

#include "res://rendering/shaders/chroma.gdshaderinc"

group_uniforms surface;
uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale : hint_range(-4.0, 4.0) = 1.0;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;   // low contrast: anisotropy does not show
uniform float ao_strength : hint_range(0.0, 1.0) = 1.0;
uniform float ao_light_affect : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_scale : hint_range(0.0, 2.0) = 1.0;
uniform float metallic_scale : hint_range(0.0, 1.0) = 0.0;
uniform float specular_level : hint_range(0.0, 1.0) = 0.5;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);

group_uniforms triplanar;
// Projects the textures from three axes instead of using UV: no seams or stretching on kit
// pieces of any size. Static geometry projects in world space, props in object space.
uniform bool triplanar = false;
uniform float triplanar_tile : hint_range(0.01, 16.0) = 1.0;   // metres per texture repeat
uniform float triplanar_sharpness : hint_range(1.0, 16.0) = 6.0;

group_uniforms grime;
// Detail dirt: darkens, dulls and roughens the surface, strongest near the floor.
uniform sampler2D grime_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.0;
uniform float grime_tile : hint_range(0.01, 16.0) = 1.5;       // metres per mask repeat
uniform float grime_height : hint_range(0.0, 4.0) = 0.5;       // metres above grime_floor
uniform float grime_floor = 0.0;                                // world height of the floor
uniform float grime_base : hint_range(0.0, 1.0) = 0.3;         // share of the mask everywhere

group_uniforms emission;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform sampler2D emission_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float emission_energy : hint_range(0.0, 64.0) = 1.0;
group_uniforms;

// Surface values before desaturation and lighting.
struct DotSurface {
	vec3 albedo;
	float alpha;
	float ao;
	float roughness;
	float metallic;
	vec3 emission;
	vec3 normal;    // triplanar only: perturbed unit normal in mapping space
	float grime;
};

// Samples every surface input. uv0 is the mesh UV; p (metres) and n (unit normal) are the
// triplanar mapping space; height is the world height above grime_floor. Each projection
// plane is one branch around all of its textures, so a flat wall pays for one plane.
DotSurface dot_sample_surface(vec2 uv0, vec3 p, vec3 n, float height) {
	DotSurface s;
	vec2 uv = uv0 * uv_scale + uv_offset;
	vec3 w = dot_triplanar_weights(n, triplanar_sharpness);
	bool dirty = grime_amount > 0.0;
	vec4 albedo = vec4(0.0);
	vec3 orm = vec3(0.0);
	vec3 bent = vec3(0.0);
	float mask = 0.0;
	vec3 tp = dot_triplanar_position(p, triplanar_tile);
	vec3 gp = dot_triplanar_position(p, grime_tile);
	if (w.x > 0.0) {
		if (triplanar) {
			albedo += texture(albedo_tex, tp.zy) * w.x;
			orm += texture(orm_tex, tp.zy).rgb * w.x;
			bent += dot_plane_normal_x(dot_unpack_normal(texture(normal_tex, tp.zy), normal_scale), n) * w.x;
		}
		if (dirty) {
			mask += texture(grime_tex, gp.zy).r * w.x;
		}
	}
	if (w.y > 0.0) {
		if (triplanar) {
			albedo += texture(albedo_tex, tp.xz) * w.y;
			orm += texture(orm_tex, tp.xz).rgb * w.y;
			bent += dot_plane_normal_y(dot_unpack_normal(texture(normal_tex, tp.xz), normal_scale), n) * w.y;
		}
		if (dirty) {
			mask += texture(grime_tex, gp.xz).r * w.y;
		}
	}
	if (w.z > 0.0) {
		if (triplanar) {
			albedo += texture(albedo_tex, tp.xy) * w.z;
			orm += texture(orm_tex, tp.xy).rgb * w.z;
			bent += dot_plane_normal_z(dot_unpack_normal(texture(normal_tex, tp.xy), normal_scale), n) * w.z;
		}
		if (dirty) {
			mask += texture(grime_tex, gp.xy).r * w.z;
		}
	}
	if (triplanar) {
		s.normal = normalize(bent);
	} else {
		albedo = texture(albedo_tex, uv);
		orm = texture(orm_tex, uv).rgb;
		s.normal = n;
	}
	s.grime = dirty ? dot_grime_mask(mask, height, grime_height, grime_base) * grime_amount : 0.0;
	s.albedo = albedo.rgb * albedo_tint.rgb * (1.0 - s.grime * 0.55);
	s.alpha = albedo.a * albedo_tint.a;
	s.ao = mix(1.0, orm.r, ao_strength) * (1.0 - s.grime * 0.25);
	s.roughness = clamp(mix(orm.g * roughness_scale, 1.0, s.grime * 0.6), 0.0, 1.0);
	s.metallic = clamp(orm.b * metallic_scale * (1.0 - s.grime), 0.0, 1.0);
	s.emission = emission_color.rgb * texture(emission_tex, uv).rgb * emission_energy;
	return s;
}

#endif
