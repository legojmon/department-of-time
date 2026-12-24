// A window of the interface as a picture tube, drawn over a CanvasGroup.
shader_type canvas_item;
render_mode unshaded;

#include "phosphor.gdshaderinc"

uniform sampler2D group : hint_screen_texture, repeat_disable, filter_linear;
// How far scan lines have come loose, 0 to 1.
uniform float tear : hint_range(0.0, 1.0) = 0.0;
// Extra light while the tube warms up or takes a change.
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float bleed = 0.34;
uniform float lines = 0.11;

const vec2 RING[8] = {
	vec2(1.0, 0.0), vec2(0.7071, 0.7071), vec2(0.0, 1.0), vec2(-0.7071, 0.7071),
	vec2(-1.0, 0.0), vec2(-0.7071, -0.7071), vec2(0.0, -1.0), vec2(0.7071, -0.7071)
};

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	float row = floor(FRAGCOORD.y);
	vec2 at = SCREEN_UV + vec2(tube_slip(row, TIME, tear) * px.x, 0.0);
	vec4 here = textureLod(group, at, 0.0);
	vec3 halo = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		halo += textureLod(group, at + RING[i] * px * 2.0, 0.0).rgb;
		halo += textureLod(group, at + RING[i] * px * 4.5, 0.0).rgb * 0.55;
	}
	halo /= 12.4;
	// The group is premultiplied.
	vec3 col = here.a > 0.001 ? here.rgb / here.a : vec3(0.0);
	col += halo * bleed * (1.0 - col);
	float height = 1.0 / px.y;
	col *= tube_light(row, height, TIME, lines);
	col += (tube_hash(FRAGCOORD.xy + fract(TIME) * 61.0) - 0.5) * 0.022;
	col = mix(col, vec3(0.93, 0.95, 0.92), flash * 0.8);
	COLOR = vec4(max(col, vec3(0.0)), here.a * COLOR.a);
}
