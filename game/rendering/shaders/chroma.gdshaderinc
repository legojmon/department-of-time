// Department of Time - shared surface code for the monochrome world and its chroma objects.
//
// Colour is time: the world is a silver-gelatin photograph and only registered objects keep
// their colour, in proportion to the time they hold. Albedo and emission are desaturated in
// linear space with Rec.709 luminance *before* lighting, so lights, shadows, lightmaps, probes
// and mirrors stay physically correct and neutral (docs/tech/adr/0004-chroma-master-shader.md).
// Included by world_mono.gdshader, chroma_object.gdshader and ghost.gdshader.

#ifndef DOT_CHROMA_INC
#define DOT_CHROMA_INC

// Project shader globals (Project Settings > Shader Globals).
// world_chroma: floor of the saturation everywhere (cutscenes, endings, debug). 0 in play.
// world_tint: the 2 % temperature of the grey world: warm in living rooms, cool in dead zones.
//             Multiplies the grey part only, so an object's own colour is never tinted.
global uniform float world_chroma;
global uniform vec3 world_tint;

const vec3 DOT_LUMA = vec3(0.2126, 0.7152, 0.0722);

// Rec.709 relative luminance of a linear colour.
float dot_luma(vec3 c) {
	return dot(c, DOT_LUMA);
}

// Linear albedo at saturation k: 0 = luminance-preserving grey with the world tint,
// 1 = the authored colour, above 1 over-saturated. Kept in [0, 1] (albedo energy).
vec3 dot_chroma_albedo(vec3 c, float k) {
	vec3 grey = vec3(dot_luma(c)) * world_tint;
	return clamp(mix(grey, c, k), vec3(0.0), vec3(1.0));
}

// Linear emission at saturation k (HDR, only kept non-negative).
vec3 dot_chroma_emission(vec3 c, float k) {
	vec3 grey = vec3(dot_luma(c)) * world_tint;
	return max(mix(grey, c, k), vec3(0.0));
}

// ---- noise -------------------------------------------------------------------------------

float dot_hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

// Smooth 3D value noise in [0, 1].
float dot_value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = mix(dot_hash13(i), dot_hash13(i + vec3(1.0, 0.0, 0.0)), u.x);
	float b = mix(dot_hash13(i + vec3(0.0, 1.0, 0.0)), dot_hash13(i + vec3(1.0, 1.0, 0.0)), u.x);
	float c = mix(dot_hash13(i + vec3(0.0, 0.0, 1.0)), dot_hash13(i + vec3(1.0, 0.0, 1.0)), u.x);
	float d = mix(dot_hash13(i + vec3(0.0, 1.0, 1.0)), dot_hash13(i + vec3(1.0, 1.0, 1.0)), u.x);
	return mix(mix(a, b, u.y), mix(c, d, u.y), u.z);
}

// Two octaves of value noise in [0, 1].
float dot_noise2(vec3 p) {
	return dot_value_noise(p) * 0.65 + dot_value_noise(p * 2.13 + 17.1) * 0.35;
}

// ---- triplanar mapping -------------------------------------------------------------------

// Blend weights for the three projection planes from a unit normal.
vec3 dot_triplanar_weights(vec3 n, float sharpness) {
	vec3 w = pow(abs(n), vec3(sharpness));
	return w / max(w.x + w.y + w.z, 0.00001);
}

// Samples tex on the planes facing X (zy), Y (xz) and Z (xy) at position p (in tiles).
// A macro, not a function: a sampler argument must keep one filter and hint per function.
#define DOT_TRIPLANAR(tex, p, w) (texture(tex, (p).zy) * (w).x + texture(tex, (p).xz) * (w).y + texture(tex, (p).xy) * (w).z)

// Unpacks a tangent-space normal map texel. The blue channel is rebuilt because Godot may
// store normal maps as two-channel (RGTC) textures.
vec3 dot_unpack_normal(vec4 texel, float strength) {
	vec2 xy = (texel.xy * 2.0 - 1.0) * strength;
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}

// Triplanar normal mapping with the whiteout blend: returns the perturbed unit normal in the
// same space as n and p (world space for static geometry, object space for props).
vec3 dot_triplanar_normal(sampler2D tex, vec3 p, vec3 n, vec3 w, float strength) {
	vec3 s = vec3(n.x < 0.0 ? -1.0 : 1.0, n.y < 0.0 ? -1.0 : 1.0, n.z < 0.0 ? -1.0 : 1.0);
	vec3 tx = dot_unpack_normal(texture(tex, p.zy), strength);
	vec3 ty = dot_unpack_normal(texture(tex, p.xz), strength);
	vec3 tz = dot_unpack_normal(texture(tex, p.xy), strength);
	tx.x *= s.x;
	ty.x *= s.y;
	tz.x *= -s.z;
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	return normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
}

// ---- panel joints ------------------------------------------------------------------------

// A grid of cast or clad panels on a flat surface: where the joints are, how the surface
// tilts into them and which panel a point is on.
struct DotPanel {
	float joint;    // 0 on the panel face .. 1 in the joint
	vec2 tilt;      // slope of the bevel along the two plane axes, towards the nearest joint
	float tone;     // -1 .. 1, constant over one panel
};

// The plane a flat world surface with unit normal n lies in: walls run along X or Z and up
// Y, floors and ceilings along X and Z. Returns the plane coordinates of p in metres.
vec2 dot_panel_plane(vec3 p, vec3 n, out vec3 axis_u, out vec3 axis_v) {
	vec3 a = abs(n);
	if (a.y >= a.x && a.y >= a.z) {
		axis_u = vec3(1.0, 0.0, 0.0);
		axis_v = vec3(0.0, 0.0, 1.0);
		return p.xz;
	}
	if (a.x >= a.z) {
		axis_u = vec3(0.0, 0.0, 1.0);
		axis_v = vec3(0.0, 1.0, 0.0);
		return p.zy;
	}
	axis_u = vec3(1.0, 0.0, 0.0);
	axis_v = vec3(0.0, 1.0, 0.0);
	return p.xy;
}

// Panel grid at plane position q (metres) for panels of size metres, joints joint_width wide
// with a bevel of bevel_width beside them. Joints thinner than a pixel keep one pixel of
// width and fade instead, so distant walls do not shimmer.
DotPanel dot_panel(vec2 q, vec2 size, float joint_width, float bevel_width) {
	DotPanel panel;
	vec2 g = q / size;
	vec2 cell = floor(g);
	vec2 f = g - cell;
	vec2 d = min(f, 1.0 - f) * size;
	vec2 px = max(fwidth(q), vec2(0.00001));
	vec2 half_width = vec2(joint_width * 0.5);
	vec2 w = max(half_width, px);
	vec2 stripe = (1.0 - smoothstep(w - px, w + px, d)) * (half_width / w);
	panel.joint = clamp(max(stripe.x, stripe.y), 0.0, 1.0);
	vec2 towards = sign(f - 0.5);
	vec2 slope = 1.0 - smoothstep(half_width, half_width + vec2(bevel_width), d);
	panel.tilt = towards * slope * clamp(vec2(bevel_width) / px, 0.0, 1.0) * (1.0 - panel.joint);
	panel.tone = dot_hash13(vec3(cell, 7.31)) * 2.0 - 1.0;
	return panel;
}

// ---- grime -------------------------------------------------------------------------------

// Dirt mask in [0, 1]: a tiling texture, stronger towards the floor. base is the share applied
// at any height; below floor_y + height the mask fades in fully.
float dot_grime_mask(float tex_value, float height_above_floor, float height, float base) {
	float low = 1.0 - smoothstep(0.0, max(height, 0.001), height_above_floor);
	return clamp(tex_value * mix(base, 1.0, low), 0.0, 1.0);
}

#endif
