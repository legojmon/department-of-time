extends GdUnitTestSuite
## Checks the shipped definitions of the first stage against
## docs/design/30-stage-edu-01.md §2 and §4, and that every translation key they use
## exists in both languages.

const ARCHETYPES: PackedStringArray = [
	"res://data/archetypes/fallen_cabinet.tres",
	"res://data/archetypes/birthday_cake.tres",
	"res://data/archetypes/wall_clock.tres",
]
const STAGE: String = "res://data/stages/edu_01.tres"
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR

var _locale_before: String


func before() -> void:
	_locale_before = TranslationServer.get_locale()


func after() -> void:
	TranslationServer.set_locale(_locale_before)


func test_every_definition_validates() -> void:
	for path: String in ARCHETYPES:
		var archetype: ObjectArchetype = load(path) as ObjectArchetype
		assert_object(archetype).override_failure_message(path).is_not_null()
		assert_array(archetype.validate()).override_failure_message(path).is_empty()
	var stage: StageDef = load(STAGE) as StageDef
	assert_object(stage).is_not_null()
	assert_array(stage.validate()).is_empty()


func test_fallen_cabinet() -> void:
	var cabinet: ObjectArchetype = _archetype("fallen_cabinet")
	assert_str(cabinet.id).is_equal("fallen_cabinet")
	assert_int(cabinet.kind).is_equal(ObjectClass.Kind.BREAKABLE)
	assert_int(cabinet.lifeline.life_ms).is_equal(40 * YEAR)
	assert_int(cabinet.default_age_ms()).is_equal(22 * YEAR)
	assert_bool(cabinet.lifeline.irreversible).is_false()
	assert_int(cabinet.lifeline.events.size()).is_equal(2)
	var fallen: LifelineEvent = cabinet.lifeline.events[0]
	assert_str(fallen.id).is_equal("fallen")
	assert_str(fallen.label_key).is_equal("event.fallen_cabinet.fallen")
	assert_bool(fallen.destroys).is_false()
	# "넘어짐 — 2일 전": the cabinet fell two days before its starting age.
	assert_int(cabinet.default_age_ms() - fallen.at_ms).is_equal(2 * DAY)
	# The wood rots through at the end of its forty years (docs/DECISIONS.md P30).
	var rotted: LifelineEvent = cabinet.lifeline.events[1]
	assert_str(rotted.id).is_equal("rotted")
	assert_str(rotted.label_key).is_equal("event.fallen_cabinet.rotted")
	assert_int(rotted.at_ms).is_equal(40 * YEAR)
	assert_bool(rotted.destroys).is_true()
	assert_str(cabinet.scene_path).is_equal(
		"res://entities/objects/fallen_cabinet/fallen_cabinet.tscn"
	)


func test_birthday_cake() -> void:
	var cake: ObjectArchetype = _archetype("birthday_cake")
	assert_int(cake.kind).is_equal(ObjectClass.Kind.CONSUMABLE)
	assert_int(cake.lifeline.life_ms).is_equal(12 * DAY)
	assert_int(cake.default_age_ms()).is_equal(2 * HOUR)
	assert_bool(cake.lifeline.irreversible).is_false()
	var expected: Array = [
		[DAY, &"cream_fallen"], [2 * DAY, &"cracked"], [4 * DAY, &"mold"], [12 * DAY, &"dust"]
	]
	assert_int(cake.lifeline.events.size()).is_equal(expected.size())
	for index: int in expected.size():
		var event: LifelineEvent = cake.lifeline.events[index]
		var entry: Array = expected[index]
		assert_int(event.at_ms).is_equal(entry[0])
		assert_str(event.id).is_equal(entry[1])
		assert_str(event.label_key).is_equal("event.birthday_cake.%s" % entry[1])
		# Only dust destroys the cake (docs/DECISIONS.md P30).
		assert_bool(event.destroys).is_equal(entry[1] == &"dust")
	assert_str(cake.scene_path).is_equal("res://entities/objects/birthday_cake/birthday_cake.tscn")


func test_wall_clock() -> void:
	var clock: ObjectArchetype = _archetype("wall_clock")
	assert_int(clock.kind).is_equal(ObjectClass.Kind.STORAGE)
	assert_int(clock.default_age_ms()).is_equal(6 * HOUR)
	assert_array(clock.lifeline.events).is_empty()
	# It takes at most 12 hours: a quarter of the two days the door needs.
	assert_int(clock.lifeline.life_ms - clock.default_age_ms()).is_equal(12 * HOUR)
	assert_str(clock.scene_path).is_equal("res://entities/objects/wall_clock/wall_clock.tscn")


func test_no_object_starts_locked_or_without_colour() -> void:
	for path: String in ARCHETYPES:
		var archetype: ObjectArchetype = load(path) as ObjectArchetype
		assert_bool(archetype.locked_by_default).override_failure_message(path).is_false()
		var colour: Color = archetype.dominant_color
		assert_float(colour.s).override_failure_message(path).is_greater(0.1)
		assert_float(colour.a).is_equal(1.0)


func test_stage_edu_01() -> void:
	var stage: StageDef = load(STAGE) as StageDef
	assert_str(stage.id).is_equal("edu_01")
	assert_str(stage.floor_label).is_equal("B1")
	assert_int(stage.scale).is_equal(ScaleClass.Scale.DAYS)
	assert_str(stage.rate_override).is_equal("12h")
	assert_int(stage.rate_ms_per_s()).is_equal(12 * HOUR)
	assert_str(stage.scene_path).is_equal("res://stages/edu_01/edu_01.tscn")
	assert_int(stage.objectives.size()).is_equal(2)
	assert_str(stage.objectives[0].id).is_equal("clear_door")
	assert_str(stage.objectives[1].id).is_equal("exit")


func test_puzzle_numbers_fit_the_design() -> void:
	var cabinet: ObjectArchetype = _archetype("fallen_cabinet")
	var cake: ObjectArchetype = _archetype("birthday_cake")
	var rate: int = (load(STAGE) as StageDef).rate_ms_per_s()
	# Two days take four seconds at full rate (plus half the 0.4 s ramp).
	assert_int(2 * DAY).is_equal(4 * rate)
	# Two days in the cake: dried and cracked, not yet mouldy.
	assert_str(cake.lifeline.phase_at(cake.default_age_ms() + 2 * DAY)).is_equal("cracked")
	# Rewinding just over two days stands the cabinet up: before the "fallen" event, which
	# applies from its own age on (docs/DECISIONS.md P32).
	assert_str(cabinet.lifeline.phase_at(cabinet.default_age_ms())).is_equal("fallen")
	assert_str(cabinet.lifeline.phase_at(cabinet.default_age_ms() - 2 * DAY)).is_equal("fallen")
	assert_str(cabinet.lifeline.phase_at(cabinet.default_age_ms() - 2 * DAY - 1)).is_empty()


func test_every_translation_key_exists_in_both_languages() -> void:
	var keys: PackedStringArray = ["verb.use"]
	keys.append_array(TimeUnits.UNIT_KEYS)
	for path: String in ARCHETYPES:
		var archetype: ObjectArchetype = load(path) as ObjectArchetype
		keys.append(archetype.display_name_key)
		for event: LifelineEvent in archetype.lifeline.events:
			keys.append(event.label_key)
	var stage: StageDef = load(STAGE) as StageDef
	keys.append(stage.title_key)
	keys.append(stage.department_key)
	for objective: ObjectiveDef in stage.objectives:
		keys.append(objective.text_key)
	for locale: String in ["ko", "en"]:
		TranslationServer.set_locale(locale)
		for key: String in keys:
			var text: String = TranslationServer.translate(StringName(key))
			assert_str(text).override_failure_message("%s: %s" % [locale, key]).is_not_equal(key)


func test_korean_names() -> void:
	TranslationServer.set_locale("ko")
	assert_str(tr("object.fallen_cabinet.name")).is_equal("넘어진 서류장")
	assert_str(tr("event.fallen_cabinet.fallen")).is_equal("넘어짐")
	assert_str(tr("stage.edu_01.title")).is_equal('제1교육실 "값"')
	assert_str(tr("department.new_staff_training")).is_equal("신입교육부")


func _archetype(id: String) -> ObjectArchetype:
	return load("res://data/archetypes/%s.tres" % id) as ObjectArchetype
