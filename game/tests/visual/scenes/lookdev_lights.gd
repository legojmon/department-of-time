class_name LookdevLights
extends RefCounted
## The lights of the look-development chamber (lookdev_builder.gd): two shadowed key lights
## that stay real-time and four baked fills. Nodes are left without an owner; the caller owns
## them.

## Where the corridor key light lands on the chamber floor.
const KEY_TARGET: Vector3 = Vector3(-0.2, 0.0, 0.1)
## One baked fill under each lit ceiling panel.
const FILLS: Array[Vector3] = [
	Vector3(-4.0, 5.7, -2.0),
	Vector3(0.0, 5.7, -2.0),
	Vector3(4.0, 5.7, -2.0),
	Vector3(4.0, 5.7, 2.0),
]


## The "Lights" group: the corridor key at [param key_from], the exhibit wash at
## [param wash_from] aimed at [param wash_at], and the fills.
static func build(key_from: Vector3, wash_from: Vector3, wash_at: Vector3) -> Node3D:
	var lights: Node3D = Node3D.new()
	lights.name = "Lights"
	# Key 1: the corridor light through the doorway (style bible: one corridor light, long
	# shadows, dust in its shaft).
	var key: SpotLight3D = SpotLight3D.new()
	key.name = "CorridorKey"
	key.light_energy = 130.0
	key.spot_range = 18.0
	key.spot_angle = 11.0
	key.spot_angle_attenuation = 0.4
	key.spot_attenuation = 1.1
	key.shadow_enabled = true
	key.shadow_bias = 0.03
	key.shadow_normal_bias = 1.0
	key.light_size = 0.0
	key.light_bake_mode = Light3D.BAKE_DYNAMIC
	key.light_volumetric_fog_energy = 0.7
	key.add_to_group(Quality.KEY_LIGHT_GROUP, true)
	key.transform = Transform3D(Basis.looking_at(KEY_TARGET - key_from, Vector3.UP), key_from)
	lights.add_child(key)
	# Key 2: the wash over the exhibits from the middle light panel, with shadows, so the
	# registered objects get real highlights and contact shadows.
	var wash: SpotLight3D = SpotLight3D.new()
	wash.name = "ExhibitKey"
	wash.light_energy = 22.0
	wash.spot_range = 11.0
	wash.spot_angle = 58.0
	wash.spot_angle_attenuation = 1.6
	wash.spot_attenuation = 0.9
	wash.shadow_enabled = true
	wash.shadow_bias = 0.04
	wash.shadow_normal_bias = 1.2
	wash.shadow_blur = 1.5
	wash.light_size = 0.0
	wash.light_specular = 0.6
	wash.light_bake_mode = Light3D.BAKE_DYNAMIC
	wash.light_volumetric_fog_energy = 0.0
	wash.add_to_group(Quality.KEY_LIGHT_GROUP, true)
	wash.transform = Transform3D(Basis.looking_at(wash_at - wash_from, Vector3.BACK), wash_from)
	lights.add_child(wash)
	# Fills: one baked omni under each lit panel (the panels' own emission bakes too).
	for i: int in FILLS.size():
		var fill: OmniLight3D = OmniLight3D.new()
		fill.name = "PanelFill%d" % i
		fill.light_energy = 1.3 if i < 3 else 0.6
		fill.omni_range = 9.5
		fill.omni_attenuation = 1.0
		# Point-sized on purpose: a static light with a size makes the lightmapper trace its
		# whole ray count per texel for that light's penumbra, and with four such lights the
		# integrated Radeon lost the Vulkan device on every bake (tools/bake/README.md).
		fill.light_size = 0.0
		fill.shadow_enabled = false
		fill.light_specular = 0.3
		fill.light_bake_mode = Light3D.BAKE_STATIC
		fill.light_volumetric_fog_energy = 0.0
		fill.position = FILLS[i]
		lights.add_child(fill)
	return lights
