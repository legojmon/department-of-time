// The same material for the copies mirrored below the wet road (the reflections): shaded as
// their twins above the ground, without specular highlights and without received shadows.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled, shadows_disabled;

#define MIRROR
#include "exterior_mono.gdshaderinc"
