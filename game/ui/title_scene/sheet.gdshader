// The duty form under the cup on the bench. One corner is free and can lift.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://ui/title_scene/title_view.gdshaderinc"

uniform sampler2D panorama : filter_linear, repeat_enable;
uniform float exposure = 2.0;
uniform float lift = 0.0;
uniform float flutter = 0.0;
uniform float lamp = 0.0;

varying vec3 world;
varying vec3 facing;

float height_at(vec2 uv) {
	// Distance from the cup's corner towards the free one, 0..1.
	float along = clamp((uv.x * 0.45 + (1.0 - uv.y) * 0.75) - 0.22, 0.0, 1.0);
	float rest = 0.006 * along * along + 0.0015 * sin(uv.x * 9.0 + uv.y * 4.0) * along;
	float raised = lift * 0.115 * along * along;
	raised += flutter * 0.012 * along * sin(along * 7.0 - flutter * 9.0);
	return rest + max(raised, 0.0);
}

void vertex() {
	float h = height_at(UV);
	float e = 0.02;
	vec3 slope_x = vec3(0.21 * e, height_at(UV + vec2(e, 0.0)) - h, 0.0);
	vec3 slope_z = vec3(0.0, height_at(UV + vec2(0.0, e)) - h, 0.297 * e);
	vec3 n = normalize(cross(slope_z, slope_x));
	VERTEX.y += h;
	// Paper does not stretch: what rises draws in.
	VERTEX.z += h * 0.45;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(MODEL_NORMAL_MATRIX * n);
}

float ruled(float at, float where, float width) {
	return 1.0 - smoothstep(width * 0.5, width * 0.5 + 0.004, abs(at - where));
}

void fragment() {
	vec3 view = normalize(world - CAMERA_POSITION_WORLD);
	vec3 n = facing * -sign(dot(facing, view));
	// The same form as the menu's: a heading, a heavy rule, four lines and a column for seals.
	float ink = ruled(UV.y, 0.19, 0.008) * step(0.08, UV.x) * step(UV.x, 0.92);
	for (int i = 0; i < 5; i++) {
		ink = max(ink, 0.6 * ruled(UV.y, 0.27 + 0.13 * float(i), 0.003) * step(0.08, UV.x) * step(UV.x, 0.92));
	}
	ink = max(ink, 0.6 * ruled(UV.x, 0.74, 0.004) * step(0.19, UV.y) * step(UV.y, 0.79));
	ink = max(ink, step(0.08, UV.x) * step(UV.x, 0.38) * step(0.09, UV.y) * step(UV.y, 0.13) * 0.8);
	float tone = mix(0.62, 0.10, ink);
	float damp = view_noise(vec3(UV * 6.0, 2.0));
	tone *= 0.72 + 0.28 * smoothstep(0.35, 0.6, damp);
	vec3 sky = textureLod(panorama, panorama_uv(normalize(n + vec3(0.0, 0.15, 0.0))), 6.0).rgb;
	vec3 to_lamp = LAMP_AT - world;
	float lit = max(dot(n, normalize(to_lamp)), 0.0) * lamp_at(world) * lamp * 0.42;
	ALBEDO = (sky * 0.8 + vec3(0.075 + lit)) * tone * exposure;
}
