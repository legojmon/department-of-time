// Department of Time - motes of colour carried from one port to another during a transfer
// (rendering/vfx/transfer_stream.gd).
//
// SUPERSEDED by the time arc (owner decision C22; rendering/vfx/time_arc/ on wave/time-arc).
// Kept as a cheap fallback only; not developed further.
//
// Every mote of a MultiMesh computes its own place on a Bezier arc from INSTANCE_ID and TIME,
// so the stream costs no script work per frame. Motes are stretched along their motion and
// drawn additively in the giving object's colour.
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled, world_vertex_coords;

uniform float mote_size : hint_range(0.001, 0.05) = 0.0032;
uniform float stretch : hint_range(1.0, 16.0) = 7.0;
uniform float speed : hint_range(0.05, 10.0) = 1.2;        // metres per second
uniform float spread : hint_range(0.0, 0.3) = 0.022;       // metres around the arc
uniform float energy : hint_range(0.0, 32.0) = 1.8;

instance uniform vec3 stream_from = vec3(0.0);
instance uniform vec3 stream_to = vec3(0.0, 0.0, -1.0);
instance uniform vec3 stream_bend = vec3(0.0, 0.3, 0.0);
instance uniform vec4 stream_color : source_color = vec4(1.0);
instance uniform float stream_amount = 0.0;    // share of motes alive, 0..1
instance uniform float stream_count = 256.0;

varying float v_alpha;

float hash11(float n) {
	return fract(sin(n * 127.1 + 0.5) * 43758.5453);
}

vec3 arc(float t) {
	vec3 c = (stream_from + stream_to) * 0.5 + stream_bend;
	float u = 1.0 - t;
	return u * u * stream_from + 2.0 * u * t * c + t * t * stream_to;
}

void vertex() {
	float id = float(INSTANCE_ID);
	float seed = hash11(id * 0.137);
	float length = max(distance(stream_from, stream_to), 0.01);
	float t = fract(seed + TIME * speed * (0.8 + 0.4 * hash11(id + 3.1)) / length);
	vec3 p = arc(t);
	vec3 tangent = normalize(arc(min(t + 0.01, 1.0)) - arc(max(t - 0.01, 0.0)) + vec3(1e-5));
	vec3 side = normalize(cross(tangent, vec3(0.0, 1.0, 0.0) + vec3(1e-3, 0.0, 0.0)));
	vec3 up = cross(side, tangent);
	float swirl = TIME * 2.0 + seed * 40.0 + t * 9.0;
	// Spread is widest mid-way: the stream leaves and enters the ports as a thin jet.
	float width = spread * sin(t * 3.14159) * (0.3 + 0.7 * hash11(id + 7.7));
	p += (side * cos(swirl) + up * sin(swirl)) * width;
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - p);
	vec3 across = normalize(cross(tangent, to_eye) + vec3(1e-5));
	float size = mote_size * (0.6 + 0.8 * hash11(id + 1.3));
	VERTEX = p + across * VERTEX.x * size + tangent * VERTEX.y * size * stretch;
	float alive = step(id / max(stream_count, 1.0), stream_amount);
	v_alpha = alive * smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.9, 1.0, t));
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float m = exp(-dot(d, d) * 3.0);
	vec3 hot = mix(stream_color.rgb, vec3(1.0), m * m * 0.15);
	ALBEDO = hot * energy * m * v_alpha;
}
