// Low overcast with one frozen break of light. Static: no TIME, so the radiance map is built once.
// The lower hemisphere mirrors the upper one: the wet road is drawn see-through over mirrored
// copies of the street, and what shows between those copies has to be the reflected sky.
shader_type sky;

uniform sampler2D cloud_noise : repeat_enable, filter_linear_mipmap;
uniform vec3 sun_dir = vec3(-0.86, 0.42, 0.28);
uniform float zenith = 0.3;
uniform float horizon = 0.62;
uniform float break_energy = 3.0;
uniform float energy = 1.0;
uniform float mirror_dim = 0.8; // The reflected sky is a little darker than the sky.

void sky() {
	vec3 dir = normalize(EYEDIR);
	float below = step(dir.y, 0.0);
	dir.y = abs(dir.y);
	float h = clamp(dir.y, 0.0, 1.0);
	vec2 uv = dir.xz / (dir.y + 0.16) * 0.11;
	float n = texture(cloud_noise, uv).r * 0.55 + texture(cloud_noise, uv * 2.9 + vec2(0.37, 0.11)).r * 0.3
			+ texture(cloud_noise, uv * 7.3 + vec2(0.71, 0.53)).r * 0.15;
	n = mix(n, smoothstep(0.22, 0.78, n), 0.75);
	float base = mix(horizon, zenith, pow(h, 0.45));
	float cloud = base * (0.45 + 1.1 * n);
	float s = dot(dir, normalize(sun_dir));
	float gap = smoothstep(0.962, 0.997, s + (n - 0.5) * 0.14);
	float halo = pow(max(s, 0.0), 10.0) * 0.22 + pow(max(s, 0.0), 80.0) * 0.6;
	float value = cloud + halo + gap * break_energy;
	// A band of haze on the horizon, the colour the distance fog fades to.
	value = mix(value, horizon, exp(-h * 14.0) * 0.85);
	COLOR = vec3(value) * energy * mix(1.0, mirror_dim, below);
}
