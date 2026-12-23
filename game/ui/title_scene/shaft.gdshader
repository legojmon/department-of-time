// The one shaft of light: wet air lit inside a slanted cylinder, summed along the view ray and
// cut off where something stands in the way.
shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

#include "res://ui/title_scene/title_view.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform float strength = 0.085;
uniform float reach = 11.0;
uniform int steps : hint_range(2, 16) = 8;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 origin = CAMERA_POSITION_WORLD;
	vec3 ray = normalize(world - origin);
	float raw = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float limit = length(seen.xyz / seen.w);
	// The ray against the cylinder.
	float radius = LIGHT_RADIUS * 1.05;
	vec3 rel = origin - LIGHT_POOL;
	vec3 d = ray - LIGHT_TOWARDS * dot(ray, LIGHT_TOWARDS);
	vec3 o = rel - LIGHT_TOWARDS * dot(rel, LIGHT_TOWARDS);
	float a = max(dot(d, d), 1e-5);
	float b = dot(d, o);
	float under = b * b - a * (dot(o, o) - radius * radius);
	if (under <= 0.0) {
		discard;
	}
	float root = sqrt(under);
	float near = max((-b - root) / a, 0.0);
	float far = min((-b + root) / a, limit);
	if (far <= near) {
		discard;
	}
	float stride = (far - near) / float(steps);
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float sum = 0.0;
	for (int i = 0; i < steps; i++) {
		vec3 p = origin + ray * (near + (float(i) + jitter) * stride);
		float along = dot(p - LIGHT_POOL, LIGHT_TOWARDS);
		float fade = smoothstep(reach, reach * 0.15, along) * smoothstep(-0.2, 0.3, p.y - LIGHT_POOL.y);
		float cloud = 0.62 + 0.55 * view_noise(p * vec3(1.7, 0.55, 1.7)) * view_noise(p * 3.7 + 9.0) * 2.0;
		sum += in_shaft(p) * fade * cloud;
	}
	ALBEDO = vec3(0.965, 1.0, 1.03) * sum * stride * strength;
}
