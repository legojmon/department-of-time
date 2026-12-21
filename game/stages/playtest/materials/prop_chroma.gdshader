shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Registered objects in the play-test room. The world is black and white; a registered
// object carries its colour by its time level (ChromaDriver sets `chroma` per instance):
// 0 is grey, 1 is the full colour, above 1 oversaturated. While time flows through it the
// ChromaDriver also sets the flow uniforms, and bands of the side's colour travel across it.

uniform vec3 albedo_color : source_color = vec3(0.8);
uniform float roughness_value : hint_range(0.0, 1.0) = 0.6;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy : hint_range(0.0, 16.0) = 0.0;
// Pushes the grey towards dark for the 'struck off' heap and for detail parts.
uniform float value_scale : hint_range(0.0, 2.0) = 1.0;

instance uniform float chroma = 1.0;
instance uniform float flow_amount = 0.0;
instance uniform vec4 flow_color : source_color = vec4(1.0);
instance uniform vec4 flow_plane = vec4(0.0, 1.0, 0.0, -100000.0);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = albedo_color * value_scale;
	float luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
	float amount = clamp(chroma, 0.0, 1.5);
	vec3 colour = mix(vec3(luma), base, amount);
	ALBEDO = clamp(colour, vec3(0.0), vec3(1.0));
	ROUGHNESS = roughness_value;
	METALLIC = metallic_value;
	float along = dot(world_position, flow_plane.xyz) - flow_plane.w;
	float band = smoothstep(0.55, 1.0, 0.5 + 0.5 * sin(along * 22.0 - TIME * 18.0));
	vec3 flow = flow_color.rgb * flow_amount * (0.25 + 1.6 * band);
	EMISSION = emission_color * emission_energy + flow;
}
