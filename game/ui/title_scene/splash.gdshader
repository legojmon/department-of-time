// Water thrown up by a drop, caught mid-air: thin glass bent by its own shape.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://ui/title_scene/title_view.gdshaderinc"

uniform sampler2D panorama : filter_linear, repeat_enable;
uniform float exposure = 2.0;
// Seconds since time started.
uniform float ran = 0.0;

varying vec3 world;
varying vec3 facing;
varying flat float lit;
varying flat float left;

void vertex() {
	float life = clamp(ran * 5.0 + INSTANCE_CUSTOM.x * step(0.0001, ran), 0.0, 1.0);
	left = 1.0 - life;
	VERTEX.xz *= 1.0 + life * 0.8;
	VERTEX.y *= 1.0 - life * life;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	lit = in_shaft(MODEL_MATRIX[3].xyz);
}

void fragment() {
	vec3 view = normalize(world - CAMERA_POSITION_WORLD);
	vec3 n = normalize(facing);
	n *= -sign(dot(n, view));
	float graze = 1.0 - abs(dot(n, view));
	float fresnel = 0.03 + 0.97 * pow(graze, 4.0);
	vec3 through = normalize(view - n * 0.55);
	vec3 bounced = reflect(view, n);
	vec3 light = textureLod(panorama, panorama_uv(through), 1.0).rgb * 0.75;
	light = mix(light, textureLod(panorama, panorama_uv(bounced), 1.0).rgb, fresnel);
	float spark = pow(max(dot(bounced, LIGHT_TOWARDS), 0.0), 60.0) * 3.0;
	spark += pow(max(dot(through, LIGHT_TOWARDS), 0.0), 16.0) * 1.2;
	light += vec3(spark + 0.22) * lit;
	ALBEDO = light * exposure;
	ALPHA = clamp(0.16 + fresnel * 0.8 + spark * 0.4 * lit, 0.0, 0.95) * left;
}
