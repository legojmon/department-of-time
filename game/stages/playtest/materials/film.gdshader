shader_type canvas_item;
render_mode unshaded;

// The last step of the picture: a black and white negative printed on matte paper. Grain is
// strongest in the mid greys and nearly gone in clean white, corners fall off as a real lens
// does, and black is a very dark grey. Registered colour passes through untouched.

uniform sampler2D picture : hint_screen_texture, filter_nearest, repeat_disable;
uniform float grain : hint_range(0.0, 0.2) = 0.032;
uniform float falloff : hint_range(0.0, 1.0) = 0.42;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec3 colour = texture(picture, SCREEN_UV).rgb;
	vec2 pixel = floor(FRAGCOORD.xy);
	// 24 different frames of grain a second, as film has.
	float frame = mod(floor(TIME * 24.0), 97.0);
	float speck = hash12(pixel + frame * 17.3) + hash12(floor(pixel * 0.5) + frame * 5.1) - 1.0;
	float light = dot(colour, vec3(0.2126, 0.7152, 0.0722));
	float middle = 4.0 * light * (1.0 - light);
	colour *= 1.0 + speck * grain * (0.35 + 0.65 * middle);
	vec2 off = (SCREEN_UV - 0.5) * vec2(1.0, 0.72);
	float corner = dot(off, off) * 2.6;
	colour *= 1.0 - falloff * smoothstep(0.12, 1.0, corner);
	COLOR = vec4(colour * 0.985 + 0.008, 1.0);
}
