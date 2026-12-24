class_name ToolSpew
extends Node3D
## What the T-01 throws off while it works (C25): sparks that crackle off the crystal tips
## while an arc is held, and steam that puffs from the vents when a transfer starts and stops.
##
## Give it the tool's markers, in the inspector or with [method set_markers]: each muzzle
## marker gets a spark emitter and each vent marker a steam emitter, which follow the markers
## every frame. Sparks and steam leave along a marker's -Z.
## [codeblock]
## spew.set_active(true)     # an arc latched: the tips crackle
## spew.burst()              # a transfer started or stopped: the vents puff
## spew.set_active(false)    # the last arc let go
## [/codeblock]
## Budget per muzzle: [constant TimeArcAssets.MUZZLE_SPARK_AMOUNT] particles with 3 trail
## sections. Per vent: [constant TimeArcAssets.STEAM_AMOUNT] soft quads per puff. At most
## [constant MAX_MUZZLES] muzzles and [constant MAX_VENTS] vents. All emitters share their
## materials, processes and meshes ([TimeArcAssets]).

## Value of [code]side[/code] that means every muzzle.
const ALL_SIDES: int = -1
## Most muzzle markers used.
const MAX_MUZZLES: int = 2
## Most vent markers used.
const MAX_VENTS: int = 4
## Share of the muzzle sparks emitted while active without a burst.
const IDLE_SPARK_RATIO: float = 0.5
## Seconds the muzzles spit at the full rate after a burst.
const SPIT_SECONDS: float = 0.18

const _SPARK_COLOR: StringName = &"spark_color"

## Markers on the crystal tips: the first is the past side, the second the future side.
@export var muzzle_paths: Array[NodePath] = []
## Markers on the vents of the tool's body.
@export var vent_paths: Array[NodePath] = []
## Colour of the muzzle sparks. Neutral by default: what the tool throws off has no colour of
## its own (style bible section 8); blue and orange belong to the arcs. Alpha is their
## brightness: well below the bolt's core, so they flicker beside it instead of covering it.
@export var spark_color: Color = Color(0.92, 0.92, 0.92, 0.32)
## Render layers of the sparks and the steam.
@export_flags_3d_render var visual_layers: int = 1

var _muzzles: Array[Node3D] = []
var _vents: Array[Node3D] = []
var _muzzle_sparks: Array[GPUParticles3D] = []
var _vent_steam: Array[GPUParticles3D] = []
var _muzzle_active: Array[bool] = []
var _spit_left: float = 0.0
var _bursts: int = 0


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 100
	set_process(false)


func _ready() -> void:
	if _muzzles.is_empty() and _vents.is_empty():
		var muzzles: Array[Node3D] = []
		for path: NodePath in muzzle_paths:
			muzzles.append(get_node_or_null(path) as Node3D)
		var vents: Array[Node3D] = []
		for path: NodePath in vent_paths:
			vents.append(get_node_or_null(path) as Node3D)
		set_markers(muzzles, vents)
	# The engine switches processing on when a node with _process becomes ready.
	set_process(is_active() or _spit_left > 0.0)


func _process(delta: float) -> void:
	step(delta)


## Sets the markers the emitters follow and rebuilds the emitters. Null entries and entries
## past [constant MAX_MUZZLES] and [constant MAX_VENTS] are dropped.
func set_markers(muzzles: Array[Node3D], vents: Array[Node3D]) -> void:
	for emitter: GPUParticles3D in _muzzle_sparks + _vent_steam:
		emitter.queue_free()
	_muzzles = _kept(muzzles, MAX_MUZZLES)
	_vents = _kept(vents, MAX_VENTS)
	_muzzle_sparks.clear()
	_vent_steam.clear()
	_muzzle_active.clear()
	for index: int in _muzzles.size():
		var sparks: GPUParticles3D = _make_sparks(index)
		add_child(sparks)
		_muzzle_sparks.append(sparks)
		_muzzle_active.append(false)
	for index: int in _vents.size():
		var steam: GPUParticles3D = _make_steam(index)
		add_child(steam)
		_vent_steam.append(steam)


## Switches the crackle at the muzzles on or off. [param side] is 0 for the past muzzle, 1
## for the future muzzle, or [constant ALL_SIDES].
func set_active(active: bool, side: int = ALL_SIDES) -> void:
	for index: int in _muzzle_sparks.size():
		if side == ALL_SIDES or side == index:
			_muzzle_active[index] = active
			_muzzle_sparks[index].emitting = active
	_apply_spark_rate()
	if active:
		_follow()
		set_process(true)


## One puff of steam from every vent and a short spit of sparks from every active muzzle.
## Call it when a transfer starts and when it stops. [param strength] 0..1 scales the puff.
func burst(strength: float = 1.0) -> void:
	var amount: float = clampf(strength, 0.0, 1.0)
	if amount <= 0.0:
		return
	_bursts += 1
	_follow()
	for steam: GPUParticles3D in _vent_steam:
		steam.amount_ratio = amount
		steam.restart()
	_spit_left = SPIT_SECONDS
	_apply_spark_rate()
	set_process(true)


## Moves the emitters to their markers and ends a spit. [method Node._process] calls it; call
## it yourself only where frames must be exact, after [code]set_process(false)[/code].
func step(delta: float) -> void:
	_follow()
	if _spit_left > 0.0:
		_spit_left = maxf(_spit_left - delta, 0.0)
		if _spit_left == 0.0:
			_apply_spark_rate()
	if not is_active() and _spit_left == 0.0:
		set_process(false)


## True while any muzzle crackles.
func is_active() -> bool:
	return _muzzle_active.has(true)


## Bursts asked for so far (for tests).
func burst_count() -> int:
	return _bursts


## The spark emitters, one per muzzle marker (for tests).
func muzzle_emitters() -> Array[GPUParticles3D]:
	return _muzzle_sparks


## The steam emitters, one per vent marker (for tests).
func vent_emitters() -> Array[GPUParticles3D]:
	return _vent_steam


## Most particle instances this node can have alive at one time, trail sections included.
func particle_budget() -> int:
	var sparks: int = TimeArcAssets.MUZZLE_SPARK_AMOUNT * TimeArcAssets.MUZZLE_SPARK_SECTIONS
	return _muzzle_sparks.size() * sparks + _vent_steam.size() * TimeArcAssets.STEAM_AMOUNT


func _follow() -> void:
	for index: int in _muzzles.size():
		if is_instance_valid(_muzzles[index]) and _muzzles[index].is_inside_tree():
			_muzzle_sparks[index].global_transform = (
				_muzzles[index].get_global_transform_interpolated().orthonormalized()
			)
	for index: int in _vents.size():
		if is_instance_valid(_vents[index]) and _vents[index].is_inside_tree():
			_vent_steam[index].global_transform = (
				_vents[index].get_global_transform_interpolated().orthonormalized()
			)


func _apply_spark_rate() -> void:
	var ratio: float = 1.0 if _spit_left > 0.0 else IDLE_SPARK_RATIO
	for sparks: GPUParticles3D in _muzzle_sparks:
		sparks.amount_ratio = ratio


func _make_sparks(index: int) -> GPUParticles3D:
	var sparks: GPUParticles3D = GPUParticles3D.new()
	sparks.name = "MuzzleSparks%d" % index
	_configure(sparks, TimeArcAssets.MUZZLE_SPARK_AMOUNT, TimeArcAssets.MUZZLE_SPARK_LIFETIME)
	sparks.process_material = TimeArcAssets.muzzle_spark_process()
	sparks.draw_pass_1 = TimeArcAssets.muzzle_spark_mesh()
	sparks.trail_enabled = true
	sparks.trail_lifetime = 0.035
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	sparks.amount_ratio = IDLE_SPARK_RATIO
	sparks.set_instance_shader_parameter(_SPARK_COLOR, spark_color)
	return sparks


func _make_steam(index: int) -> GPUParticles3D:
	var steam: GPUParticles3D = GPUParticles3D.new()
	steam.name = "VentSteam%d" % index
	_configure(steam, TimeArcAssets.STEAM_AMOUNT, TimeArcAssets.STEAM_LIFETIME)
	steam.process_material = TimeArcAssets.steam_process()
	steam.draw_pass_1 = TimeArcAssets.steam_mesh()
	steam.one_shot = true
	steam.explosiveness = 0.82
	return steam


func _configure(emitter: GPUParticles3D, amount: int, lifetime: float) -> void:
	emitter.top_level = true
	emitter.amount = amount
	emitter.lifetime = lifetime
	emitter.emitting = false
	emitter.local_coords = false
	emitter.fixed_fps = 60
	emitter.layers = visual_layers
	emitter.visibility_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3.0, 3.0, 3.0))
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


static func _kept(markers: Array[Node3D], limit: int) -> Array[Node3D]:
	var kept: Array[Node3D] = []
	for marker: Node3D in markers:
		if marker != null and kept.size() < limit:
			kept.append(marker)
	return kept
