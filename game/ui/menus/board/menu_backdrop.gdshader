// What lies behind a menu: the running game itself, out of focus and drained of colour, darker
// away from the middle. Sixteen taps on a spiral keep the blur round instead of blocky.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec3 ink : source_color = vec3(0.016, 0.027, 0.033);
uniform float amount = 0.40;
uniform float drained = 0.92;
// Radius of the blur as a part of the screen's height.
uniform float radius = 0.021;

void fragment() {
	vec2 aspect = vec2(SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y, 1.0);
	// The mip matches the gap between taps.
	float lod = max(log2(radius / SCREEN_PIXEL_SIZE.y * 0.42), 0.0);
	vec3 sum = vec3(0.0);
	float total = 0.0;
	for (int i = 0; i < 16; i++) {
		float t = (float(i) + 0.5) / 16.0;
		float turn = float(i) * 2.3999632;
		vec2 at = SCREEN_UV + vec2(cos(turn), sin(turn)) * sqrt(t) * radius * aspect;
		float weight = 1.0 - 0.6 * t;
		sum += textureLod(screen_tex, clamp(at, vec2(0.002), vec2(0.998)), lod).rgb * weight;
		total += weight;
	}
	vec3 behind = sum / total;
	float grey = dot(behind, vec3(0.299, 0.587, 0.114));
	behind = mix(behind, vec3(grey), drained);
	vec2 c = (SCREEN_UV - vec2(0.5)) * vec2(1.05, 1.15);
	float vignette = 1.0 - smoothstep(0.12, 0.85, length(c)) * 0.72;
	vec3 col = mix(behind, ink, amount) * vignette;
	col += (fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) - 0.5) / 255.0;
	COLOR = vec4(col, 1.0) * COLOR;
}
