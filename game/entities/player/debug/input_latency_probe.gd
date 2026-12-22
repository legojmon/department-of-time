class_name InputLatencyProbe
extends RefCounted
## Measures, in rendered frames, how long the game takes to answer an input: from the frame
## an input event reaches the player to the frame in which the first visible change it
## causes is in place for drawing. 0 means the answer is drawn by the very frame that
## received the event.
##
## The player calls [method press] when the event arrives and the code that makes the
## visible change calls [method respond] in the frame it does so. Channels: looking (the
## camera turns), selecting (the tool kicks and its tip lights), starting a transfer (the
## tool recoils) and jumping (the eye rises). The probe also notes how many physics ticks
## passed, which is what a jump or the first tick of a transfer waits for.
##
## What it cannot see: the time the event spent in the mouse, the operating system and the
## engine's event queue before the game got it, and the time the finished frame spends in
## the GPU, the compositor and the display. Those add to every number here.

enum Channel { LOOK, SELECT, TRANSFER, JUMP }

## Samples kept per channel for the statistics.
const HISTORY: int = 240

## Set false to stop recording (release builds).
var enabled: bool = true

var _pending_frame: Dictionary[int, int] = {}
var _pending_tick: Dictionary[int, int] = {}
var _pending_usec: Dictionary[int, int] = {}
var _frames: Dictionary[int, PackedInt32Array] = {}
var _ticks: Dictionary[int, PackedInt32Array] = {}
var _usec: Dictionary[int, PackedInt64Array] = {}
var _frame_source: Callable = Engine.get_process_frames
var _tick_source: Callable = Engine.get_physics_frames
var _clock_source: Callable = Time.get_ticks_usec


## Replaces the frame, physics tick and microsecond clocks (tests).
func set_clocks(frames: Callable, ticks: Callable, usec: Callable) -> void:
	_frame_source = frames
	_tick_source = ticks
	_clock_source = usec


## An input event for [param channel] arrived now. A press that is still waiting for its
## answer keeps its earlier time.
func press(channel: Channel) -> void:
	if not enabled or _pending_frame.has(channel):
		return
	_pending_frame[channel] = _frame_source.call()
	_pending_tick[channel] = _tick_source.call()
	_pending_usec[channel] = _clock_source.call()


## The first visible answer to the waiting press of [param channel] is in place now.
## Ignored when no press is waiting.
func respond(channel: Channel) -> void:
	if not _pending_frame.has(channel):
		return
	var frame_now: int = _frame_source.call()
	var tick_now: int = _tick_source.call()
	var usec_now: int = _clock_source.call()
	_append(_frames, channel, frame_now - _pending_frame[channel])
	_append(_ticks, channel, tick_now - _pending_tick[channel])
	if not _usec.has(channel):
		_usec[channel] = PackedInt64Array()
	_usec[channel].append(usec_now - _pending_usec[channel])
	if _usec[channel].size() > HISTORY:
		_usec[channel] = _usec[channel].slice(_usec[channel].size() - HISTORY)
	cancel(channel)


## Forgets the waiting press of [param channel] (the command did nothing visible).
func cancel(channel: Channel) -> void:
	_pending_frame.erase(channel)
	_pending_tick.erase(channel)
	_pending_usec.erase(channel)


## True while a press of [param channel] waits for its answer.
func is_pending(channel: Channel) -> bool:
	return _pending_frame.has(channel)


## Number of answered presses recorded for [param channel].
func count(channel: Channel) -> int:
	return _samples(_frames, channel).size()


## Frames the last answer of [param channel] took, -1 when there is none.
func last_frames(channel: Channel) -> int:
	var samples: PackedInt32Array = _samples(_frames, channel)
	return samples[samples.size() - 1] if not samples.is_empty() else -1


## The most frames any recorded answer of [param channel] took, -1 when there is none.
func worst_frames(channel: Channel) -> int:
	var samples: PackedInt32Array = _samples(_frames, channel)
	var worst: int = -1
	for sample: int in samples:
		worst = maxi(worst, sample)
	return worst


## Mean frames per answer of [param channel], -1.0 when there is none.
func mean_frames(channel: Channel) -> float:
	var samples: PackedInt32Array = _samples(_frames, channel)
	if samples.is_empty():
		return -1.0
	var total: int = 0
	for sample: int in samples:
		total += sample
	return float(total) / samples.size()


## The most physics ticks that passed before an answer of [param channel], -1 when none.
func worst_ticks(channel: Channel) -> int:
	var worst: int = -1
	for sample: int in _samples(_ticks, channel):
		worst = maxi(worst, sample)
	return worst


## Mean microseconds from the event reaching the game to the answer being in place, for
## [param channel]; -1.0 when there is none. Game-side time only (see the class notes).
func mean_usec(channel: Channel) -> float:
	if not _usec.has(channel) or _usec[channel].is_empty():
		return -1.0
	var total: int = 0
	for sample: int in _usec[channel]:
		total += sample
	return float(total) / _usec[channel].size()


## Forgets everything.
func clear() -> void:
	_pending_frame.clear()
	_pending_tick.clear()
	_pending_usec.clear()
	_frames.clear()
	_ticks.clear()
	_usec.clear()


## One line per channel: count, last, mean and worst frames, worst ticks, mean game-side ms.
func report() -> String:
	var lines: PackedStringArray = []
	for channel: Channel in Channel.values():
		var label: String = str(Channel.find_key(channel)).to_lower()
		if count(channel) == 0:
			lines.append("%-8s -" % label)
			continue
		(
			lines
			. append(
				(
					"%-8s n=%d  last %d f  mean %.2f f  worst %d f  ticks<=%d  %.2f ms"
					% [
						label,
						count(channel),
						last_frames(channel),
						mean_frames(channel),
						worst_frames(channel),
						worst_ticks(channel),
						mean_usec(channel) / 1000.0,
					]
				)
			)
		)
	return "\n".join(lines)


func _samples(store: Dictionary[int, PackedInt32Array], channel: Channel) -> PackedInt32Array:
	var samples: PackedInt32Array = store.get(channel, PackedInt32Array())
	return samples


func _append(store: Dictionary[int, PackedInt32Array], channel: Channel, sample: int) -> void:
	var samples: PackedInt32Array = store.get(channel, PackedInt32Array())
	samples.append(sample)
	if samples.size() > HISTORY:
		samples = samples.slice(samples.size() - HISTORY)
	store[channel] = samples
