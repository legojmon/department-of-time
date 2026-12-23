extends GdUnitTestSuite
## Tests for the sounds of loose props and fixtures, against stand-ins that keep the contract:
## the groups, the signals and the surface metadata.

const PlayerRoom := preload("res://tests/integration/player/fixtures/player_room.gd")

var _stage: StageRoot
var _sfx: SfxDirector
var _heard: Array[StringName] = []
var _places: Array[Vector3] = []


class _Loose:
	extends RigidBody3D
	signal knocked(speed: float, at: Vector3)


class _Fixture:
	extends Node3D
	signal moved(action: StringName, at: Vector3)


func before_test() -> void:
	_stage = PlayerRoom.stage()
	add_child(_stage)


func after_test() -> void:
	_stage.queue_free()
	await get_tree().process_frame


func _loose(surface: StringName) -> _Loose:
	var prop: _Loose = _Loose.new()
	prop.freeze = true
	prop.set_meta(&"surface", surface)
	prop.add_to_group(SfxThings.LOOSE)
	_stage.add_child(prop)
	return prop


func _fixture() -> _Fixture:
	var fixture: _Fixture = _Fixture.new()
	fixture.add_to_group(SfxThings.FIXTURES)
	_stage.add_child(fixture)
	return fixture


func _bind() -> void:
	var player: PlayerController = PlayerRoom.spawn_player(_stage, Vector3.ZERO)
	_sfx = SfxDirector.new(SfxBank.new(1))
	_stage.add_child(_sfx)
	_sfx.bind(player, _stage)
	_sfx.props.set_process(false)
	_sfx.played.connect(_on_played)
	_heard.clear()
	_places.clear()


func _on_played(id: StringName, position: Vector3) -> void:
	_heard.append(id)
	_places.append(position)


func test_every_surface_and_action_has_at_least_four_takes() -> void:
	for surface: StringName in SfxThings.SURFACES:
		for speed: float in [0.5, 5.0]:
			var id: StringName = SfxThings.knock_id(surface, speed)
			assert_int(SfxCatalog.variants(id)).override_failure_message(id).is_greater_equal(4)
	for action: StringName in SfxThings.ACTIONS:
		assert_int(SfxCatalog.variants(action)).override_failure_message(action).is_greater_equal(4)


func test_a_knock_sounds_of_its_surface_where_it_happened() -> void:
	var mug: _Loose = _loose(&"ceramic")
	var tin: _Loose = _loose(&"steel")
	_bind()
	mug.knocked.emit(1.0, Vector3(1.0, 0.0, 2.0))
	tin.knocked.emit(5.0, Vector3(3.0, 0.0, 2.0))
	assert_array(_heard).contains_exactly([&"knock_ceramic_soft", &"knock_steel_hard"])
	assert_vector(_places[1]).is_equal(Vector3(3.0, 0.0, 2.0))


func test_faster_is_never_quieter() -> void:
	var last: float = -100.0
	for step: int in 80:
		var speed: float = SfxThings.QUIET_BELOW + step * 0.1
		var id: StringName = SfxThings.knock_id(&"wood", speed)
		# The hard files are stored 6 dB above the soft ones.
		var stored: float = 6.0 if speed >= SfxThings.HARD_FROM else 0.0
		var level: float = stored + SfxCatalog.mix_db(id) + SfxThings.knock_db(speed)
		assert_float(level).is_greater_equal(last - 0.01)
		last = level


func test_settling_and_chattering_are_not_heard() -> void:
	var box: _Loose = _loose(&"cardboard")
	_bind()
	box.knocked.emit(0.1, Vector3.ZERO)
	assert_array(_heard).is_empty()
	box.knocked.emit(2.0, Vector3.ZERO)
	box.knocked.emit(2.0, Vector3.ZERO)
	assert_array(_heard).has_size(1)


func test_an_unknown_surface_is_not_silent() -> void:
	assert_str(SfxThings.knock_id(&"velvet", 1.0)).is_equal("knock_cardboard_soft")


func test_a_pile_does_not_cut_other_sounds_short() -> void:
	var box: _Loose = _loose(&"cardboard")
	_bind()
	for _index: int in SfxDirector.VOICES:
		_sfx.play_at(&"cabinet_fall", Vector3.ZERO)
	_heard.clear()
	box.knocked.emit(3.0, Vector3.ZERO)
	assert_array(_heard).is_empty()


func test_fixtures_answer_each_action() -> void:
	var desk: _Fixture = _fixture()
	_bind()
	for action: StringName in SfxThings.ACTIONS:
		desk.moved.emit(action, Vector3(0.0, 0.8, -1.0))
	assert_array(_heard).contains_exactly(SfxThings.ACTIONS)


func test_an_unknown_action_plays_nothing() -> void:
	var desk: _Fixture = _fixture()
	_bind()
	desk.moved.emit(&"kettle_boil", Vector3.ZERO)
	assert_array(_heard).is_empty()


func test_a_thing_added_later_can_be_handed_over_once() -> void:
	_bind()
	var cup: _Loose = _loose(&"plastic")
	_sfx.things.watch(cup)
	_sfx.things.watch(cup)
	cup.knocked.emit(1.0, Vector3.ZERO)
	assert_array(_heard).contains_exactly([&"knock_plastic_soft"])
