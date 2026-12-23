// Shows a rendered plate on the real shapes it was rendered from, so the picture shifts with
// depth when the camera drifts.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://ui/title_scene/title_view.gdshaderinc"

uniform sampler2D plate : filter_linear, repeat_disable;
uniform sampler2D lamp_plate : filter_linear, repeat_disable;
uniform float exposure = 2.0;
// 0..1: how far the shelter's lamp is lit. Its light was rendered apart and is added.
uniform float lamp = 0.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = plate_uv(world);
	vec3 light = textureLod(plate, uv, 0.0).rgb;
	if (lamp > 0.001) {
		light += textureLod(lamp_plate, uv, 0.0).rgb * lamp;
	}
	ALBEDO = light * exposure;
}
