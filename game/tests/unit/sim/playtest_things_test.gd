extends GdUnitTestSuite
## The play-test rooms' tone and their props that hold no time (docs/art/tone.md): nothing
## shows colour except registered objects, every fixture answers E, everything loose stays
## where it was put until somebody touches it and comes back with R, and none of it touches
## the ledger.


func test_records_room() -> void:
	await _check_room("room")


func test_supply_store() -> void:
	await _check_room("ledge")


func test_pump_room() -> void:
	await _check_room("ice")


func test_intake_room() -> void:
	await _check_room("wearer")


func test_the_tone_check_notices_colour() -> void:
	var root: Node3D = auto_free(Node3D.new())
	add_child(root)
	PlaytestKit.box(
		root, "Yellow", Vector3.ZERO, Vector3.ONE, PlaytestKit.plain_material(Color.YELLOW), 0
	)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.light_color = Color.ORANGE
	root.add_child(lamp)
	assert_int(PlaytestTone.offenders(root).size()).is_equal(2)


func _check_room(room_name: String) -> void:
	var path: String = "res://stages/playtest/playtest_%s.tscn" % room_name
	var room: StageRoot = auto_free((load(path) as PackedScene).instantiate())
	add_child(room)
	await get_tree().physics_frame
	var total: int = room.ledger.total_ms()
	assert_array(PlaytestTone.offenders(room)).is_empty()
	await _check_loose(room)
	_check_fixtures(room)
	assert_int(room.ledger.total_ms()).is_equal(total)


func _check_fixtures(room: StageRoot) -> void:
	var count: int = 0
	for node: Node in get_tree().get_nodes_in_group(Fixture.GROUP):
		if not room.is_ancestor_of(node):
			continue
		count += 1
		var fixture: Fixture = node as Fixture
		var heard: Array[StringName] = []
		fixture.moved.connect(func(action: StringName, _at: Vector3) -> void: heard.append(action))
		var verb: String = fixture.interactable.verb_key
		assert_str(tr(verb)).is_not_equal(verb)
		fixture.interactable.interact(null)
		assert_array(heard).override_failure_message("%s is silent" % node.name).is_not_empty()
		if fixture is FixtureNote:
			var key: String = (fixture as FixtureNote).text_key
			assert_str(tr(key)).is_not_equal(key)
	assert_int(count).is_greater(3)


func _check_loose(room: StageRoot) -> void:
	var props: Array[LooseProp] = []
	var places: Array[Vector3] = []
	for node: Node in get_tree().get_nodes_in_group(LooseProp.GROUP):
		if room.is_ancestor_of(node):
			var prop: LooseProp = node as LooseProp
			props.append(prop)
			places.append(prop.global_position)
			prop.sleeping = false
	assert_int(props.size()).is_greater(12)
	await _ticks(60)
	for index: int in props.size():
		var moved: float = props[index].global_position.distance_to(places[index])
		var label: String = "%s %s moved %.2f m" % [props[index].name, places[index], moved]
		assert_float(moved).override_failure_message(label).is_less(0.12)
	var stool: LooseProp = room.get_node(^"Things/Stool") as LooseProp
	var stood: Vector3 = stool.global_position
	stool.nudge(Vector3(1.5, 3.0, 0.5))
	await _ticks(20)
	assert_float(stool.global_position.distance_to(stood)).is_greater(0.1)
	room.reset_room()
	for index: int in props.size():
		var off: float = props[index].global_position.distance_to(places[index])
		var label: String = "%s %s is %.3f m off after R" % [props[index].name, places[index], off]
		assert_float(off).override_failure_message(label).is_less(0.01)


func _ticks(count: int) -> void:
	for _tick: int in count:
		await get_tree().physics_frame
