// The person in the raincoat, cut out on a card that stands where they stand. The only thing
// in the scene that keeps its colour.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_prepass_alpha;

#include "res://ui/title_scene/title_view.gdshaderinc"

uniform sampler2D plate : filter_linear, repeat_disable;
// Part of the full plate this cut-out covers: left, top, width, height.
uniform vec4 plate_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float exposure = 2.0;
uniform float saturation = 1.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = (plate_uv(world) - plate_rect.xy) / plate_rect.zw;
	vec4 person = textureLod(plate, uv, 0.0);
	vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	float grey = dot(person.rgb, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = max(mix(vec3(grey), person.rgb, saturation), vec3(0.0)) * exposure;
	ALPHA = clamp(person.a, 0.0, 1.0) * inside.x * inside.y;
}
