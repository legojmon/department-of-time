// Viewmodel projection shared by the T-01 shader materials: the same two controls BaseMaterial3D
// offers as use_fov_override and use_z_clip_scale. The tool is drawn with its own field of view
// (it does not stretch when the player changes the camera FOV) and its depth is squeezed towards
// the near plane, so it never clips into a wall the player is pressed against.

// Off for a third-person or mirror copy of the tool: plain camera projection.
uniform bool viewmodel = true;
uniform float fov_override : hint_range(1.0, 179.0, 0.1) = 52.0;
uniform float z_clip_scale : hint_range(0.01, 1.0, 0.01) = 0.3;

// Projection with the viewmodel field of view (same aspect ratio and clip planes).
mat4 viewmodel_projection(mat4 projection) {
	float flip = sign(projection[1][1]);
	float aspect = abs(projection[1][1] / projection[0][0]);
	float focal = 1.0 / tan(radians(fov_override) * 0.5);
	projection[0][0] = focal / aspect;
	projection[1][1] = focal * flip;
	return projection;
}

// Squeezes clip-space depth towards the near plane (reverse Z: near is w).
vec4 viewmodel_clip(vec4 clip) {
	clip.z = mix(clip.w, clip.z, z_clip_scale);
	return clip;
}

// Clip-space position of a vertex. A shader that writes POSITION must write it on every path
// (the engine then skips its own transform), so this also covers the plain, non-viewmodel case.
vec4 viewmodel_position(mat4 projection, mat4 modelview, vec3 vertex) {
	if (!viewmodel) {
		return projection * modelview * vec4(vertex, 1.0);
	}
	return viewmodel_clip(viewmodel_projection(projection) * modelview * vec4(vertex, 1.0));
}
