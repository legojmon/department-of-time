// Shared by the shaft shaders: the lamps of the footbridge, worked out in the material instead
// of being real lights. Seven OmniLight3D cost close to 3 ms of the frame on the target laptop;
// this is a few lines of arithmetic. A row of lamps runs along z over the deck, alternating left
// and right, and one more hangs over each landing. Diffuse only.

// x: z of the first lamp of the row, y: spacing, z: last index, w: energy (0 turns all of it off).
uniform vec4 lamp_row = vec4(0.0);
// x: sideways offset (alternating sign), y: height, z: range, w: decay.
uniform vec4 lamp_row_shape = vec4(0.65, 3.1, 9.0, 1.4);
// x: |z| of the two landing lamps, y: height, z: range, w: energy.
uniform vec4 lamp_ends = vec4(0.0);

// The falloff of Godot's own omni light, so the stand-ins match the lights they replace.
float lamp_one(vec3 world, vec3 n, vec3 lamp, float range, float decay) {
	vec3 to_lamp = lamp - world;
	float dist = length(to_lamp);
	float nd = dist / range;
	nd *= nd;
	nd = max(1.0 - nd * nd, 0.0);
	return nd * nd * pow(max(dist, 0.05), -decay) * max(dot(n, to_lamp / max(dist, 0.001)), 0.0);
}

// Light arriving at `world` on a face with normal `n` (both world space), to multiply by albedo.
float lamp_light(vec3 world, vec3 n) {
	if (lamp_row.w <= 0.0 || abs(world.x) > 10.0 || abs(world.y - 2.0) > 10.0) {
		return 0.0;
	}
	float place = clamp((world.z - lamp_row.x) / lamp_row.y, 0.0, lamp_row.z);
	float total = 0.0;
	for (int step_index = 0; step_index < 2; step_index++) {
		float index = min(floor(place) + float(step_index), lamp_row.z);
		float side = mod(index, 2.0) < 0.5 ? lamp_row_shape.x : -lamp_row_shape.x;
		vec3 lamp = vec3(side, lamp_row_shape.y, lamp_row.x + index * lamp_row.y);
		// At a lamp both steps name the same one; count it once.
		float once = (step_index == 1 && index == floor(place)) ? 0.0 : 1.0;
		total += once * lamp_row.w * lamp_one(world, n, lamp, lamp_row_shape.z, lamp_row_shape.w);
	}
	vec3 landing = vec3(0.0, lamp_ends.y, sign(world.z) * lamp_ends.x);
	total += lamp_ends.w * lamp_one(world, n, landing, lamp_ends.z, 1.0);
	return total;
}
