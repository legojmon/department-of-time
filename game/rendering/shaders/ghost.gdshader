// Department of Time - the afterimage: a translucent preview of an object at the age it
// would have after a transfer (rendering/vfx/time_afterimage.gd).
//
// Copies the surface parameters of the object's own material (albedo texture, tint, UV and
// triplanar mapping) so the ghost reads as the same object, shown at the target chroma, with
// a rim in the side's colour (orange future, blue past) and slow scan lines. Inflated by a
// few millimetres so it never fights the real object for depth.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded, shadows_disabled;

#include "res://rendering/shaders/chroma.gdshaderinc"

uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform bool triplanar = false;
uniform float triplanar_tile = 1.0;
uniform float triplanar_sharpness = 6.0;
uniform float inflate : hint_range(0.0, 0.02) = 0.003;
uniform float body_alpha : hint_range(0.0, 1.0) = 0.22;
uniform float rim_power : hint_range(0.5, 8.0) = 2.5;
uniform float rim_energy : hint_range(0.0, 16.0) = 1.8;
uniform float rim_alpha : hint_range(0.0, 1.0) = 0.4;
uniform float scan_density : hint_range(1.0, 200.0) = 60.0;   // lines per metre

instance uniform float chroma : hint_range(0.0, 1.5) = 1.0;
instance uniform vec4 ghost_color : source_color = vec4(1.0, 0.651, 0.349, 1.0);
instance uniform float ghost_fade = 1.0;

varying vec3 v_obj_pos;
varying vec3 v_obj_normal;
varying float v_height;

void vertex() {
	VERTEX += NORMAL * inflate;
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_obj_pos = VERTEX * scale;
	v_obj_normal = NORMAL;
	v_height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 base;
	if (triplanar) {
		vec3 w = dot_triplanar_weights(normalize(v_obj_normal), triplanar_sharpness);
		vec3 tp = dot_triplanar_position(v_obj_pos, triplanar_tile);
		vec4 texel = vec4(0.0);
		DOT_TRIPLANAR(texel, albedo_tex, tp, w)
		base = texel.rgb;
	} else {
		base = texture(albedo_tex, UV * uv_scale + uv_offset).rgb;
	}
	base = dot_chroma_albedo(base * albedo_tint.rgb, max(chroma, world_chroma));
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, rim_power);
	float wave = sin((v_height - TIME * 0.12) * scan_density * 6.2831);
	float scan = 0.75 + 0.25 * wave;
	// The rim carries the scan lines too: a flat face seen at a grazing angle is all rim, and
	// without the lines it would be one solid slab of the side's colour.
	float rim_lines = 0.675 + 0.325 * wave;
	ALBEDO = base * 0.6 + ghost_color.rgb * rim * rim_energy * rim_lines;
	ALPHA = clamp((body_alpha * scan + rim * rim_alpha * rim_lines) * ghost_fade, 0.0, 1.0);
}
