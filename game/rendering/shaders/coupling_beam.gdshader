// Department of Time - the T-01's coupling beam (rendering/vfx/coupling_beam.gd).
//
// SUPERSEDED by the time arc (owner decision C22; rendering/vfx/time_arc/ on wave/time-arc).
// Kept as a cheap fallback only; not developed further.
//
// A thin tube bent along a quadratic Bezier from the tool to the target port, built from a
// straight cylinder in the vertex shader, so one mesh serves every beam. Bands of light run
// from the tool to the port. Blue reads past, orange future (UI colours, never lighting).
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled, world_vertex_coords;

uniform float radius_start : hint_range(0.0005, 0.05) = 0.006;
uniform float radius_end : hint_range(0.0005, 0.05) = 0.0035;
uniform float band_density : hint_range(0.5, 40.0) = 9.0;     // bands per metre
uniform float band_speed : hint_range(0.0, 20.0) = 3.5;       // metres per second
uniform float energy : hint_range(0.0, 32.0) = 4.0;

instance uniform vec3 beam_from = vec3(0.0);
instance uniform vec3 beam_to = vec3(0.0, 0.0, -1.0);
instance uniform vec3 beam_bend = vec3(0.0, 0.1, 0.0);   // control-point offset from the middle
instance uniform vec4 beam_color : source_color = vec4(0.404, 0.729, 1.0, 1.0);
instance uniform float beam_intensity = 0.0;

varying float v_t;
varying float v_length;

vec3 bezier(float t) {
	vec3 c = (beam_from + beam_to) * 0.5 + beam_bend;
	float u = 1.0 - t;
	return u * u * beam_from + 2.0 * u * t * c + t * t * beam_to;
}

void vertex() {
	// Source: CylinderMesh of height 1 along Y (y in -0.5..0.5), radius 1.
	float t = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	vec3 p = bezier(t);
	vec3 tangent = normalize(bezier(min(t + 0.01, 1.0)) - bezier(max(t - 0.01, 0.0)) + vec3(0.0, 0.0, 1e-5));
	vec3 side = normalize(cross(tangent, abs(tangent.y) > 0.95 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(side, tangent);
	float r = mix(radius_start, radius_end, t) * (0.85 + 0.15 * sin(TIME * 9.0 + t * 20.0));
	vec3 n = side * VERTEX.x + up * VERTEX.z;
	VERTEX = p + n * r;
	NORMAL = normalize(n);
	v_t = t;
	v_length = distance(beam_from, beam_to);
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float core = pow(facing, 2.0);
	float s = v_t * v_length * band_density - TIME * band_speed * band_density;
	float band = 0.55 + 0.45 * smoothstep(0.2, 0.8, abs(fract(s) - 0.5) * 2.0);
	float ends = smoothstep(0.0, 0.04, v_t) * (0.6 + 0.4 * smoothstep(0.9, 1.0, v_t));
	vec3 hot = mix(beam_color.rgb, vec3(1.0), core * 0.6);
	ALBEDO = hot * energy * beam_intensity * band * ends * (0.25 + core);
}
