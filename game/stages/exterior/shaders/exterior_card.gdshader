// Additive light card: shafts of light and fog sheets without volumetrics.
// UV.x runs across the shaft, UV.y along it (0 = source end).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D streak_noise : repeat_enable, filter_linear_mipmap;
uniform vec3 color : source_color = vec3(1.0);
uniform float energy = 0.2;
uniform float streak_scale = 3.0;
uniform float streak_contrast = 0.8;
uniform float edge_softness = 0.35;
uniform float length_fade_in = 0.1;
uniform float length_fade_out = 0.35;
uniform float near_fade = 6.0; // Metres over which a card fades as the camera reaches it.
uniform float soft_depth = 3.0; // Unused: reading the depth buffer cost a copy of it every frame.
uniform float facing_power = 1.5;
uniform float seed = 0.0;
// Direction to the light (world). Set, the card shows only when looked at against the light.
uniform vec3 toward = vec3(0.0);
uniform float drift = 0.0; // Scroll speed of the streaks (shaft dust); 0 in the frozen world.

void fragment() {
	float across = 1.0 - smoothstep(1.0 - edge_softness, 1.0, abs(UV.x * 2.0 - 1.0));
	float along = smoothstep(0.0, length_fade_in, UV.y) * (1.0 - smoothstep(1.0 - length_fade_out, 1.0, UV.y));
	float streaks = texture(streak_noise, vec2(UV.x * streak_scale + seed + COLOR.r * 7.0, UV.y * 0.15 + (seed + COLOR.r) * 0.37 + TIME * drift)).r;
	streaks = mix(1.0, smoothstep(0.25, 0.75, streaks) * 1.6, streak_contrast);
	float facing = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), facing_power);
	float soft = 1.0;
	float near = clamp(-VERTEX.z / near_fade, 0.0, 1.0);
	float against = 1.0;
	if (dot(toward, toward) > 0.0) {
		vec3 view_world = (INV_VIEW_MATRIX * vec4(-normalize(VIEW), 0.0)).xyz;
		against = smoothstep(-0.1, 0.75, dot(view_world, normalize(toward)));
	}
	ALBEDO = color * energy * across * along * streaks * facing * soft * near * against;
}
