shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, depth_draw_always, shadows_disabled;

// The surface of the frozen basin of B1-10, and of the water it turns into (`melt` 1).
//
// Ice: clear black lake ice. What is under it (steps, lamp, tape) is the picture already
// drawn, looked up along the ray bent into the ice and dimmed by the length it travels.
// Fractures are upright planes: the bent ray is intersected with the nearest one from
// crack_field.exr, so they reach down into the ice and slide against the surface as you
// walk. Bubbles hang at three depths. Rime grows in from the walls.
//
// Water: a shallow clear sheet. The floor shows through it, bent by ripples and lit by
// caustics; rings spread from whoever wades in it (`rings`, set by PlaytestIce).

const float TILE = 8.0;
const int RINGS = 8;

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D crack_field : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_map : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wave_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D caustic_map : hint_default_black, filter_linear_mipmap, repeat_enable;

uniform float melt : hint_range(0.0, 1.0) = 0.0;
// How warm the ice is while it still carries weight: less rime, wetter, whiter cracks.
uniform float thaw : hint_range(0.0, 1.0) = 0.0;
// The basin's sides in world x and z.
uniform vec4 basin = vec4(-7.0, -4.0, 7.0, 3.0);
// Light lost per metre in ice; red goes first.
uniform vec3 ice_loss = vec3(0.62, 0.42, 0.38);
// A lamp in the ice: the haze it lights around itself.
uniform vec3 glow_at = vec3(0.0, -1.0, 0.0);
uniform float glow_energy : hint_range(0.0, 8.0) = 0.0;
// x, z, seconds since it started, strength.
uniform vec4 rings[RINGS];

instance uniform float chroma = 1.0;
instance uniform float flow_amount = 0.0;
instance uniform vec4 flow_color : source_color = vec4(1.0);
instance uniform vec4 flow_plane = vec4(0.0, 1.0, 0.0, -100000.0);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Brightness of the first fracture face the bent ray meets (x) and how deep that is (y).
// `slide` is how far the ray moves sideways for each metre it goes down.
vec2 fracture(vec2 at, vec2 slide) {
	float reach = 10.0;
	float bright = 0.0;
	for (int step_index = 0; step_index < 3; step_index++) {
		float start = float(step_index) * float(step_index) * 0.075 + float(step_index) * 0.09;
		vec2 from = at + slide * start;
		vec3 field = texture(crack_field, from / TILE).rgb;
		float away = length(field.rg);
		vec2 across = field.rg / max(away, 0.0005);
		float closing = dot(slide, across);
		if (closing < 0.03) {
			continue;
		}
		float depth = start + away / closing;
		if (depth > field.b || depth > reach) {
			continue;
		}
		vec2 hit = at + slide * depth;
		float along = dot(hit, vec2(-across.y, across.x));
		// The face is feathered: hackle lines fan down it and its lower edge is torn.
		float hackle = texture(surface_map, vec2(along * 0.55, depth * 0.35)).b;
		float fine = texture(surface_map, vec2(along * 1.7 + depth * 0.8, depth * 0.45)).r;
		float torn = field.b * (0.55 + 0.6 * hackle);
		float face = (1.0 - smoothstep(torn * 0.55, torn, depth)) * (0.12 + 0.95 * fine + 0.6 * hackle * hackle);
		// Seen edge on, a ray stays longer in the crushed ice.
		face *= 0.55 + 0.6 * (1.0 - clamp(closing, 0.0, 1.0));
		reach = depth;
		bright = face * exp(-depth * 1.5);
	}
	return vec2(bright, reach);
}

float bubbles(vec2 at, vec2 slide, float depth, float cell, float pixel) {
	vec2 grid = (at + slide * depth) / cell + depth * 17.0;
	vec2 id = floor(grid);
	float pick = hash12(id);
	float cluster = texture(surface_map, (at + slide * depth) / 5.3 + depth).b;
	if (pick > smoothstep(0.58, 0.98, cluster) * 0.6) {
		return 0.0;
	}
	vec2 centre = vec2(hash12(id + 3.7), hash12(id + 9.1)) * 0.5 + 0.25;
	float radius = mix(0.035, 0.26, pow(hash12(id + 5.3), 3.0));
	float off = length(fract(grid) - centre);
	float soft = max(pixel / cell, 0.02);
	float disc = 1.0 - smoothstep(radius - soft, radius + soft, off);
	float rim = smoothstep(radius * 0.45, radius, off);
	return disc * (0.35 + 0.65 * rim) * exp(-depth * 1.3) * clamp(radius / soft, 0.0, 1.0);
}

vec3 behind(vec2 uv, mat4 inverse_projection, mat4 inverse_view) {
	vec4 seen = inverse_projection * vec4(uv * 2.0 - 1.0, textureLod(depth_map, uv, 0.0).r, 1.0);
	return (inverse_view * vec4(seen.xyz / seen.w, 1.0)).xyz;
}

// The room mirrored in the surface: marches the reflected ray across the picture already
// drawn. w is how much of it can be trusted (0 where the ray leaves the picture).
vec4 mirrored(vec3 from, vec3 way, mat4 to_clip, mat4 inverse_projection, mat4 inverse_view, float jitter) {
	float reach = 0.25 + 0.35 * jitter;
	float last = 0.0;
	for (int index = 0; index < 16; index++) {
		vec4 clip = to_clip * vec4(from + way * reach, 1.0);
		vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
		if (clip.w <= 0.0 || any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
			return vec4(0.0);
		}
		// Reverse depth: the picture is nearer than the ray where its value is larger.
		if (textureLod(depth_map, uv, 0.0).r > clip.z / clip.w) {
			float near = last;
			float far = reach;
			for (int halving = 0; halving < 5; halving++) {
				float middle = (near + far) * 0.5;
				clip = to_clip * vec4(from + way * middle, 1.0);
				uv = clip.xy / clip.w * 0.5 + 0.5;
				if (textureLod(depth_map, uv, 0.0).r > clip.z / clip.w) {
					far = middle;
				} else {
					near = middle;
				}
			}
			vec3 met = behind(uv, inverse_projection, inverse_view);
			float gap = distance(met, from + way * far);
			vec2 edge = smoothstep(vec2(0.0), vec2(0.1), uv) * smoothstep(vec2(0.0), vec2(0.1), 1.0 - uv);
			return vec4(textureLod(screen, uv, 0.0).rgb, edge.x * edge.y * (1.0 - smoothstep(0.3, 0.9, gap)));
		}
		last = reach;
		reach *= 1.28;
	}
	return vec4(0.0);
}

void fragment() {
	vec2 at = world_position.xz;
	vec3 to_eye = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float pixel = max(length(dFdx(at)), length(dFdy(at)));

	// Surface shape.
	vec3 waves = texture(wave_map, at / 2.6 + vec2(TIME * 0.011, TIME * 0.007)).xyz * 2.0 - 1.0;
	vec3 cross_waves = texture(wave_map, at.yx / 1.7 - vec2(TIME * 0.009, -TIME * 0.013)).xyz * 2.0 - 1.0;
	vec2 slope = (waves.xy + cross_waves.yx) * 0.32;
	for (int index = 0; index < RINGS; index++) {
		vec4 ring = rings[index];
		if (ring.w <= 0.0) {
			continue;
		}
		vec2 out_from = at - ring.xy;
		float far = length(out_from);
		float phase = far - ring.z * 0.62;
		float strength = ring.w * exp(-phase * phase * 55.0) * exp(-ring.z * 1.5);
		slope += out_from / max(far, 0.02) * cos(phase * 46.0) * strength;
	}
	float swell_x = texture(surface_map, at / 9.0 + vec2(0.01, 0.0)).b - texture(surface_map, at / 9.0).b;
	float swell_z = texture(surface_map, at / 9.0 + vec2(0.0, 0.01)).b - texture(surface_map, at / 9.0).b;
	vec2 ice_slope = vec2(swell_x, swell_z) * 0.16;
	float liquid = smoothstep(0.35, 0.85, melt);
	vec3 normal = normalize(vec3(mix(ice_slope, slope, liquid), 1.0).xzy);

	// What lies below, along the bent ray.
	vec3 ray = refract(-to_eye, normal, 1.0 / mix(1.31, 1.333, liquid));
	vec3 straight = behind(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float below = max(world_position.y - straight.y, 0.01);
	vec3 landing = world_position + ray * below / max(-ray.y, 0.2);
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(landing, 1.0);
	vec2 bent = clip.xy / clip.w * 0.5 + 0.5;
	vec2 border = smoothstep(vec2(0.0), vec2(0.06), bent) * smoothstep(vec2(0.0), vec2(0.06), 1.0 - bent);
	vec2 look = mix(SCREEN_UV, clamp(bent, vec2(0.002), vec2(0.998)), border.x * border.y);
	vec3 floor_point = behind(look, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	if (floor_point.y > world_position.y - 0.004) {
		look = SCREEN_UV;
		floor_point = straight;
	}
	float path = distance(floor_point, world_position);

	// Ice.
	vec3 ice_albedo = vec3(0.0);
	vec3 ice_through = vec3(0.0);
	float ice_rough = 0.05;
	float veins = 0.0;
	if (liquid < 1.0) {
		vec2 slide = ray.xz / max(-ray.y, 0.25);
		vec2 face = fracture(at, slide);
		vec3 field = texture(crack_field, at / TILE).rgb;
		float trace_width = 0.0016 + 0.002 * thaw;
		float trace = 1.0 - smoothstep(trace_width, trace_width + max(pixel, 0.002), length(field.rg));
		trace *= clamp(trace_width * 2.0 / max(pixel, 0.002), 0.15, 1.0) * smoothstep(0.02, 0.2, field.b);
		float air = bubbles(at, slide, 0.1, 0.085, pixel) + bubbles(at, slide, 0.3, 0.13, pixel)
				+ bubbles(at, slide, 0.62, 0.17, pixel);
		vec4 skin = texture(surface_map, at / 1.35);
		float patchy = texture(surface_map, at / 6.1 + 0.37).b;
		vec2 inside = min(at - basin.xy, basin.zw - at);
		float shore = min(inside.x, inside.y);
		float frosted = smoothstep(0.75, 0.0, shore + (patchy - 0.5) * 0.9 + thaw * 0.5);
		frosted = max(frosted, smoothstep(0.72, 1.0, patchy) * 0.55 * (1.0 - thaw));
		float rime = frosted * smoothstep(0.75 - frosted * 0.75, 1.0 - frosted * 0.35, skin.r + 0.12);
		float scratches = texture(surface_map, at / 3.4 + 0.2).g * (1.0 - thaw * 0.7);
		veins = face.x + trace * 0.6;
		float white = clamp(face.x * 0.78 + trace * 0.5 + air * 0.6 + rime * 0.6 + scratches * 0.1, 0.0, 1.0);
		float haze = 1.0 - exp(-path * 0.35);
		ice_albedo = mix(vec3(0.012, 0.017, 0.019) + vec3(0.02, 0.028, 0.031) * haze, vec3(0.74, 0.79, 0.8), white);
		vec3 kept = exp(-ice_loss * path);
		vec3 picture = textureLod(screen, look, clamp(path * 0.75, 0.0, 3.0)).rgb;
		ice_through = picture * kept * (1.0 - white);
		// The lamp lights the haze round itself; that is what is first seen of it.
		vec3 to_lamp = glow_at - world_position;
		float miss = length(to_lamp - ray * max(dot(to_lamp, ray), 0.0));
		float halo = exp(-miss * miss * 5.0) * 0.5 + 0.22 * exp(-miss * 1.9);
		ice_through += vec3(1.0, 0.97, 0.93) * glow_energy * halo * exp(-0.4 * length(to_lamp)) * (0.5 + 1.6 * face.x + air);
		ice_rough = mix(0.07, 0.03, thaw) + rime * 0.5 + scratches * 0.22 + skin.r * 0.05;
	}

	// Water.
	vec3 water_through = vec3(0.0);
	if (liquid > 0.0) {
		vec2 spot = floor_point.xz;
		float focus = min(
			texture(caustic_map, spot / 3.4 + vec2(TIME * 0.012, TIME * 0.008)).r,
			texture(caustic_map, spot / 4.3 + vec2(0.4 - TIME * 0.010, TIME * 0.011)).r);
		vec3 picture = textureLod(screen, look, 0.0).rgb;
		float submerged = smoothstep(0.0, 0.05, world_position.y - floor_point.y);
		picture *= mix(1.0, 0.74 + smoothstep(0.02, 0.5, focus) * 0.85 * exp(-path * 1.2), submerged);
		water_through = picture * exp(-vec3(1.5, 0.75, 0.6) * path);
	}

	vec3 through = mix(ice_through, water_through, liquid);
	vec3 matter = mix(ice_albedo, vec3(0.004, 0.006, 0.007), liquid);
	float facing = clamp(dot(normal, to_eye), 0.0, 1.0);
	float mirror = 0.02 + 0.98 * pow(1.0 - facing, 5.0);
	through *= 1.0 - mirror;
	if (mirror > 0.03) {
		vec3 way = reflect(-to_eye, normalize(mix(vec3(0.0, 1.0, 0.0), normal, 0.55)));
		way.y = abs(way.y);
		vec4 room = mirrored(world_position, way, PROJECTION_MATRIX * VIEW_MATRIX,
				INV_PROJECTION_MATRIX, INV_VIEW_MATRIX, hash12(FRAGCOORD.xy));
		float polish = 1.0 - smoothstep(0.1, 0.5, mix(ice_rough, 0.025, liquid));
		through += room.rgb * room.w * mirror * polish;
	}
	vec3 weights = vec3(0.2126, 0.7152, 0.0722);
	float amount = clamp(chroma, 0.0, 1.5);
	ALBEDO = clamp(mix(vec3(dot(matter, weights)), matter, amount), vec3(0.0), vec3(1.0));
	float band = 0.5 + 0.5 * sin((dot(world_position, flow_plane.xyz) - flow_plane.w) * 9.0 - TIME * 14.0);
	// Moving time runs along the fractures.
	vec3 flow = flow_color.rgb * flow_amount * band * (0.03 + veins * 1.8);
	EMISSION = mix(vec3(dot(through, weights)), through, amount) + flow;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	ROUGHNESS = clamp(mix(ice_rough, 0.025, liquid), 0.02, 1.0);
	SPECULAR = 0.25;
}
