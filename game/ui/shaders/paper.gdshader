// A sheet of office paper with its drop shadow: warm off-white with fine grain, a few fibres,
// faint blotches and slightly worn, darker edges. Drawn by BureauPanel over a rectangle that is
// larger than the sheet by `shadow_px` on every side; UV spans that whole rectangle.
shader_type canvas_item;

#include "res://ui/shaders/ui_noise.gdshaderinc"

uniform vec2 size_px = vec2(400.0, 200.0);
uniform float shadow_px = 24.0;
uniform vec4 paper_color : source_color = vec4(0.961, 0.957, 0.914, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.031, 0.09, 0.114, 1.0);
uniform float shadow_alpha = 0.55;
uniform vec2 shadow_offset = vec2(0.0, 6.0);
uniform float corner_radius = 1.5;
uniform float grain = 0.045;
uniform float blotch = 0.035;
uniform float edge_wear = 0.06;
uniform float seed = 0.0;
// 0 = plain sheet, 1 = a header band of the bureau teal across the top `band_px`.
uniform float band_px = 0.0;
uniform vec4 band_color : source_color = vec4(0.157, 0.376, 0.392, 1.0);

void fragment() {
	// COLOR arrives with the draw colour and the node's modulate; keep both.
	vec4 base = COLOR;
	vec2 full = size_px + vec2(2.0 * shadow_px);
	vec2 p = UV * full - vec2(shadow_px);
	float d = ui_rect_sdf(p, size_px, corner_radius);
	float pixel = max(fwidth(d), 0.0001);
	float inside = 1.0 - smoothstep(-0.5 * pixel, 0.5 * pixel, d);

	float shadow_d = ui_rect_sdf(p - shadow_offset, size_px, corner_radius + 6.0);
	float soft = max(shadow_px, 1.0);
	float shadow = shadow_alpha * (1.0 - smoothstep(-soft * 0.35, soft, shadow_d));

	vec2 s = p + vec2(seed * 37.0, seed * 91.0);
	float fine = ui_value_noise(s * 0.85) - 0.5;
	float fibre = ui_value_noise(vec2(s.x * 0.05, s.y * 1.3)) - 0.5;
	float blot = ui_fbm(s * 0.012) - 0.5;
	vec3 col = paper_color.rgb;
	col *= 1.0 + grain * fine + grain * 0.6 * fibre + blotch * blot;
	if (band_px > 0.0) {
		float band = 1.0 - smoothstep(band_px - 0.5, band_px + 0.5, p.y);
		col = mix(col, band_color.rgb * (1.0 + grain * fine), band);
	}
	float wear = 1.0 - smoothstep(0.0, 14.0, -d);
	col *= 1.0 - edge_wear * wear * (0.6 + 0.8 * ui_value_noise(s * 0.09));

	vec4 sheet = vec4(col, paper_color.a);
	vec4 under = vec4(shadow_color.rgb, shadow);
	COLOR = vec4(mix(under.rgb, sheet.rgb, inside), mix(under.a, sheet.a, inside)) * base;
}
