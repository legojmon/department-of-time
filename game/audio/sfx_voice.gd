class_name SfxVoice
extends AudioStreamPlayer3D
## One place in the room that a sound comes from. The [SfxDirector] keeps a pool of these for
## one-shots; with [method hold] it is a loop that swells and dies away with
## [member wanted] instead of switching on and off.

## Level a loop moves to, 0 (silent, then stopped) to 1 (its trim in the mix).
var wanted: float = 0.0
## Seconds a loop takes to swell from nothing and to die away.
var attack_s: float = 0.08
var release_s: float = 0.18

var _bank: SfxBank
var _loop_id: StringName = &""
var _level: float = 0.0


func _init() -> void:
	attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	max_db = 3.0


## Sets how far the sound carries: [param reach] is the distance in metres at which it has
## its level in the mix, the distance at which it is gone, and the frequency above which
## distance and walls dull it.
func set_reach(reach: Vector3) -> void:
	unit_size = reach.x
	max_distance = reach.y
	attenuation_filter_cutoff_hz = reach.z


## Makes this the loop [param id], take [param index], silent until [member wanted] rises.
func hold(bank: SfxBank, id: StringName, index: int, reach: Vector3) -> void:
	_bank = bank
	_loop_id = id
	stream = bank.take_at(id, index)
	bus = SfxCatalog.bus(id)
	set_reach(reach)
	set_process(true)


## Current level of the loop, 0 to 1.
func level() -> float:
	return _level


func _ready() -> void:
	# Not in _init: a node with a _process has it switched on again when it enters the tree,
	# and a one-shot that ran it would stop itself in its first frame.
	set_process(not _loop_id.is_empty())


func _process(delta: float) -> void:
	advance(delta)


## Moves the loop towards [member wanted] by [param delta] seconds; does nothing for a one-shot.
func advance(delta: float) -> void:
	if _loop_id.is_empty():
		return
	var seconds: float = attack_s if wanted > _level else release_s
	_level = move_toward(_level, clampf(wanted, 0.0, 1.0), delta / maxf(seconds, 0.001))
	if _level <= 0.0:
		if playing:
			stop()
		return
	volume_db = SfxCatalog.mix_db(_loop_id) + linear_to_db(_level)
	if not playing and is_inside_tree():
		play(_bank.loop_start(stream))
