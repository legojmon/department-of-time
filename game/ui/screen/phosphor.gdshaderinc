// The picture tube every line of the interface is shown on: light bleeds a little around the
// lettering, scan lines stay with the glass, and a slow band rolls down.

float tube_hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// Sideways slip of a scan line, in pixels. [amount] 0 keeps the picture still.
float tube_slip(float row, float time, float amount) {
	float block = floor(row / 4.0);
	float beat = floor(time * 18.0);
	float hit = step(1.0 - 0.22 * amount, tube_hash(vec2(block, beat)));
	return (tube_hash(vec2(beat, block + 7.0)) - 0.5) * 26.0 * amount * hit;
}

// Brightness of a point of the glass from its scan line and the rolling band.
float tube_light(float row, float height, float time, float depth) {
	float line = 1.0 - depth * step(1.5, mod(row, 3.0));
	float band = fract(row / height - time * 0.07);
	return line * (1.0 + 0.055 * smoothstep(0.90, 1.0, band));
}
