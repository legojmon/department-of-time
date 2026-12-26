shader_type spatial;
render_mode unshaded, shadows_disabled;

// An old bureau mirror: what the mirrored camera saw, a little dark, with
// the silver gone in spots along the edges and wiping marks across it.

uniform sampler2D seen : source_color, filter_linear, repeat_disable;
uniform float gain = 0.88;
uniform sampler2D lattice : filter_linear_mipmap, repeat_enable;
uniform vec2 pane_size = vec2(1.0, 1.0);

varying vec2 place;

void vertex() {
	place = VERTEX.xy;
}

float grain(vec2 at) {
	return texture(lattice, at).r;
}

void fragment() {
	vec2 warp = vec2(grain(place * 0.05), grain(place * 0.05 + 0.37)) - 0.5;
	vec2 screen = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + warp * 0.0014;
	vec3 picture = texture(seen, screen).rgb * gain;
	// Metres to the nearest edge: the damp comes in from there.
	vec2 inward = pane_size * 0.5 - abs(place);
	float edge = min(inward.x, inward.y);
	float damp = grain(place * 0.11) * 0.6 + grain(place * 0.43 + 0.2) * 0.4;
	float gone = smoothstep(0.0, 0.05, damp * 0.16 - edge - 0.035);
	float haze = smoothstep(0.35, 0.8, grain(vec2(place.x * 0.02 + place.y * 0.06, place.y * 0.012)));
	picture = mix(picture, vec3(dot(picture, vec3(0.33)) + 0.012), haze * 0.12) + haze * 0.004;
	ALBEDO = mix(picture, picture * 0.12 + 0.004, gone * 0.85);
}
