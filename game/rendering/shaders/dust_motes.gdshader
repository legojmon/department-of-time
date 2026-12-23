// Department of Time - dust hanging in still air (rendering/vfx/dust_motes.gd).
//
// One camera-facing quad per mote, drawn additively and lit only by real lights through a
// forward-scattering phase, so motes show inside light shafts and vanish in the dark. Motes
// drift slowly in living rooms and hang perfectly still in dead zones (global dead_zone = 1,
// or freeze = true), where only the glints change as the eye moves.
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

global uniform float dead_zone;

uniform float mote_size : hint_range(0.0005, 0.02) = 0.0016;     // metres
uniform float drift : hint_range(0.0, 0.2) = 0.04;               // metres of wander
uniform float drift_speed : hint_range(0.0, 2.0) = 0.15;
uniform vec3 mote_color : source_color = vec3(1.0, 0.98, 0.95);
uniform float brightness : hint_range(0.0, 4.0) = 0.07;   // per unit of light energy
uniform float glint : hint_range(0.0, 8.0) = 1.2;
uniform float min_pixels : hint_range(0.5, 4.0) = 1.3;    // a mote never draws thinner than this
uniform float near_fade : hint_range(0.1, 4.0) = 1.0;     // metres: motes fade out close to the eye

instance uniform float freeze = 0.0;                      // 1 = still even outside dead zones
instance uniform vec3 light_dir = vec3(0.0, -1.0, 0.0);   // world direction the shaft travels
instance uniform vec3 light_color : source_color = vec3(1.0);
instance uniform vec3 shaft_origin = vec3(0.0);
instance uniform float shaft_radius = 0.6;                // metres, cone radius at shaft_length
instance uniform float shaft_length = 6.0;
instance uniform float shaft_near_radius = 0.25;

varying float v_lit;
varying float v_seed;

float hash11(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void vertex() {
	vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float seed = float(INSTANCE_ID) * 0.6180339 + INSTANCE_CUSTOM.x;
	v_seed = seed;
	float still = (freeze > 0.5 || dead_zone > 0.5) ? 0.0 : 1.0;
	float t = TIME * drift_speed;
	centre += still * drift * vec3(sin(t + seed * 6.28), sin(t * 0.7 + seed * 3.1) * 0.6, cos(t * 0.9 + seed * 4.7));
	// Inside the shaft cone? (soft edge, fades along the length)
	vec3 rel = centre - shaft_origin;
	float along = dot(rel, normalize(light_dir));
	float radius = mix(shaft_near_radius, shaft_radius, clamp(along / shaft_length, 0.0, 1.0));
	float off_axis = length(rel - along * normalize(light_dir));
	float inside = 1.0 - smoothstep(radius * 0.7, radius, off_axis);
	inside *= smoothstep(0.0, 0.3, along) * (1.0 - smoothstep(shaft_length * 0.8, shaft_length, along));
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - centre);
	// Forward scattering: motes between the eye and the light glow most.
	float cos_theta = dot(-to_eye, normalize(light_dir));
	float g = 0.6;
	float phase = (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * cos_theta, 1.5) * 0.25;
	float sparkle = pow(hash11(seed * 13.7 + floor(dot(to_eye, vec3(37.0, 17.0, 23.0)))), 24.0) * glint;
	v_lit = inside * (phase + sparkle) * (0.4 + 0.6 * hash11(seed));
	// Camera-facing quad. A mote smaller than min_pixels would flicker between pixels, so it
	// is drawn at min_pixels and dimmed by the area it gained (same light, no shimmer).
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_eye));
	vec3 up = cross(to_eye, right);
	float size = mote_size * (0.5 + hash11(seed * 7.3));
	float eye_distance = length(CAMERA_POSITION_WORLD - centre);
	float pixels = size * abs(PROJECTION_MATRIX[1][1]) / max(eye_distance, 0.001) * VIEWPORT_SIZE.y;
	float grow = max(1.0, min_pixels / max(pixels, 0.0001));
	size *= grow;
	v_lit *= smoothstep(0.2, near_fade, eye_distance) / (grow * grow);
	vec3 world = centre + (right * VERTEX.x + up * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float disc = exp(-dot(d, d) * 3.5);
	ALBEDO = mote_color * light_color * brightness * v_lit * disc;
	ALPHA = 1.0;
}
