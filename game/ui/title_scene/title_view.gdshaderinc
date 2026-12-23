// What every shader of the title scene shares: where the plates were taken from, the shaft of
// light, and the panorama that wet things reflect. Units are metres, colours linear.

const vec3 VIEW_ORIGIN = vec3(0.0, 1.05, 0.0);
const float VIEW_FOCAL = 1.4537037;  // In image heights.
const vec2 VIEW_VANISH = vec2(0.58, 0.62);
const float VIEW_OVERSCAN = 1.10;
const float VIEW_ASPECT = 1.7777778;

// The break in the clouds. Same numbers as tools/blender/title/plan.py, in Godot axes.
const vec3 LIGHT_TOWARDS = vec3(0.62235, 0.72273, -0.30114);
const vec3 LIGHT_POOL = vec3(0.82, -0.16, -6.55);
const float LIGHT_RADIUS = 1.15;

// The bulb of the shelter's lamp.
const vec3 LAMP_AT = vec3(-1.29, 2.02, -6.3);

// Light of the lamp, at full, on something small at a world position.
float lamp_at(vec3 world) {
	vec3 rel = world - LAMP_AT;
	// The shade cuts it off above the bulb.
	float below = smoothstep(0.05, -0.25, rel.y / max(length(rel), 0.001));
	return below / (0.25 + dot(rel, rel));
}

// Where a world position lies on the plates.
vec2 plate_uv(vec3 world) {
	vec3 rel = world - VIEW_ORIGIN;
	float depth = max(-rel.z, 0.001);
	vec2 offset = vec2(rel.x / VIEW_ASPECT, -rel.y) * VIEW_FOCAL / depth;
	return vec2(0.5) + (VIEW_VANISH - vec2(0.5) + offset) / VIEW_OVERSCAN;
}

// 0..1: how far inside the shaft a world position is.
float in_shaft(vec3 world) {
	vec3 rel = world - LIGHT_POOL;
	vec3 across = rel - LIGHT_TOWARDS * dot(rel, LIGHT_TOWARDS);
	return 1.0 - smoothstep(LIGHT_RADIUS * 0.45, LIGHT_RADIUS * 1.05, length(across));
}

// Direction to a position on the panorama.
vec2 panorama_uv(vec3 dir) {
	return vec2(0.5 + atan(dir.x, -dir.z) / TAU, 0.5 - asin(clamp(dir.y, -1.0, 1.0)) / PI);
}

float view_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float view_noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(view_hash(cell), view_hash(cell + vec3(1.0, 0.0, 0.0)), f.x);
	float b = mix(view_hash(cell + vec3(0.0, 1.0, 0.0)), view_hash(cell + vec3(1.0, 1.0, 0.0)), f.x);
	float c = mix(view_hash(cell + vec3(0.0, 0.0, 1.0)), view_hash(cell + vec3(1.0, 0.0, 1.0)), f.x);
	float d = mix(view_hash(cell + vec3(0.0, 1.0, 1.0)), view_hash(cell + vec3(1.0, 1.0, 1.0)), f.x);
	return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
}
