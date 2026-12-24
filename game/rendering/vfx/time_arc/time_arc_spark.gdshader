// Department of Time - sparks of a TimeArc and of the T-01's muzzle: GPUParticles3D trails,
// additive and unshaded. Each trail is drawn as a streak with a wide head that narrows to
// nothing and fades at its tail. A spark leaves white-hot and cools to the side's colour as its
// particle colour (the process material's ramp) fades. The side's colour is an instance
// uniform, so every emitter in the game shares one material.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled,
		particle_trails;

/** HDR emission of a fresh spark. */
uniform float energy : hint_range(0.0, 64.0) = 9.0;

// Colour of the side (rgb) and brightness (a).
instance uniform vec4 spark_color : source_color = vec4(0.404, 0.729, 1.0, 1.0);

void fragment() {
	// UV.x runs across the trail, UV.y from its head to its tail.
	float along = clamp(1.0 - UV.y, 0.0, 1.0);
	float across = clamp(1.0 - abs(UV.x * 2.0 - 1.0) / max(along, 0.04), 0.0, 1.0);
	along *= along;
	float heat = COLOR.r;
	vec3 hot = mix(spark_color.rgb, vec3(1.0), heat * 0.8);
	ALBEDO = hot * (energy * COLOR.a * across * along * spark_color.a);
}
