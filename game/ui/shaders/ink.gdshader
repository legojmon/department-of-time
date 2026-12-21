// Rubber-stamp ink: whatever the node draws (rings, boxes, glyphs) is printed with uneven
// pressure. Coverage drops in blotches and specks, the rim of each stroke holds more ink,
// and the pattern is fixed to the stamp, so it moves and scales with it.
shader_type canvas_item;

#include "res://ui/shaders/ui_noise.gdshaderinc"

uniform float erosion = 0.32;
uniform float speck = 0.18;
uniform float pattern_scale = 0.11;
uniform float seed = 0.0;
// 0..1: how far the stamp has been pressed (1 = fully printed).
uniform float press = 1.0;

varying vec2 local_px;

void vertex() {
	local_px = VERTEX;
}

void fragment() {
	vec4 base = COLOR;
	vec2 s = local_px * pattern_scale + vec2(seed * 13.1, seed * 7.7);
	float body = ui_fbm(s);
	float fine = ui_value_noise(local_px * 0.9 + vec2(seed * 3.0));
	float coverage = smoothstep(erosion - 0.18, erosion + 0.22, body);
	coverage *= 1.0 - speck * step(0.86, fine);
	coverage = mix(coverage, 1.0, 0.25);
	float printed = clamp(coverage * (0.55 + 0.45 * press) + (press - 1.0) * 0.6, 0.0, 1.0);
	COLOR = vec4(base.rgb * (0.92 + 0.12 * body), base.a * printed);
}
