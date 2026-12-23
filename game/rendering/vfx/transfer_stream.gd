class_name TransferStream
extends MultiMeshInstance3D
## SUPERSEDED (owner decision C22, docs/DECISIONS.md): the transfer between two ports is drawn
## by [code]TimeArc[/code] (branch [code]wave/time-arc[/code],
## [code]rendering/vfx/time_arc/[/code]). This mote stream is kept only as a cheap fallback
## and is not developed further; new code should not use it.
## [br][br]
## Motes of colour streaming from the giving object's port to the receiving object's port
## while a transfer runs. A [MultiMesh] of [member count] quads animated wholly on the GPU;
## [method set_amount] sets the share of motes alive (follow the transfer rate with it).

const _SHADER: Shader = preload("res://rendering/shaders/transfer_stream.gdshader")
## Seconds the stream takes to fade out after [method end].
const FADE_SECONDS: float = 0.4

static var _material: ShaderMaterial

## Number of motes; a few hundred at most.
@export_range(8, 512, 1) var count: int = 448

var _amount: float = 0.0
var _target: float = 0.0


func _ready() -> void:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = _SHADER
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = count
	for i: int in count:
		mm.set_instance_transform(i, Transform3D())
	multimesh = mm
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	set_instance_shader_parameter(&"stream_count", float(count))
	visible = false
	set_process(false)


## Starts a stream from [param from] to [param to] (world positions of the two ports) in the
## giving object's [param color]. Starts empty; raise it with [method set_amount].
func begin(from: Vector3, to: Vector3, color: Color) -> void:
	set_instance_shader_parameter(&"stream_color", color)
	set_endpoints(from, to)
	_amount = 0.0
	_target = 0.0
	_push()
	visible = true


## Moves the two ends of the stream.
func set_endpoints(from: Vector3, to: Vector3) -> void:
	var length: float = from.distance_to(to)
	var bend: Vector3 = Vector3.UP * clampf(length * 0.18, 0.05, 0.8)
	set_instance_shader_parameter(&"stream_from", from)
	set_instance_shader_parameter(&"stream_to", to)
	set_instance_shader_parameter(&"stream_bend", bend)
	var box: AABB = AABB(from, Vector3.ZERO).expand(to).expand((from + to) * 0.5 + bend)
	custom_aabb = AABB(
		global_transform.affine_inverse() * box.position - Vector3.ONE * 0.3,
		box.size + Vector3.ONE * 0.6
	)


## Share of motes alive, 0..1.
func set_amount(amount: float) -> void:
	_amount = clampf(amount, 0.0, 1.0)
	_target = _amount
	set_process(false)
	_push()


## Fades the stream out.
func end() -> void:
	_target = 0.0
	set_process(true)


func _process(delta: float) -> void:
	_amount = move_toward(_amount, _target, delta / FADE_SECONDS)
	_push()
	if _amount == _target:
		set_process(false)
		visible = _amount > 0.0


func _push() -> void:
	set_instance_shader_parameter(&"stream_amount", _amount)
