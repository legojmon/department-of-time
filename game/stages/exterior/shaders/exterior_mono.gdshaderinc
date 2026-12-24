// Body of the greyscale world material of the exterior kits (see exterior_mono.gdshader).
// The look of each face is packed into its vertex colour by tools/blender/exterior/common.py:
// R grey (display-referred), G roughness, B metallic (0..0.5) or emission (0.5..1), A strength of
// the triplanar detail texture. The albedo is neutral grey times `tint`.

#include "exterior_sun.gdshaderinc"
#include "exterior_lamps.gdshaderinc"

uniform sampler2D detail_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_scale = 0.31;
uniform float detail_mean = 0.3; // Mean of the detail texture's green channel (linear).
uniform float wetness : hint_range(0.0, 1.0) = 0.6;
uniform float emission_energy = 1.4;
uniform float canyon_height = 10.0; // Sky light is dimmed below this height. 0 turns it off.
uniform float ambient_floor = 0.62;
uniform float brightness = 1.0;
uniform vec3 tint : source_color = vec3(1.0); // Neutral everywhere but the colour hint.
uniform float paver_size = 0.0; // Side of the paving slabs drawn on upward faces. 0 = none.
uniform bool use_sun_mask = true;
// Coloured light rising from the reservoir (shaft only). xyz = centre, w = reach in metres.
uniform vec3 glow_color_a : source_color = vec3(0.0);
uniform vec3 glow_color_b : source_color = vec3(0.0);
uniform vec4 glow_origin = vec4(0.0, -1000.0, 0.0, 1.0);
uniform float glow_energy = 0.0;
// Emissive parts flash at this rate (Hz), each instance with its own phase. 0 = steady.
uniform float blink_rate = 0.0;
// Directional light is dimmed below light_fade.y and gone at light_fade.x (world height).
uniform vec2 light_fade = vec2(0.0);

varying vec3 v_world;
varying vec3 v_normal;
varying float v_blink;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_blink = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.137, 0.291, 0.173)));
#ifdef MIRROR
	// Shade as the real twin above the ground would be shaded.
	v_world.y = -v_world.y;
	v_normal.y = -v_normal.y;
#endif
}

void fragment() {
	vec3 n = normalize(v_normal);
#ifdef MIRROR
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
#else
	n *= FRONT_FACING ? 1.0 : -1.0;
#endif
	float up = clamp(n.y, 0.0, 1.0);
#ifdef MIRROR
	// A reflection in rough water needs no surface detail.
	float detail = 1.0;
#else
	// One projection, along the axis the face looks most: the kit is flat-shaded boxes.
	vec3 facing_axis = abs(n);
	vec2 detail_uv = facing_axis.y > max(facing_axis.x, facing_axis.z) ? v_world.xz
			: (facing_axis.x > facing_axis.z ? v_world.zy : v_world.xy);
	float d = texture(detail_tex, detail_uv * detail_scale).g;
	// Long vertical water streaks on walls.
	float streak = texture(detail_tex, vec2((v_world.x + v_world.z) * 0.23, v_world.y * 0.017)).g;
	float detail = clamp(d / detail_mean, 0.45, 1.7) * mix(1.0, 0.72 + 0.56 * streak / detail_mean, (1.0 - up) * 0.7);
#endif
	float emit = max(COLOR.b - 0.5, 0.0) * 2.0;
	if (blink_rate > 0.0) {
		emit *= 0.04 + 0.96 * step(0.62, fract(TIME * blink_rate * (0.7 + 0.6 * v_blink) + v_blink * 7.0));
	}
	float grey = pow(COLOR.r, 2.2) * mix(1.0, detail, COLOR.a) * brightness;
	if (paver_size > 0.0 && up > 0.9) {
		vec2 cell = fract(v_world.xz / paver_size + vec2(0.0, floor(v_world.x / paver_size) * 0.5));
		float joint = min(min(cell.x, 1.0 - cell.x), min(cell.y, 1.0 - cell.y)) * paver_size;
		grey *= mix(0.55, 1.0, smoothstep(0.004, 0.022, joint));
		grey *= 0.9 + 0.2 * fract(sin(dot(floor(v_world.xz / paver_size), vec2(12.99, 78.23))) * 43758.5);
	}
	float wet = wetness * mix(0.3, 1.0, up) * (1.0 - emit);
	ALBEDO = grey * mix(1.0, 0.6, wet) * tint;
	ROUGHNESS = clamp(COLOR.g * mix(1.0, 0.4, wet), 0.03, 1.0);
	METALLIC = COLOR.b < 0.5 ? clamp(COLOR.b * 2.0, 0.0, 1.0) : 0.0;
	EMISSION = emit * emission_energy * pow(COLOR.r, 2.2) * tint;
	// Sky light: less of it deep in the street canyon and on faces that look down.
	float ambient = mix(0.45, 1.0, n.y * 0.5 + 0.5);
	if (canyon_height > 0.0) {
		ambient *= mix(ambient_floor, 1.0, smoothstep(0.0, canyon_height, v_world.y));
		ambient *= mix(0.72, 1.0, smoothstep(0.0, 0.35, v_world.y));
	}
	AO = ambient;
	AO_LIGHT_AFFECT = 0.0;
	if (glow_energy > 0.0) {
		vec3 to_glow = glow_origin.xyz - v_world;
		float dist = length(to_glow);
		float facing = clamp(dot(n, to_glow / max(dist, 0.001)) * 0.6 + 0.4, 0.0, 1.0);
		float reach = exp(-dist / glow_origin.w);
		float side = smoothstep(-0.5, 0.5, v_world.x / 22.0 + 0.35 * sin(v_world.y * 0.035 + v_world.z * 0.08));
		EMISSION += mix(glow_color_a, glow_color_b, side) * glow_energy * reach * facing * (0.2 + grey);
	}
#ifndef MIRROR
	EMISSION += ALBEDO * (1.0 - METALLIC) * lamp_light(v_world, n);
#endif
}

void light() {
	float mask = (LIGHT_IS_DIRECTIONAL && use_sun_mask) ? sun_mask(v_world) : 1.0;
	if (LIGHT_IS_DIRECTIONAL && light_fade.x != light_fade.y) {
		mask *= mix(0.06, 1.0, smoothstep(light_fade.x, light_fade.y, v_world.y));
	}
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR * mask / PI;
#ifndef MIRROR
	vec3 h = normalize(VIEW + LIGHT);
	float a = max(ROUGHNESS * ROUGHNESS, 0.002);
	float ndh = max(dot(NORMAL, h), 0.0);
	float denom = ndh * ndh * (a * a - 1.0) + 1.0;
	float ggx = a * a / (PI * denom * denom);
	float fresnel = 0.04 + 0.96 * pow(1.0 - max(dot(VIEW, h), 0.0), 5.0);
	SPECULAR_LIGHT += min(ggx, 40.0) * fresnel * ndl * ATTENUATION * LIGHT_COLOR * mask * SPECULAR_AMOUNT * 0.5;
#endif
}
