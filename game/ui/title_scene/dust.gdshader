// Motes near the lens, far out of focus. Apart from the camera they are all that moves.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

uniform float exposure = 2.0;
uniform float strength = 0.012;

varying vec2 disc;
varying flat float glow;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float seed = INSTANCE_CUSTOM.y;
	float t = TIME * (0.045 + 0.04 * seed);
	at += vec3(sin(t + seed * 40.0), sin(t * 0.73 + seed * 71.0), sin(t * 0.51 + seed * 13.0)) * 0.055;
	glow = 0.55 + 0.45 * sin(TIME * 0.21 + seed * 60.0);
	disc = VERTEX.xy * 2.0;
	vec3 middle = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	middle.xy += disc * INSTANCE_CUSTOM.x;
	VERTEX = middle;
	POSITION = PROJECTION_MATRIX * vec4(middle, 1.0);
}

void fragment() {
	float r = length(disc);
	float plateau = 1.0 - smoothstep(0.62, 1.0, r);
	float rim = smoothstep(0.45, 0.8, r) * plateau;
	ALBEDO = vec3((plateau + rim * 0.5) * glow * strength * exposure);
}
