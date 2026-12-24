// Department of Time - how much of the protagonist's hair is gone at a point of the scalp.
// Shared by the hair (which removes strands) and the skin (which shades the scalp under the
// hair that is left), so the two always agree on where the hairline is.

// Share of the strands that are gone, 0..1, where the recession rank is `rank` (0 = forehead
// and crown, 1 = the horseshoe above the ears and around the back).
//   thin_amount     0..1: strands lost all over before the hairline moves; most over the top
//   recede_amount   rank the hairline has reached; everything below it is bare
float aging_hair_removed(float rank, float thin_amount, float recede_amount) {
	float top = 1.0 - smoothstep(0.62, 0.92, rank);
	float sparse = thin_amount * (0.22 + 0.5 * top);
	float behind = 1.0 - smoothstep(recede_amount - 0.2, recede_amount + 0.08, rank);
	behind *= smoothstep(0.0, 0.08, recede_amount);
	return clamp(max(sparse, behind), 0.0, 1.0);
}

// Value noise in 0..1 with one cell per unit of `p`.
float aging_value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 corners = fract(sin(vec4(
			dot(cell, vec2(127.1, 311.7)),
			dot(cell + vec2(1.0, 0.0), vec2(127.1, 311.7)),
			dot(cell + vec2(0.0, 1.0), vec2(127.1, 311.7)),
			dot(cell + vec2(1.0, 1.0), vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(corners.x, corners.y, f.x), mix(corners.z, corners.w, f.x), f.y);
}
