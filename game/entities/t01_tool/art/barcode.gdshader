// T-01 level strip: a row of barcode-thin bars that light up from one end as the side fills.
//
// UV.x runs along the strip (0 = the end the level grows from), UV.y across it. Bar widths come
// from a seeded hash, so each strip has its own fixed pattern. Lit bars are written in HDR
// (energy > 1) so the glow pass picks them up; unlit bars stay as a dim ghost of the pattern.
shader_type spatial;
render_mode unshaded, shadows_disabled, cull_back;

#include "viewmodel.gdshaderinc"

// Number of bar slots along the strip.
uniform float slots : hint_range(8.0, 96.0, 1.0) = 32.0;
// Brightness of a lit bar (HDR) and of an unlit one.
uniform float lit_energy : hint_range(0.0, 16.0) = 4.2;
uniform float unlit_energy : hint_range(0.0, 1.0) = 0.07;
// Scanlines across the strip and how deep they cut.
uniform float scanline_count : hint_range(0.0, 64.0, 1.0) = 14.0;
uniform float scanline_depth : hint_range(0.0, 1.0) = 0.22;
// Flicker of the lit bars at rest and extra flicker under load.
uniform float flicker : hint_range(0.0, 1.0) = 0.05;
uniform float load_flicker : hint_range(0.0, 1.0) = 0.22;

// Per strip, set by T01ArtRig.
instance uniform vec3 lit_color : source_color = vec3(0.404, 0.729, 1.0);
instance uniform float fill : hint_range(0.0, 1.0) = 0.5;
instance uniform float seed = 1.0;
instance uniform float load : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	POSITION = viewmodel_position(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX);
}

void fragment() {
	float along = UV.x * slots;
	float slot = floor(along);
	float in_slot = fract(along);
	// Each slot holds one bar: thin, medium or wide, with the rest of the slot left as a gap.
	float pick = hash(vec2(slot, seed));
	float width = pick < 0.45 ? 0.34 : (pick < 0.8 ? 0.58 : 0.86);
	float aa = fwidth(along) * 0.75;
	float bar = smoothstep(0.5 * (1.0 - width) - aa, 0.5 * (1.0 - width) + aa, in_slot)
			* (1.0 - smoothstep(0.5 * (1.0 + width) - aa, 0.5 * (1.0 + width) + aa, in_slot));
	// A few slots are empty: the pattern reads as a code, not as a comb.
	bar *= step(0.08, hash(vec2(slot + 17.0, seed)));

	// Whole bars switch on, one after another; the bar at the front edge fades in.
	float level = clamp(fill, 0.0, 1.0) * slots;
	float lit = clamp(level - slot, 0.0, 1.0);
	float front = 1.0 - smoothstep(0.0, 2.5, abs(level - slot - 0.5));

	float tick = floor(TIME * 24.0);
	float shimmer = hash(vec2(slot, tick + seed * 7.0)) - 0.5;
	float strength = flicker + load * load_flicker;
	float wobble = 1.0 + shimmer * 2.0 * strength + front * load * 0.35 * shimmer;
	float scan = 1.0 - scanline_depth * (0.5 + 0.5 * cos(UV.y * scanline_count * TAU));
	// A slow roll down the tube, like a refreshing display.
	float roll = 1.0 + 0.08 * sin((UV.x * 3.0 - TIME * 0.7) * TAU);
	// The strip sits in a recess: darker towards the long edges and the ends.
	float inset = smoothstep(0.0, 0.14, UV.y) * smoothstep(1.0, 0.86, UV.y)
			* smoothstep(0.0, 0.02, UV.x) * smoothstep(1.0, 0.98, UV.x);

	float energy = mix(unlit_energy, lit_energy * wobble * roll, lit);
	vec3 bars = lit_color * bar * energy * scan * inset;
	// Faint backlight bleed behind the lit part, so the gaps are not pure black.
	vec3 bleed = lit_color * 0.035 * lit * inset;
	ALBEDO = bars + bleed;
}
