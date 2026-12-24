// The hanging rain. Each MultiMesh instance is one drop, fixed in world space on a lattice that
// repeats every `lattice` metres; the shader draws the copy nearest the camera, so the density
// around the viewer is constant while every drop stays where it is (it parallaxes and can be
// walked around). Drops under a roof are removed with a top-down height map of the shelters.
// Drops near the recent path of the viewer are pushed aside and drift back (`wake`).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled,
		fog_disabled, skip_vertex_transform;

#include "exterior_sun.gdshaderinc"

const int WAKE = 8;

uniform vec3 lattice = vec3(18.0, 12.0, 18.0); // Repeat in x and z; y is the height of the volume.
uniform float drop_width = 0.007;
uniform float drop_height = 0.016;
uniform float min_pixels = 1.15;
uniform float opacity = 0.6;
uniform float sky_value = 0.85;
uniform float ground_value = 0.05;
uniform float glint_energy = 7.0;
uniform float fade_start = 0.7; // Fraction of the half lattice where drops begin to fade.
uniform sampler2D shelter_tex : repeat_disable, filter_linear;
uniform vec4 shelter_rect = vec4(-110.0, -28.0, 220.0, 56.0); // Origin x, z and size x, z.
uniform float shelter_height = 16.0;
// Recent positions of the viewer's feet (xyz) and how strongly each still pushes (w, 0..1).
uniform vec4 wake[WAKE];
uniform float wake_radius = 0.75;
uniform float wake_push = 0.3;
uniform float body_height = 1.9;
uniform vec3 fog_color = vec3(0.5);
uniform float fog_density = 0.01;

varying float v_sun;
varying float v_alpha;
varying float v_phase;
varying vec2 v_sun_2d;
varying float v_seed;
varying float v_big;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	vec3 cam = CAMERA_POSITION_WORLD;
	vec2 rel = base.xz - cam.xz;
	rel -= lattice.xz * round(rel / lattice.xz);
	vec3 world = vec3(cam.x + rel.x, base.y, cam.z + rel.y);
	float size = INSTANCE_CUSTOM.x;
	v_seed = INSTANCE_CUSTOM.y;

	vec2 suv = (world.xz - shelter_rect.xy) / shelter_rect.zw;
	float roof = textureLod(shelter_tex, suv, 0.0).r * shelter_height;
	float alive = step(roof, world.y);

	// The strongest push among the wake points wins, so adding a point never makes a jump.
	vec2 push = vec2(0.0);
	float best = 0.0;
	for (int i = 0; i < WAKE; i++) {
		vec4 w = wake[i];
		vec2 away = world.xz - w.xz;
		float d = length(away);
		float reach = 1.0 - smoothstep(0.0, wake_radius, d);
		float tall = step(w.y - 0.1, world.y) * step(world.y, w.y + body_height + 0.25);
		float amount = w.w * reach * tall;
		if (amount > best) {
			best = amount;
			push = away / max(d, 0.001) * amount;
		}
	}
	world.xz += push * wake_push;
	world.y += best * 0.04 * sin(v_seed * 40.0);

	vec3 to_cam = cam - world;
	float dist = length(to_cam);
	vec3 view_dir = -to_cam / max(dist, 0.001);
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;
	float steep = smoothstep(0.55, 0.95, abs(view_dir.y));
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), cam_up, steep));
	vec3 right = normalize(cross(up, to_cam));
	float width = drop_width * size;
	float height = mix(drop_height * size * INSTANCE_CUSTOM.z, width, steep);
	float pixel = dist * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float wide = max(width, pixel * min_pixels);
	float tall = max(height, pixel * min_pixels * 2.2);
	float coverage = (width / wide) * (height / tall);
	v_big = smoothstep(2.0, 5.0, width / pixel);

	float edge = max(abs(rel.x) / lattice.x, abs(rel.y) / lattice.z) * 2.0;
	float fade = 1.0 - smoothstep(fade_start, 1.0, edge);
	float near = smoothstep(0.12, 0.3, dist);
	float fog = exp(-dist * fog_density);
	v_alpha = alive * fade * near * mix(1.0, sqrt(coverage), 0.85) * fog;
	// Collapse culled drops so they cost no fill.
	wide *= step(0.001, v_alpha);

	vec3 pos = world + right * VERTEX.x * wide + up * VERTEX.y * tall;
	VERTEX = (VIEW_MATRIX * vec4(pos, 1.0)).xyz;

	v_sun = sun_mask(world);
	// Glints are strongest looking towards the light (forward scattering through the drop).
	float forward = max(dot(view_dir, normalize(sun_dir)), 0.0);
	v_phase = 0.18 + 2.2 * pow(forward, 5.0) + 0.3 * pow(max(-dot(view_dir, normalize(sun_dir)), 0.0), 3.0);
	v_sun_2d = vec2(dot(sun_dir, right), dot(sun_dir, up));
	// Past the size of a pixel a drop is one glittering point.
	v_phase *= mix(1.0, 2.4, 1.0 - clamp(coverage * 4.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	// A hanging drop: round below, drawn out above.
	float taper = mix(1.0, 0.45, smoothstep(-0.2, 1.0, p.y));
	float r = length(vec2(p.x / taper, p.y));
	float body = 1.0 - smoothstep(0.72, 1.0, r);
	// A drop is a lens: it shows the scene upside down, so sky below and ground above.
	float value = mix(sky_value, ground_value, smoothstep(-0.45, 0.35, p.y));
	float rim = smoothstep(0.5, 0.95, r) * 0.5 * sky_value;
	vec2 sun_2d = normalize(v_sun_2d + vec2(0.0001));
	float glint = exp(-dot(p - sun_2d * 0.45, p - sun_2d * 0.45) * 9.0);
	// Water is clear: a drop shows as a bright crescent below, a dark cap above, little between.
	float glass = mix(0.3, 1.0, smoothstep(0.25, 0.9, r)) * mix(1.0, 0.55, smoothstep(0.0, 0.6, -p.y) * (1.0 - smoothstep(0.5, 0.9, r)));
	float alpha = body * opacity * v_alpha * mix(1.0, glass, v_big);
	vec3 colour = vec3(value + rim) * alpha;
	colour += vec3(glint * body * v_alpha * glint_energy * v_sun * v_phase);
	// Even outside the light a drop catches a little of the bright sky.
	colour += vec3(body * v_alpha * 0.1 * sky_value);
	ALBEDO = colour;
	ALPHA = alpha;
}
