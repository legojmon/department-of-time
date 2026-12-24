extends GdUnitTestSuite
## Unit tests for TimeArcTimeline: the timing of the whip, the hold, the transfer and the
## release.

const FRAME: float = 1.0 / 60.0
const MILLISECOND: float = 0.001


func _latched(arc_seed: int = 1) -> TimeArcTimeline:
	var timeline: TimeArcTimeline = TimeArcTimeline.new()
	timeline.begin(arc_seed)
	timeline.advance(TimeArcTimeline.LATCH_SECONDS)
	return timeline


func test_starts_idle_and_ignores_time() -> void:
	var timeline: TimeArcTimeline = TimeArcTimeline.new()
	assert_int(timeline.state).is_equal(TimeArcTimeline.State.IDLE)
	assert_bool(timeline.is_active()).is_false()
	assert_int(timeline.advance(1.0)).is_equal(0)
	timeline.release()
	assert_int(timeline.state).is_equal(TimeArcTimeline.State.IDLE)


func test_latch_takes_about_ninety_milliseconds() -> void:
	assert_float(TimeArcTimeline.LATCH_SECONDS).is_between(0.08, 0.1)
	var timeline: TimeArcTimeline = TimeArcTimeline.new()
	timeline.begin(3)
	var elapsed: float = 0.0
	var latched_at: float = -1.0
	while elapsed < 0.2:
		var events: int = timeline.advance(MILLISECOND)
		elapsed += MILLISECOND
		if events & TimeArcTimeline.EVENT_LATCHED:
			assert_float(latched_at).is_equal(-1.0)
			latched_at = elapsed
	assert_float(latched_at).is_equal_approx(TimeArcTimeline.LATCH_SECONDS, 0.0015)
	assert_int(timeline.state).is_equal(TimeArcTimeline.State.HELD)
	assert_float(timeline.reach).is_equal(1.0)


func test_whip_overshoots_a_little_and_settles_on_the_port() -> void:
	var peak: float = 0.0
	var previous: float = 0.0
	var steps: int = 90
	for index: int in steps + 1:
		var seconds: float = TimeArcTimeline.LATCH_SECONDS * float(index) / float(steps)
		var reach: float = TimeArcTimeline.latch_reach(seconds)
		if seconds <= TimeArcTimeline.LATCH_SECONDS * TimeArcTimeline.OVERSHOOT_AT:
			assert_float(reach).is_greater_equal(previous)
		peak = maxf(peak, reach)
		previous = reach
	assert_float(TimeArcTimeline.latch_reach(0.0)).is_equal(0.0)
	assert_float(peak).is_equal_approx(1.0 + TimeArcTimeline.OVERSHOOT, 0.002)
	assert_float(peak).is_between(1.02, 1.15)
	assert_float(TimeArcTimeline.latch_reach(TimeArcTimeline.LATCH_SECONDS)).is_equal(1.0)
	assert_float(TimeArcTimeline.latch_reach(10.0)).is_equal(1.0)


func test_contact_flashes_and_the_flash_decays() -> void:
	var timeline: TimeArcTimeline = TimeArcTimeline.new()
	timeline.begin(5)
	timeline.advance(TimeArcTimeline.LATCH_SECONDS * 0.5)
	assert_float(timeline.flash).is_equal(0.0)
	var events: int = timeline.advance(TimeArcTimeline.LATCH_SECONDS * 0.5)
	assert_int(events & TimeArcTimeline.EVENT_LATCHED).is_equal(TimeArcTimeline.EVENT_LATCHED)
	assert_float(timeline.flash).is_equal(1.0)
	assert_float(timeline.energy).is_greater(TimeArcTimeline.HELD_ENERGY * 1.4)
	for frame: int in 30:
		assert_int(timeline.advance(FRAME) & TimeArcTimeline.EVENT_LATCHED).is_equal(0)
	assert_float(timeline.flash).is_less(0.01)
	assert_float(timeline.energy).is_between(0.8, 1.01)


func test_bolt_is_reseeded_twenty_to_thirty_times_a_second() -> void:
	var timeline: TimeArcTimeline = _latched(11)
	var reseeds: int = 0
	var since_last: float = 0.0
	var shortest: float = INF
	var longest: float = 0.0
	var last_seed: int = timeline.bolt_seed
	for step: int in 4000:
		since_last += MILLISECOND
		if timeline.advance(MILLISECOND) & TimeArcTimeline.EVENT_RESEED:
			reseeds += 1
			shortest = minf(shortest, since_last)
			longest = maxf(longest, since_last)
			since_last = 0.0
			assert_int(timeline.bolt_seed).is_not_equal(last_seed)
			last_seed = timeline.bolt_seed
	assert_int(reseeds).is_between(80, 120)
	assert_float(shortest).is_greater_equal(1.0 / TimeArcTimeline.RESEED_HZ_MAX - 0.0011)
	assert_float(longest).is_less_equal(1.0 / TimeArcTimeline.RESEED_HZ_MIN + 0.0011)


func test_a_long_frame_reseeds_once() -> void:
	var timeline: TimeArcTimeline = _latched(2)
	var index_before: int = timeline.bolt_index
	var events: int = timeline.advance(0.5)
	assert_int(events & TimeArcTimeline.EVENT_RESEED).is_equal(TimeArcTimeline.EVENT_RESEED)
	assert_int(timeline.bolt_index).is_equal(index_before + 1)


func test_first_step_of_the_whip_seeds_a_bolt() -> void:
	var timeline: TimeArcTimeline = TimeArcTimeline.new()
	timeline.begin(4)
	var events: int = timeline.advance(FRAME)
	assert_int(events & TimeArcTimeline.EVENT_RESEED).is_equal(TimeArcTimeline.EVENT_RESEED)
	assert_float(timeline.reach).is_greater(0.0)
	assert_float(timeline.whip).is_between(0.5, 1.0)


func test_transfer_charges_up_pulses_and_charges_down() -> void:
	var timeline: TimeArcTimeline = _latched(6)
	assert_float(timeline.charge).is_equal(0.0)
	timeline.set_transferring(true)
	assert_int(timeline.state).is_equal(TimeArcTimeline.State.TRANSFER)
	var pulses: int = 0
	for step: int in 1000:
		if timeline.advance(MILLISECOND) & TimeArcTimeline.EVENT_PULSE:
			pulses += timeline.pulses_landed
		if step == 100:
			assert_float(timeline.charge).is_between(0.3, 0.6)
	assert_float(timeline.charge).is_equal(1.0)
	assert_int(pulses).is_between(3, 5)
	assert_float(timeline.energy).is_greater(TimeArcTimeline.HELD_ENERGY * 0.82)
	timeline.set_transferring(false)
	assert_int(timeline.state).is_equal(TimeArcTimeline.State.HELD)
	for step: int in 400:
		assert_int(timeline.advance(MILLISECOND) & TimeArcTimeline.EVENT_PULSE).is_equal(0)
	assert_float(timeline.charge).is_equal(0.0)
	# No pulse moves once the charge is gone.
	var phase: float = timeline.pulse_phase
	timeline.advance(0.1)
	assert_float(timeline.pulse_phase).is_equal(phase)


func test_transfer_asked_for_during_the_whip_starts_on_contact() -> void:
	var timeline: TimeArcTimeline = TimeArcTimeline.new()
	timeline.begin(8)
	timeline.set_transferring(true)
	assert_int(timeline.state).is_equal(TimeArcTimeline.State.LATCHING)
	assert_bool(timeline.is_transfer_wanted()).is_true()
	timeline.advance(TimeArcTimeline.LATCH_SECONDS)
	assert_int(timeline.state).is_equal(TimeArcTimeline.State.TRANSFER)


func test_release_snaps_back_and_ends_after_about_120_milliseconds() -> void:
	assert_float(TimeArcTimeline.RELEASE_SECONDS).is_between(0.1, 0.14)
	var timeline: TimeArcTimeline = _latched(9)
	timeline.advance(0.3)
	timeline.release()
	assert_int(timeline.state).is_equal(TimeArcTimeline.State.RELEASE)
	assert_bool(timeline.is_active()).is_true()
	var elapsed: float = 0.0
	var ended_at: float = -1.0
	var last_reach: float = 1.0
	var last_energy: float = INF
	while elapsed < 0.3 and ended_at < 0.0:
		var events: int = timeline.advance(MILLISECOND)
		elapsed += MILLISECOND
		if events & TimeArcTimeline.EVENT_ENDED:
			ended_at = elapsed
		else:
			assert_float(timeline.reach).is_less(last_reach)
			assert_float(timeline.energy).is_less(last_energy)
			last_reach = timeline.reach
			last_energy = timeline.energy
	assert_float(ended_at).is_equal_approx(TimeArcTimeline.RELEASE_SECONDS, 0.0015)
	assert_int(timeline.state).is_equal(TimeArcTimeline.State.IDLE)
	assert_float(timeline.energy).is_equal(0.0)
	assert_float(timeline.reach).is_equal(0.0)
	assert_float(last_reach).is_less(0.01)


func test_release_during_the_whip_starts_from_where_the_tip_is() -> void:
	var timeline: TimeArcTimeline = TimeArcTimeline.new()
	timeline.begin(10)
	timeline.advance(0.02)
	var reach: float = timeline.reach
	assert_float(reach).is_between(0.1, 0.9)
	timeline.release()
	timeline.advance(MILLISECOND)
	assert_float(timeline.reach).is_between(reach * 0.9, reach)
	# A second release changes nothing.
	timeline.release()
	var events: int = timeline.advance(TimeArcTimeline.RELEASE_SECONDS)
	assert_int(events).is_equal(TimeArcTimeline.EVENT_ENDED)


func test_cut_goes_idle_at_once() -> void:
	var timeline: TimeArcTimeline = _latched(12)
	timeline.set_transferring(true)
	timeline.advance(0.1)
	timeline.cut()
	assert_bool(timeline.is_active()).is_false()
	assert_bool(timeline.is_transfer_wanted()).is_false()
	assert_float(timeline.charge).is_equal(0.0)
	assert_int(timeline.advance(FRAME)).is_equal(0)


func test_same_seed_gives_the_same_run() -> void:
	var first: TimeArcTimeline = TimeArcTimeline.new()
	var second: TimeArcTimeline = TimeArcTimeline.new()
	var other: TimeArcTimeline = TimeArcTimeline.new()
	first.begin(77)
	second.begin(77)
	other.begin(78)
	var differs: bool = false
	for frame: int in 120:
		if frame == 20:
			first.set_transferring(true)
			second.set_transferring(true)
			other.set_transferring(true)
		assert_int(first.advance(FRAME)).is_equal(second.advance(FRAME))
		other.advance(FRAME)
		assert_int(first.bolt_seed).is_equal(second.bolt_seed)
		assert_float(first.energy).is_equal(second.energy)
		assert_float(first.strength).is_equal(second.strength)
		differs = differs or first.bolt_seed != other.bolt_seed
	assert_bool(differs).is_true()


func test_begin_again_restarts_the_whip() -> void:
	var timeline: TimeArcTimeline = _latched(13)
	timeline.set_transferring(true)
	timeline.advance(0.3)
	timeline.begin(14)
	assert_int(timeline.state).is_equal(TimeArcTimeline.State.LATCHING)
	assert_float(timeline.charge).is_equal(0.0)
	assert_float(timeline.reach).is_equal(0.0)
	assert_bool(timeline.is_transfer_wanted()).is_false()
