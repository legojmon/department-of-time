// Department of Time - planar mirror surface (rendering/mirrors/planar_mirror.gd).
//
// Shows the reflection a PlanarMirror renders into its SubViewport. The texture holds linear
// HDR colour (use_hdr_2d, linear tonemap in the mirror camera), so the main view tonemaps it
// exactly once. Fog is skipped here because the mirror camera already fogged the full optical
// path (eye to mirror to object).
//   use_screen_uv = true  (oblique technique): the texture covers screen_rect of the screen.
//   use_screen_uv = false (frustum technique): the texture covers the mirror quad.
// Either way the reflected camera's X is negated, so U is flipped back here.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled, depth_draw_opaque;

#include "res://rendering/shaders/chroma.gdshaderinc"

uniform sampler2D mirror_tex : filter_linear, repeat_disable;
uniform bool use_screen_uv = true;
uniform vec4 screen_rect = vec4(0.0, 0.0, 1.0, 1.0);   // u0, v0, u1, v1 in screen UV
uniform vec3 tint : source_color = vec3(0.93, 0.93, 0.92);   // silvered glass loses ~7 %
uniform float exposure = 1.0;
// Breath and dust on the glass: a faint lift that scatters light, strongest at the edges.
uniform float smudge : hint_range(0.0, 0.2) = 0.025;
uniform float smudge_scale : hint_range(0.5, 64.0) = 9.0;

void fragment() {
	vec2 uv;
	if (use_screen_uv) {
		vec2 r = (SCREEN_UV - screen_rect.xy) / max(screen_rect.zw - screen_rect.xy, vec2(0.00001));
		uv = vec2(1.0 - r.x, r.y);
	} else {
		uv = vec2(1.0 - UV.x, UV.y);
	}
	vec3 reflection = texture(mirror_tex, clamp(uv, vec2(0.0), vec2(1.0))).rgb * tint * exposure;
	vec2 edge = abs(UV - 0.5) * 2.0;
	float rim = smoothstep(0.75, 1.0, max(edge.x, edge.y));
	float dirt = dot_noise2(vec3(UV * smudge_scale, 0.0)) * (0.6 + 0.4 * rim);
	vec3 grey_light = vec3(dot_luma(reflection)) * world_tint;
	ALBEDO = mix(reflection, grey_light * 0.6 + 0.012, smudge * dirt);
}
