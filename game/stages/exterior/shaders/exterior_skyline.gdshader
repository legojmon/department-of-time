// Distant city silhouettes (MultiMesh of unit boxes, ridge strips). Unshaded, with its own
// distance haze so the skyline dissolves over kilometres while the street fog stays short.
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;

uniform float haze_start = 60.0;
uniform float haze_length = 1400.0;
uniform float haze_grey = 0.6;
uniform float wall_grey = 0.13;
uniform float window_density = 0.1;
uniform float height_haze = 0.35;
uniform vec3 sun_dir = vec3(-0.9, 0.42, 0.1);
uniform float sun_haze = 0.35; // How much brighter the haze is towards the break in the clouds.

varying vec3 v_world;
varying vec3 v_normal;
varying float v_seed;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_seed = fract(MODEL_MATRIX[3].x * 0.0137 + MODEL_MATRIX[3].z * 0.0071);
}

void fragment() {
	vec3 n = normalize(v_normal);
	float side = abs(n.x) > abs(n.z) ? v_world.z : v_world.x;
	vec2 cell = vec2(floor(side / 3.4), floor(v_world.y / 3.3));
	vec2 f = vec2(fract(side / 3.4), fract(v_world.y / 3.3));
	float near = smoothstep(260.0, 90.0, length(v_world - CAMERA_POSITION_WORLD));
	float pane = step(0.14, f.x) * step(f.x, 0.86) * step(0.36, f.y) * step(f.y, 0.84) * step(abs(n.y), 0.5);
	// Near by: the bar between two sashes, a curtain drawn over some, a sill that catches light.
	pane *= 1.0 - near * step(abs(f.x - 0.5), 0.02);
	float drawn = hash(cell + v_seed * 37.0);
	float lit = step(1.0 - window_density, hash(cell + v_seed * 91.0)) * (0.55 + 0.45 * step(0.4, fract(drawn * 7.0)));
	float curtain = near * 0.16 * step(0.55, drawn) * step(fract(drawn * 13.0), abs(f.x - 0.5) * 2.0);
	float grey = wall_grey * (0.7 + 0.6 * v_seed) * (0.8 + 0.25 * max(n.y, 0.0) + 0.2 * max(-n.x, 0.0));
	grey *= 1.0 + near * (0.35 * step(abs(f.y - 0.335), 0.022) - 0.2 * step(f.y, 0.05)) * step(abs(n.y), 0.5);
	grey = mix(grey, grey * 0.45 + lit * 0.5 + curtain, pane * smoothstep(900.0, 250.0, length(v_world - CAMERA_POSITION_WORLD)));
	float dist = length(v_world - CAMERA_POSITION_WORLD);
	float haze = 1.0 - exp(-max(dist - haze_start, 0.0) / haze_length);
	haze = clamp(haze + height_haze * exp(-max(v_world.y, 0.0) / 60.0) * haze, 0.0, 1.0);
	vec3 view_dir = normalize(v_world - CAMERA_POSITION_WORLD);
	float toward = pow(max(dot(normalize(vec3(view_dir.x, abs(view_dir.y), view_dir.z)), normalize(sun_dir)), 0.0), 6.0);
	ALBEDO = vec3(mix(grey, haze_grey * (1.0 + sun_haze * toward), haze));
}
