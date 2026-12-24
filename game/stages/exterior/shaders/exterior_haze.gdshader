// A sheet of lit haze above the reservoir. Stacked, the sheets are the glow that rises through
// the shaft: each takes the colour of the fluid under it and thins out with height.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 color_past : source_color = vec3(0.404, 0.729, 1.0);
uniform vec3 color_future : source_color = vec3(1.0, 0.651, 0.349);
uniform float energy = 0.2;
uniform float speed = 0.012;
uniform float balance = 0.0;
uniform float near_fade = 12.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float t = TIME * speed;
	// COLOR.r is the sheet's place in the stack: 0 at the surface, 1 at the top.
	float lift = COLOR.r;
	vec3 cloud = texture(noise_tex, p * 0.012 + vec2(t, lift * 0.37)).rgb;
	float drift = cloud.r;
	float fine = 0.35 + 0.65 * cloud.b;
	float side = smoothstep(-0.6 - lift, 0.6 + lift, p.x / 24.0 + (drift - 0.5) * 1.6 + balance);
	vec3 colour = mix(color_past, color_future, side);
	// Whiter towards the middle where the two meet, as the seam below.
	colour = mix(colour, vec3(1.0), exp(-pow(p.x / 9.0 + (drift - 0.5) * 2.0, 2.0)) * 0.25 * (1.0 - lift));
	float density = (0.35 + 0.9 * drift * fine * 2.0) * exp(-lift * 2.6);
	float near = clamp(-VERTEX.z / near_fade, 0.0, 1.0);
	ALBEDO = colour * energy * density * near;
}
