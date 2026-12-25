// The wet road. It is drawn see-through over mirrored copies of the street (ExteriorMirror):
// where the water film reflects, the road lets the copy below show, so reflections are exact
// and cost one extra draw of the mirrored pieces instead of a second camera or SSR.
// Markings (zebra crossings, lane lines, stop lines) are drawn from world coordinates.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_lambert, specular_disabled;

#include "exterior_sun.gdshaderinc"

const int CROSSINGS = 4;
const int GAPS = 4;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray surface_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float detail_mean = 0.3;
uniform float asphalt_grey = 0.05;
uniform float paint_grey = 0.52;
uniform float puddle_amount : hint_range(0.0, 1.0) = 0.38;
uniform float puddle_reflectivity = 0.85;
uniform float glare_energy = 1.5; // The streak of light on the wet road under the cloud break.
uniform float film_reflectivity = 0.5;
uniform float avenue_half_width = 10.0;
uniform float lane_width = 3.3;
// Zebra crossings: centre x, centre z, half size x, half size z. Stripes repeat along the long side.
uniform vec4 crossings[CROSSINGS];
// Stretches of the avenue (x from, x to) without lane lines: junctions and crossings.
uniform vec2 line_gaps[GAPS];
// Side streets: centre x, half width. They get a centre line only.
uniform vec2 side_streets[2];

varying vec3 v_world;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float box_mask(vec2 p, vec2 half_size, float soft) {
	vec2 d = half_size - abs(p);
	return smoothstep(0.0, soft, min(d.x, d.y));
}

float markings(vec2 p, float soft) {
	float m = 0.0;
	float in_gap = 0.0;
	for (int i = 0; i < CROSSINGS; i++) {
		vec4 c = crossings[i];
		if (c.z <= 0.0) {
			continue;
		}
		vec2 q = p - c.xy;
		float along = c.z > c.w ? q.x : q.y;
		float stripe = smoothstep(0.0, soft, abs(fract(along / 0.95) - 0.5) - 0.24);
		m = max(m, (1.0 - stripe) * box_mask(q, c.zw, soft));
	}
	for (int i = 0; i < GAPS; i++) {
		in_gap = max(in_gap, step(line_gaps[i].x, p.x) * step(p.x, line_gaps[i].y));
	}
	float on_avenue = step(abs(p.y), avenue_half_width) * (1.0 - in_gap);
	// Double centre line, dashed lane lines, solid edge lines.
	float centre = 1.0 - smoothstep(0.0, soft, abs(abs(p.y) - 0.16) - 0.06);
	float lane_pos = abs(abs(p.y) - lane_width * 1.5) - lane_width * 0.5;
	float dash = step(fract(p.x / 8.0), 0.375);
	float lanes = (1.0 - smoothstep(0.0, soft, abs(lane_pos) - 0.06)) * dash;
	float edge = 1.0 - smoothstep(0.0, soft, abs(abs(p.y) - (avenue_half_width - 0.45)) - 0.07);
	m = max(m, max(centre, max(lanes, edge)) * on_avenue);
	// Stop lines, 1.6 m before each crossing on the approach side (traffic keeps right).
	for (int i = 0; i < CROSSINGS; i++) {
		vec4 c = crossings[i];
		if (c.z <= 0.0 || c.z > c.w) {
			continue;
		}
		float side = p.y > 0.0 ? -1.0 : 1.0;
		float line_x = c.x + side * (c.z + 1.6);
		float on_side = step(0.3, abs(p.y)) * step(abs(p.y), avenue_half_width - 0.6);
		m = max(m, (1.0 - smoothstep(0.0, soft, abs(p.x - line_x) - 0.22)) * on_side);
	}
	for (int i = 0; i < 2; i++) {
		vec2 s = side_streets[i];
		if (s.y <= 0.0) {
			continue;
		}
		float off = step(avenue_half_width + 6.0, abs(p.y));
		m = max(m, (1.0 - smoothstep(0.0, soft, abs(p.x - s.x) - 0.07)) * off);
	}
	return m;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float dist = length(v_world - CAMERA_POSITION_WORLD);
	float soft = clamp(dist * 0.0025, 0.01, 0.4);
	vec4 chippings = texture(surface_tex, vec3(p * 0.5, 5.0)); // Layer 5 is asphalt.
	float d = texture(detail_tex, p * 0.37).g / detail_mean * mix(1.0, chippings.r * 2.0, 0.85);
	vec3 broad = texture(noise_tex, p * 0.045).rgb;
	float coarse = broad.g;
	float wear = texture(noise_tex, p * 0.31 + 0.17).g;
	float paint = markings(p, soft) * smoothstep(0.2, 0.5, wear + coarse * 0.35);
	float grey = asphalt_grey * clamp(d, 0.3, 2.2) * (0.8 + 0.4 * coarse);
	grey = mix(grey, paint_grey * (0.75 + 0.25 * d), paint);

	// Standing water: broad pools, more of it along the gutters.
	float gutter = smoothstep(avenue_half_width - 2.2, avenue_half_width - 0.2, abs(p.y)) * 0.1;
	vec3 wide = texture(noise_tex, p * 0.017).rgb;
	float pools = wide.r * 0.6 + broad.b * 0.4;
	float puddle = smoothstep(0.94 - puddle_amount, 1.02 - puddle_amount, pools + gutter);

	// Frozen ripple rings where drops had just landed.
	float rings = 0.0;
	float ring_fade = smoothstep(26.0, 9.0, dist);
	if (ring_fade > 0.0 && puddle > 0.01) {
		vec2 cell = floor(p / 0.6);
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec2 c = cell + vec2(float(i), float(j));
				float seed = hash21(c);
				if (seed > 0.55) {
					continue;
				}
				vec2 centre = (c + vec2(hash21(c + 3.1), hash21(c + 7.7))) * 0.6;
				float radius = 0.06 + 0.32 * hash21(c + 1.3);
				float r = length(p - centre) - radius;
				rings += cos(r * 55.0) * exp(-abs(r) * 16.0) * (1.0 - radius * 2.0);
			}
		}
		rings *= ring_fade * puddle;
	}

	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = 0.04 + 0.96 * pow(1.0 - ndv, 3.6);
	float film = film_reflectivity * (0.5 + 0.5 * broad.r) * (0.85 + 0.15 * wear);
	float reflect_amount = mix(film, puddle_reflectivity, puddle) * fresnel;
	reflect_amount *= 1.0 - paint * 0.55 * (1.0 - puddle);
	reflect_amount = clamp(reflect_amount * (1.0 - 0.6 * abs(rings)), 0.0, 0.97);

	ALBEDO = vec3(grey * mix(1.0, 0.45, puddle) + max(rings, 0.0) * 0.05);
	ROUGHNESS = 1.0;
	// Rough water draws the bright gap in the clouds out into a long streak towards the viewer.
	vec3 from_eye = normalize(v_world - CAMERA_POSITION_WORLD);
	vec3 bounce = vec3(from_eye.x, -from_eye.y, from_eye.z);
	vec3 sun = normalize(sun_dir);
	float turn = atan(bounce.x * sun.z - bounce.z * sun.x, bounce.x * sun.x + bounce.z * sun.z);
	float lift = asin(clamp(bounce.y, -1.0, 1.0)) - asin(sun.y);
	float glare = exp(-turn * turn / 0.012) * exp(-lift * lift / 0.16);
	float sheen = mix(film * 1.2, 1.0, puddle) * (0.55 + 0.45 * wear) * (1.0 - paint * 0.4);
	EMISSION = vec3(glare * glare_energy * sheen);
	ALPHA = 1.0 - reflect_amount;
}

void light() {
	float mask = LIGHT_IS_DIRECTIONAL ? sun_mask(v_world) : 1.0;
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * LIGHT_COLOR * mask / PI;
}
