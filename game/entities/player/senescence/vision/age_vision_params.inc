// Shared by every pass of the age vision effect (age_vision_effect.gd fills the block).
// Blur amounts are levels of the blur stack: 0 sharp, 0.5 the half-resolution image,
// 1 the smoothed quarter-resolution image.
layout(set = 0, binding = 0, std140) uniform AgeVisionBlock {
	vec4 depth; // x and y turn a depth value into metres (see linear_depth), z near focus limit (dioptres), w blur level per dioptre of defocus
	vec4 blur; // x full-frame blur, y largest near blur, z 1 when any blur is on, w debug view
	vec4 stray; // x haze share, y contrast veil share, z glare boost, w glare threshold
	vec4 burst; // x starburst strength, y streak length (of the view height), z width / height, w streak threshold
	vec4 tint; // rgb light the lens lets through, a unused
	vec4 sepia; // rgb sepia tone, a sepia share
	vec4 field; // x vignette strength, y vignette start radius, z vignette end radius, w floater darkness
	vec4 adapt; // x blend towards brighter, y blend towards darker, z strength, w lowest gain
	vec4 floater[4]; // xy centre (uv), z radius (of the view height), w weight
}
p;

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

// Distance from the camera in metres for a depth buffer value, for a perspective camera:
// x is the projection matrix's w.z, y its z.z (Godot hands effects the reversed-Z matrix).
float linear_depth(float d) {
	return p.depth.x / max(d + p.depth.y, 0.000001);
}

// Blur level of a point at depth buffer value d: presbyopia blurs what is nearer than the
// near point, by the dioptres of focus the eye lacks.
float near_blur(float d) {
	float defocus = max(1.0 / max(linear_depth(d), 0.02) - p.depth.z, 0.0);
	return min(defocus * p.depth.w, p.blur.y);
}
