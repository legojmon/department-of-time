// Department of Time - the bolt of a TimeArc (C22): crackling electricity between the T-01 and
// a port. One additive, unshaded pass draws three layers across each ribbon: a white-hot core,
// a glow in the side's colour and a faint outer haze. The core is far above 1.0, so the
// environment's glow blooms it.
//
// The mesh comes from TimeArcRibbon: two vertices per bolt point, both at the point, in the
// bolt frame (x along the arc 0..1, yz sideways as a share of the length). The node's
// transform takes that frame to the world; this shader bows the arc, pushes each pair of
// vertices apart so the ribbon faces the camera, and animates flicker and transfer pulses.
// Everything that differs between two arcs is an instance uniform, so every arc in the game
// shares one material.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled,
		skip_vertex_transform;

group_uniforms shape;
/** Half the width in metres of a strand of width 1, out to the edge of its haze. */
uniform float half_width_m : hint_range(0.005, 0.5) = 0.085;
/** Radius of the white core as a share of the half width. */
uniform float core_radius : hint_range(0.01, 1.0) = 0.085;
/** Falloff radius of the coloured glow as a share of the half width. */
uniform float glow_radius : hint_range(0.05, 1.0) = 0.36;
/** A strand never gets thinner on screen than this half width in pixels; it dims instead. */
uniform float min_half_width_px : hint_range(0.0, 16.0) = 5.0;
/** Metres the ribbon is pulled towards the camera, so the port's surface does not cut it. */
uniform float depth_bias_m : hint_range(0.0, 0.2) = 0.025;

group_uniforms energy;
/** HDR emission of the core. */
uniform float core_energy : hint_range(0.0, 64.0) = 14.0;
/** HDR emission of the coloured glow. */
uniform float glow_energy : hint_range(0.0, 16.0) = 2.6;
/** HDR emission of the outer haze. */
uniform float haze_energy : hint_range(0.0, 4.0) = 0.22;
/** How far the core leaves the side's colour for white (1 = pure white). */
uniform float core_whiteness : hint_range(0.0, 1.0) = 0.82;

group_uniforms motion;
/** How deep branches, twigs and grips dip in brightness from one flicker tick to the next. */
uniform float flicker_depth : hint_range(0.0, 1.0) = 0.75;
/** Transfer pulses on the arc at one time. */
uniform float pulse_count : hint_range(0.5, 8.0) = 2.5;
/** Sharpness of a pulse: higher is shorter. */
uniform float pulse_sharpness : hint_range(1.0, 16.0) = 5.0;
/** Brightness a pulse adds at full charge. */
uniform float pulse_gain : hint_range(0.0, 8.0) = 2.2;
/** Width a pulse adds at full charge, as a share of the strand's width. */
uniform float pulse_bulge : hint_range(0.0, 2.0) = 0.7;
group_uniforms;

// Colour of the side (rgb) and overall brightness (a).
instance uniform vec4 arc_color : source_color = vec4(0.404, 0.729, 1.0, 1.0);
// xy: sideways bow at the middle of the arc as a share of its length. z: width scale.
// w: charge, 0 held .. 1 full transfer.
instance uniform vec4 arc_shape = vec4(0.0, 0.0, 1.0, 0.0);
// x: pulse phase (rising = pulses run from the muzzle to the port). y: flicker tick.
instance uniform vec4 arc_anim = vec4(0.0, 0.0, 0.0, 0.0);

// x: signed distance from the centre line, y: half width. Their ratio stays correct where a
// strand tapers; a plain -1..1 coordinate would skew across the two triangles of a quad.
varying vec2 v_across;
// Brightness of this vertex: strand intensity, flicker, pulse and the thin-line correction.
varying float v_gain;
// 0 on main strands, 1 on everything else.
varying float v_side_strand;

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	float side = (VERTEX_ID & 1) == 0 ? -1.0 : 1.0;
	vec3 point = VERTEX;
	vec3 tangent = CUSTOM0.xyz;
	float s = clamp(point.x, 0.0, 1.0);
	// The bow: a parabola over the arc, 0 at the muzzle and at the port.
	point.yz += arc_shape.xy * (4.0 * s * (1.0 - s));
	tangent.yz += arc_shape.xy * ((4.0 - 8.0 * s) * tangent.x);

	float intensity = COLOR.r;
	float random = COLOR.g;
	float kind = COLOR.b * 3.0;
	v_side_strand = step(0.5, kind);

	// Flicker: side strands jump in brightness every tick, the main strand only shimmers.
	float tick = floor(arc_anim.y);
	float jump = hash21(vec2(random * 157.0 + 3.0, tick));
	float depth = mix(0.12, flicker_depth, v_side_strand);
	float flicker = 1.0 - depth * jump * jump;

	// Transfer pulses run along s; side strands take the pulse of the place they fork from.
	float wave = fract(point.x * pulse_count - arc_anim.x);
	// Squared by hand: pow() of a negative base is undefined in GLSL and gives NaN on some
	// drivers, which the glow then spreads as black blocks.
	float pulse_offset = (wave - 0.5) * pulse_sharpness;
	float pulse = exp(-pulse_offset * pulse_offset) * arc_shape.w;

	vec3 view_point = (MODELVIEW_MATRIX * vec4(point, 1.0)).xyz;
	vec3 view_tangent = normalize(mat3(MODELVIEW_MATRIX) * tangent);
	float distance_to_eye = length(view_point);
	view_point *= 1.0 - depth_bias_m / max(distance_to_eye, depth_bias_m * 2.0);
	vec3 across = cross(view_tangent, normalize(-view_point));
	float across_length = length(across);
	across = across_length > 1e-4 ? across / across_length : vec3(1.0, 0.0, 0.0);

	float half_width = CUSTOM0.w * half_width_m * arc_shape.z * (1.0 + pulse_bulge * pulse);
	// Keep thin and distant strands at least a few pixels wide and dim them by the same
	// factor: the light they give stays the same and they do not sparkle.
	float metres_per_pixel = -view_point.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float drawn = half_width > 0.0 ? max(half_width, metres_per_pixel * min_half_width_px) : 0.0;
	float thin = drawn > 0.0 ? half_width / drawn : 0.0;

	VERTEX = view_point + across * (side * drawn);
	v_across = vec2(side * drawn, drawn);
	v_gain = intensity * flicker * thin * (1.0 + pulse_gain * pulse) * arc_color.a;
}

void fragment() {
	float u = min(abs(v_across.x) / max(v_across.y, 1e-6), 1.0);
	float edge = 1.0 - u;
	float core = 1.0 - smoothstep(core_radius * 0.4, core_radius, u);
	float glow = exp(-(u * u) / (glow_radius * glow_radius)) * edge;
	float haze = edge * edge;
	// Side strands are cooler: less white core, mostly the side's colour.
	float core_gain = mix(1.0, 0.55, v_side_strand);
	vec3 hot = mix(arc_color.rgb, vec3(1.0), core_whiteness);
	vec3 light = hot * (core * core_energy * core_gain)
			+ arc_color.rgb * (glow * glow_energy + haze * haze_energy);
	ALBEDO = light * v_gain;
}
