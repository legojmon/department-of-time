class_name SfxBank
extends RefCounted
## Hands out sound effects the way a careful foley artist would: never the take that was just
## heard, never at quite the same level, never bent far in pitch.
##
## Streams are loaded once, on [method load_all] or the first time an id is asked for, and
## kept. Choosing a take allocates nothing.

## Furthest a one-shot is moved from its level in the mix, in dB.
const GAIN_SPREAD_DB: float = 1.2
## Furthest a sound is moved in pitch, as a fraction. More than this and a steel cabinet
## starts to sound like another cabinet.
const PITCH_SPREAD: float = 0.03

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _streams: Dictionary[StringName, _Takes] = {}
## The last two takes played, by id; -1 for none.
var _last: Dictionary[StringName, Vector2i] = {}


## A typed array cannot be a typed dictionary's value by itself.
class _Takes:
	extends RefCounted
	var takes: Array[AudioStream] = []


## [param random_seed] fixes the choices (for tests); 0 draws a fresh seed.
func _init(random_seed: int = 0) -> void:
	if random_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = random_seed


## Loads every sound now, so that none has to be read from disk in the middle of play.
func load_all() -> void:
	for id: StringName in SfxCatalog.VARIANTS:
		_load(id)


## Number of takes loaded for [param id]; 0 when the id is unknown.
func count(id: StringName) -> int:
	return _load(id).size()


## The next take of [param id], or null when it is unknown or has no files.
func take(id: StringName) -> AudioStream:
	var streams: Array[AudioStream] = _load(id)
	if streams.is_empty():
		return null
	return streams[next_index(id)]


## One given take (from 0) of [param id]: the arc loops have one per side.
func take_at(id: StringName, index: int) -> AudioStream:
	var streams: Array[AudioStream] = _load(id)
	return streams[posmod(index, streams.size())] if not streams.is_empty() else null


## Chooses a take and remembers it. With four takes or more the last two are both out of the
## question, with two or three only the last one.
func next_index(id: StringName) -> int:
	var total: int = _load(id).size()
	if total < 2:
		return 0
	var last: Vector2i = _last.get(id, Vector2i(-1, -1))
	var barred: int = 2 if total >= 4 else 1
	var choice: int = _rng.randi_range(0, total - 1)
	while choice == last.x or (barred == 2 and choice == last.y):
		choice = (choice + 1 + _rng.randi_range(0, total - 2)) % total
	_last[id] = Vector2i(choice, last.x)
	return choice


## Level to play [param id] at: its trim plus a small random step.
func level_db(id: StringName) -> float:
	return SfxCatalog.mix_db(id) + _rng.randf_range(-GAIN_SPREAD_DB, GAIN_SPREAD_DB)


## Playback speed within [constant PITCH_SPREAD] of 1.
func pitch() -> float:
	return 1.0 + _rng.randf_range(-PITCH_SPREAD, PITCH_SPREAD)


## A random place to start a loop from, so two rooms never open on the same second.
func loop_start(stream: AudioStream) -> float:
	return _rng.randf_range(0.0, maxf(stream.get_length() - 0.1, 0.0)) if stream != null else 0.0


func _load(id: StringName) -> Array[AudioStream]:
	if _streams.has(id):
		return _streams[id].takes
	var streams: Array[AudioStream] = []
	if not SfxCatalog.has(id):
		Log.warn(&"audio", "no sound effect '%s'" % id)
	for variant: int in SfxCatalog.variants(id):
		var path: String = SfxCatalog.path(id, variant)
		var stream: AudioStream = load(path) as AudioStream if ResourceLoader.exists(path) else null
		if stream != null:
			streams.append(stream)
		else:
			Log.warn(&"audio", "missing sound file %s" % path)
	var kept: _Takes = _Takes.new()
	kept.takes = streams
	_streams[id] = kept
	return streams
