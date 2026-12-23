// Shows a rendered plate on the real shapes it was rendered from, so the picture shifts with
// depth when the camera drifts.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://ui/title_scene/title_view.gdshaderinc"

uniform sampler2D plate : filter_linear, repeat_disable;
uniform float exposure = 2.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = textureLod(plate, plate_uv(world), 0.0).rgb * exposure;
}
