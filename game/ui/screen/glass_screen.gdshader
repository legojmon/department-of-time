// One picture tube hanging in the air: bulged glass seen at an angle, lettering that glows
// and burns white at its core, room light sliding over the front.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "phosphor.gdshaderinc"

uniform sampler2D picture : filter_linear, repeat_disable;
// From points on the flat rect, in interface pixels, to the leaning screen (0 to 1).
uniform mat3 unwarp;
uniform vec2 extent = vec2(430.0, 240.0);
uniform vec2 rect_size = vec2(530.0, 340.0);
uniform float margin = 50.0;
uniform vec3 hue : source_color = vec3(0.9);
// How far the picture has come up: a line across first, then its height.
uniform float power : hint_range(0.0, 1.0) = 1.0;
uniform float tear : hint_range(0.0, 1.0) = 0.0;
uniform float corner = 26.0;
uniform float solid : hint_range(0.0, 1.0) = 0.9;

vec3 beam(vec2 at) {
	vec2 inside = step(vec2(0.0), at) * step(at, vec2(1.0));
	return textureLod(picture, at, 0.0).rgb * inside.x * inside.y;
}

void fragment() {
	vec3 far = unwarp * vec3(UV * rect_size - margin, 1.0);
	vec2 c = far.xy / far.z * 2.0 - 1.0;
	vec2 half_size = extent * 0.5;
	// The front bulges, so its edges bow outwards.
	vec2 bow = c * (1.0 + vec2(0.016, 0.03) * c.yx * c.yx);
	vec2 q = abs(bow * half_size) - half_size + corner;
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - corner;
	float aa = max(fwidth(d), 0.001);
	float glass = 1.0 - smoothstep(-aa, aa, d);
	float rim = 1.0 - smoothstep(-aa, aa, d - 5.0);

	float across = smoothstep(0.0, 0.4, power);
	float opened = max(smoothstep(0.3, 1.0, power), 0.012);
	vec2 at = vec2(bow.x / max(across, 0.02), bow.y / opened) * 0.5 + 0.5;
	float row = floor(at.y * extent.y);
	at.x += tube_slip(row, TIME, tear) / extent.x;

	vec2 px = 1.0 / extent;
	vec3 light = beam(at);
	vec3 near = vec3(0.0);
	vec3 wide = vec3(0.0);
	for (int i = 0; i < 12; i++) {
		float turn = float(i) * 2.3999632;
		vec2 away = vec2(cos(turn), sin(turn));
		float ring = sqrt((float(i) + 0.5) / 12.0);
		near += beam(at + away * ring * px * 5.0);
		wide += beam(at + away * ring * px * 21.0);
	}
	near /= 12.0;
	wide /= 12.0;
	float lit = max(light.r, max(light.g, light.b));
	vec3 ink = light * 1.06 + near * 0.5 + wide * 0.42;
	ink += vec3(1.0) * smoothstep(0.72, 1.0, lit) * 0.16;
	ink *= 1.0 - 0.06 * step(1.5, mod(FRAGCOORD.y, 3.0));
	ink *= 1.0 + 0.10 * smoothstep(0.86, 1.0, fract(at.y * 0.5 - TIME * 0.11));
	ink *= 0.975 + 0.025 * tube_hash(vec2(floor(TIME * 24.0), 3.0));

	float middle = 1.0 - smoothstep(0.1, 1.25, length(c * vec2(0.9, 1.0)));
	vec3 ground = vec3(0.006, 0.007, 0.008) + hue * (0.012 + 0.05 * middle);
	ground += hue * 0.55 * (1.0 - opened) * step(abs(bow.y), 0.04) * across;
	vec3 col = ground + ink;
	col += (tube_hash(FRAGCOORD.xy + fract(TIME) * 61.0) - 0.5) * 0.03;
	// Glass: darker towards the rim, a tall lamp sliding over it, a bright upper lip.
	col *= 1.0 - 0.5 * smoothstep(-16.0, 0.0, d);
	float lamp = smoothstep(0.10, 0.0, abs(c.x + c.y * 0.35 + 0.62) - 0.12) * (0.5 - 0.5 * c.y);
	col += vec3(0.75, 0.8, 0.85) * lamp * 0.035;
	float lip = smoothstep(-3.5, -0.5, d) * (0.35 - 0.65 * c.y);
	col += vec3(0.8, 0.85, 0.9) * max(lip, 0.0) * 0.2;

	float shown = smoothstep(0.0, 0.25, power);
	float cover = glass * mix(solid, 1.0, clamp(lit * 1.5, 0.0, 1.0));
	vec3 premul = max(col, vec3(0.0)) * glass;
	// The frame is a thin dark lip; past it only the light of the screen falls on the air.
	cover = max(cover, rim * 0.92);
	float spill = exp(-max(d, 0.0) / 15.0) * (1.0 - glass) * smoothstep(margin, margin * 0.4, d);
	premul += hue * spill * 0.11;
	COLOR = vec4(premul, cover) * shown * COLOR.a;
}
