// Rings standing still on the water. Only the light they add to the wet ground is drawn.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://ui/title_scene/title_view.gdshaderinc"

uniform sampler2D panorama : filter_linear, repeat_enable;
uniform float exposure = 2.0;
uniform float ran = 0.0;
uniform float strength = 1.0;

varying vec3 world;
varying vec2 disc;
varying flat float age;

void vertex() {
	disc = VERTEX.xz * 2.0;
	age = fract(INSTANCE_CUSTOM.x + ran * 1.9);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = length(disc);
	float front = 0.12 + 0.86 * age;
	float train = (r - front) * 15.0;
	float envelope = exp(-train * train * 0.10) * (1.0 - smoothstep(0.9, 1.0, r));
	float slope = cos(train * 1.9) * envelope * 0.30 * (1.0 - age * 0.75);
	vec2 away = disc / max(r, 0.001);
	vec3 n = normalize(vec3(away.x * slope, 1.0, away.y * slope));
	vec3 view = normalize(world - CAMERA_POSITION_WORLD);
	vec3 calm = reflect(view, vec3(0.0, 1.0, 0.0));
	vec3 bent = reflect(view, n);
	bent.y = abs(bent.y);
	float fresnel = 0.02 + 0.98 * pow(1.0 - clamp(dot(-view, n), 0.0, 1.0), 5.0);
	float rest = 0.02 + 0.98 * pow(1.0 - clamp(-view.y, 0.0, 1.0), 5.0);
	vec3 gain = textureLod(panorama, panorama_uv(bent), 1.5).rgb * fresnel;
	gain -= textureLod(panorama, panorama_uv(calm), 1.5).rgb * rest;
	float spark = pow(max(dot(bent, LIGHT_TOWARDS), 0.0), 40.0) * in_shaft(world) * 1.6;
	ALBEDO = (max(gain, vec3(0.0)) + vec3(spark)) * exposure * strength;
}
