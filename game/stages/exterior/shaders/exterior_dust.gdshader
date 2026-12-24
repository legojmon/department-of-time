// Dust hanging in the shaft. Motes sit on a lattice that repeats around the camera, drift
// slowly, and show where one of the shafts of light from the roof passes through them.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled,
		skip_vertex_transform;

uniform vec3 lattice = vec3(26.0, 18.0, 26.0);
uniform float mote_size = 0.012;
uniform float min_pixels = 1.0;
uniform float energy = 0.55;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 beam_dir = vec3(0.1, 1.0, 0.05); // Towards the light.
uniform vec2 half_extent = vec2(29.0, 22.0); // Motes stay inside the shaft.

varying float v_alpha;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float seed = INSTANCE_CUSTOM.y;
	base += vec3(sin(TIME * 0.05 + seed * 40.0), 0.0, cos(TIME * 0.043 + seed * 31.0)) * 0.6;
	base.y += TIME * 0.02 * (0.4 + seed);
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 rel = base - cam;
	rel -= lattice * round(rel / lattice);
	vec3 world = cam + rel;
	float dist = length(rel);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	float pixel = dist * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float size = mote_size * (0.5 + INSTANCE_CUSTOM.x);
	float shown = max(size, pixel * min_pixels);
	float coverage = (size / shown) * (size / shown);
	// The shafts of light: columns along the beam direction, patchy like the roof's glazing.
	vec2 ground = world.xz - normalize(beam_dir).xz * world.y;
	float beam = smoothstep(0.52, 0.7, texture(noise_tex, ground * 0.021).r);
	vec3 edge3 = abs(rel) / lattice * 2.0;
	float fade = 1.0 - smoothstep(0.7, 1.0, max(edge3.x, max(edge3.y, edge3.z)));
	float inside = step(abs(world.x), half_extent.x) * step(abs(world.z), half_extent.y);
	v_alpha = fade * inside * smoothstep(0.15, 0.6, dist) * (0.12 + 0.88 * beam) * mix(1.0, sqrt(coverage), 0.8);
	shown *= step(0.002, v_alpha);
	vec3 pos = world + (right * VERTEX.x + up * VERTEX.y) * shown;
	VERTEX = (VIEW_MATRIX * vec4(pos, 1.0)).xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float disc = 1.0 - smoothstep(0.3, 1.0, length(p));
	ALBEDO = vec3(disc * v_alpha * energy);
}
