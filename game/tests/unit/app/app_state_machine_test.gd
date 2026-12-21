extends GdUnitTestSuite
## Unit tests for the transition rules and mouse policy of App.

const ALLOWED: Array[Vector2i] = [
	Vector2i(App.State.BOOT, App.State.TITLE),
	Vector2i(App.State.BOOT, App.State.LOADING),
	Vector2i(App.State.TITLE, App.State.LOADING),
	Vector2i(App.State.LOADING, App.State.PLAYING),
	Vector2i(App.State.LOADING, App.State.TITLE),
	Vector2i(App.State.PLAYING, App.State.PAUSED),
	Vector2i(App.State.PLAYING, App.State.TITLE),
	Vector2i(App.State.PLAYING, App.State.LOADING),
	Vector2i(App.State.PAUSED, App.State.PLAYING),
	Vector2i(App.State.PAUSED, App.State.TITLE),
	Vector2i(App.State.PAUSED, App.State.LOADING),
]


func test_transition_table() -> void:
	for from: App.State in App.State.values():
		for to: App.State in App.State.values():
			var expected: bool = ALLOWED.has(Vector2i(from, to))
			(
				assert_bool(App.can_transition(from, to))
				. override_failure_message("%s -> %s" % [App.state_name(from), App.state_name(to)])
				. is_equal(expected)
			)


func test_only_playing_captures_the_mouse() -> void:
	for of_state: App.State in App.State.values():
		var expected: Input.MouseMode = (
			Input.MOUSE_MODE_CAPTURED if of_state == App.State.PLAYING else Input.MOUSE_MODE_VISIBLE
		)
		assert_int(App.mouse_mode_for(of_state)).is_equal(expected)


func test_session_states() -> void:
	assert_bool(App.is_session_state(App.State.PLAYING)).is_true()
	assert_bool(App.is_session_state(App.State.PAUSED)).is_true()
	assert_bool(App.is_session_state(App.State.LOADING)).is_false()
	assert_bool(App.is_session_state(App.State.TITLE)).is_false()
