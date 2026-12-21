// Greyscale world material of the exterior kits: one material draws every kit piece.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

#include "exterior_mono.gdshaderinc"
