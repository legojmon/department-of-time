shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Clean cast-concrete panels for the tall Portal-like rooms (DECISIONS C19): large panels
// with dark recessed joints in world space, a faint per-panel value shift and a few form-tie
// holes, so the scale of a wall reads at a glance. Black and white only.

uniform vec3 base_color : source_color = vec3(0.62, 0.62, 0.6);
uniform vec2 panel_size = vec2(2.4, 1.2);
uniform float joint_width = 0.02;
uniform float joint_darkness : hint_range(0.0, 1.0) = 0.55;
uniform float panel_variation : hint_range(0.0, 0.3) = 0.07;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.82;
uniform float tie_holes : hint_range(0.0, 1.0) = 1.0;

varying vec3 world_position;
varying vec3 world_normal;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = abs(world_normal);
	vec2 uv;
	if (n.y > 0.7) {
		uv = world_position.xz;
	} else if (n.x > n.z) {
		uv = world_position.zy;
	} else {
		uv = world_position.xy;
	}
	vec2 cell = uv / panel_size;
	vec2 id = floor(cell);
	vec2 local = fract(cell) * panel_size;
	vec2 edge = min(local, panel_size - local);
	float joint = 1.0 - smoothstep(joint_width * 0.5, joint_width, min(edge.x, edge.y));
	float variation = (hash12(id) - 0.5) * 2.0 * panel_variation;
	float grain = noise(uv * 9.0) * 0.05 + noise(uv * 41.0) * 0.03;
	vec2 tie_grid = vec2(panel_size.x / 4.0, panel_size.y / 2.0);
	vec2 tie_local = mod(local - tie_grid * 0.5, tie_grid) - tie_grid * 0.5;
	float tie = (1.0 - smoothstep(0.012, 0.02, length(tie_local))) * tie_holes;
	if (n.y > 0.7) {
		tie = 0.0;
	}
	vec3 colour = base_color * (1.0 + variation + grain - 0.03);
	colour *= 1.0 - joint * joint_darkness;
	colour *= 1.0 - tie * 0.45;
	ALBEDO = colour;
	ROUGHNESS = clamp(roughness_value + grain - joint * 0.1, 0.0, 1.0);
	SPECULAR = 0.35;
}
