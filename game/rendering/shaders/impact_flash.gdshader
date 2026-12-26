// Department of Time - the flash where a beam lands (rendering/vfx/impact_flash.gd): a hot
// core and an expanding ring, camera-facing, additive.
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

instance uniform vec4 flash_color : source_color = vec4(1.0);
instance uniform float flash_age = 1.0;     // 0 at the hit .. 1 at the end

uniform float energy : hint_range(0.0, 64.0) = 8.0;

void vertex() {
	// Billboard: keep the model's scale, face the camera.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float a = clamp(flash_age, 0.0, 1.0);
	float core = exp(-r * r * 30.0) * (1.0 - a) * (1.0 - a);
	float ring_r = mix(0.1, 0.95, sqrt(a));
	float ring = exp(-pow((r - ring_r) / 0.05, 2.0)) * (1.0 - a);
	vec3 hot = mix(flash_color.rgb, vec3(1.0), core);
	ALBEDO = hot * energy * (core * 2.0 + ring);
}
