// The rest of the rain, a point of light each: dim against the haze, bright inside the shaft.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://ui/title_scene/title_view.gdshaderinc"

uniform float exposure = 2.0;
uniform float fallen = 0.0;
uniform float smear = 0.0;
uniform float column = 6.2;
uniform float column_floor = -0.16;
uniform float ambient = 0.10;
uniform float shaft_gain = 2.6;
uniform float lamp = 0.0;

varying vec2 spot;
varying flat float glow;
varying flat float aspect;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	at.y = mod(at.y - column_floor - fallen, column) + column_floor;
	float radius = INSTANCE_CUSTOM.x;
	vec3 middle = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	float depth = max(-middle.z, 0.05);
	// Never narrower than a pixel; what is lost in size is taken from the brightness.
	float pixel = 2.0 * depth / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float drawn = max(radius * 1.35, pixel * 0.85);
	float kept = min(radius * 1.35 / drawn, 1.0);
	aspect = 1.0 + smear * 0.5 / drawn;
	glow = (ambient + shaft_gain * in_shaft(at) + lamp * 1.1 * lamp_at(at)) * INSTANCE_CUSTOM.y * kept * kept / sqrt(aspect);
	spot = VERTEX.xy * 2.0;
	middle.xy += VERTEX.xy * 2.0 * drawn * vec2(1.0, aspect);
	VERTEX = middle;
	POSITION = PROJECTION_MATRIX * vec4(middle, 1.0);
}

void fragment() {
	float r = length(spot);
	// A drop against the light: a bright heart in a thinner ring.
	float body = 1.0 - smoothstep(0.55, 1.0, r);
	float heart = exp(-r * r * 7.0);
	ALBEDO = vec3(0.97, 1.0, 1.02) * (body * 0.35 + heart) * glow * exposure;
}
