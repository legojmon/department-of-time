// The picture behind the title as a print: calmer on the left, where the form lies, corners a
// little burnt in, blacks that never quite close, and the grain of the film. The grain stands
// still, like everything else.
shader_type canvas_item;

uniform float shade = 0.26;
// Paper grade: below 1 opens the shadows and leaves the whites where they are.
uniform float grade = 0.68;
uniform float grain = 0.058;
// The black of the print.
uniform float base_fog = 0.010;

float speck(vec2 cell) {
	return fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
}

float clump(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	float top = mix(speck(cell), speck(cell + vec2(1.0, 0.0)), f.x);
	float low = mix(speck(cell + vec2(0.0, 1.0)), speck(cell + vec2(1.0, 1.0)), f.x);
	return mix(top, low, f.y) - 0.5;
}

void fragment() {
	vec3 col = texture(TEXTURE, UV).rgb;
	col = pow(max(col, vec3(0.0)), vec3(grade));
	float left = 1.0 - smoothstep(0.12, 0.50, UV.x);
	col *= 1.0 - shade * left;
	vec2 c = (UV - vec2(0.60, 0.52)) * vec2(1.0, 0.9);
	col *= 1.0 - smoothstep(0.34, 0.85, length(c)) * 0.30;
	col = col * (1.0 - base_fog) + base_fog;
	// Grain has a size on the film, not on the screen: a frame is 1500 grains high.
	vec2 film = UV * vec2(1500.0 * TEXTURE_PIXEL_SIZE.y / TEXTURE_PIXEL_SIZE.x, 1500.0);
	float noise = clump(film) * 0.65 + clump(film * 0.47 + 19.0) * 0.35;
	float grey = dot(col, vec3(0.299, 0.587, 0.114));
	// Strongest in the middle greys, gone in clear black and white.
	col += noise * grain * sqrt(max(grey * (1.0 - grey), 0.0)) * 2.0;
	COLOR = vec4(col, 1.0) * COLOR;
}
