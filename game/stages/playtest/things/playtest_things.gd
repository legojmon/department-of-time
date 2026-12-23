class_name PlaytestThings
extends Node
## Makes a room answer the player: loose props are kicked aside by walking and thrown by
## G, the T-01's beam knocks what it hits, papers and cups tremble, the lamps sag and the
## dust hangs still while time moves, a read sheet goes back when its reader leaves, and R
## puts everything back. None of it touches the ledger.

## How fast a tossed prop leaves the hand, and how far ahead of the eye it starts.
const TOSS_SPEED: float = 4.6
const TOSS_AHEAD: float = 0.45
const BODY_RADIUS: float = 0.32
const BEAM_REACH: float = 0.35
const BEAM_KNOCK: float = 1.5
const READ_RANGE: float = 2.6
## Lamps under load: how far they sag and how quickly the sag wavers.
const LAMP_SAG: float = 0.22

var _player: PlayerController
var _hud: PlaytestHud
var _props: Array[LooseProp] = []
var _notes: Array[FixtureNote] = []
var _lamps: Dictionary[Light3D, float] = {}
var _carried: LooseProp
var _load: float = 0.0
var _loaded: bool = false
var _clock: float = 0.0
var _tremor_left: float = 0.0
var _dust: Array[GPUParticles3D] = []


## Takes over every loose prop and fixture in [param room].
func bind(room: Node3D, player: PlayerController, hud: PlaytestHud) -> void:
	_player = player
	_hud = hud
	for node: Node in get_tree().get_nodes_in_group(LooseProp.GROUP):
		if room.is_ancestor_of(node):
			_props.append(node as LooseProp)
			(node as LooseProp).add_collision_exception_with(player)
			player.add_collision_exception_with(node)
	for node: Node in get_tree().get_nodes_in_group(Fixture.GROUP):
		if not room.is_ancestor_of(node):
			continue
		if node is FixtureNote:
			_notes.append(node as FixtureNote)
			(node as FixtureNote).read.connect(_on_read.bind(node as FixtureNote))
		elif node is FixturePhone:
			(node as FixturePhone).spoken.connect(_on_spoken)
	for node: Node in get_tree().get_nodes_in_group(PlaytestDressing.SPOT_GROUP):
		if room.is_ancestor_of(node):
			_lamps[node as Light3D] = (node as Light3D).light_energy
	for node: Node in get_tree().get_nodes_in_group(PlaytestAir.DUST_GROUP):
		if room.is_ancestor_of(node):
			_dust.append(node as GPUParticles3D)
	var carrier: ItemCarrier = _carrier_of(player)
	if carrier != null:
		carrier.held_item_changed.connect(_on_held_item_changed)
	Events.beam_fired.connect(_on_beam_fired)
	Events.transfer_started.connect(_on_transfer_started)
	Events.transfer_stopped.connect(_on_transfer_stopped)
	Events.stage_reset.connect(_on_stage_reset)
	if OS.get_cmdline_user_args().has("--tour"):
		var tour: PlaytestTour = PlaytestTour.new()
		tour.name = "Tour"
		add_child(tour)
		tour.run(room as StageRoot, player, hud)


## Every loose prop of the room.
func loose_props() -> Array[LooseProp]:
	return _props


func _process(delta: float) -> void:
	var goal: float = 1.0 if _loaded else 0.0
	if is_equal_approx(_load, goal) and goal == 0.0:
		return
	_clock += delta
	_load = move_toward(_load, goal, delta * 3.0)
	# Two slow waves and a fast one: a tired transformer, not a strobe.
	var waver: float = 0.6 + 0.25 * sin(_clock * 5.3) + 0.15 * sin(_clock * 13.7)
	# Nothing in the air has any time of its own to move with.
	for dust: GPUParticles3D in _dust:
		dust.speed_scale = 1.0 - _load
	for lamp: Light3D in _lamps:
		lamp.light_energy = _lamps[lamp] * (1.0 - LAMP_SAG * _load * waver)


func _physics_process(delta: float) -> void:
	if _player == null:
		return
	_kick_aside()
	for sheet: FixtureNote in _notes:
		if sheet.is_up() and sheet.global_position.distance_to(_eye()) > READ_RANGE:
			sheet.put_back()
	if not _loaded:
		return
	_tremor_left -= delta
	if _tremor_left <= 0.0:
		_tremor_left = randf_range(0.18, 0.4)
		_tremble()


## Walking into a prop pushes it along, with a little lift for light ones.
func _kick_aside() -> void:
	var walk: Vector3 = Vector3(_player.velocity.x, 0.0, _player.velocity.z)
	if walk.length_squared() < 0.25:
		return
	var feet: Vector3 = _player.global_position
	for prop: LooseProp in _props:
		if prop.freeze:
			continue
		var gap: Vector3 = prop.global_position - feet
		if gap.y > 1.7 or gap.y < -prop.height - 0.1:
			continue
		gap.y = 0.0
		if gap.length() > BODY_RADIUS + prop.reach or gap.dot(walk) < 0.0:
			continue
		var push: Vector3 = (walk.normalized() + gap.normalized()) * 0.5 * walk.length()
		var missing: Vector3 = push - prop.linear_velocity
		missing.y = 0.0
		if missing.dot(push) > 0.0:
			prop.nudge(missing * 0.7 + Vector3.UP * (0.5 if prop.mass < 1.0 else 0.0))


func _tremble() -> void:
	for prop: LooseProp in _props:
		if prop.mass > 1.0 or prop.freeze or randf() > 0.3:
			continue
		if prop.global_position.distance_to(_eye()) < 7.0:
			prop.nudge(Vector3(randf_range(-0.12, 0.12), 0.35, randf_range(-0.12, 0.12)))


func _on_beam_fired(_rewind: bool, hit: Vector3, vessel: Node) -> void:
	if vessel != null:
		return
	var away: Vector3 = (hit - _eye()).normalized()
	for prop: LooseProp in _props:
		var centre: Vector3 = prop.global_position + Vector3.UP * prop.height * 0.5
		if centre.distance_to(hit) < BEAM_REACH + prop.reach:
			prop.nudge(away * BEAM_KNOCK + Vector3.UP * 0.8)


func _on_transfer_started(_past: Node, _future: Node) -> void:
	_loaded = true


func _on_transfer_stopped(_moved_ms: int, _reason: int) -> void:
	_loaded = false


func _on_stage_reset(_stage_id: StringName) -> void:
	for prop: LooseProp in _props:
		if prop != _player.held_item():
			prop.go_home()


## The carrier sets things down at the feet; a loose prop leaves the hand along the view
## instead, so looking down puts it down and looking up throws it.
func _on_held_item_changed(item: Node3D) -> void:
	var left: LooseProp = _carried
	_carried = item as LooseProp
	if left == null or not is_instance_valid(left):
		return
	# Setting it down made the player solid to it again.
	_player.add_collision_exception_with(left)
	if item != null:
		return
	var eye: Vector3 = _eye()
	var ahead: Vector3 = -_player.camera().global_basis.z
	var start: Vector3 = eye + ahead * TOSS_AHEAD
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		eye, start + ahead * left.reach, PlaytestKit.LAYER_WORLD | PlaytestKit.LAYER_INTERACTABLE
	)
	ray.exclude = [left.get_rid(), _player.get_rid()]
	if not _player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return
	left.global_position = start - Vector3.UP * left.height * 0.5
	left.reset_physics_interpolation()
	left.sleeping = false
	left.linear_velocity = _player.velocity + ahead * TOSS_SPEED + Vector3.UP * 0.8
	left.angular_velocity = _player.camera().global_basis.x * -3.0


func _on_read(text_key: String, sheet: FixtureNote) -> void:
	if text_key != "":
		for other: FixtureNote in _notes:
			if other != sheet:
				other.put_back()
	_hud.show_sheet("" if text_key == "" else tr(text_key))


func _on_spoken(text_key: String) -> void:
	if text_key != "":
		_hud.show_notice(tr(text_key), 4.5)


func _eye() -> Vector3:
	return _player.camera().global_position


static func _carrier_of(player: PlayerController) -> ItemCarrier:
	for child: Node in player.get_children():
		if child is ItemCarrier:
			return child as ItemCarrier
	return null
