// The shadow under the sheet on the bench: tight while it lies, wide and pale as it lifts.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float lift = 0.0;

void fragment() {
	vec2 edge = min(UV, 1.0 - UV);
	float soft = 0.05 + 0.20 * lift;
	float cover = smoothstep(0.0, soft, edge.x) * smoothstep(0.0, soft, edge.y);
	ALBEDO = vec3(0.0);
	ALPHA = cover * (0.62 - 0.25 * lift);
}
