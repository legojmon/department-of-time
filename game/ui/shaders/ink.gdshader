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
	// The hand leans to one side: the face prints heavily there and thinly across from it.
	float lean = ui_value_noise(local_px * 0.021 + vec2(seed * 5.3 + 2.0, seed * 2.9));
	float floor_level = erosion + (0.5 - lean) * 0.34;
	float coverage = smoothstep(floor_level - 0.18, floor_level + 0.22, body);
	coverage *= 1.0 - speck * step(0.86, fine);
	// The tooth of the paper stays bare where there was little ink.
	float tooth = ui_value_noise(local_px * 1.45 + vec2(seed * 7.0, 3.0));
	coverage *= 1.0 - 0.42 * smoothstep(0.52, 0.80, tooth) * (1.0 - smoothstep(0.35, 0.75, lean));
	coverage = mix(coverage, 1.0, 0.22);
	float printed = clamp(coverage * (0.55 + 0.45 * press) + (press - 1.0) * 0.6, 0.0, 1.0);
	float heavy = smoothstep(0.45, 0.85, lean) * coverage;
	COLOR = vec4(base.rgb * (1.02 + 0.12 * body - 0.26 * heavy), base.a * printed);
}
