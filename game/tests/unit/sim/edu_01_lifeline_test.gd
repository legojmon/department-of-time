extends GdUnitTestSuite
## The lifelines of the edu_01 archetypes under the state rules of docs/DECISIONS.md P30 and
## P32 (docs/design/30-stage-edu-01.md §2 and the lifeline table at its end): every event
## applies from its own age on, at at_ms - 1, at_ms and at_ms + 1; each object is destroyed
## only where its material gives out; and the room's solutions stay far from any destruction.

const ARCHETYPE_DIR: String = "res://data/archetypes"
const HOUR: int = TimeUnits.MS_PER_HOUR
const DAY: int = TimeUnits.MS_PER_DAY
const YEAR: int = TimeUnits.MS_PER_YEAR


func test_every_event_of_every_archetype_applies_from_its_own_age() -> void:
	var checked: int = 0
	var expected: int = 0
	for archetype: ObjectArchetype in _archetypes():
		var line: Lifeline = archetype.lifeline
		expected += line.events.size() * 3
		for event: LifelineEvent in line.events:
			for age: int in [event.at_ms - 1, event.at_ms, event.at_ms + 1]:
				var label: String = "%s/%s at %d" % [archetype.id, event.id, age]
				var reached: bool = age >= event.at_ms
				(
					assert_bool(line.has_reached(event.id, age))
					. override_failure_message(label)
					. is_equal(reached)
				)
				if reached and _next_at(line, event) > age:
					assert_str(line.phase_at(age)).override_failure_message(label).is_equal(
						event.id
					)
				if not reached:
					assert_str(line.phase_at(age)).override_failure_message(label).is_not_equal(
						event.id
					)
				if event.destroys:
					# Struck off from the earliest destroying event on, so from this one too.
					(
						assert_bool(line.is_struck_off_at(age))
						. override_failure_message(label)
						. is_equal(age >= line.destruction_ms())
					)
					assert_bool(line.is_struck_off_at(event.at_ms)).is_true()
				checked += 1
	# Three ages for every event of every archetype; the first room alone has two cabinet
	# events and four cake events (the clock has none).
	assert_int(checked).is_equal(expected)
	assert_int(checked).is_greater_equal((2 + 4) * 3)


func test_fallen_cabinet_rots_through_only_at_forty_years() -> void:
	var line: Lifeline = _archetype("fallen_cabinet").lifeline
	assert_array(_rows(line)).is_equal(
		[["fallen", 22 * YEAR - 2 * DAY, false], ["rotted", 40 * YEAR, true]]
	)
	assert_int(line.destruction_ms()).is_equal(40 * YEAR)
	assert_str(line.find_event(&"rotted").label_key).is_equal("event.fallen_cabinet.rotted")


func test_birthday_cake_turns_to_dust_long_after_mould() -> void:
	var line: Lifeline = _archetype("birthday_cake").lifeline
	(
		assert_array(_rows(line))
		. is_equal(
			[
				["cream_fallen", DAY, false],
				["cracked", 2 * DAY, false],
				["mold", 4 * DAY, false],
				["dust", 12 * DAY, true],
			]
		)
	)
	assert_int(line.destruction_ms() - line.find_event(&"mold").at_ms).is_equal(8 * DAY)


func test_wall_clock_has_no_destruction_on_its_dial() -> void:
	# A storage object only turns its hands (docs/design/10-time-exchange.md §4): its line is
	# the 12-hour dial, so filling it never strikes it off and it can give the time back.
	var clock: ObjectArchetype = _archetype("wall_clock")
	assert_int(clock.lifeline.destruction_ms()).is_equal(-1)
	var state: VesselState = VesselState.new(
		&"clock", clock.kind, clock.lifeline, clock.lifeline.life_ms
	)
	assert_bool(state.is_struck_off()).is_false()
	assert_int(ExchangeCheck.evaluate_selection(state)).is_equal(ExchangeCheck.Reason.OK)


func test_the_cabinet_reads_fallen_at_exactly_twenty_two_years_minus_two_days() -> void:
	var line: Lifeline = _archetype("fallen_cabinet").lifeline
	var fell: int = 22 * YEAR - 2 * DAY
	assert_str(line.phase_at(fell)).is_equal("fallen")
	assert_bool(line.has_reached(&"fallen", fell)).is_true()
	assert_str(line.phase_at(fell - 1)).is_empty()
	assert_bool(line.has_reached(&"fallen", fell - 1)).is_false()


func test_the_intended_solution_stays_far_from_destruction() -> void:
	var cabinet: ObjectArchetype = _archetype("fallen_cabinet")
	var cake: ObjectArchetype = _archetype("birthday_cake")
	var rate: int = (load("res://data/stages/edu_01.tres") as StageDef).rate_ms_per_s()
	# The door clears just past two days; the player lets go within a few ticks of it.
	var moved: int = 2 * DAY + rate
	var cabinet_after: int = cabinet.default_age_ms() - moved
	var cake_after: int = cake.default_age_ms() + moved
	assert_bool(cabinet.lifeline.has_reached(&"fallen", cabinet_after)).is_false()
	assert_str(cake.lifeline.phase_at(cake_after)).is_equal("cracked")
	assert_int(cake.lifeline.destruction_ms() - cake_after).is_greater(9 * DAY)
	assert_int(cabinet.lifeline.destruction_ms() - cabinet_after).is_greater(18 * YEAR)


func test_the_split_solution_fills_the_clock_without_breaking_it() -> void:
	var clock: ObjectArchetype = _archetype("wall_clock")
	var cake: ObjectArchetype = _archetype("birthday_cake")
	var full_clock: int = clock.lifeline.life_ms
	assert_int(full_clock - clock.default_age_ms()).is_equal(12 * HOUR)
	assert_bool(clock.lifeline.is_struck_off_at(full_clock)).is_false()
	var cake_after: int = cake.default_age_ms() + 36 * HOUR + HOUR
	assert_int(cake.lifeline.destruction_ms() - cake_after).is_greater(9 * DAY)


## Every archetype in the data folder; rooms added later bring more, and the first room's
## three are always among them.
func _archetypes() -> Array[ObjectArchetype]:
	var found: Array[ObjectArchetype] = []
	var ids: Array[StringName] = []
	for path: String in DatabaseService.list_resource_paths(ARCHETYPE_DIR):
		var archetype: ObjectArchetype = load(path) as ObjectArchetype
		assert_object(archetype).override_failure_message(path).is_not_null()
		if archetype != null:
			found.append(archetype)
			ids.append(archetype.id)
	assert_array(ids).contains([&"fallen_cabinet", &"birthday_cake", &"wall_clock"])
	return found


func _archetype(id: String) -> ObjectArchetype:
	return load("%s/%s.tres" % [ARCHETYPE_DIR, id]) as ObjectArchetype


## [id, at_ms, destroys] of each event of [param line].
static func _rows(line: Lifeline) -> Array:
	var rows: Array = []
	for event: LifelineEvent in line.events:
		rows.append([String(event.id), event.at_ms, event.destroys])
	return rows


## Age of the first event after [param event] in [param line], or the int limit.
static func _next_at(line: Lifeline, event: LifelineEvent) -> int:
	var next: int = TimeUnits.MAX_VESSEL_MS
	for other: LifelineEvent in line.events:
		if other.at_ms > event.at_ms:
			next = mini(next, other.at_ms)
	return next
