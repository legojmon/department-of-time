// Instrument glass: the room behind is blurred and darkened with ink, a faint top-lit sheen
// runs across, a one-pixel bevel catches light on the upper edge and brass ticks mark the
// corners. Drawn by BureauPanel over a rectangle larger than the panel by `shadow_px`.
shader_type canvas_item;

#include "res://ui/shaders/ui_noise.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 size_px = vec2(400.0, 200.0);
uniform float shadow_px = 16.0;
uniform vec4 tint : source_color = vec4(0.031, 0.09, 0.114, 0.74);
uniform vec4 shadow_color : source_color = vec4(0.0, 0.02, 0.03, 1.0);
uniform float shadow_alpha = 0.35;
uniform float corner_radius = 3.0;
uniform float blur_lod = 2.5;
uniform float blur_radius_px = 6.0;
uniform vec4 rim_color : source_color = vec4(0.961, 0.957, 0.914, 0.16);
uniform vec4 tick_color : source_color = vec4(0.78, 0.592, 0.333, 0.85);
uniform float tick_len = 10.0;
uniform float tick_width = 1.5;
// 0..1: how much of the room shows through; 0 gives an opaque ink panel.
uniform float clarity = 1.0;

void fragment() {
	// COLOR arrives with the draw colour and the node's modulate; keep both.
	vec4 base = COLOR;
	vec2 full = size_px + vec2(2.0 * shadow_px);
	vec2 p = UV * full - vec2(shadow_px);
	float d = ui_rect_sdf(p, size_px, corner_radius);
	float pixel = max(fwidth(d), 0.0001);
	float inside = 1.0 - smoothstep(-0.5 * pixel, 0.5 * pixel, d);

	float soft = max(shadow_px, 1.0);
	float shadow_d = ui_rect_sdf(p - vec2(0.0, 3.0), size_px, corner_radius + 4.0);
	float shadow = shadow_alpha * (1.0 - smoothstep(-soft * 0.4, soft, shadow_d));

	vec2 texel = SCREEN_PIXEL_SIZE * blur_radius_px;
	vec3 behind = vec3(0.0);
	behind += textureLod(screen_tex, SCREEN_UV, blur_lod).rgb * 0.2;
	behind += textureLod(screen_tex, SCREEN_UV + vec2(texel.x, 0.0), blur_lod).rgb * 0.1;
	behind += textureLod(screen_tex, SCREEN_UV - vec2(texel.x, 0.0), blur_lod).rgb * 0.1;
	behind += textureLod(screen_tex, SCREEN_UV + vec2(0.0, texel.y), blur_lod).rgb * 0.1;
	behind += textureLod(screen_tex, SCREEN_UV - vec2(0.0, texel.y), blur_lod).rgb * 0.1;
	behind += textureLod(screen_tex, SCREEN_UV + texel, blur_lod).rgb * 0.1;
	behind += textureLod(screen_tex, SCREEN_UV - texel, blur_lod).rgb * 0.1;
	behind += textureLod(screen_tex, SCREEN_UV + vec2(texel.x, -texel.y), blur_lod).rgb * 0.1;
	behind += textureLod(screen_tex, SCREEN_UV + vec2(-texel.x, texel.y), blur_lod).rgb * 0.1;
	// The world is monochrome; keep the glass from picking up the colour of a lit prop.
	float lum = dot(behind, vec3(0.299, 0.587, 0.114));
	behind = mix(vec3(lum), behind, 0.35);

	vec2 q = p / max(size_px, vec2(1.0));
	vec3 col = mix(behind * clarity, tint.rgb, tint.a + (1.0 - clarity) * (1.0 - tint.a));
	col += vec3(0.035) * (1.0 - q.y);
	float sheen = smoothstep(0.0, 0.5, q.x - q.y * 0.6 + 0.1) * (1.0 - smoothstep(0.5, 1.0, q.x - q.y * 0.6 + 0.1));
	col += vec3(0.018) * sheen;

	float rim = 1.0 - smoothstep(0.0, 1.25, -d);
	float top_weight = mix(1.0, 0.35, smoothstep(0.0, 0.25, q.y));
	col = mix(col, rim_color.rgb, rim * rim_color.a * top_weight);

	vec2 to_edge = min(p, size_px - p);
	float near_x = step(to_edge.x, tick_len) * step(to_edge.y, tick_width);
	float near_y = step(to_edge.y, tick_len) * step(to_edge.x, tick_width);
	float tick = clamp(near_x + near_y, 0.0, 1.0) * step(0.0, to_edge.x) * step(0.0, to_edge.y);
	col = mix(col, tick_color.rgb, tick * tick_color.a);

	col += (ui_hash(p + vec2(13.0, 7.0)) - 0.5) / 255.0;
	vec4 under = vec4(shadow_color.rgb, shadow);
	COLOR = vec4(mix(under.rgb, col, inside), mix(under.a, 1.0, inside)) * base;
}
