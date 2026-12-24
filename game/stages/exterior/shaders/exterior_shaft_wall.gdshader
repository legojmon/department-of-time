// The walls of the shaft: floor upon floor of offices drawn on four flat planes. Every window
// is a room with real depth (interior mapping: the view ray is intersected with a box per
// room), a ceiling with strip lights, cabinets on the back wall and two desks with a clerk at
// some of them. Rooms are lit, dim or dark by a hash, so no two floors look the same.
// The concrete between the windows takes the coloured light of the reservoir like the kit does.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D detail_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_mean = 0.3;
uniform float floor_height = 4.5;
uniform float level_height = 36.0;
uniform float top_height = 108.0; // World height of the top of level B1.
uniform float basin_height = -180.0; // Below this there are no offices, only the basin wall.
uniform float room_width = 5.0;
uniform float room_depth = 7.0;
uniform float lit_fraction = 0.62;
uniform float window_energy = 1.6;
uniform float wall_grey = 0.19;
uniform float blank_half_width = 10.0; // The windowless panel that carries the level numeral.
uniform vec3 glow_color_a : source_color = vec3(0.0);
uniform vec3 glow_color_b : source_color = vec3(0.0);
uniform vec4 glow_origin = vec4(0.0, -1000.0, 0.0, 1.0);
uniform float glow_energy = 0.0;
uniform vec2 light_fade = vec2(0.0);

#include "exterior_lamps.gdshaderinc"

varying vec3 v_world;
varying vec3 v_normal;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float box2(vec2 p, vec2 centre, vec2 half_size) {
	vec2 d = abs(p - centre) - half_size;
	return step(max(d.x, d.y), 0.0);
}

// Light inside one room for a ray entering at `p0` (metres in the room, z = 0 at the glass).
float room(vec3 p0, vec3 rd, vec2 cell, float detail) {
	float seed = hash21(cell);
	vec3 lo = vec3(0.0, 0.25, 0.0);
	vec3 hi = vec3(room_width, floor_height - 0.3, room_depth);
	vec3 far = mix(lo, hi, step(0.0, rd));
	vec3 t3 = (far - p0) / (rd + vec3(1e-5) * sign(rd + vec3(1e-6)));
	float t = min(t3.x, min(t3.y, t3.z));
	vec3 hit = p0 + rd * t;
	float value;
	if (t == t3.y) {
		if (rd.y > 0.0) {
			// Ceiling with two rows of strip lights.
			float strip = box2(vec2(fract(hit.z / 2.4), fract(hit.x / 2.5)), vec2(0.5), vec2(0.08, 0.38));
			value = mix(0.5, 3.2, strip * detail);
		} else {
			value = 0.2 + 0.08 * step(0.5, fract(hit.x / 1.2 + floor(hit.z / 1.2) * 0.5));
		}
	} else if (t == t3.z) {
		// Back wall: filing cabinets, a door, a notice.
		float cabinet = step(hit.y, 2.1) * step(0.12, fract(hit.x / 0.82)) * step(0.06, fract(hit.y / 0.5));
		float door = box2(hit.xy, vec2(room_width - 0.9, 1.3), vec2(0.45, 1.05));
		value = mix(0.52, 0.3, cabinet * detail);
		value = mix(value, 0.16, door * detail);
		value = mix(value, 0.8, box2(hit.xy, vec2(1.3, 2.9), vec2(0.35, 0.25)) * step(0.4, seed) * detail);
	} else {
		value = 0.42 - 0.1 * step(hit.y, 1.1);
	}
	value *= mix(1.0, 0.55, hit.z / room_depth);
	// Two rows of desks: flat cards across the room, the nearer drawn last.
	for (int row = 1; row >= 0; row--) {
		float zd = 1.9 + float(row) * 2.6;
		float td = (zd - p0.z) / max(rd.z, 1e-4);
		if (td > t) {
			continue;
		}
		vec2 q = (p0 + rd * td).xy;
		float half_room = room_width * 0.5;
		float bay = floor(q.x / half_room);
		vec2 d = vec2(q.x - (bay + 0.5) * half_room, q.y - 0.25);
		float who = hash21(cell + vec2(bay * 3.7 + float(row) * 1.3, 9.1));
		float desk = box2(d, vec2(0.0, 0.38), vec2(0.8, 0.38));
		float top = box2(d, vec2(0.0, 0.78), vec2(0.86, 0.03));
		float papers = box2(d, vec2(-0.45, 0.9), vec2(0.16, 0.1 * who + 0.04));
		float lamp = box2(d, vec2(0.52, 1.12), vec2(0.13, 0.05));
		float stem = box2(d, vec2(0.62, 0.95), vec2(0.015, 0.15));
		float body = box2(d, vec2(0.05, 1.05), vec2(0.24 - 0.12 * clamp((d.y - 0.85) * 2.0, 0.0, 1.0), 0.28));
		float head = step(length(d - vec2(0.05, 1.47)), 0.115);
		float clerk = max(body, head) * step(0.42, who);
		float shade = mix(1.0, 0.7, float(row));
		value = mix(value, 0.13 * shade, desk);
		value = mix(value, 0.34 * shade, top);
		value = mix(value, 0.03, clerk * detail);
		value = mix(value, 0.9 * shade, papers * detail);
		value = mix(value, 0.1, stem * detail);
		value = mix(value, 3.0, lamp * detail * step(0.3, who));
	}
	return value;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(v_normal);
	vec3 tangent = normalize(cross(vec3(0.0, 1.0, 0.0), n));
	float u = dot(v_world, tangent);
	float h = top_height - v_world.y;
	float in_level = mod(h, level_height);
	float level = floor(h / level_height);
	float storey = floor(h / floor_height);
	float y = floor_height - mod(h, floor_height); // Height above this storey's floor.
	float footprint = max(fwidth(u), fwidth(v_world.y));
	float detail = 1.0 - smoothstep(0.12, 0.45, footprint);

	// Concrete: board marks, stains running down, a joint every half bay.
	float d = texture(detail_tex, vec2(u, v_world.y) * 0.31).g / detail_mean;
	float streak = texture(detail_tex, vec2(u * 0.23, v_world.y * 0.017)).g / detail_mean;
	float joint = smoothstep(0.0, 0.04, abs(fract(u / 2.5 + 0.5) - 0.5) * 2.5);
	float grey = wall_grey * clamp(d, 0.5, 1.6) * (0.7 + 0.6 * streak) * mix(0.6, 1.0, joint);

	// Where the offices are: not in the basin, not behind a ring beam, not on the numeral panel,
	// and one storey in eight is plant with louvres.
	float offices = step(basin_height, v_world.y) * step(0.0, h);
	float blank = step(abs(u), blank_half_width) * step(in_level, floor_height * 4.0);
	float plant = step(floor_height * 7.0, in_level);
	float band = step(1.05, y) * step(y, 3.75);
	float glass = offices * (1.0 - blank) * (1.0 - plant) * band;
	float mullion = smoothstep(0.05, 0.075, abs(fract(u / 2.5 + 0.5) - 0.5) * 2.5);
	float transom = smoothstep(0.03, 0.05, abs(y - 3.05));
	float frame = mix(1.0, mullion * transom, detail);

	vec3 emission = vec3(0.0);
	if (glass > 0.5) {
		vec2 cell = vec2(floor(u / room_width), storey + n.x * 31.0 + n.z * 57.0);
		float seed = hash21(cell + 0.31);
		float lit = seed < lit_fraction ? mix(0.7, 1.15, hash21(cell + 4.2))
				: (seed < lit_fraction + 0.14 ? 0.12 : 0.012);
		// Whole floors go dark now and then, and the lights thin out with depth.
		lit *= mix(0.06, 1.0, step(0.16, hash21(vec2(storey, n.x + 2.0 * n.z))));
		vec3 ray = normalize(v_world - CAMERA_POSITION_WORLD);
		vec3 rd = vec3(dot(ray, tangent), ray.y, -dot(ray, n));
		vec3 p0 = vec3(fract(u / room_width) * room_width, y, 0.0);
		// Far away a window is one patch of light: the mean of its room.
		float value = 0.42;
		if (detail > 0.02) {
			value = mix(0.42, room(p0, rd, cell, detail), detail);
		}
		float grime = 0.8 + 0.2 * d;
		emission = vec3(value * lit * window_energy * frame * grime);
		grey = mix(0.01, wall_grey * 0.5, 1.0 - frame);
	} else if (offices * plant * (1.0 - blank) > 0.5 && y > 0.9 && y < 3.9) {
		// Louvres on the plant storey.
		grey *= mix(0.35, 1.0, smoothstep(0.2, 0.6, fract(y / 0.22)) * detail + (1.0 - detail) * 0.6);
	}
	// A dark line under every sill and head, as a recess would cast.
	grey *= mix(1.0, 0.6, offices * (1.0 - blank) * (1.0 - smoothstep(0.0, 0.18, abs(y - 3.9))));

	ALBEDO = vec3(grey);
	ROUGHNESS = 0.9;
	AO = mix(0.55, 1.0, n.y * 0.5 + 0.5);
	AO_LIGHT_AFFECT = 0.0;
	if (glow_energy > 0.0) {
		vec3 to_glow = glow_origin.xyz - v_world;
		float dist = length(to_glow);
		float facing = clamp(dot(n, to_glow / max(dist, 0.001)) * 0.6 + 0.4, 0.0, 1.0);
		float reach = exp(-dist / glow_origin.w);
		float side = smoothstep(-0.5, 0.5, v_world.x / 22.0 + 0.35 * sin(v_world.y * 0.035 + v_world.z * 0.08));
		emission += mix(glow_color_a, glow_color_b, side) * glow_energy * reach * facing * (0.2 + grey);
	}
	EMISSION = emission + vec3(grey) * lamp_light(v_world, n);
}

void light() {
	float mask = 1.0;
	if (LIGHT_IS_DIRECTIONAL && light_fade.x != light_fade.y) {
		mask = mix(0.06, 1.0, smoothstep(light_fade.x, light_fade.y, v_world.y));
	}
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * LIGHT_COLOR * mask / PI;
}
