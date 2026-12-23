extends GdUnitTestSuite
## Tests for the sound bank and its table: the table matches the generated files, takes do not
## repeat, and level and pitch stay within their small limits.

const MANIFEST: String = "res://audio/sfx/manifest.json"


func _manifest_files() -> Array[Dictionary]:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var files: Array[Dictionary] = []
	var raw: Array = manifest["files"]
	files.assign(raw)
	return files


func test_the_table_says_what_the_manifest_says() -> void:
	var counted: Dictionary[StringName, int] = {}
	for entry: Dictionary in _manifest_files():
		var id: StringName = StringName(str(entry["id"]))
		var trim: float = entry["mix_db"]
		var loops: bool = entry["loop"]
		var variant: float = entry["variant"]
		counted[id] = counted.get(id, 0) + 1
		assert_float(SfxCatalog.mix_db(id)).is_equal_approx(trim, 0.001)
		assert_str(SfxCatalog.bus(id)).is_equal(str(entry["bus"]))
		assert_bool(SfxCatalog.is_loop(id)).is_equal(loops)
		var path: String = SfxCatalog.path(id, int(variant) - 1)
		assert_str(path).is_equal("res://audio/sfx/" + str(entry["file"]))
	assert_int(counted.size()).is_equal(SfxCatalog.VARIANTS.size())
	for id: StringName in counted:
		assert_int(SfxCatalog.variants(id)).is_equal(counted[id])


func test_every_file_loads_and_only_loops_loop() -> void:
	var bank: SfxBank = SfxBank.new(1)
	for id: StringName in SfxCatalog.VARIANTS:
		assert_int(bank.count(id)).override_failure_message(id).is_equal(SfxCatalog.variants(id))
		for index: int in bank.count(id):
			var wav: AudioStreamWAV = bank.take_at(id, index) as AudioStreamWAV
			var loops: bool = wav.loop_mode != AudioStreamWAV.LOOP_DISABLED
			assert_bool(loops).override_failure_message(id).is_equal(SfxCatalog.is_loop(id))
			assert_int(wav.mix_rate).is_equal(48000)
			assert_bool(wav.stereo).is_equal(SfxCatalog.folder(id) == &"beds")


func test_no_generated_audio_is_among_the_sources() -> void:
	for entry: Dictionary in _manifest_files():
		assert_str(str(entry["licence"])).contains("Original work")
		var sources: Array = entry["sources"]
		if not sources.is_empty():
			assert_str(str(entry["licence"])).contains("CC0-1.0")


func test_a_take_never_follows_itself() -> void:
	var bank: SfxBank = SfxBank.new(7)
	for id: StringName in SfxCatalog.VARIANTS:
		var total: int = bank.count(id)
		if total < 2:
			continue
		var last: int = -1
		var earlier: int = -1
		for _draw: int in 200:
			var index: int = bank.next_index(id)
			assert_int(index).is_between(0, total - 1)
			assert_int(index).is_not_equal(last)
			if total >= 4:
				assert_int(index).is_not_equal(earlier)
			earlier = last
			last = index


func test_every_take_is_heard() -> void:
	var bank: SfxBank = SfxBank.new(3)
	var heard: Dictionary[int, bool] = {}
	for _draw: int in 100:
		heard[bank.next_index(&"foot_concrete_walk_l")] = true
	assert_int(heard.size()).is_equal(SfxCatalog.variants(&"foot_concrete_walk_l"))


func test_level_and_pitch_move_only_a_little() -> void:
	var bank: SfxBank = SfxBank.new(11)
	var trim: float = SfxCatalog.mix_db(&"door_open")
	for _draw: int in 300:
		assert_float(bank.level_db(&"door_open")).is_between(trim - 1.2, trim + 1.2)
		assert_float(bank.pitch()).is_between(0.97, 1.03)


func test_the_same_seed_gives_the_same_takes() -> void:
	var one: SfxBank = SfxBank.new(5)
	var two: SfxBank = SfxBank.new(5)
	for _draw: int in 20:
		assert_int(one.next_index(&"land_soft")).is_equal(two.next_index(&"land_soft"))


func test_an_unknown_sound_is_silence_not_an_error() -> void:
	var bank: SfxBank = SfxBank.new(1)
	assert_object(bank.take(&"no_such_sound")).is_null()
	assert_int(bank.count(&"no_such_sound")).is_equal(0)


func test_the_room_goes_through_the_world_bus_and_forms_do_not() -> void:
	var world: int = AudioServer.get_bus_index(SfxDirector.WORLD_BUS)
	assert_int(world).is_greater(0)
	for bus: StringName in [&"Ambience", &"SFX"]:
		assert_str(AudioServer.get_bus_send(AudioServer.get_bus_index(bus))).is_equal("World")
	for bus: StringName in [&"World", &"Music", &"Voice", &"UI"]:
		assert_str(AudioServer.get_bus_send(AudioServer.get_bus_index(bus))).is_equal("Master")
