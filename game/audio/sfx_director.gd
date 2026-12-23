class_name SfxDirector
extends Node
## Puts the sounds of a stage in their places. One node per stage:
## [codeblock]
## var sfx: SfxDirector = SfxDirector.new()
## add_child(sfx)
## sfx.bind(player, self)  # after the player, the props and the arc presenter exist
## [/codeblock]
## From then on it follows the player's feet, the T-01, the two arcs, the age of every object
## in the stage (see [SfxProps]), what gets knocked over or used (see [SfxThings]) and the
## stage's objectives. Things that move for another
## reason are played by hand with [method play_at] or tied to an objective with
## [method watch_objective].
## [br][br]
## Everything in the room goes through the bus [constant WORLD_BUS], which is where the
## wearer's hearing ages; menus and voices do not.

## A sound was started. For tests, and for captions later.
signal played(id: StringName, position: Vector3)

const WORLD_BUS: StringName = &"World"
const VOICES: int = 20
## Faster than this, in m/s, a step is a running step.
const RUN_FROM: float = 4.2
## Landings slower than this are only the end of a stair; faster than the second one hurt.
## A jump on the spot comes down at about 6 to 7 m/s.
const LAND_FROM: float = 2.0
const LAND_HARD_FROM: float = 8.5
## Half the distance between the feet, in metres.
const FOOT_ASIDE: float = 0.11
## Repeats of one tool sound within this many milliseconds are the same event.
const SAME_EVENT_MS: int = 30
const FADE_SILENT_DB: float = -60.0
## Metres at full level, metres at which it is gone, dulling frequency: by folder and by id.
const REACH: Dictionary[StringName, Vector3] = {
	&"feet": Vector3(1.7, 30.0, 20500.0),
	&"tool": Vector3(0.7, 40.0, 9000.0),
	&"props": Vector3(5.0, 70.0, 5200.0),
	&"arc_attach": Vector3(2.5, 50.0, 8000.0),
	&"arc_release": Vector3(2.0, 40.0, 8000.0),
	&"arc_held": Vector3(1.4, 40.0, 8000.0),
	&"clock_tick": Vector3(1.4, 16.0, 5000.0),
	&"cake_decay": Vector3(1.2, 12.0, 5000.0),
	&"tape_wind": Vector3(2.2, 30.0, 5000.0),
	&"tape_reel": Vector3(1.6, 20.0, 5000.0),
	&"locker_lean": Vector3(3.5, 40.0, 5000.0),
	&"things": Vector3(2.0, 30.0, 6000.0),
	&"lights_sag": Vector3(4.0, 40.0, 6000.0),
}
## Floor names of the scenes, by the steps they get; anything else is concrete.
const FLOORS: Dictionary[StringName, StringName] = {
	&"steel": &"steel",
	&"metal": &"steel",
	&"grate": &"steel",
	&"ice": &"ice",
	&"water": &"water",
}

## How far the room tone's pitch drops while time runs at full rate: the mains sags.
const BED_SAG: float = 0.012
const CEILING_UP: float = 2.2

## Room tone faded in by [method bind]; empty for none.
@export var bed: StringName = &"bed_room"

## The bank the sounds come from.
var bank: SfxBank
## The objects of the room.
var props: SfxProps
## What lies about and can be used.
var things: SfxThings
## Stamps and paper; also what a pause menu inside the stage can use.
var ui: SfxUi

var _player: PlayerController
var _tool: T01Tool
var _stage: StageRoot
var _arcs: T01ArcPresenter
var _voices: Array[SfxVoice] = []
var _started: PackedInt64Array = PackedInt64Array()
var _starts: int = 0
var _last_ms: Dictionary[StringName, int] = {}
var _held: Array[SfxVoice] = []
var _body: SfxVoice
var _tension: SfxVoice
var _lights: SfxVoice
var _was_holding: Array[bool] = [false, false]
var _missed: Array[bool] = [false, false]
var _beds: Array[AudioStreamPlayer] = []
var _bed_index: int = 0
var _bed_fade: Tween
var _floor_ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _objective_sounds: Dictionary[StringName, _ObjectiveSound] = {}


class _ObjectiveSound:
	extends RefCounted
	var done: StringName
	var undone: StringName
	var at: Vector3


func _init(sound_bank: SfxBank = null) -> void:
	bank = sound_bank if sound_bank != null else SfxBank.new()


func _ready() -> void:
	bank.load_all()
	for index: int in VOICES:
		var voice: SfxVoice = SfxVoice.new()
		voice.name = "Voice%d" % index
		add_child(voice)
		_voices.append(voice)
	_started.resize(VOICES)
	for side: int in 2:
		_held.append(add_loop(&"arc_held", side))
	_body = add_loop(&"transfer_body", 0)
	_tension = add_loop(&"transfer_tension", 0)
	_tension.release_s = 0.1
	_lights = add_loop(&"lights_sag", 0)
	_lights.attack_s = 0.25
	_lights.release_s = 0.5
	for index: int in 2:
		var bed_player: AudioStreamPlayer = AudioStreamPlayer.new()
		bed_player.name = "Bed%d" % index
		bed_player.bus = &"Ambience"
		# The room does not stop humming because the form is on the desk.
		bed_player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(bed_player)
		_beds.append(bed_player)
	ui = SfxUi.new(bank)
	ui.name = "Ui"
	add_child(ui)
	props = SfxProps.new()
	props.name = "Props"
	props.setup(self)
	add_child(props)
	things = SfxThings.new()
	things.name = "Things"
	things.setup(self)
	add_child(things)


## Starts following [param player] and [param stage]. Call it once, in the tree, when the
## stage's props and the player are. [param stage] may be null in a place without objects.
func bind(player: PlayerController, stage: StageRoot) -> void:
	_player = player
	_stage = stage
	_tool = player.t01()
	player.footstep.connect(_on_footstep)
	player.jumped.connect(_on_jumped)
	player.landed.connect(_on_landed)
	if _tool != null:
		var feel: T01Feedback = _tool.feedback
		feel.latch.connect(_on_latch)
		feel.unlatch.connect(_on_unlatch)
		feel.refused.connect(_on_refused)
		feel.transfer_started.connect(_on_transfer_started)
		feel.transfer_stopped.connect(_on_transfer_stopped)
		_tool.beam_fired.connect(_on_beam_fired)
	if stage != null:
		for child: Node in stage.get_children():
			if child is T01ArcPresenter:
				bind_arcs(child as T01ArcPresenter)
		props.watch_stage(stage)
		things.watch_stage(stage)
	Events.objective_changed.connect(_on_objective_changed)
	if not bed.is_empty():
		set_bed(bed, 1.5)


## Follows the arcs drawn by [param presenter]. [method bind] finds one that is a child of
## the stage by itself.
func bind_arcs(presenter: T01ArcPresenter) -> void:
	_arcs = presenter


## Plays [param id] at [param position] (world). [param trim_db] is added to its level.
## Returns the voice, or null when there is no such sound.
func play_at(id: StringName, position: Vector3, trim_db: float = 0.0) -> SfxVoice:
	var stream: AudioStream = bank.take(id)
	if stream == null or _voices.is_empty() or not is_inside_tree():
		return null
	var index: int = _free_voice()
	var voice: SfxVoice = _voices[index]
	_starts += 1
	_started[index] = _starts
	voice.stream = stream
	voice.bus = SfxCatalog.bus(id)
	voice.set_reach(reach_of(id))
	voice.volume_db = bank.level_db(id) + trim_db
	voice.pitch_scale = bank.pitch()
	voice.global_position = position
	voice.play()
	played.emit(id, position)
	return voice


## True when a sound can start without cutting another one short.
func has_free_voice() -> bool:
	return not _voices[_free_voice()].playing


## Plays [param done_sound] at [param position] when objective [param objective_id] is met
## and [param undone_sound] when it is lost again (empty for none): a door, for example.
func watch_objective(
	objective_id: StringName, done_sound: StringName, undone_sound: StringName, position: Vector3
) -> void:
	var entry: _ObjectiveSound = _ObjectiveSound.new()
	entry.done = done_sound
	entry.undone = undone_sound
	entry.at = position
	_objective_sounds[objective_id] = entry


## Crossfades the room tone to [param id] over [param seconds]; an empty id fades it out.
func set_bed(id: StringName, seconds: float = 2.0) -> void:
	var from: AudioStreamPlayer = _beds[_bed_index]
	_bed_index = 1 - _bed_index
	var to: AudioStreamPlayer = _beds[_bed_index]
	if _bed_fade != null:
		_bed_fade.kill()
	_bed_fade = create_tween().set_parallel(true)
	_bed_fade.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_bed_fade.tween_property(from, ^"volume_db", FADE_SILENT_DB, seconds)
	_bed_fade.tween_callback(from.stop).set_delay(seconds)
	to.stream = bank.take(id) if not id.is_empty() else null
	if to.stream == null:
		to.stop()
		return
	to.bus = SfxCatalog.bus(id)
	to.volume_db = FADE_SILENT_DB
	to.play(bank.loop_start(to.stream))
	var fade_in: PropertyTweener = _bed_fade.tween_property(
		to, ^"volume_db", SfxCatalog.mix_db(id), seconds
	)
	fade_in.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


## Adds a loop voice for take [param index] of [param id], silent until its
## [member SfxVoice.wanted] rises.
func add_loop(id: StringName, index: int) -> SfxVoice:
	var voice: SfxVoice = SfxVoice.new()
	voice.name = "Loop_%s_%d" % [id, index]
	voice.hold(bank, id, index, reach_of(id))
	add_child(voice, true)
	return voice


## Distances for [param id]: its own, or those of its folder.
static func reach_of(id: StringName) -> Vector3:
	if REACH.has(id):
		return REACH[id]
	return REACH.get(SfxCatalog.folder(id), REACH[&"props"])


## The step for a floor called [param floor_name] at [param speed] with [param foot]
## (0 left, 1 right).
static func step_id(floor_name: StringName, speed: float, foot: int) -> StringName:
	var side: String = "l" if foot == 0 else "r"
	match FLOORS.get(floor_name, &"concrete"):
		&"ice":
			return &"foot_ice_walk_l" if foot == 0 else &"foot_ice_walk_r"
		&"water":
			return &"foot_water_walk_l" if foot == 0 else &"foot_water_walk_r"
		&"steel":
			return StringName("foot_steel_%s_%s" % ["run" if speed > RUN_FROM else "walk", side])
	return StringName("foot_concrete_%s_%s" % ["run" if speed > RUN_FROM else "walk", side])


func _process(_delta: float) -> void:
	if _tool == null or not is_instance_valid(_tool):
		return
	var rate: float = _tool.flow_rate()
	var middle: Vector3 = (_muzzle(0) + _muzzle(1)) * 0.5
	_body.global_position = middle
	_tension.global_position = middle
	# The windings load first; the strain only comes when time really runs.
	_body.wanted = sqrt(rate)
	_tension.wanted = rate * rate
	_body.pitch_scale = 0.97 + 0.03 * rate
	_tension.pitch_scale = 0.97 + 0.06 * rate
	# The fittings overhead starve, and the hum of the whole room gives a little.
	_lights.wanted = rate
	_lights.global_position = middle + Vector3.UP * CEILING_UP
	for bed_player: AudioStreamPlayer in _beds:
		bed_player.pitch_scale = 1.0 - BED_SAG * rate
	if _arcs == null or not is_instance_valid(_arcs):
		return
	for side: int in 2:
		var arc: TimeArc = _arcs.arc(side)
		var holding: bool = arc.is_holding()
		_held[side].wanted = (0.6 + 0.4 * rate) if holding and not _missed[side] else 0.0
		_held[side].global_position = _muzzle(side).lerp(arc.target_point, 0.4)
		if _was_holding[side] and not holding and not _missed[side]:
			play_at(&"arc_release", arc.target_point)
		_was_holding[side] = holding


func _free_voice() -> int:
	var oldest: int = 0
	for index: int in _voices.size():
		if not _voices[index].playing:
			return index
		if _started[index] < _started[oldest]:
			oldest = index
	return oldest


func _muzzle(side: int) -> Vector3:
	var node: Node3D = _tool.muzzle(side)
	return node.global_position if node != null else _tool.global_position


func _last_time(id: StringName) -> int:
	return _last_ms[id] if _last_ms.has(id) else -SAME_EVENT_MS - 1


## Plays a sound of the tool once, however many signals announce the same event.
func _play_tool(id: StringName, position: Vector3, trim_db: float = 0.0) -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_time(id) <= SAME_EVENT_MS:
		return
	_last_ms[id] = now
	play_at(id, position, trim_db)


func _on_footstep(foot: int, speed: float, surface: StringName) -> void:
	var aside: float = -FOOT_ASIDE if foot == 0 else FOOT_ASIDE
	var at: Vector3 = _player.global_position + _player.global_basis.x * aside
	var trim: float = clampf(remap(speed, 1.0, 3.2, -5.0, 0.0), -5.0, 0.0)
	play_at(step_id(_floor_name(surface), speed, foot), at, trim)


## The floor under the player: what the player reports, else ice or the water it became, else
## what is written on the collider under the feet or on the mesh that holds it. The player
## reports nothing on level ground, because walking along a floor does not collide with it,
## so this looks down itself, once a step.
func _floor_name(reported: StringName = &"") -> StringName:
	if not reported.is_empty():
		return reported
	var feet: Vector3 = _player.global_position
	_floor_ray.from = feet + Vector3.UP * 0.3
	_floor_ray.to = feet + Vector3.DOWN * 0.5
	_floor_ray.collision_mask = _player.collision_mask
	_floor_ray.exclude = [_player.get_rid()]
	var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(_floor_ray)
	var node: Node = null
	if hit.has(&"collider"):
		node = hit[&"collider"]
	var wet: StringName = props.wet_floor(node, feet)
	if not wet.is_empty():
		return wet
	for _level: int in 2:
		if node == null:
			break
		if node.has_meta(&"surface"):
			return StringName(str(node.get_meta(&"surface")))
		node = node.get_parent()
	return &""


## Feet that go into or out of water say so, over the sound of the shoes.
func _splash(trim_db: float) -> void:
	if _floor_name() == &"water":
		play_at(step_id(&"water", 0.0, _starts % 2), _player.global_position, trim_db)


func _on_jumped() -> void:
	play_at(&"jump_takeoff", _player.global_position)
	_splash(0.0)


func _on_landed(fall_speed: float) -> void:
	if fall_speed < LAND_FROM:
		return
	var hard: bool = fall_speed >= LAND_HARD_FROM
	play_at(&"land_hard" if hard else &"land_soft", _player.global_position)
	_splash(8.0 if hard else 4.0)


func _on_latch(side: int, strength: float) -> void:
	var id: StringName = &"t01_select_past" if side == T01Tool.SIDE_PAST else &"t01_select_future"
	_play_tool(id, _muzzle(side), linear_to_db(lerpf(0.4, 1.0, strength)))


func _on_unlatch(side: int) -> void:
	_play_tool(&"t01_deselect", _muzzle(side))


func _on_refused(_strength: float) -> void:
	_play_tool(&"t01_refused", _muzzle(T01Tool.SIDE_FUTURE))


func _on_beam_fired(rewind: bool, hit_position: Vector3, vessel: TimeVessel) -> void:
	var side: int = T01Tool.SIDE_PAST if rewind else T01Tool.SIDE_FUTURE
	_missed[side] = vessel == null
	if vessel == null:
		# A miss only licks the wall.
		play_at(&"arc_release", hit_position)
	else:
		play_at(&"arc_attach", vessel.port_global_position())


func _on_transfer_started(_strength: float) -> void:
	# While time runs the arcs hold ports, whatever the last shot hit.
	_missed[0] = false
	_missed[1] = false
	_play_tool(&"transfer_start", (_muzzle(0) + _muzzle(1)) * 0.5)


func _on_transfer_stopped(reason: int, _strength: float) -> void:
	var middle: Vector3 = (_muzzle(0) + _muzzle(1)) * 0.5
	var ran_out: bool = (
		reason == TransferSession.Stop.PAST_EMPTY
		or reason == TransferSession.Stop.FUTURE_FULL
		or reason == TransferSession.Stop.STRUCK_OFF
	)
	_play_tool(&"transfer_end" if ran_out else &"transfer_stop", middle)


func _on_objective_changed(stage_id: StringName, objective_id: StringName, done: bool) -> void:
	if _stage == null or stage_id != _stage.stage_id:
		return
	if done:
		ui.approve()
	var entry: _ObjectiveSound = _objective_sounds.get(objective_id)
	if entry == null:
		return
	var id: StringName = entry.done if done else entry.undone
	if not id.is_empty():
		play_at(id, entry.at)
