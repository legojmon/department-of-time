// Small value-noise helpers shared by the interface shaders. Deterministic: no TIME inside,
// callers pass time explicitly so captures at a fixed frame are repeatable.

float ui_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float ui_value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = ui_hash(i);
	float b = ui_hash(i + vec2(1.0, 0.0));
	float c = ui_hash(i + vec2(0.0, 1.0));
	float d = ui_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float ui_fbm(vec2 p) {
	float total = 0.0;
	float amplitude = 0.5;
	for (int octave = 0; octave < 4; octave++) {
		total += amplitude * ui_value_noise(p);
		p = p * 2.03 + vec2(17.1, 9.7);
		amplitude *= 0.5;
	}
	return total;
}

// Signed distance from p to a rectangle at the origin with size `size` and corner radius r.
float ui_rect_sdf(vec2 p, vec2 size, float r) {
	vec2 half_size = size * 0.5;
	vec2 q = abs(p - half_size) - (half_size - vec2(r));
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}
