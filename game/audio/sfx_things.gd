class_name SfxThings
extends Node
## Gives a room's small things their sounds. Made by [method SfxDirector.bind], which hands it
## every node of the stage in two groups:
## [br]- [constant LOOSE]: bodies that emit [code]knocked(speed: float, at: Vector3)[/code] and
## carry the metadata [code]surface[/code], one of [constant SURFACES];
## [br]- [constant FIXTURES]: things that emit [code]moved(action: StringName, at: Vector3)[/code]
## with one of [constant ACTIONS].
## [br][br]
## [code]at[/code] is a place in the world. Things added to a stage later are handed over with
## [method watch].

const LOOSE: StringName = &"loose_props"
const FIXTURES: StringName = &"fixtures"
const SURFACES: Array[StringName] = [
	&"ceramic", &"paper", &"cardboard", &"steel", &"wood", &"plastic"
]
## Every action is also the name of its sound.
const ACTIONS: Array[StringName] = [
	&"drawer_open",
	&"drawer_close",
	&"switch_on",
	&"switch_off",
	&"valve_turn",
	&"lid_open",
	&"lid_close",
	&"phone_lift",
	&"phone_down",
	&"page_lift",
	&"page_down",
]
## Slower than this, in m/s, a thing only settles.
const QUIET_BELOW: float = 0.25
## From here on the hard takes are used, which are brighter as well as louder.
const HARD_FROM: float = 2.2
const LOUDEST_AT: float = 7.0
const SOFTEST_DB: float = -12.0
## A thing that tumbles is heard at most this often, in milliseconds.
const SAME_KNOCK_MS: int = 70
## Mass in kg of the things in the recordings, and the furthest a heavier or lighter one is
## moved in pitch.
const USUAL_MASS: float = 0.5
const MASS_PITCH: float = 0.12

var _director: SfxDirector
var _last_ms: Dictionary[int, int] = {}
var _followed: Dictionary[int, bool] = {}


func setup(director: SfxDirector) -> void:
	_director = director


## Listens to every loose prop and fixture of [param stage] that is there now.
func watch_stage(stage: Node) -> void:
	for group: StringName in [LOOSE, FIXTURES]:
		for node: Node in stage.get_tree().get_nodes_in_group(group):
			if stage.is_ancestor_of(node):
				watch(node)


## Listens to [param node]; one that is in neither group or lacks the signal is left alone.
func watch(node: Node) -> void:
	var key: int = node.get_instance_id()
	if _followed.has(key):
		return
	if node.is_in_group(LOOSE) and node.has_signal(&"knocked"):
		node.connect(&"knocked", _on_knocked.bind(node))
		_followed[key] = true
	if node.is_in_group(FIXTURES) and node.has_signal(&"moved"):
		node.connect(&"moved", _on_moved)
		_followed[key] = true


## The knock of [param surface] at [param speed]; an unknown surface sounds like cardboard,
## the least remarkable of them.
static func knock_id(surface: StringName, speed: float) -> StringName:
	var known: StringName = surface if SURFACES.has(surface) else &"cardboard"
	return StringName("knock_%s_%s" % [known, "hard" if speed >= HARD_FROM else "soft"])


## Level of a knock at [param speed] against the loudest of its kind. It rises within the soft
## takes and within the hard ones, and never drops where one hands over to the other.
static func knock_db(speed: float) -> float:
	if speed >= HARD_FROM:
		return clampf(remap(speed, HARD_FROM, LOUDEST_AT, -7.0, 0.0), -7.0, 0.0)
	return clampf(remap(speed, QUIET_BELOW, HARD_FROM, SOFTEST_DB, 0.0), SOFTEST_DB, 0.0)


func _on_knocked(speed: float, at: Vector3, node: Node) -> void:
	if speed < QUIET_BELOW:
		return
	var key: int = node.get_instance_id()
	var now: int = Time.get_ticks_msec()
	if _last_ms.has(key) and now - _last_ms[key] < SAME_KNOCK_MS:
		return
	# A pile coming down must not silence the locker that brought it down.
	if not _director.has_free_voice():
		return
	_last_ms[key] = now
	var surface: StringName = StringName(str(node.get_meta(&"surface", &"cardboard")))
	var voice: SfxVoice = _director.play_at(knock_id(surface, speed), at, knock_db(speed))
	if voice != null and node is RigidBody3D:
		var mass: float = (node as RigidBody3D).mass
		var bend: float = pow(USUAL_MASS / maxf(mass, 0.01), 0.1)
		voice.pitch_scale *= clampf(bend, 1.0 - MASS_PITCH, 1.0 + MASS_PITCH)


func _on_moved(action: StringName, at: Vector3) -> void:
	if ACTIONS.has(action):
		_director.play_at(action, at)
	else:
		Log.warn(&"audio", "no sound for the fixture action '%s'" % action)
