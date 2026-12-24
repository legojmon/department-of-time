// The reactor reservoir at the bottom of the shaft: the only colour in the Bureau. Two bodies of
// light share the basin, the blue of what has been and the orange of what is to come, and turn
// slowly around each other; where they meet the surface burns white.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 color_past : source_color = vec3(0.404, 0.729, 1.0);
uniform vec3 color_future : source_color = vec3(1.0, 0.651, 0.349);
uniform float energy = 3.0;
uniform float speed = 0.012;
uniform float balance = 0.0; // -1 all past, +1 all future.

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float t = TIME * speed;
	float angle = t * 1.7 + length(p) * 0.03;
	vec2 q = mat2(vec2(cos(angle), -sin(angle)), vec2(sin(angle), cos(angle))) * p;
	vec2 warp = vec2(texture(noise_tex, q * 0.011 + t).r, texture(noise_tex, q * 0.011 - t + 0.5).r) - 0.5;
	float cells = texture(noise_tex, q * 0.03 + warp * 0.6 + t * 0.7).b;
	float billow = texture(noise_tex, q * 0.017 - warp * 0.4).r;
	float split = q.x / 26.0 + warp.x * 2.2 + (billow - 0.5) * 0.8 + balance;
	float side = smoothstep(-0.22, 0.22, split);
	vec3 colour = mix(color_past, color_future, side);
	float seam = exp(-split * split * 26.0);
	float body = 0.3 + 0.75 * billow * billow + 0.45 * cells * cells;
	vec3 light = colour * body + mix(colour, vec3(1.0), 0.6) * seam * 0.55 * (0.5 + cells);
	ALBEDO = light * energy;
}
