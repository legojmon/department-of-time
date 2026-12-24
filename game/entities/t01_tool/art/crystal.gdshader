// T-01 emitter crystal: faceted quartz that is clear and colourless at rest and fills with the
// colour of its side (blue past, orange future) as T01ArtRig.set_tip_glow raises `glow`.
//
// The quartz is drawn over what is behind it: the screen is sampled with a small offset along
// the facet normal (a cheap refraction), tinted slightly milky, and the facets that turn away
// from the eye brighten like the inside of a cut stone. Sharp speculars come from the lights.
shader_type spatial;
render_mode cull_back, shadows_disabled;

#include "viewmodel.gdshaderinc"

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
// Brightness of a fully charged crystal (HDR, so the glow pass picks it up).
uniform float glow_energy : hint_range(0.0, 32.0) = 7.0;
uniform float rim_power : hint_range(0.5, 8.0) = 2.2;
// How far the background shifts behind a facet, in screen UV units.
uniform float refraction : hint_range(0.0, 0.1) = 0.03;
// Share of the surface that is cloudy mineral instead of see-through.
uniform float milkiness : hint_range(0.0, 1.0) = 0.07;

instance uniform vec3 glow_color : source_color = vec3(0.404, 0.729, 1.0);
instance uniform float glow : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	POSITION = viewmodel_position(PROJECTION_MATRIX, MODELVIEW_MATRIX, VERTEX);
}

void fragment() {
	vec3 normal = normalize(NORMAL);
	float facing = clamp(dot(normal, normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, rim_power);
	// Two looks through the stone: straight through with a small shift, and a mirrored one for
	// the light bouncing off the far facets. Each facet shifts differently, so the cut shows.
	vec3 through = textureLod(screen_texture, SCREEN_UV + normal.xy * refraction, 1.0).rgb;
	vec3 bounced = textureLod(screen_texture, SCREEN_UV - normal.xy * refraction * 3.0, 2.5).rgb;
	vec3 behind = mix(through, bounced, 0.35 + 0.3 * rim) * 1.12 + vec3(0.012);
	// Quartz scatters very little: a thin milky veil, denser where a facet turns away.
	float clouded = clamp(milkiness + rim * 0.3, 0.0, 1.0);
	ALBEDO = vec3(0.86, 0.88, 0.9) * clouded * 0.25;
	METALLIC = 0.0;
	ROUGHNESS = 0.04;
	SPECULAR = 1.0;
	// The charge sits in the core and bleeds out to the edges of the facets.
	float core = mix(1.0, 0.45, rim);
	vec3 charge = glow_color * glow * (glow_energy * core + rim * 1.5);
	EMISSION = behind * (1.0 - clouded) * mix(1.0, 0.25, glow) + charge;
}
