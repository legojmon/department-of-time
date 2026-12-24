// Department of Time - the reflection of a TimeArc's bolt on the floor: the same ribbon,
// mirrored about the floor by its node and laid on the floor where the eye sees it.
// See time_arc_ribbon.gdshaderinc, which holds the whole shader.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled,
		skip_vertex_transform;

#define TIME_ARC_MIRROR
#include "time_arc_ribbon.gdshaderinc"
