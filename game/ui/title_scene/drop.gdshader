// A hanging rain drop close to the eye. Each quad is a true lens: the ray is bent as a ball of
// water bends it and looks up the panorama, so every drop holds the street upside down.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://ui/title_scene/title_view.gdshaderinc"

uniform sampler2D panorama : filter_linear, repeat_enable;
uniform float exposure = 2.0;
// Metres fallen since time started, and the length smeared by one exposure.
uniform float fallen = 0.0;
uniform float smear = 0.0;
uniform float lamp = 0.0;
uniform float column = 2.4;
uniform float column_floor = -0.16;

varying vec3 centre;
varying vec3 corner;
varying flat float seed;
varying flat float blur;
varying flat float thinning;
// A touched drop rings: how strongly, and where in its swing.
varying flat vec2 ringing;

void vertex() {
	// Custom: radius, seed, blur, 1 when the drop hangs from the gutter rather than falling.
	vec3 at = MODEL_MATRIX[3].xyz;
	float height = at.y - column_floor;
	float radius = INSTANCE_CUSTOM.x;
	seed = INSTANCE_CUSTOM.y;
	blur = INSTANCE_CUSTOM.z;
	// Colour: where the player has pushed it (sideways, up), then the ringing.
	ringing = COLOR.zw;
	at.y = mix(mod(height - fallen, column) + column_floor, at.y, INSTANCE_CUSTOM.w);
	float falling = 1.0 - INSTANCE_CUSTOM.w;
	float stretch = 1.0 + falling * smear / (radius * 2.0);
	thinning = 1.0 / sqrt(stretch);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	at += right * COLOR.x + up * COLOR.y;
	float grow = 1.0 + blur * 0.9;
	vec2 p = VERTEX.xy * 2.0;
	corner = vec3(p * grow, 0.0);
	// Falling drops are a little flatter than round; hanging ones a little longer.
	float tall = mix(0.93, 1.16, INSTANCE_CUSTOM.w);
	vec3 place = at + (right * p.x + up * p.y * stretch * tall) * radius * grow;
	centre = at;
	VERTEX = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 p = corner.xy;
	// No drop is a perfect ball: a slow wobble frozen in its outline.
	float turn = atan(p.y, p.x);
	float wobble = 1.0 + 0.035 * sin(turn * 2.0 + seed * 40.0) + 0.02 * sin(turn * 3.0 + seed * 91.0);
	wobble += ringing.x * (cos(turn * 2.0) * sin(ringing.y) + 0.5 * cos(turn * 3.0) * sin(ringing.y * 1.9));
	float r = length(p) / wobble;
	float soft = max(fwidth(r) * 1.2, blur * 0.9);
	float cover = 1.0 - smoothstep(1.0 - soft, 1.0 + soft * 0.35, r);
	if (cover <= 0.002) {
		discard;
	}
	float b = min(r, 0.998);
	vec2 dir2 = r > 0.0001 ? p / max(length(p), 0.0001) : vec2(0.0);
	float into = asin(b);
	float inside = asin(b / 1.333);
	float bend = 2.0 * (into - inside);
	vec3 view = normalize(centre - CAMERA_POSITION_WORLD);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 outward = right * dir2.x + up * dir2.y;
	vec3 through = normalize(view * cos(bend) - outward * sin(bend));
	vec3 bounced = reflect(view, outward * b - view * sqrt(1.0 - b * b));
	float edge = pow(b, 5.0);
	float fresnel = 0.02 + 0.55 * edge * edge;
	float lod = blur * 4.0;
	vec3 light = textureLod(panorama, panorama_uv(through), lod).rgb * (1.0 - fresnel);
	light += textureLod(panorama, panorama_uv(bounced), 1.0 + lod).rgb * fresnel;
	// The lens gathers: what is seen in a drop is a little brighter than the street itself.
	light *= 1.7;
	// The rim swallows light: the ray leaves towards the ground.
	light *= mix(1.0, 0.55, smoothstep(0.78, 0.99, b));
	// The sun itself, a pinpoint through the drop and another off its shoulder.
	float lit = 0.35 + 3.5 * in_shaft(centre);
	float focus = pow(max(dot(through, LIGHT_TOWARDS), 0.0), 700.0) * 9.0;
	float spark = pow(max(dot(bounced, LIGHT_TOWARDS), 0.0), 260.0) * 2.5;
	light += vec3(focus + spark) * lit;
	if (lamp > 0.001) {
		vec3 to_lamp = normalize(LAMP_AT - centre);
		light += vec3(pow(max(dot(through, to_lamp), 0.0), 900.0) * 7.0 + pow(max(dot(bounced, to_lamp), 0.0), 500.0) * 2.0) * lamp;
	}
	ALBEDO = light * exposure;
	ALPHA = cover * thinning * mix(1.0, 0.55, clamp(blur, 0.0, 1.0));
}
