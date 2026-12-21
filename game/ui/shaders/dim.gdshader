// Full-screen dimmer behind menus and the papers clipboard: blurs and darkens what is
// behind with ink and pulls its colour out, so paper in front of it reads first.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec4 ink : source_color = vec4(0.031, 0.09, 0.114, 1.0);
uniform float amount = 0.6;
uniform float blur_lod = 3.0;
uniform float desaturate = 0.7;

void fragment() {
	vec3 behind = textureLod(screen_tex, SCREEN_UV, blur_lod).rgb;
	float lum = dot(behind, vec3(0.299, 0.587, 0.114));
	behind = mix(behind, vec3(lum), desaturate);
	vec2 c = SCREEN_UV - vec2(0.5);
	float vignette = 1.0 - dot(c, c) * 0.9;
	vec3 col = mix(behind, ink.rgb, amount) * vignette;
	COLOR = vec4(col, 1.0) * COLOR;
}
