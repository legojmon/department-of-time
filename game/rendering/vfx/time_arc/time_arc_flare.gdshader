// Department of Time - the contact glow of a TimeArc: a camera-facing flare on the brass port
// (and a smaller one on the crystal tip) that flickers with the bolt. Additive and unshaded,
// with an HDR core for the environment's glow. Drawn on a unit quad; the node's scale is the
// flare's diameter in metres. Per-flare values are instance uniforms: one material for all.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled,
		skip_vertex_transform;

/** HDR emission of the white centre. */
uniform float core_energy : hint_range(0.0, 64.0) = 3.5;
/** HDR emission of the coloured halo. */
uniform float halo_energy : hint_range(0.0, 16.0) = 2.6;
/** HDR emission of the thin rays that jump around the centre. */
uniform float ray_energy : hint_range(0.0, 16.0) = 3.2;
/** Rays around the centre. */
uniform float ray_count : hint_range(2.0, 16.0) = 7.0;
/** Metres the flare is pulled towards the camera, so the surface it sits on does not cut it. */
uniform float depth_bias_m : hint_range(0.0, 0.5) = 0.06;
/** Largest diameter on screen in pixels of a 1080-line image, so a flare next to the camera
 * does not fill the view. */
uniform float max_diameter_px : hint_range(16.0, 1080.0) = 200.0;

// Colour of the side (rgb) and brightness (a).
instance uniform vec4 flare_color : source_color = vec4(0.404, 0.729, 1.0, 0.0);
// x: flicker tick (the rays jump when it passes a whole number). y: random phase of this flare.
instance uniform vec4 flare_anim = vec4(0.0, 0.0, 0.0, 0.0);

varying vec2 v_plane;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	vec3 centre = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float diameter = length(MODEL_MATRIX[0].xyz);
	centre *= 1.0 - depth_bias_m / max(length(centre), depth_bias_m * 2.0);
	float metres_per_pixel = max(-centre.z, 0.01) * 2.0
			/ (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	diameter = min(diameter, max_diameter_px * (VIEWPORT_SIZE.y / 1080.0) * metres_per_pixel);
	v_plane = VERTEX.xy * 2.0;
	VERTEX = centre + vec3(VERTEX.xy * diameter, 0.0);
}

void fragment() {
	float r = length(v_plane);
	float edge = clamp(1.0 - r, 0.0, 1.0);
	float core = exp(-r * r * 260.0);
	float halo = exp(-r * r * 14.0) * edge;
	// Rays: narrow lobes at angles and lengths that are re-rolled every flicker tick.
	float tick = floor(flare_anim.x) + flare_anim.y * 61.0;
	float turn = atan(v_plane.y, v_plane.x) / 6.2831853 + 0.5;
	float sector = turn * ray_count + hash11(tick) * ray_count;
	float lobe = floor(sector);
	float inside = abs(fract(sector) - 0.5) * 2.0;
	float reach = mix(0.25, 1.0, hash11(lobe * 7.31 + tick * 1.37));
	float ray = pow(1.0 - inside, 10.0) * clamp(1.0 - r / reach, 0.0, 1.0) * edge;
	vec3 hot = mix(flare_color.rgb, vec3(1.0), 0.45);
	// The side's colour with more saturation and the same hue, as in the bolt's halo.
	float grey = dot(flare_color.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 deep = max(mix(vec3(grey), flare_color.rgb, 2.0), vec3(0.0));
	vec3 light = hot * (core * core_energy) + deep * (halo * halo_energy + ray * ray_energy);
	ALBEDO = light * flare_color.a;
}
