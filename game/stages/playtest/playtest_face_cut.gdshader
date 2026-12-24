// The portrait as film: bright skin bleeds into the dark, grain sits in the middle greys, the
// corners fall away, and at the cut itself the picture is still finding its lines.
shader_type canvas_item;

#include "res://ui/screen/phosphor.gdshaderinc"

// 1 at the cut, 0 once the picture has settled.
uniform float cut : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	float row = floor(UV.y / px.y);
	vec2 at = UV + vec2(tube_slip(row, TIME, cut) * px.x * 3.0, 0.0);
	vec3 col = texture(TEXTURE, at).rgb;
	vec3 halo = vec3(0.0);
	float total = 0.0;
	for (int i = 0; i < 14; i++) {
		float t = (float(i) + 0.5) / 14.0;
		float turn = float(i) * 2.3999632;
		vec2 away = vec2(cos(turn), sin(turn)) * sqrt(t) * vec2(px.x / px.y, 1.0) * 0.024;
		vec3 there = texture(TEXTURE, at + away).rgb;
		halo += max(there - 0.5, vec3(0.0)) * (1.0 - 0.7 * t);
		total += 1.0 - 0.7 * t;
	}
	col += halo / total * 0.35;
	vec2 c = (UV - vec2(0.5, 0.46)) * vec2(1.05, 1.0);
	col *= 1.0 - smoothstep(0.30, 0.86, length(c)) * 0.75;
	float grey = dot(col, vec3(0.299, 0.587, 0.114));
	float grain = tube_hash(floor(UV / px / 1.4) + fract(TIME * 7.0) * 53.0) - 0.5;
	col += grain * 0.075 * sqrt(max(grey * (1.0 - grey), 0.0));
	col *= tube_light(row, 1.0 / px.y, TIME, 0.05);
	col += cut * cut * 0.5;
	COLOR = vec4(col, 1.0);
}
