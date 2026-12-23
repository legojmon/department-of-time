shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Clean cast-concrete panels for the tall Portal-like rooms (DECISIONS C19): large panels
// with dark recessed joints in world space, a faint per-panel value shift and a few form-tie
// holes, so the scale of a wall reads at a glance. A scanned surface (its brightness only)
// gives the grain, and walls can carry the glossy enamel band every bureau corridor has up to
// waist height, chipped along its top edge. Black and white only.

uniform vec3 base_color : source_color = vec3(0.62, 0.62, 0.6);
uniform vec2 panel_size = vec2(2.4, 1.2);
uniform float joint_width = 0.011;
uniform float joint_darkness : hint_range(0.0, 1.0) = 0.55;
uniform float panel_variation : hint_range(0.0, 0.3) = 0.07;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.82;
uniform float tie_holes : hint_range(0.0, 1.0) = 1.0;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
// The scanned surface: brightness, normal and roughness, detail_size metres to a tile.
uniform sampler2D detail_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_size = 2.0;
// Average brightness of the scan, so base_color stays the surface's real tone.
uniform float detail_mean = 1.0;
uniform float detail_amount : hint_range(0.0, 1.0) = 0.0;
// Height of the painted band's top edge in world metres; below band_bottom there is none.
uniform float band_top = -100.0;
uniform float band_bottom = -100.0;
uniform float band_value = 0.2;
// Dirty water runs down from the joints of a tall wall.
uniform float stains : hint_range(0.0, 1.0) = 0.0;

// A waxed floor: polished where the machine went, dull and scuffed where people walk.
uniform float wax : hint_range(0.0, 1.0) = 0.0;

// 256 x 256 random values (tools/materials/bake_lattice.py).
uniform sampler2D lattice : filter_linear, repeat_enable, hint_default_white;

varying vec3 world_position;
varying vec3 world_normal;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Value noise from a texture of random texels: the corner values are read by one filtered
// fetch, with the coordinate eased as usual.
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	return textureLod(lattice, (i + f * f * (3.0 - 2.0 * f) + 0.5) / 256.0, 0.0).r;
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = abs(world_normal);
	vec2 uv;
	vec3 along = vec3(1.0, 0.0, 0.0);
	vec3 up = vec3(0.0, 1.0, 0.0);
	bool level = n.y > 0.7;
	if (level) {
		uv = world_position.xz;
		up = vec3(0.0, 0.0, 1.0);
	} else if (n.x > n.z) {
		uv = world_position.zy;
		along = vec3(0.0, 0.0, 1.0);
	} else {
		uv = world_position.xy;
	}
	vec2 cell = uv / panel_size;
	vec2 id = floor(cell);
	vec2 local = fract(cell) * panel_size;
	vec2 edge = min(local, panel_size - local);
	// Far away a joint is thinner than a pixel: it fades instead of turning into a black wire.
	float pixel = max(fwidth(uv.x), fwidth(uv.y));
	float crumble = joint_width * (0.8 + 0.4 * noise(uv * 23.0));
	float near_edge = min(edge.x, edge.y);
	float joint = 1.0 - smoothstep(crumble * 0.5, crumble + pixel, near_edge);
	joint *= clamp(joint_width / max(pixel, 0.0001), 0.0, 1.0);
	float variation = (hash12(id) - 0.5) * 2.0 * panel_variation;
	float grain = (noise(uv * 9.0) * 0.05 + noise(uv * 41.0) * 0.03) * (1.0 - wax);
	grain += 0.03 * wax;
	vec2 tie_grid = vec2(panel_size.x / 4.0, panel_size.y / 2.0);
	vec2 tie_local = mod(local - tie_grid * 0.5, tie_grid) - tie_grid * 0.5;
	float tie = (1.0 - smoothstep(0.012, 0.02, length(tie_local))) * tie_holes;
	if (level) {
		tie = 0.0;
	}
	vec3 colour = base_color * (1.0 + variation + grain - 0.03);
	// Pours and years: broad clouds over many panels, and panels that were patched later.
	float cloud = noise(uv * 0.31 + 5.0) * 0.6 + noise(uv * 0.83) * 0.4;
	colour *= mix(1.0, 0.74 + 0.52 * cloud, wax > 0.0 ? 0.35 : 0.8);
	float patched = level ? 0.0 : step(0.94, hash12(id + 3.7));
	colour *= 1.0 + patched * 0.16;
	colour *= 1.0 - joint * joint_darkness;
	colour *= 1.0 - tie * 0.45;
	float rough = clamp(roughness_value + grain - joint * 0.1, 0.0, 1.0);

	vec2 detail_uv = uv * vec2(1.0, -1.0) / detail_size;
	float scan = dot(texture(detail_albedo, detail_uv).rgb, vec3(0.2126, 0.7152, 0.0722));
	colour *= mix(1.0, clamp(scan / detail_mean, 0.35, 1.7), detail_amount);
	vec3 orm = texture(detail_orm, detail_uv).rgb;
	rough = mix(rough, clamp(rough * (0.55 + 0.6 * orm.g), 0.05, 1.0), detail_amount);
	vec2 bump = (texture(detail_normal, detail_uv).rg * 2.0 - 1.0) * detail_amount;
	// Rounded arrises: the edge of every panel catches the lamp or loses it.
	vec2 toward = sign(local - panel_size * 0.5);
	vec2 arris = smoothstep(vec2(joint_width * 3.5), vec2(joint_width * 0.6), edge);
	bump += toward * arris * (level ? 0.12 : 0.5) * clamp(joint_width / max(pixel, 0.0001), 0.0, 1.0);
	if (wax > 0.0) {
		float traffic = noise(uv * 0.42 + 11.0) * 0.55 + noise(uv * 1.35) * 0.3 + noise(uv * 5.0) * 0.15;
		// The buffing machine leaves overlapping arcs.
		vec2 turn = mod(uv + vec2(noise(uv * 0.5), 0.0), 0.9) - 0.45;
		float arcs = 0.5 + 0.5 * sin(length(turn) * 95.0);
		float dull = smoothstep(0.42, 0.68, traffic);
		float shine = mix(0.07 + arcs * 0.03, 0.3, dull) + (orm.g - 0.5) * 0.12;
		rough = mix(rough, clamp(shine + joint * 0.3, 0.06, 1.0), wax);
		colour *= 1.0 - wax * dull * 0.16;
		bump *= mix(1.0, 0.1, wax);
	}

	if (stains > 0.0 && !level) {
		float run = noise(vec2(uv.x * 0.9, uv.y * 0.12)) * (0.55 * noise(vec2(uv.x * 6.0, uv.y * 0.3 + 7.0)) + 0.45 * noise(vec2(uv.x * 19.0, uv.y * 0.6)));
		colour *= 1.0 - stains * smoothstep(0.22, 0.8, run) * 0.4;
		// Rust water under some of the form ties.
		vec2 tie_id = floor((uv + tie_grid * 0.5) / tie_grid);
		float below = -tie_local.y;
		float streak = (1.0 - smoothstep(0.004, 0.022, abs(tie_local.x + 0.006 * sin(uv.y * 31.0))))
				* step(0.0, below) * exp(-below * 5.5) * step(0.7, hash12(tie_id + 1.9));
		colour *= 1.0 - stains * tie_holes * streak * 0.5;
	}
	if (!level && world_position.y < band_top + 0.05 && world_position.y > band_bottom) {
		// Paint: it covers the scan's grain, shines, and is knocked off where trolleys pass.
		float ragged = band_top + (noise(uv * vec2(3.0, 1.0)) - 0.5) * 0.012;
		float inside = 1.0 - smoothstep(ragged - 0.004, ragged + 0.004, world_position.y);
		float wear = noise(uv * 14.0) * 0.6 + noise(uv * 47.0) * 0.4;
		float knocks = 0.09 * exp(-abs(world_position.y - band_top) * 14.0)
				+ 0.07 * exp(-abs(world_position.y - band_bottom - 0.22) * 9.0);
		float chipped = smoothstep(0.88 - knocks * 1.5, 0.91 - knocks * 1.5, wear);
		float paint = inside * (1.0 - chipped);
		float sheen = 0.94 + 0.12 * noise(uv * 1.7);
		colour = mix(colour, vec3(band_value) * sheen * (1.0 - joint * 0.35), paint);
		rough = mix(rough, 0.3 + 0.12 * noise(uv * 6.0), paint);
		bump *= mix(1.0, 0.35, paint);
	}
	vec3 surface = normalize(along * bump.x + up * bump.y + world_normal);
	NORMAL = normalize((VIEW_MATRIX * vec4(surface, 0.0)).xyz);
	ALBEDO = colour;
	ROUGHNESS = rough;
	METALLIC = metallic_value;
	SPECULAR = mix(0.4, 1.0, wax);
}
