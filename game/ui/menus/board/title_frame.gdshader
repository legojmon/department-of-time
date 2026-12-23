// The picture behind the title as it is put on the screen: calmer and darker on the left, where
// the form lies, corners drawn in, a last trace of film grain.
shader_type canvas_item;

uniform float shade = 0.58;
uniform float grain = 0.010;

void fragment() {
	vec3 col = texture(TEXTURE, UV).rgb;
	float left = 1.0 - smoothstep(0.10, 0.52, UV.x);
	col *= 1.0 - shade * left;
	vec2 c = (UV - vec2(0.56, 0.52)) * vec2(1.0, 0.9);
	col *= 1.0 - smoothstep(0.30, 0.80, length(c)) * 0.42;
	float noise = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	float grey = dot(col, vec3(0.299, 0.587, 0.114));
	col += (noise - 0.5) * grain * (0.35 + sqrt(grey));
	COLOR = vec4(col, 1.0) * COLOR;
}
