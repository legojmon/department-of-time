// A part of the picture cut out on a card, so that it can move: the person in the raincoat and
// the hanging stop sign. The card takes its picture from where it stood when the plates were
// made and carries it along when it turns.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_prepass_alpha;

#include "res://ui/title_scene/title_view.gdshaderinc"

// Frames side by side: steps of a movement, then (with has_lamp) the lamp's light alone.
uniform sampler2D plate : filter_linear, repeat_disable;
// Part of the full plate a frame covers: left, top, width, height.
uniform vec4 plate_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform mat4 rest_pose;
uniform float frames = 1.0;
uniform bool has_lamp = false;
// Which step is shown; between two steps they are mixed.
uniform float step_shown = 0.0;
uniform float lamp = 0.0;
uniform float exposure = 2.0;
uniform float saturation = 1.0;

varying vec3 stood;

void vertex() {
	stood = (rest_pose * vec4(VERTEX, 1.0)).xyz;
}

vec4 frame_at(vec2 uv, float index) {
	return textureLod(plate, vec2((uv.x + index) / frames, uv.y), 0.0);
}

void fragment() {
	vec2 uv = (plate_uv(stood) - plate_rect.xy) / plate_rect.zw;
	vec2 inside = step(vec2(0.004), uv) * step(uv, vec2(0.996));
	uv = clamp(uv, vec2(0.004), vec2(0.996));
	float low = floor(step_shown);
	vec4 shown = frame_at(uv, low);
	float part = step_shown - low;
	if (part > 0.001) {
		shown = mix(shown, frame_at(uv, low + 1.0), part);
	}
	if (has_lamp && lamp > 0.001) {
		shown.rgb += max(frame_at(uv, frames - 1.0).rgb, vec3(0.0)) * lamp;
	}
	float grey = dot(shown.rgb, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = max(mix(vec3(grey), shown.rgb, saturation), vec3(0.0)) * exposure;
	ALPHA = clamp(shown.a, 0.0, 1.0) * inside.x * inside.y;
}
