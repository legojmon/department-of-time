class_name JumpModel
extends RefCounted
## The rules of the jump, counted in physics ticks so they are exact and the same on every
## machine: when a press becomes a jump, the late-jump window after walking off an edge
## ("coyote time") and the early-jump window before landing (the jump buffer).
##
## Use: call [method press] when the jump input arrives (an input event, at any moment), and
## [method tick] once per physics tick before the body moves, with whether the body stood on
## the floor when the tick began. [method tick] answers whether the body takes off now.
##
## Windows, with the tick numbered from the last one that began on the floor (tick 0):
## [br]- late jump: a press is honoured on ticks 1 to [member coyote_ticks] in the air after
## walking (not jumping) off the floor, and no later;
## [br]- early jump: a press made on tick P takes off on the first tick from P to
## P + [member buffer_ticks] on which a jump is possible, and is forgotten after that.
## [br]A jump is spent until the body has stood on the floor again, so there is no double
## jump and holding the key does not bounce.
##
## The windows come from [PlayerFeel] in seconds and are rounded down to whole ticks: 0.12 s
## at 60 ticks per second is 7 ticks (116.7 ms); the eighth tick is 133 ms and too late.

## Ticks after leaving the floor on which a jump still works.
var coyote_ticks: int = 7
## Ticks a press waits for the floor.
var buffer_ticks: int = 7

var _air_ticks: int = 0
var _buffer_left: int = 0
var _spent: bool = false


## Sets the windows from [param feel] for a physics rate of [param ticks_per_second].
func configure(feel: PlayerFeel, ticks_per_second: int) -> void:
	coyote_ticks = ticks_for(feel.coyote_time, ticks_per_second)
	buffer_ticks = ticks_for(feel.jump_buffer_time, ticks_per_second)


## Whole ticks that fit in [param seconds] at [param ticks_per_second].
static func ticks_for(seconds: float, ticks_per_second: int) -> int:
	# The small bias keeps 0.1 s at 60 Hz at 6 ticks despite binary rounding of the product.
	return maxi(floori(seconds * ticks_per_second + 0.0001), 0)


## The jump input was pressed. It is honoured on the next [method tick] that can jump, up to
## [member buffer_ticks] ticks after the first one.
func press() -> void:
	_buffer_left = buffer_ticks + 1


## Advances one physics tick. [param on_floor] is whether the body stood on the floor when
## the tick began. Returns true when the body takes off on this tick.
func tick(on_floor: bool) -> bool:
	if on_floor:
		_air_ticks = 0
		_spent = false
	else:
		_air_ticks += 1
	if _buffer_left <= 0:
		return false
	if can_jump(on_floor):
		_buffer_left = 0
		_spent = true
		return true
	_buffer_left -= 1
	return false


## True when a press would take off on a tick that began [param on_floor].
func can_jump(on_floor: bool) -> bool:
	return not _spent and (on_floor or _air_ticks <= coyote_ticks)


## True while a press is waiting for the floor.
func is_buffered() -> bool:
	return _buffer_left > 0


## Ticks spent in the air since the floor was last under the feet.
func air_ticks() -> int:
	return _air_ticks


## Forgets a waiting press and the airborne count (teleports, controls turned off).
func reset() -> void:
	_air_ticks = 0
	_buffer_left = 0
	_spent = false


## Forgets a waiting press only.
func cancel_press() -> void:
	_buffer_left = 0
