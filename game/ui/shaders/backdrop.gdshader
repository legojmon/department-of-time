// Default title backdrop while no 3D lobby fills the background slot: a dark, cold grey
// room tone with one soft shaft of light from the upper right, motes of dust held still in
// it, a vignette and fine film grain. Monochrome, like the world.
shader_type canvas_item;

#include "res://ui/shaders/ui_noise.gdshaderinc"

uniform vec4 shadow_tone : source_color = vec4(0.035, 0.047, 0.055, 1.0);
uniform vec4 light_tone : source_color = vec4(0.30, 0.31, 0.31, 1.0);
uniform vec2 light_origin = vec2(0.86, -0.1);
uniform vec2 light_direction = vec2(-0.55, 1.0);
uniform float shaft_width = 0.16;
uniform float grain = 0.035;
uniform float time_s = 0.0;

void fragment() {
	vec2 uv = UV;
	float aspect = 16.0 / 9.0;
	vec2 p = vec2(uv.x * aspect, uv.y);
	vec2 origin = vec2(light_origin.x * aspect, light_origin.y);
	vec2 dir = normalize(light_direction);
	vec2 rel = p - origin;
	float along = dot(rel, dir);
	float across = abs(rel.x * dir.y - rel.y * dir.x);
	float width = shaft_width * (0.4 + along * 0.9);
	float shaft = (1.0 - smoothstep(0.0, width, across)) * smoothstep(0.0, 0.35, along);
	shaft *= 1.0 - smoothstep(0.6, 1.6, along);
	shaft *= 0.75 + 0.25 * ui_fbm(vec2(across * 9.0, along * 2.0) + vec2(3.0, 1.0));

	float floor_glow = smoothstep(0.55, 1.0, uv.y) * (1.0 - smoothstep(0.0, 0.9, abs(uv.x - 0.62)));
	vec3 col = mix(shadow_tone.rgb, light_tone.rgb, shaft * 0.55 + floor_glow * 0.12);

	vec2 cell = floor(p * 60.0);
	float mote = step(0.9965, ui_hash(cell + vec2(5.0, 11.0)));
	vec2 in_cell = fract(p * 60.0) - 0.5;
	mote *= 1.0 - smoothstep(0.05, 0.22, length(in_cell));
	col += vec3(0.5) * mote * shaft;

	float vignette = smoothstep(1.25, 0.35, length((uv - vec2(0.5)) * vec2(1.2, 1.0)));
	col *= mix(0.45, 1.0, vignette);
	float frame = floor(time_s * 24.0);
	col += (ui_hash(FRAGCOORD.xy + vec2(frame * 7.0, frame * 3.0)) - 0.5) * grain;
	COLOR = vec4(col, 1.0) * COLOR;
}
