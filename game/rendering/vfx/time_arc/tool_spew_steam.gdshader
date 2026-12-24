// Department of Time - steam puffs of the T-01's vents (ToolSpew): soft camera-facing quads of
// GPUParticles3D, alpha blended and lit by the room, so a puff next to a live arc picks up the
// arc's light. Steam has no time of its own: it is neutral grey like the rest of the world.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled,
		diffuse_lambert_wrap;

/** Colour of the steam. */
uniform vec3 tint : source_color = vec3(0.86, 0.86, 0.86);
/** Opacity of the thickest part of a fresh puff. */
uniform float opacity : hint_range(0.0, 1.0) = 0.32;
/** How much the puff is broken up by noise. */
uniform float breakup : hint_range(0.0, 1.0) = 0.65;
/** Share of the light from behind that passes through a puff. */
uniform float translucency : hint_range(0.0, 1.0) = 0.6;

varying float v_seed;

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(cell);
	float b = hash21(cell + vec2(1.0, 0.0));
	float c = hash21(cell + vec2(0.0, 1.0));
	float d = hash21(cell + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	// Face the camera, keep the particle's scale, and roll by the particle's angle.
	float roll = INSTANCE_CUSTOM.x;
	mat4 facing = mat4(
			normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	facing = facing * mat4(
			vec4(cos(roll), -sin(roll), 0.0, 0.0), vec4(sin(roll), cos(roll), 0.0, 0.0),
			vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * facing * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_seed = float(INSTANCE_ID) * 7.13 + INSTANCE_CUSTOM.w;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float body = clamp(1.0 - r, 0.0, 1.0);
	body *= body;
	float n = value_noise(p * 2.2 + v_seed) * 0.65 + value_noise(p * 5.1 - v_seed) * 0.35;
	float alpha = body * mix(1.0, smoothstep(0.2, 0.8, n), breakup);
	ALBEDO = tint * COLOR.rgb;
	ALPHA = clamp(alpha * opacity * COLOR.a, 0.0, 1.0);
	ROUGHNESS = 1.0;
	BACKLIGHT = vec3(translucency);
	NORMAL = vec3(0.0, 0.0, 1.0);
}
