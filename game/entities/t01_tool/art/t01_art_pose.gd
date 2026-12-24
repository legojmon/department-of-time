extends Node
## Puts a [T01ArtRig] into a fixed state when the scene starts. Used by the capture scenes under
## res://tests/visual/scenes (t01_art_*.tscn) and handy for look-dev in the editor; the game
## drives the rig from T01Tool instead.

@export var rig: T01ArtRig
@export_range(0.0, 1.0, 0.01) var past_level: float = 0.55
@export_range(0.0, 1.0, 0.01) var future_level: float = 1.0
@export_range(0.0, 1.0, 0.01) var needle: float = 0.7
@export_range(0.0, 1.0, 0.01) var past_glow: float = 0.0
@export_range(0.0, 1.0, 0.01) var future_glow: float = 0.0
@export var transfer_active: bool = false


func _ready() -> void:
	if rig == null:
		push_error("T01ArtPose: no rig assigned")
		return
	rig.set_level(T01ArtRig.Side.PAST, past_level)
	rig.set_level(T01ArtRig.Side.FUTURE, future_level)
	rig.set_needle(needle)
	rig.set_tip_glow(T01ArtRig.Side.PAST, past_glow)
	rig.set_tip_glow(T01ArtRig.Side.FUTURE, future_glow)
	rig.set_transfer_active(transfer_active)
