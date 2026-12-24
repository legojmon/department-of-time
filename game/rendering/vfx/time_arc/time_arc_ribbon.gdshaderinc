// Department of Time - the bolt of a TimeArc (C22): crackling electricity between the T-01 and
// a port. One additive, unshaded pass draws three layers across each ribbon: a hair-thin
// white-hot core, a glow in the side's colour and a faint outer haze. Core and glow are above
// 1.0, so the environment's glow blooms them; the glow carries most of the energy, so the
// bloom is the side's colour and not white.
//
// This file is included by time_arc_ribbon.gdshader (the bolt) and by
// time_arc_ribbon_mirror.gdshader (its reflection on the floor, which defines
// TIME_ARC_MIRROR). Each of the two declares shader_type and render_mode.
//
// The mesh comes from TimeArcRibbon: two vertices per bolt point, both at the point, in the
// bolt frame (x along the arc 0..1, yz sideways as a share of the length). The node's
// transform takes that frame to the world. This shader rolls the pooled bolt around the axis,
// bows it, fits it to the arc's length and to the perspective, pushes each pair of vertices
// apart so the ribbon faces the camera, and animates flicker and transfer pulses. Everything
// that differs between two arcs is an instance uniform, so every arc shares one material.
group_uniforms shape;
/** Half the width in metres of a strand of width 1, out to the edge of its haze. */
uniform float half_width_m : hint_range(0.005, 0.5) = 0.07;
/** Radius of the white core as a share of the half width. */
uniform float core_radius : hint_range(0.01, 1.0) = 0.055;
/** Falloff radius of the coloured glow as a share of the half width. */
uniform float glow_radius : hint_range(0.05, 1.0) = 0.36;
/** Width the halo (glow and haze) gains at full transfer, as a share of the held width. */
uniform float halo_swell : hint_range(0.0, 2.0) = 0.35;
/** Width the core gains at full transfer. Small on purpose: a transfer is a brighter halo
 * around the same thin line, never a tube. */
uniform float core_swell : hint_range(0.0, 1.0) = 0.2;
/** Widest half width on screen in pixels of a 1080-line image, so a bolt next to the camera
 * stays a line. */
uniform float max_half_width_px : hint_range(4.0, 256.0) = 26.0;
/** Narrowest half width on screen in pixels; thinner strands dim instead of aliasing. */
uniform float min_half_width_px : hint_range(0.0, 16.0) = 3.0;
/** Metres the ribbon is pulled towards the camera, so the port's surface does not cut it. */
uniform float depth_bias_m : hint_range(0.0, 0.2) = 0.03;
/** How far the bolt is laid out evenly on the screen instead of evenly in the world
 * (0 = world, 1 = screen). Keeps a bolt jagged along its whole seen length in first person. */
uniform float perspective_fit : hint_range(0.0, 1.0) = 1.0;
/** The muzzle counts as at least this far from the eye for the perspective fit, in metres. */
uniform float near_fit_m : hint_range(0.05, 2.0) = 0.3;
/** Sideways offsets that point at the eye are scaled by this, since a kink towards the camera
 * cannot be seen: the bolt is flattened into the plane the eye sees it in, where it zigzags. */
uniform float depth_flatten : hint_range(0.0, 1.0) = 0.35;

group_uniforms energy;
/** HDR emission of the core. */
uniform float core_energy : hint_range(0.0, 64.0) = 3.3;
/** HDR emission of the coloured glow. */
uniform float glow_energy : hint_range(0.0, 16.0) = 2.0;
/** HDR emission of the outer haze. */
uniform float haze_energy : hint_range(0.0, 4.0) = 0.16;
/** How far the core leaves the side's colour for white (1 = pure white). */
uniform float core_whiteness : hint_range(0.0, 1.0) = 0.5;
/** Saturation of the side's colour in the glow and the haze (1 = as given). Above 1 the halo
 * stays vivid under a tonemapper that bleaches bright colours; the hue does not move. */
uniform float halo_saturation : hint_range(1.0, 3.0) = 2.5;
/** Emission of the halo (glow and haze) of one fragment is rolled off towards this value, so
 * stacked strands stay inside what the tonemapper shows in colour. */
uniform float emission_limit : hint_range(1.0, 64.0) = 1.7;
/** The same for the core, which is allowed to burn out to white: it is a few pixels wide. */
uniform float core_limit : hint_range(1.0, 64.0) = 6.0;
/** Core of branches, twigs and grips as a share of the main strand's. */
uniform float side_core : hint_range(0.0, 1.0) = 0.32;

group_uniforms motion;
/** How deep branches, twigs and grips dip in brightness from one flicker tick to the next. */
uniform float flicker_depth : hint_range(0.0, 1.0) = 0.8;
/** Transfer pulses on the arc at one time. */
uniform float pulse_count : hint_range(0.5, 8.0) = 2.5;
/** Length of a pulse's soft leading edge, as a share of the arc. */
uniform float pulse_lead : hint_range(0.002, 0.2) = 0.028;
/** Length of a pulse's trailing tail, as a share of the arc: the tail tells the direction
 * even in a still. */
uniform float pulse_tail : hint_range(0.01, 0.4) = 0.075;
/** Brightness a pulse adds to the halo at full charge. */
uniform float pulse_gain : hint_range(0.0, 8.0) = 2.2;
/** Width a pulse adds to the halo at full charge, as a share of the strand's width. */
uniform float pulse_bulge : hint_range(0.0, 2.0) = 0.35;
/** How far the bolt dims between two pulses at full charge, for contrast. */
uniform float pulse_dim : hint_range(0.0, 1.0) = 0.55;
group_uniforms;

#ifdef TIME_ARC_MIRROR
group_uniforms mirror;
/** Brightness of the reflection as a share of the bolt, at mirror strength 1. */
uniform float mirror_energy : hint_range(0.0, 2.0) = 1.0;
/** The reflection is this much wider than the bolt: a floor is never a clean mirror. */
uniform float mirror_blur : hint_range(1.0, 4.0) = 2.6;
/** Share of the core that shows in the reflection. */
uniform float mirror_core : hint_range(0.0, 1.0) = 0.15;
/** Metres the reflection is pulled towards the camera, so the floor does not cut it. */
uniform float mirror_bias_m : hint_range(0.0, 0.3) = 0.07;
group_uniforms;
#endif

// Colour of the side (rgb) and overall brightness (a).
instance uniform vec4 arc_color : source_color = vec4(0.404, 0.729, 1.0, 1.0);
// xy: sideways bow at the middle of the arc as a share of its length. z: width scale.
// w: charge, 0 held .. 1 full transfer.
instance uniform vec4 arc_shape = vec4(0.0, 0.0, 1.0, 0.0);
// x: pulse phase (rising = pulses run from the muzzle to the port, falling = from the port to
// the muzzle). y: flicker tick. z: roll of the bolt around the arc's axis in radians.
// w: direction of the pulses, +1 or -1 (the sign of the change of x).
instance uniform vec4 arc_anim = vec4(0.0, 0.0, 0.0, 0.0);
// x: factor for sideways offsets (below 1 on long arcs). y: factor for the length of grips.
// z: height of the floor in the world, metres. w: strength of the reflection on it, 0..1
// (both used by the mirror only).
instance uniform vec4 arc_fit = vec4(1.0, 1.0, 0.0, 0.0);

// x: signed distance from the centre line in pixels. y: half width as drawn, in pixels.
// z: half width the strand's halo really has, in pixels (smaller than y for very thin strands).
// w: radius of the core in pixels.
varying vec4 v_px;
// Brightness of this vertex: strand intensity, flicker and the dimming between pulses.
varying float v_gain;
// Where this vertex is along the arc in the direction the pulses run, 0..1.
varying float v_run;
// 0 on main strands, 1 on everything else.
varying float v_side_strand;
#ifdef TIME_ARC_MIRROR
// Where on the floor this vertex lies, in the world (x and z), for the streaks.
varying vec2 v_floor;
#endif

// Strength 0..1 of the transfer pulses at [run] along the arc: short bright beads, each with
// a soft edge of length [lead] ahead of it and a longer tail behind it.
float pulse_at(float run, float lead) {
	float behind = fract(abs(arc_anim.x) - run * pulse_count) / pulse_count;
	float ahead = 1.0 / pulse_count - behind;
	return min((exp(-behind / pulse_tail) + exp(-ahead / lead)) * arc_shape.w, 1.0);
}

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	float side = (VERTEX_ID & 1) == 0 ? -1.0 : 1.0;
	vec3 point = VERTEX;
	vec3 tangent = CUSTOM0.xyz;
	float intensity = COLOR.r;
	float random = COLOR.g;
	float kind = COLOR.b * 3.0;
	v_side_strand = step(0.5, kind);
	float grip = step(2.5, kind);

	// Roll around the axis.
	float roll_cos = cos(arc_anim.z);
	float roll_sin = sin(arc_anim.z);
	mat2 roll = mat2(vec2(roll_cos, roll_sin), vec2(-roll_sin, roll_cos));
	point.yz = roll * point.yz;
	tangent.yz = roll * tangent.yz;

	// Flatten the bolt into the plane the eye sees it in: of the two sideways axes, shrink
	// what lies along the line from the eye to the middle of the arc.
	vec3 eye_line = (MODELVIEW_MATRIX * vec4(0.5, 0.0, 0.0, 1.0)).xyz * mat3(MODELVIEW_MATRIX);
	float eye_side = length(eye_line.yz);
	if (eye_side > 1e-5) {
		vec2 towards = eye_line.yz / eye_side;
		float squash = depth_flatten - 1.0;
		point.yz += towards * (dot(point.yz, towards) * squash);
		tangent.yz += towards * (dot(tangent.yz, towards) * squash);
	}

	// The bow: a parabola over the arc, 0 at the muzzle and at the port.
	float u = clamp(point.x, 0.0, 1.0);
	point.yz += arc_shape.xy * (4.0 * u * (1.0 - u) * (1.0 - grip));
	tangent.yz += arc_shape.xy * ((4.0 - 8.0 * u) * tangent.x * (1.0 - grip));

	// Fit the pooled bolt to this arc. An arc that runs away from a first-person camera is
	// foreshortened: laid out evenly in the world, most of the bolt would crumple into a knot
	// at the far port while the stretch next to the muzzle stayed a straight line. So the bolt
	// is laid out evenly on the screen instead: u becomes the place along the arc that is
	// seen u of the way from the muzzle to the port, and sideways offsets grow with the
	// distance from the eye. Seen from the side this changes nothing.
	vec3 view_from = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 view_to = (MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 1.0)).xyz;
	float arc_length = max(length(view_to - view_from), 1e-4);
	float z_from = max(-view_from.z, near_fit_m);
	float z_to = max(-view_to.z, near_fit_m);
	float weight = mix(z_to, z_from, u);
	float along = mix(u, u * z_from / weight, perspective_fit);
	float along_slope = mix(1.0, z_from * z_to / (weight * weight), perspective_fit);
	// Length of the arc as the eye sees it, as a tangent; never less than a third of what it
	// would be side on, so an arc seen end on keeps some shape.
	float seen = max(length(view_to.xy / z_to - view_from.xy / z_from), 0.3 * arc_length / z_to);
	float even_wide = seen * mix(z_from, z_to, along) / arc_length;
	float wide = mix(arc_fit.x, min(even_wide, arc_fit.x), perspective_fit);
	float wide_slope = even_wide < arc_fit.x
			? perspective_fit * seen * (z_to - z_from) * along_slope / arc_length : 0.0;
	// A point behind the muzzle (a fork that leans back) keeps the scale the layout has at
	// the muzzle; unscaled, it would shoot off towards a first-person camera as a long line.
	float behind_muzzle = min(point.x, 0.0) * along_slope;
	vec3 strand_point = vec3(along + behind_muzzle + max(point.x - u, 0.0), point.yz * wide);
	vec3 strand_tangent = vec3(
			tangent.x * along_slope, tangent.yz * wide + point.yz * (wide_slope * tangent.x));
	// Grips keep their length in metres: they scale around their root (the muzzle or the
	// port), which also leaves their direction alone.
	vec3 root = vec3(step(0.5, point.x), 0.0, 0.0);
	point = mix(strand_point, root + (point - root) * arc_fit.y, grip);
	tangent = mix(strand_tangent, tangent, grip);

	// Flicker: side strands jump in brightness every tick, the main strand only shimmers.
	float tick = floor(arc_anim.y);
	float jump = hash21(vec2(random * 157.0 + 3.0, tick));
	float flicker = 1.0 - mix(0.15, flicker_depth, v_side_strand) * jump * jump;

	// Transfer pulses run along the arc as it is seen; a side strand pulses where it is. The
	// brightness of a pulse is worked out per pixel; its bulge, here, has a longer leading
	// edge than the brightness, because the ribbon can only change width from point to point.
	float run = arc_anim.w < 0.0 ? 1.0 - u : u;
	float pulse = pulse_at(run, max(pulse_lead, 0.05));

	vec3 view_point = (MODELVIEW_MATRIX * vec4(point, 1.0)).xyz;
	vec3 view_tangent = mat3(MODELVIEW_MATRIX) * tangent;
#ifdef TIME_ARC_MIRROR
	// The mirrored bolt lies under the floor. Each point is slid along its line of sight up
	// to the floor, where it is seen in the same place, so the reflection is drawn on the
	// floor with the usual depth test: whatever stands on the floor covers it, and no copy
	// of the depth buffer is needed.
	vec3 floor_normal = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float floor_offset = dot((VIEW_MATRIX * vec4(0.0, arc_fit.z, 0.0, 1.0)).xyz, floor_normal);
	vec3 view_ahead = view_point + view_tangent * 0.01;
	float slide = floor_offset / min(dot(view_point, floor_normal), -1e-4);
	float slide_ahead = floor_offset / min(dot(view_ahead, floor_normal), -1e-4);
	// An eye under the floor, or a point above it, has no reflection to show.
	float mirrored = step(floor_offset, 0.0) * step(slide, 1.0);
	view_point *= clamp(slide, 0.0, 1.0);
	view_tangent = view_ahead * clamp(slide_ahead, 0.0, 1.0) - view_point;
	v_floor = (INV_VIEW_MATRIX * vec4(view_point, 1.0)).xz;
	float bias_m = mirror_bias_m;
#else
	float bias_m = depth_bias_m;
#endif
	float distance_to_eye = length(view_point);
	view_point *= 1.0 - bias_m / max(distance_to_eye, bias_m * 2.0);
	vec3 across = cross(view_tangent, view_point);
	float across_length = length(across);
	across = across_length > 1e-7 ? across / across_length : vec3(1.0, 0.0, 0.0);

	// Widths in pixels: capped next to the camera, floored far away.
	float pixel_scale = VIEWPORT_SIZE.y / 1080.0;
	float metres_per_pixel = max(-view_point.z, 0.01) * 2.0
			/ (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float full_px = min(half_width_m / metres_per_pixel, max_half_width_px * pixel_scale);
	float base_px = CUSTOM0.w * full_px * arc_shape.z;
	float true_px = base_px * (1.0 + halo_swell * arc_shape.w + pulse_bulge * pulse);
#ifdef TIME_ARC_MIRROR
	true_px *= mirror_blur * mirrored;
#endif
	float drawn_px = true_px > 0.0 ? max(true_px, min_half_width_px * pixel_scale) : 0.0;
	float core_px = base_px * core_radius * (1.0 + core_swell * arc_shape.w);

	VERTEX = view_point + across * (side * drawn_px * metres_per_pixel);
	v_px = vec4(side * drawn_px, drawn_px, true_px, core_px);
	v_gain = intensity * flicker * arc_color.a;
	v_run = run;
}

void fragment() {
	float d = abs(v_px.x);
	float edge = clamp(1.0 - d / max(v_px.y, 1e-3), 0.0, 1.0);
	// Each layer keeps a minimum footprint in pixels and gives up brightness for it, so thin
	// and distant strands fade instead of breaking into dots.
	float core_px = v_px.w;
	float core_drawn = max(core_px, 0.7);
	float core = (1.0 - smoothstep(core_drawn - 0.7, core_drawn + 0.7, d)) * (core_px / core_drawn);
	float glow_px = glow_radius * v_px.z;
	float glow_drawn = max(glow_px, 1.6);
	float glow = exp(-(d * d) / (glow_drawn * glow_drawn)) * (glow_px / glow_drawn) * edge;
	float haze = edge * edge * (v_px.z / max(v_px.y, 1e-3));
	vec3 hot = mix(arc_color.rgb, vec3(1.0), core_whiteness);
	float grey = dot(arc_color.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 deep = max(mix(vec3(grey), arc_color.rgb, halo_saturation), vec3(0.0));
	// A pulse is mostly more of the side's colour: it must read as blue or orange, not white.
	// It brightens the glow and leaves the haze alone, so the bead is a bright lozenge on the
	// strand and not a bar across the whole ribbon.
	float pulse = pulse_at(v_run, pulse_lead);
	float boost = 1.0 + pulse_gain * pulse;
	float gain = v_gain * (1.0 - pulse_dim * arc_shape.w * (1.0 - pulse));
#ifdef TIME_ARC_MIRROR
	float core_light = core * core_energy * mirror_core * gain;
	float halo_light = glow * glow_energy * boost * gain;
#else
	float core_light = core * core_energy * mix(1.0, side_core, v_side_strand)
			* (1.0 + 0.35 * pulse_gain * pulse) * gain;
	float halo_light = (glow * glow_energy * boost + haze * haze_energy) * gain;
#endif
	// Rolled off apart: the halo stays where the tonemapper keeps the side's colour, and
	// the thin core alone goes white-hot.
	float deep_peak = max(deep.r, max(deep.g, deep.b));
	halo_light *= emission_limit / (emission_limit + halo_light * deep_peak);
	core_light *= core_limit / (core_limit + core_light);
	vec3 light = hot * core_light + deep * halo_light;
#ifdef TIME_ARC_MIRROR
	// Broken into streaks, as a worn floor mirrors a light.
	float streak = 0.62 + 0.38 * sin(v_floor.x * 23.0 + sin(v_floor.y * 9.0) * 1.7)
			* sin(v_floor.y * 17.0 + v_floor.x * 5.0);
	light *= streak * mirror_energy * arc_fit.w;
#endif
	ALBEDO = light;
}
