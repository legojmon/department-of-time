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

// Projections with less than this share of the blend are not sampled at all.
const float DOT_TRIPLANAR_CUTOFF = 0.02;

// Blend weights for the three projection planes from a unit normal. Shares below the cutoff
// become exactly 0 and the rest is shifted down to match, so the blend stays continuous and
// flat walls, floors and box props need one projection instead of three.
vec3 dot_triplanar_weights(vec3 n, float sharpness) {
	vec3 w = pow(abs(n), vec3(sharpness));
	w /= max(w.x + w.y + w.z, 0.00001);
	w = max(w - vec3(DOT_TRIPLANAR_CUTOFF), vec3(0.0));
	return w / max(w.x + w.y + w.z, 0.00001);
}

// The position to sample a triplanar texture at, in tiles. Y points down so textures stand
// upright on walls (V runs down a texture), as in StandardMaterial3D.
vec3 dot_triplanar_position(vec3 p, float tile) {
	return p * vec3(1.0, -1.0, 1.0) / tile;
}

// Adds to `result` (a vec4) the samples of tex on the planes facing X (zy), Y (xz) and Z (xy)
// at position p (in tiles). Planes without weight are skipped: where a weight reaches 0 its
// sample no longer counts, so the undefined mip level at the branch edge is never visible.
// A macro, not a function: a sampler argument must keep one filter and hint per function.
#define DOT_TRIPLANAR(result, tex, p, w) \
	if ((w).x > 0.0) { \
		result += texture(tex, (p).zy) * (w).x; \
	} \
	if ((w).y > 0.0) { \
		result += texture(tex, (p).xz) * (w).y; \
	} \
	if ((w).z > 0.0) { \
		result += texture(tex, (p).xy) * (w).z; \
	}

// Unpacks a tangent-space normal map texel. The blue channel is rebuilt because Godot may
// store normal maps as two-channel (RGTC) textures.
vec3 dot_unpack_normal(vec4 texel, float strength) {
	vec2 xy = (texel.xy * 2.0 - 1.0) * strength;
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}

// One plane's share of a triplanar normal map (whiteout blend). t is the unpacked texel (Y+)
// of the plane sampled at dot_triplanar_position(), n the unit surface normal in the mapping
// space. Weight the planes that count and normalise the sum: the perturbed normal in the same
// space. Each function adds the texel's tilt along the plane's own U and against its V, so
// a bump stays a bump on all six sides.
vec3 dot_plane_normal_x(vec3 t, vec3 n) {
	return vec3(abs(t.z) * n.x, n.y + t.y, n.z + t.x);
}

vec3 dot_plane_normal_y(vec3 t, vec3 n) {
	return vec3(n.x + t.x, abs(t.z) * n.y, n.z - t.y);
}

vec3 dot_plane_normal_z(vec3 t, vec3 n) {
	return vec3(n.x + t.x, n.y + t.y, abs(t.z) * n.z);
}

// Normal mapping without vertex tangents: the tangent frame is the gradient of the UV on the
// surface, taken from screen derivatives, so it works on any mesh with a UV and costs nothing
// where it is not called (writing NORMAL_MAP makes the engine interpolate a tangent frame for
// every pixel of the material, about 5 % of a frame in the lookdev chamber). p and n share one
// space. Same orientation as NORMAL_MAP: green points up the texture, against V.
vec3 dot_uv_normal(vec4 texel, float strength, vec3 p, vec3 n, vec2 uv) {
	vec3 dpx = dFdx(p);
	vec3 dpy = dFdy(p);
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec3 px = cross(dpy, n);
	vec3 py = cross(n, dpx);
	float side = dot(dpx, px) < 0.0 ? -1.0 : 1.0;   // screen handedness
	vec3 grad_u = (px * dx.x + py * dy.x) * side;
	vec3 grad_v = (px * dx.y + py * dy.y) * side;
	float longest = max(dot(grad_u, grad_u), dot(grad_v, grad_v));
	if (longest <= 0.0) {
		return n;
	}
	float inv = inversesqrt(longest);
	vec3 t = dot_unpack_normal(texel, strength);
	return normalize(grad_u * (inv * t.x) - grad_v * (inv * t.y) + n * t.z);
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
