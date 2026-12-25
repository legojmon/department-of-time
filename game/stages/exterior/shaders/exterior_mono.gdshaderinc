// Body of the greyscale world material of the exterior kits (see exterior_mono.gdshader).
// The look of each face is packed into its vertex colour by tools/blender/exterior/common.py:
// R grey (display-referred), G roughness, B metallic (0..0.5) or emission (0.5..1), A strength of
// the triplanar detail texture. The albedo is neutral grey times `tint`.
// The UV says what the face shows (common.py, PLAIN): u below 0 names a layer of `surface_tex`
// (-1/8 the first), tiled in metres along the walls; -10/8 is an overhead wire, -11/8 cloth; u in
// 0..1 is a place on `sign_tex`, the sheet of shop signs, posters and lit rooms. Faces without a
// UV map are plain.

#include "exterior_sun.gdshaderinc"
#include "exterior_lamps.gdshaderinc"

// Per layer: metres one tile covers, and how strongly its relief turns the light.
const vec2 SURFACES[8] = {
	vec2(3.0, 1.0), vec2(2.5, 0.9), vec2(1.2, 1.0), vec2(1.6, 1.0),
	vec2(1.5, 0.5), vec2(2.0, 0.8), vec2(1.2, 0.8), vec2(1.2, 1.0)
};

uniform sampler2DArray surface_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sign_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform int plain_layer = -1; // Layer of the faces that have no UV map (the pavements).
uniform sampler2D detail_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_scale = 0.31;
uniform float detail_mean = 0.3; // Mean of the detail texture's green channel (linear).
uniform float wetness : hint_range(0.0, 1.0) = 0.6;
uniform float emission_energy = 1.4;
uniform float canyon_height = 10.0; // Sky light is dimmed below this height. 0 turns it off.
uniform float ambient_floor = 0.62;
// Sky light in the street: overall, along the street, and towards the break in the clouds.
uniform vec3 street_light = vec3(1.0, 0.0, 0.0);
// Light out of the shop windows on the pavement: |z| of the shop fronts and strength.
uniform vec2 shop_glow = vec2(0.0);
uniform float cloth_folds = 5.0;
uniform float brightness = 1.0;
uniform vec3 tint : source_color = vec3(1.0); // Neutral everywhere but the colour hint.
uniform float paver_size = 0.0; // Side of the paving slabs drawn on upward faces. 0 = none.
uniform bool use_sun_mask = true;
uniform float sky_gloss = 0.0; // Strength of the painted sky in glass and car paint. 0 = none.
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
varying float v_tone;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	if (UV.x < -1.2 && UV.x > -1.3) {
		// A wire far away is thinner than a pixel and breaks up into dashes: widen it.
		float extra = max(distance(v_world, CAMERA_POSITION_WORLD) * 0.0009 - 0.012, 0.0);
		v_world += v_normal * extra;
		VERTEX += NORMAL * extra;
	}
	v_blink = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.137, 0.291, 0.173)));
	// Sheet metal in car paint: every vehicle has a grey of its own, from soot to cream.
	bool is_paint = abs(COLOR.g - 0.22) < 0.012 && abs(COLOR.b - 0.15) < 0.012;
	float pick = fract(v_blink * 7.31);
	v_tone = is_paint ? (pick < 0.3 ? 0.34 : (pick < 0.55 ? 0.8 : (pick < 0.8 ? 1.2 : 1.62))) : 1.0;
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
	bool shows_picture = UV.x >= 0.0 && UV.x + UV.y > 0.0001;
	float rough = COLOR.g;
	float picture = 1.0;
	if (shows_picture) {
		picture = textureGrad(sign_tex, UV, dFdx(UV), dFdy(UV)).r;
	}
#ifdef MIRROR
	// A reflection in rough water needs no surface detail.
	float detail = 1.0;
#else
	// One projection, along the axis the face looks most: the kit is flat-shaded boxes.
	vec3 facing_axis = abs(n);
	bool on_floor = facing_axis.y > max(facing_axis.x, facing_axis.z);
	bool along_z = !on_floor && facing_axis.x > facing_axis.z;
	vec2 plane = on_floor ? v_world.xz : (along_z ? v_world.zy : v_world.xy);
	int layer = UV.x < 0.0 ? int(round(-UV.x * 8.0)) - 1 : (shows_picture ? 8 : plain_layer);
	// Long vertical water streaks on walls, and the dirt that splashes up from the pavement.
	float streak = texture(detail_tex, vec2((v_world.x + v_world.z) * 0.23, v_world.y * 0.017)).g / detail_mean;
	float detail = mix(1.0, 0.72 + 0.56 * streak, (1.0 - up) * 0.7);
	if (layer >= 0 && layer < 8) {
		vec4 made = texture(surface_tex, vec3(vec2(plane.x, -plane.y) / SURFACES[layer].x, float(layer)));
		detail *= made.r * 2.0;
		rough = clamp(rough * made.a * 2.0, 0.03, 1.0);
		vec2 tilt = (made.gb * 2.0 - 1.0) * SURFACES[layer].y;
		vec3 across = along_z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		vec3 rise = on_floor ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
		n = normalize(n * sqrt(max(1.0 - dot(tilt, tilt), 0.05)) + across * tilt.x + rise * tilt.y);
		detail *= mix(0.62 + 0.2 * streak, 1.0, smoothstep(0.0, 1.1, v_world.y + up * 2.0));
	} else if (UV.x < -1.3 && UV.x > -1.45) {
		// Wet cloth: long soft folds down the way it hangs, a weave, and dark where the rain sat.
		vec2 hang = vec2(plane.x * 1.5 + plane.y * 0.22, plane.y * 0.5);
		vec2 fold = textureLod(surface_tex, vec3(hang, 1.0), 4.5).gb * 2.0 - 1.0;
		fold += 0.5 * (textureLod(surface_tex, vec3(hang * 2.7 + 0.31, 1.0), 4.0).gb * 2.0 - 1.0);
		vec3 across = along_z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		n = normalize(n + (across * fold.x + vec3(0.0, fold.y * 0.5, 0.0)) * cloth_folds);
		float soaked = texture(detail_tex, plane * 0.45).g / detail_mean;
		detail = mix(1.0, clamp(texture(detail_tex, plane * 4.0).g / detail_mean, 0.6, 1.4), 0.35);
		detail *= mix(0.72, 1.08, smoothstep(0.5, 1.2, soaked)) * (1.0 - 0.6 * clamp(-fold.x - fold.y, 0.0, 0.5));
	} else {
		detail = mix(1.0, detail * clamp(texture(detail_tex, plane * detail_scale).g / detail_mean, 0.45, 1.7), COLOR.a);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
#endif
	float emit = max(COLOR.b - 0.5, 0.0) * 2.0;
	if (blink_rate > 0.0) {
		emit *= 0.04 + 0.96 * step(0.62, fract(TIME * blink_rate * (0.7 + 0.6 * v_blink) + v_blink * 7.0));
	}
	// Cloth drinks the rain: it darkens but does not shine, and black wool is still a grey.
	bool is_cloth = UV.x < -1.3 && UV.x > -1.45;
	float shade = is_cloth ? 0.1 + 0.9 * COLOR.r : COLOR.r * v_tone;
	float grey = pow(shade, 2.2) * detail * picture * brightness;
	if (paver_size > 0.0 && up > 0.9) {
		vec2 cell = fract(v_world.xz / paver_size + vec2(0.0, floor(v_world.x / paver_size) * 0.5));
		float joint = min(min(cell.x, 1.0 - cell.x), min(cell.y, 1.0 - cell.y)) * paver_size;
		grey *= mix(0.55, 1.0, smoothstep(0.004, 0.022, joint));
		grey *= 0.9 + 0.2 * fract(sin(dot(floor(v_world.xz / paver_size), vec2(12.99, 78.23))) * 43758.5);
	}
	float wet = wetness * mix(0.3, 1.0, up) * (1.0 - emit);
	ALBEDO = grey * mix(1.0, 0.6, wet) * tint;
	ROUGHNESS = clamp(rough * mix(1.0, is_cloth ? 0.85 : 0.4, wet), 0.03, 1.0);
	SPECULAR = is_cloth ? 0.12 : 0.5;
	METALLIC = COLOR.b < 0.5 ? clamp(COLOR.b * 2.0, 0.0, 1.0) : 0.0;
	EMISSION = emit * emission_energy * pow(COLOR.r, 2.2) * picture * tint;
	// Sky light: less of it deep in the street canyon and on faces that look down.
	float ambient = mix(0.45, 1.0, n.y * 0.5 + 0.5);
	if (canyon_height > 0.0) {
		ambient *= mix(ambient_floor, 1.0, smoothstep(0.0, canyon_height, v_world.y));
		// The open sky is at the two ends of the street, and brightest where the clouds break:
		// that is what models a coat, a car or a pier between two dark rows of houses.
		ambient = ambient * street_light.x + street_light.y * n.x * n.x
				+ street_light.z * max(dot(n, normalize(sun_dir)), 0.0);
		ambient *= mix(0.72, 1.0, smoothstep(0.0, 0.35, v_world.y));
	}
#ifndef MIRROR
	if (shop_glow.y > 0.0) {
		// Every shop is about 5.6 m wide; some are shut.
		float shop = v_world.x / 5.6 + step(0.0, v_world.z) * 13.3;
		float open_shop = step(0.24, fract(sin(floor(shop) * 91.7) * 4375.5)) * smoothstep(0.5, 0.36, abs(fract(shop) - 0.5));
		float reach = max(shop_glow.x - abs(v_world.z), 0.0);
		float glow = open_shop * exp(-reach * 0.62) * smoothstep(0.0, 0.5, reach);
		// Wet slabs draw it out towards the eye.
		EMISSION += glow * shop_glow.y * (grey * 1.6 + 0.05 * rough) * up;
	}
#endif
	AO = min(ambient, 1.0);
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
	// What a glossy face sees in the street: the pale band of sky between two dark rows of houses.
	float gloss = sky_gloss * smoothstep(0.32, 0.06, rough) * (1.0 - emit * 0.5);
	if (gloss > 0.0) {
		vec3 to_eye = normalize(CAMERA_POSITION_WORLD - v_world);
		vec3 bounce = reflect(-to_eye, n);
		float roofs = 0.34 + 0.08 * sin(bounce.x * 9.0 + v_world.x * 0.1) + 0.05 * sin(bounce.x * 31.0);
		float open_sky = smoothstep(roofs - 0.05, roofs + 0.07, bounce.y + abs(bounce.x) * 0.22);
		float mirror_like = 0.05 + 0.95 * pow(1.0 - clamp(dot(to_eye, n), 0.0, 1.0), 4.0);
		EMISSION += gloss * (0.05 + 0.5 * open_sky) * mirror_like;
	}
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
