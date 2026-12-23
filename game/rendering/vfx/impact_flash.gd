class_name ImpactFlash
extends Node3D
## A short flash where a time arc lands on a port: a hot core, an expanding ring and a brief
## real light (no shadows) so the port and its surroundings light up. Call [method flash] for
## each hit; the node is reused.

## Seconds a flash lasts.
const DURATION: float = 0.35
## Radius of the ring at its widest, in metres.
const RADIUS: float = 0.18
## Peak energy of the light.
const LIGHT_ENERGY: float = 2.5

const _SHADER: Shader = preload("res://rendering/shaders/impact_flash.gdshader")

static var _material: ShaderMaterial

var _card: MeshInstance3D
var _light: OmniLight3D
var _age: float = 1.0


func _ready() -> void:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = _SHADER
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(RADIUS * 2.0, RADIUS * 2.0)
	_card = MeshInstance3D.new()
	_card.name = "Card"
	_card.mesh = quad
	_card.material_override = _material
	_card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_card.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_card.extra_cull_margin = RADIUS
	add_child(_card, false, Node.INTERNAL_MODE_FRONT)
	_light = OmniLight3D.new()
	_light.name = "Light"
	_light.omni_range = 1.2
	_light.shadow_enabled = false
	_light.light_bake_mode = Light3D.BAKE_DISABLED
	_light.light_energy = 0.0
	add_child(_light, false, Node.INTERNAL_MODE_FRONT)
	_apply()
	set_process(false)


## Flashes at [param world_position], blue for the past side (true) or orange for the future.
func flash(world_position: Vector3, past: bool) -> void:
	global_position = world_position
	var color: Color = RenderGlobals.side_color(past)
	_card.set_instance_shader_parameter(&"flash_color", color)
	_light.light_color = color
	_age = 0.0
	_apply()
	set_process(true)


func _process(delta: float) -> void:
	_age = minf(_age + delta / DURATION, 1.0)
	_apply()
	if _age >= 1.0:
		set_process(false)


func _apply() -> void:
	var live: bool = _age < 1.0
	_card.visible = live
	_light.visible = live
	_card.set_instance_shader_parameter(&"flash_age", _age)
	_light.light_energy = LIGHT_ENERGY * (1.0 - _age) * (1.0 - _age)
