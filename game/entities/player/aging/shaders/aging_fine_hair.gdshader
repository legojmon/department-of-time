// Department of Time - the protagonist's brows and lashes: thin alpha-blended cards that lie
// on the skin, so their soft edges never look cut out. They grey and get sparse like the
// scalp hair, hair by hair, and never shrink to a line. See aging_hair.gdshaderinc.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://entities/player/aging/shaders/aging_hair.gdshaderinc"

uniform float opacity : hint_range(0.0, 1.0) = 1.0;
// Texture u beyond which the card is faded out, and the width of the fade: clips a tail that
// would otherwise run on towards the temple. 0..1 keeps the whole card.
uniform vec2 clip_u = vec2(0.0, 1.0);
uniform float clip_fade : hint_range(0.001, 0.5) = 0.05;
// The photograph is magnified by `fullness` across the hairs (texture v), around the v of the
// row of hairs the card shows: `row_centres` are the rows above and below `row_split`. A
// brow that is a thin line on its card becomes a full one.
uniform float fullness : hint_range(1.0, 3.0) = 1.0;
uniform float row_split : hint_range(0.0, 1.0) = 0.5;
uniform vec2 row_centres = vec2(0.25, 0.75);

// Distance in metres the card is drawn nearer to the camera than it lies, so the skin under
// it never covers it when the face changes shape.
uniform float depth_offset : hint_range(0.0, 0.02) = 0.004;

void vertex() {
	v_rank = use_rank ? COLOR.r : 1.0;
	vec4 view_position = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view_position.xyz *= 1.0 - depth_offset / max(length(view_position.xyz), 0.001);
	POSITION = PROJECTION_MATRIX * view_position;
}

void fragment() {
	float turned;
	float centre = UV.y < row_split ? row_centres.x : row_centres.y;
	vec2 uv = vec2(UV.x, centre + (UV.y - centre) / fullness);
	// Stay within the card's own row of the photograph.
	float own_row = step(0.0, (uv.y - row_split) * (UV.y - row_split));
	vec4 hair = aging_hair(uv, turned);
	hair.a *= own_row;
	float inside = smoothstep(clip_u.x - clip_fade, clip_u.x, UV.x)
			* (1.0 - smoothstep(clip_u.y, clip_u.y + clip_fade, UV.x));
	ALBEDO = hair.rgb;
	ALPHA = hair.a * opacity * inside;
	ROUGHNESS = mix(roughness, roughness_grey, turned);
	SPECULAR = specular_level;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
