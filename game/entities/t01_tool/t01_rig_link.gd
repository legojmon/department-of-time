class_name T01RigLink
extends RefCounted
## Drives any T-01 art rig through the rig API, without knowing its class. A rig is a
## [Node3D] scene that implements these methods (sides: 0 past, 1 future):
## [codeblock]
## set_level(side: int, fill: float)         # 0..1 of the target's lifeline on that side
## set_needle(value: float)                  # 0..1, the transfer rate
## set_tip_glow(side: int, amount: float)    # 0..1, the side holds a target
## set_transfer_active(active: bool)         # time is flowing
## play_latch(side: int)                     # a target latched on that side
## play_recoil()                             # a transfer started
## [/codeblock]
## and contains [Marker3D] nodes named [constant MUZZLE_PAST], [constant MUZZLE_FUTURE],
## [constant VENT_LEFT] and [constant VENT_RIGHT]. A rig may leave methods or markers out:
## missing ones are skipped, and [method missing] lists them so the gap is logged once
## instead of failing every frame.

const METHODS: Array[StringName] = [
	&"set_level",
	&"set_needle",
	&"set_tip_glow",
	&"set_transfer_active",
	&"play_latch",
	&"play_recoil",
]
const MUZZLE_PAST: String = "Muzzle_Past"
const MUZZLE_FUTURE: String = "Muzzle_Future"
const VENT_LEFT: String = "Vent_L"
const VENT_RIGHT: String = "Vent_R"
const MARKERS: Array[String] = [MUZZLE_PAST, MUZZLE_FUTURE, VENT_LEFT, VENT_RIGHT]
## Level shown for a side without a target.
const NO_TARGET_LEVEL: float = 0.0

const _SLOT_LEVEL: int = 0
const _SLOT_GLOW: int = 2
const _SLOT_NEEDLE: int = 4

## The rig being driven. May be freed by its owner; every call checks.
var rig: Node3D

var _has: Dictionary[StringName, bool] = {}
var _markers: Dictionary[String, Node3D] = {}
var _active: bool = false
var _sent_active: bool = false
## Last value sent per slot (level past, level future, glow past, glow future, needle), so
## unchanged values are not sent again. NAN: nothing sent yet.
var _sent: PackedFloat64Array = [NAN, NAN, NAN, NAN, NAN]


func _init(rig_node: Node3D) -> void:
	rig = rig_node
	for method: StringName in METHODS:
		_has[method] = rig != null and rig.has_method(method)
	if rig == null:
		return
	for marker_name: String in MARKERS:
		var found: Node3D = rig.find_child(marker_name, true, false) as Node3D
		if found == null and rig.name == marker_name:
			found = rig
		if found != null:
			_markers[marker_name] = found


## Shows the state of [param tool] on the rig: both levels, the tip glows, the needle and
## whether time is flowing. Call once per rendered frame; the rig is only called when a
## value changed.
func sync(tool: T01Tool) -> void:
	if not is_valid() or tool == null:
		return
	for side: int in 2:
		var level: float = tool.target_level(side == T01Tool.SIDE_PAST)
		var held: bool = level >= 0.0
		_send_side(&"set_level", _SLOT_LEVEL + side, side, level if held else NO_TARGET_LEVEL)
		_send_side(&"set_tip_glow", _SLOT_GLOW + side, side, 1.0 if held else 0.0)
	var needle: float = tool.flow_rate()
	if _changed(_SLOT_NEEDLE, needle) and _has[&"set_needle"]:
		rig.call(&"set_needle", needle)
	var active: bool = tool.is_transferring()
	if active != _active or not _sent_active:
		_active = active
		_sent_active = true
		if _has[&"set_transfer_active"]:
			rig.call(&"set_transfer_active", active)


## Plays the latch motion of [param side].
func latch(side: int) -> void:
	if _has[&"play_latch"] and is_valid():
		rig.call(&"play_latch", side)


## Plays the recoil of a transfer start.
func recoil() -> void:
	if _has[&"play_recoil"] and is_valid():
		rig.call(&"play_recoil")


## The marker named [param marker_name] (one of [constant MARKERS]) in the rig, or null.
func marker(marker_name: String) -> Node3D:
	# A freed marker cannot be read into a typed variable, so it is checked in place.
	if not _markers.has(marker_name) or not is_instance_valid(_markers[marker_name]):
		return null
	return _markers[marker_name]


## The muzzle marker of [param side] (0 past, 1 future), or null.
func muzzle(side: int) -> Node3D:
	return marker(MUZZLE_PAST if side == T01Tool.SIDE_PAST else MUZZLE_FUTURE)


## True while the rig exists.
func is_valid() -> bool:
	return is_instance_valid(rig)


## Names of the API methods and markers the rig does not have.
func missing() -> PackedStringArray:
	var names: PackedStringArray = []
	for method: StringName in METHODS:
		if not _has[method]:
			names.append("%s()" % method)
	for marker_name: String in MARKERS:
		if not _markers.has(marker_name):
			names.append(marker_name)
	return names


## Calls a per-side setter of the rig with [param value] when it differs from the last one
## sent for [param slot]. Runs every rendered frame for every rig, so it allocates nothing.
func _send_side(method: StringName, slot: int, side: int, value: float) -> void:
	if _changed(slot, value) and _has[method]:
		rig.call(method, side, value)


## Remembers [param value] for [param slot]; true when it differs from the one before.
func _changed(slot: int, value: float) -> bool:
	# Exactly equal: a level creeps by millionths per tick and every one of them is shown.
	var stored: float = _sent[slot]
	_sent[slot] = value
	return is_nan(stored) or stored != value
