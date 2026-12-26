shader_type spatial;
render_mode unshaded;

// The narrow pane in a lift door: nearly black while the cab stands, and the lit landings
// slide past behind it while it moves.

uniform float half_height = 0.4;
uniform float riding : hint_range(0.0, 1.0) = 0.0;
uniform float travelled = 0.0;

varying float up;

void vertex() {
	up = VERTEX.y / half_height;
}

void fragment() {
	float place = abs(fract(up * 0.22 + travelled) - 0.5);
	ALBEDO = vec3(0.03 + riding * 1.6 * smoothstep(0.16, 0.05, place));
}
