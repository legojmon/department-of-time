// Shared by the surface shaders: the frozen break in the clouds.
// Sunlight reaches the street only inside two pools of light, a world-space mask with ragged,
// cloud-shaped edges. Every lit surface, the rain and the light shafts read the same mask, so
// the pool, the glitter in the air and the shafts line up.

uniform vec3 sun_dir = vec3(-0.86, 0.42, 0.28); // Unit vector towards the sun, world space.
uniform vec4 sun_pool_a = vec4(4.0, 0.0, 30.0, 13.0); // Centre x, centre z, radius x, radius z.
uniform vec4 sun_pool_b = vec4(-62.0, 3.0, 20.0, 9.0);
uniform float sun_strength = 1.0;
uniform sampler2D sun_noise : repeat_enable, filter_linear_mipmap;

// 0 outside the light, 1 in full sun, for a world position (slid along the rays to the ground).
float sun_mask(vec3 world) {
	vec2 ground = world.xz - sun_dir.xz * (max(world.y, 0.0) / max(sun_dir.y, 0.05));
	float n = texture(sun_noise, ground * 0.009).r;
	float a = 1.0 - smoothstep(0.35, 1.0, length((ground - sun_pool_a.xy) / sun_pool_a.zw) + (n - 0.5) * 0.9);
	float b = 1.0 - smoothstep(0.35, 1.0, length((ground - sun_pool_b.xy) / sun_pool_b.zw) + (n - 0.5) * 0.9);
	return clamp(max(a, b * 0.8), 0.0, 1.0) * sun_strength;
}
