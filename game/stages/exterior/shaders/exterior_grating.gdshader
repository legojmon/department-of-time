// The open grating of the bridge deck. Looking straight down you see through it into the shaft;
// at a shallow angle the depth of the bars closes it. Far away, where the bars are smaller than
// a pixel, it becomes an even veil of the same openness.
shader_type spatial;
// Unshaded: the bars are near black, and a lit transparent surface over the whole lower half of
// the view cost over a millisecond. The sky light is a constant and the lamps are arithmetic.
render_mode blend_mix, cull_disabled, unshaded, depth_draw_never;

uniform float pitch = 0.034; // Spacing of the bearing bars, which run along z.
uniform float bar = 0.006;
uniform float cross_pitch = 0.1;
uniform float depth = 0.03;
uniform float grey = 0.035;
uniform float sky_light = 0.6;

#include "exterior_lamps.gdshaderinc"

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 ray = normalize(v_world - CAMERA_POSITION_WORLD);
	float steep = max(abs(ray.y), 0.02);
	float solid_x = clamp((bar + depth * abs(ray.x) / steep) / pitch, 0.0, 1.0);
	float solid_z = clamp((bar + depth * 0.35 * abs(ray.z) / steep) / cross_pitch, 0.0, 1.0);
	float cover = 1.0 - (1.0 - solid_x) * (1.0 - solid_z);
	float pattern = max(step(fract(v_world.x / pitch), solid_x), step(fract(v_world.z / cross_pitch), solid_z));
	float footprint = max(fwidth(v_world.x) / pitch, fwidth(v_world.z) / cross_pitch);
	ALBEDO = vec3(grey * (sky_light + lamp_light(v_world, vec3(0.0, 1.0, 0.0))));
	ALPHA = mix(pattern, cover, smoothstep(0.3, 0.9, footprint));
}
