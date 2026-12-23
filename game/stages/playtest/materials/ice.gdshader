shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

// The frozen basin of B1-10. Lamps under the ice stay readable through it; `melt` (0 frozen
// hard, 1 about to go) clears the frost, opens the cracks and wets the surface.

uniform vec3 tint : source_color = vec3(0.5, 0.78, 0.9);
uniform float melt : hint_range(0.0, 1.0) = 0.0;
// A lamp frozen in below the surface: its light is scattered by the ice into a soft glow at
// the place it is seen through the surface.
uniform vec3 glow_at = vec3(0.0, -1.0, 0.0);
uniform vec3 glow_color : source_color = vec3(1.0, 0.55, 0.25);
uniform float glow_energy : hint_range(0.0, 8.0) = 0.0;
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;

instance uniform float chroma = 1.0;
instance uniform float flow_amount = 0.0;
instance uniform vec4 flow_color : source_color = vec4(1.0);
instance uniform vec4 flow_plane = vec4(0.0, 1.0, 0.0, -100000.0);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float crack(vec2 at) {
	float field = texture(noise_map, at).r + 0.5 * texture(noise_map, at * 2.7 + 0.31).r;
	// Never thinner than a pixel, and fainter instead, so distant cracks do not sparkle.
	float width = mix(0.012, 0.03, melt);
	float drawn = max(width, fwidth(field) * 1.5);
	return (1.0 - smoothstep(0.0, drawn, abs(field - 0.76))) * width / drawn;
}

void fragment() {
	vec2 at = world_position.xz;
	float frost = texture(noise_map, at * 0.11).r * 0.6 + texture(noise_map, at * 0.53).r * 0.4;
	// Cracks on the surface and a fainter set deeper down, shifted by the view for depth.
	vec3 view = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float lines = crack(at * 0.17);
	float deep = crack(at * 0.17 - view.xz / max(view.y, 0.25) * 0.05 + 0.4);
	vec3 base = mix(tint * 0.22, tint * 0.85, frost * mix(0.75, 0.3, melt));
	// Frost whitens the frozen floor in patches; water has none.
	float rime = smoothstep(0.35, 0.8, frost) * (1.0 - smoothstep(0.45, 0.9, melt));
	base = mix(base, vec3(0.72, 0.82, 0.86), rime * 0.75);
	base += tint * (lines * 0.5 + deep * 0.18);
	float luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = clamp(mix(vec3(luma), base, clamp(chroma, 0.0, 1.5)), vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(0.16 + frost * 0.34 + rime * 0.3, 0.05, melt);
	SPECULAR = 0.6;
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALPHA = clamp(mix(0.95, mix(0.72, 0.5, melt), facing) + lines * 0.2, 0.0, 1.0);
	float along = dot(world_position, flow_plane.xyz) - flow_plane.w;
	float band = smoothstep(0.55, 1.0, 0.5 + 0.5 * sin(along * 9.0 - TIME * 18.0));
	// Distance from the lamp to the sight line once it is bent into the ice.
	vec3 inward = normalize(vec3(-view.x / 1.31, -max(view.y, 0.12), -view.z / 1.31));
	vec3 to_lamp = glow_at - world_position;
	float miss = length(to_lamp - inward * max(dot(to_lamp, inward), 0.0));
	float halo = exp(-miss * miss * 2.2) + 0.35 * exp(-miss * 1.1);
	vec3 glow = glow_color * glow_energy * halo * (0.55 + 0.6 * frost + lines) * (1.0 - melt);
	EMISSION = flow_color.rgb * flow_amount * (0.1 + 0.6 * band) + glow;
}
