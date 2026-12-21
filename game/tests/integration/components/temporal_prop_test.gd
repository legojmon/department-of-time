extends GdUnitTestSuite
## Tests for TemporalProp: it finds its vessel and receives every age, starting with the
## age it enters the stage with.

const PropFactory := preload("res://tests/integration/fixtures/prop_factory.gd")
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY

var _stage: StageRoot


## A prop that records what it was asked to show.
class RecordingProp:
	extends TemporalProp

	var shown: Array = []

	func _apply_age(age_ms: int, level: float, phase: StringName) -> void:
		shown.append([age_ms, level, phase])


func before_test() -> void:
	_stage = auto_free(PropFactory.stage())


func test_prop_finds_its_vessel() -> void:
	var prop: TemporalProp = PropFactory.prop("Cake", &"birthday_cake")
	_stage.add_child(prop)
	add_child(_stage)
	assert_object(prop.vessel).is_same(PropFactory.vessel_of(prop))


func test_prop_shows_its_entry_age_then_every_change() -> void:
	var cake: RecordingProp = (
		PropFactory.prop("Cake", &"birthday_cake", "", RecordingProp) as RecordingProp
	)
	_stage.add_child(cake)
	_stage.add_child(PropFactory.prop("Cabinet", &"fallen_cabinet"))
	add_child(_stage)
	assert_array(cake.shown).is_equal([[2 * HOUR, cake.vessel.state.level(), &""]])
	_stage.ledger.transfer(&"Cabinet", &"Cake", DAY - 2 * HOUR)
	_stage.ledger.transfer(&"Cake", &"Cabinet", HOUR)
	assert_int(cake.shown.size()).is_equal(3)
	var line: Lifeline = cake.vessel.state.lifeline
	assert_array(cake.shown[1]).is_equal([DAY, line.level(DAY), &"cream_fallen"])
	assert_array(cake.shown[2]).is_equal([DAY - HOUR, line.level(DAY - HOUR), &""])


func test_prop_without_vessel_does_nothing() -> void:
	var bare: RecordingProp = RecordingProp.new()
	bare.name = "Bare"
	_stage.add_child(bare)
	add_child(_stage)
	assert_object(bare.vessel).is_null()
	assert_array(bare.shown).is_empty()


func test_prop_with_unknown_archetype_shows_nothing() -> void:
	var prop: RecordingProp = (
		PropFactory.prop("Thing", &"no_such_archetype", "", RecordingProp) as RecordingProp
	)
	_stage.add_child(prop)
	add_child(_stage)
	assert_object(prop.vessel).is_not_null()
	assert_array(prop.shown).is_empty()
