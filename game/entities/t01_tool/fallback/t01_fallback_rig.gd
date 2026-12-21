class_name T01FallbackRig
extends Node3D
## The primitive T-01 (brass, porcelain and two vials, assembled in code) wrapped in the rig
## API that [T01RigLink] drives. It is the stand-in that [ViewmodelMotion] and [PlayerBody]
## fall back to when no art rig is given; the hero model comes from the art track through
## [member PlayerController.viewmodel_scene]. Not polished further.
##
## The scene's root transform is the rest pose in eye space (-Z forward, +X right, +Y up),
## as [ViewmodelMotion] expects of any rig. Markers [code]Muzzle_Past[/code],
## [code]Muzzle_Future[/code], [code]Vent_L[/code] and [code]Vent_R[/code] are in the scene.

## First-person materials (own field of view, depth squeeze) and the hand; false builds the
## plain world copy the mirrors see.
@export var view_model: bool = true

## The model being driven.
var model: T01Model

var _levels: PackedFloat32Array = [0.0, 0.0]
var _glow: PackedFloat32Array = [0.0, 0.0]
var _needle: float = 0.0
var _active: bool = false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model = T01ModelBuilder.build(view_model)
	add_child(model)
	model.show_state(0.0, 0.0, false, false, 0.0, 0.0)


func _process(delta: float) -> void:
	model.show_state(
		_levels[0],
		_levels[1],
		_glow[0] > 0.01,
		_glow[1] > 0.01,
		_needle if _active else 0.0,
		delta
	)


## Shows [param fill] (0..1 of the target's lifeline) in the vial of [param side].
func set_level(side: int, fill: float) -> void:
	_levels[clampi(side, 0, 1)] = clampf(fill, 0.0, 1.0)


## Shows the transfer rate [param value] (0..1) on the dial.
func set_needle(value: float) -> void:
	_needle = clampf(value, 0.0, 1.0)


## Lights the crystal of [param side] by [param amount] (0..1): that side holds a target.
func set_tip_glow(side: int, amount: float) -> void:
	_glow[clampi(side, 0, 1)] = clampf(amount, 0.0, 1.0)


## Time is flowing ([param active]): the rotor spins and the trigger is pulled.
func set_transfer_active(active: bool) -> void:
	_active = active


## A target latched on [param side]: its crystal flashes.
func play_latch(side: int) -> void:
	if model != null:
		model.flash(side == 0)


## A transfer started: both crystals flash.
func play_recoil() -> void:
	if model != null:
		model.flash(true)
		model.flash(false)


## Levels last set, index 0 past and 1 future (for tests).
func levels() -> PackedFloat32Array:
	return _levels
