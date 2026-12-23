class_name CouplingBeam
extends MeshInstance3D
## SUPERSEDED (owner decision C22, docs/DECISIONS.md): the coupling between the T-01 and its
## targets is drawn by [code]TimeArc[/code] (crackling electric arcs, branch
## [code]wave/time-arc[/code], [code]rendering/vfx/time_arc/[/code]). This smooth tube is kept
## only as a cheap fallback and is not developed further; new code should not use it.
## [br][br]
## One coupling beam of the T-01: a bending tube of light from the tool's muzzle to a coupled
## object's port. Use one per coupled object. Blue ([constant PAST_COLOR]) for the past side,
## orange ([constant FUTURE_COLOR]) for the future side.
## [br][br]
## The tube is bent on the GPU; [method set_endpoints] only writes instance uniforms and the
## culling box, so moving the beam every frame is cheap.

## Past (rewind) side: #67BAFF. Same as [constant RenderGlobals.PAST_COLOR].
const PAST_COLOR: Color = RenderGlobals.PAST_COLOR
## Future (advance) side: #FFA659. Same as [constant RenderGlobals.FUTURE_COLOR].
const FUTURE_COLOR: Color = RenderGlobals.FUTURE_COLOR
## Seconds the beam takes to fade in or out.
const FADE_SECONDS: float = 0.12
## Sag of the beam as a share of its length (bends gently downwards like a cable).
const SAG: float = 0.06

const _SHADER: Shader = preload("res://rendering/shaders/coupling_beam.gdshader")

static var _material: ShaderMaterial
static var _tube: CylinderMesh

var _active: bool = false
var _intensity: float = 0.0


func _ready() -> void:
	if _tube == null:
		_tube = CylinderMesh.new()
		_tube.top_radius = 1.0
		_tube.bottom_radius = 1.0
		_tube.height = 1.0
		_tube.radial_segments = 8
		_tube.rings = 32
		_tube.cap_top = false
		_tube.cap_bottom = false
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = _SHADER
	mesh = _tube
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	set_process(false)
	_push_intensity()


## Moves the beam to run from [param from] (the muzzle) to [param to] (the port), world space.
func set_endpoints(from: Vector3, to: Vector3) -> void:
	var length: float = from.distance_to(to)
	var bend: Vector3 = Vector3.DOWN * length * SAG
	set_instance_shader_parameter(&"beam_from", from)
	set_instance_shader_parameter(&"beam_to", to)
	set_instance_shader_parameter(&"beam_bend", bend)
	var box: AABB = AABB(from, Vector3.ZERO).expand(to).expand((from + to) * 0.5 + bend)
	custom_aabb = AABB(
		global_transform.affine_inverse() * box.position - Vector3.ONE * 0.05,
		box.size + Vector3.ONE * 0.1
	)


## Past side (true, blue) or future side (false, orange).
func set_side(past: bool) -> void:
	set_instance_shader_parameter(&"beam_color", PAST_COLOR if past else FUTURE_COLOR)


## Fades the beam in (true) or out (false).
func set_active(on: bool) -> void:
	_active = on
	set_process(true)


func _process(delta: float) -> void:
	_intensity = move_toward(_intensity, 1.0 if _active else 0.0, delta / FADE_SECONDS)
	_push_intensity()
	if _intensity == (1.0 if _active else 0.0):
		set_process(false)


func _push_intensity() -> void:
	visible = _intensity > 0.0
	set_instance_shader_parameter(&"beam_intensity", _intensity)
