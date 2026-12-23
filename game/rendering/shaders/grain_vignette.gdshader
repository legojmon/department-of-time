// Department of Time - film grain and vignette (rendering/post/post_overlay.tscn).
//
// Drawn over the whole screen with blend_mul, so it costs one full-screen pass and no screen
// copy: the image is multiplied by (vignette x grain). The grain is the fine, even grain of
// silver-gelatin print paper (docs/art/style-bible.md section 2): strongest in the mid-tones
// is approximated by keeping it shallow. It moves at 24 frames per second and freezes in
// dead zones (global dead_zone = 1).
shader_type canvas_item;
render_mode blend_mul, unshaded;

global uniform float dead_zone;

uniform float grain_amount : hint_range(0.0, 0.3) = 0.04;
uniform float grain_size : hint_range(0.5, 4.0) = 1.3;        // screen pixels per grain cell
uniform float grain_fps : hint_range(1.0, 60.0) = 24.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.32;
uniform float vignette_radius : hint_range(0.2, 1.5) = 0.78;  // where darkening starts
uniform float vignette_softness : hint_range(0.05, 1.5) = 0.75;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Two hashed cells blended: roughly Gaussian, finer than one pixel per cell.
float grain(vec2 pixel, float frame) {
	vec2 cell = floor(pixel / grain_size);
	vec2 offset = vec2(frame * 17.13, frame * 31.71);
	float a = hash12(cell + offset);
	float b = hash12(cell * 1.37 + offset.yx + 11.0);
	return (a + b) * 0.5;
}

void fragment() {
	vec2 pixel = FRAGCOORD.xy;
	float frame = dead_zone > 0.5 ? 0.0 : floor(TIME * grain_fps);
	float g = grain(pixel, frame);
	vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	vec2 c = (SCREEN_UV - 0.5) * 2.0 * vec2(aspect.x / max(aspect.x, 1.0), 1.0);
	float r = length(c);
	float vignette = 1.0 - vignette_strength * smoothstep(vignette_radius, vignette_radius + vignette_softness, r);
	// blend_mul cannot brighten (the canvas clamps the factor to 1), so the grain sits wholly
	// below 1: even over the whole frame, at the price of a mean darkening of grain_amount.
	float grain_mul = 1.0 - grain_amount * 2.0 * g;
	COLOR = vec4(vec3(vignette * grain_mul), 1.0);
}
