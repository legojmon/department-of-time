class_name TimeArcTimeline
extends RefCounted
## The state and timing of one [TimeArc], with no nodes: how far the tip has whipped out, how
## bright the bolt is, how charged, when a new bolt is seeded and when a transfer pulse lands.
##
## [codeblock]
## IDLE --begin--> LATCHING --90 ms--> HELD <--set_transferring--> TRANSFER
##                     |                 |                            |
##                     +----release------+------------release---------+--> RELEASE --120 ms--> IDLE
## [/codeblock]
## Everything random comes from one seeded generator, so the same calls with the same seed
## give the same run.

## The states of an arc.
enum State {
	IDLE,  ## Hidden.
	LATCHING,  ## The tip whips from the muzzle to the port and overshoots a little.
	HELD,  ## Latched: continuous crackle.
	TRANSFER,  ## Latched and moving time: thicker, brighter, pulses run along the bolt.
	RELEASE,  ## The tip snaps back to the muzzle and the bolt fades.
}

## Bits of the value [method advance] returns.
const EVENT_LATCHED: int = 1  ## The tip settled on the port.
const EVENT_RESEED: int = 2  ## [member bolt_seed] changed: build a new bolt.
const EVENT_PULSE: int = 4  ## A transfer pulse reached the end of the bolt.
const EVENT_ENDED: int = 8  ## The release finished; the arc is idle.

## Seconds from the first frame to the tip settling on the port.
const LATCH_SECONDS: float = 0.09
## Seconds from letting go to the bolt being gone.
const RELEASE_SECONDS: float = 0.12
## How far past the port the tip whips, as a share of the arc's length.
const OVERSHOOT: float = 0.08
## Share of [constant LATCH_SECONDS] at which the tip is furthest out.
const OVERSHOOT_AT: float = 0.72
## Bolts per second, slowest and fastest. Each interval is drawn between the two.
const RESEED_HZ_MIN: float = 20.0
const RESEED_HZ_MAX: float = 30.0
## Seconds for the charge to rise to 1 once a transfer starts, and to fall back after it.
const CHARGE_UP_SECONDS: float = 0.22
const CHARGE_DOWN_SECONDS: float = 0.3
## Transfer pulses that reach the end of the bolt per second at full charge.
const PULSE_HZ: float = 5.0
## Brightness while latching, on the frame the tip settles, and while held.
const LATCH_ENERGY: float = 1.15
const FLASH_ENERGY: float = 1.9
const HELD_ENERGY: float = 1.0
## Brightness the charge adds at full transfer.
const TRANSFER_ENERGY: float = 0.3
## Seconds for the contact flash to fall to 1/e.
const FLASH_DECAY_SECONDS: float = 0.07
## Brightness steps per second of the flicker between two bolts.
const FLICKER_HZ: float = 48.0

## Current state.
var state: State = State.IDLE
## How far the tip is from the muzzle as a share of the way to the port: 0 at the muzzle, 1 on
## the port, up to 1 + [constant OVERSHOOT] during the whip.
var reach: float = 0.0
## Brightness of the bolt: 0 hidden, 1 held, more while latching, flashing or transferring.
var energy: float = 0.0
## 0 while only held, rising to 1 during a transfer.
var charge: float = 0.0
## Brightness of the contact flash, 1 on the frame the tip settles and fading after it.
var flash: float = 0.0
## Counts transfer pulses that reached the end of the bolt, with the fraction of the next one.
var pulse_phase: float = 0.0
## Counts flicker steps; branches change brightness whenever it passes a whole number.
var flicker_tick: float = 0.0
## 1 when the whip starts, falling to 0 on contact: how much further the bolt bows.
var whip: float = 0.0
## Seed of the bolt to show now.
var bolt_seed: int = 0
## How hard the current bolt crackles, 0..1, drawn anew for every bolt.
var strength: float = 0.0
## Bolts seeded since [method begin].
var bolt_index: int = 0
## Pulses that landed during the last [method advance].
var pulses_landed: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _state_seconds: float = 0.0
var _reseed_in: float = 0.0
var _transfer_wanted: bool = false
var _release_reach: float = 1.0
var _release_energy: float = 1.0


## Starts the whip towards the port from any state. [param arc_seed] fixes every random choice
## of the run.
func begin(arc_seed: int) -> void:
	_rng.seed = arc_seed
	state = State.LATCHING
	_state_seconds = 0.0
	_transfer_wanted = false
	charge = 0.0
	flash = 0.0
	pulse_phase = 0.0
	flicker_tick = 0.0
	pulses_landed = 0
	bolt_index = 0
	_reseed_in = 0.0
	reach = 0.0
	whip = 1.0
	energy = LATCH_ENERGY


## Asks for the transfer look. While latching the request is kept and applied on contact.
func set_transferring(active: bool) -> void:
	_transfer_wanted = active
	if state == State.HELD and active:
		state = State.TRANSFER
	elif state == State.TRANSFER and not active:
		state = State.HELD


## True between [method set_transferring] (true) and the next false or [method release].
func is_transfer_wanted() -> bool:
	return _transfer_wanted


## Lets go: the tip snaps back from wherever it is. Does nothing when idle or already releasing.
func release() -> void:
	if state == State.IDLE or state == State.RELEASE:
		return
	_release_reach = reach
	_release_energy = maxf(energy, HELD_ENERGY)
	_transfer_wanted = false
	state = State.RELEASE
	_state_seconds = 0.0


## Goes idle at once, with no release.
func cut() -> void:
	state = State.IDLE
	_transfer_wanted = false
	reach = 0.0
	whip = 0.0
	energy = 0.0
	charge = 0.0
	flash = 0.0


## True from the first frame of the whip to the last frame of the release.
func is_active() -> bool:
	return state != State.IDLE


## Moves the arc [param delta] seconds on and returns the [code]EVENT_*[/code] bits of what
## happened.
func advance(delta: float) -> int:
	pulses_landed = 0
	if state == State.IDLE:
		return 0
	var events: int = 0
	var step: float = maxf(delta, 0.0)
	_state_seconds += step
	if state == State.LATCHING and _state_seconds >= LATCH_SECONDS:
		_state_seconds -= LATCH_SECONDS
		state = State.TRANSFER if _transfer_wanted else State.HELD
		flash = 1.0
		events |= EVENT_LATCHED
	elif state == State.RELEASE and _state_seconds >= RELEASE_SECONDS:
		cut()
		return EVENT_ENDED
	else:
		flash *= exp(-step / FLASH_DECAY_SECONDS)
	flicker_tick += step * FLICKER_HZ
	_advance_charge(step)
	events |= _advance_pulses(step)
	_reseed_in -= step
	if _reseed_in <= 0.0:
		_reseed()
		events |= EVENT_RESEED
	_update_shape()
	return events


## The tip's reach [param seconds] into the whip: out past the port, then back onto it.
static func latch_reach(seconds: float) -> float:
	var t: float = clampf(seconds / LATCH_SECONDS, 0.0, 1.0)
	if t < OVERSHOOT_AT:
		var out: float = 1.0 - t / OVERSHOOT_AT
		return (1.0 + OVERSHOOT) * (1.0 - out * out)
	return 1.0 + OVERSHOOT * (1.0 - smoothstep(OVERSHOOT_AT, 1.0, t))


func _advance_charge(step: float) -> void:
	if state == State.TRANSFER:
		charge = minf(charge + step / CHARGE_UP_SECONDS, 1.0)
	else:
		charge = maxf(charge - step / CHARGE_DOWN_SECONDS, 0.0)


func _advance_pulses(step: float) -> int:
	if charge <= 0.0:
		return 0
	var before: int = floori(pulse_phase)
	pulse_phase += step * PULSE_HZ * charge
	pulses_landed = floori(pulse_phase) - before
	return EVENT_PULSE if pulses_landed > 0 and state == State.TRANSFER else 0


func _reseed() -> void:
	bolt_index += 1
	bolt_seed = _rng.randi()
	strength = _rng.randf()
	# After a long frame the next bolt is still a whole interval away: never two in one step.
	_reseed_in = 1.0 / _rng.randf_range(RESEED_HZ_MIN, RESEED_HZ_MAX)


func _update_shape() -> void:
	match state:
		State.LATCHING:
			reach = latch_reach(_state_seconds)
			whip = 1.0 - clampf(_state_seconds / LATCH_SECONDS, 0.0, 1.0)
			energy = LATCH_ENERGY
		State.RELEASE:
			var t: float = clampf(_state_seconds / RELEASE_SECONDS, 0.0, 1.0)
			var left: float = 1.0 - t
			reach = _release_reach * left * left
			whip = t
			energy = _release_energy * left
		_:
			reach = 1.0
			whip = 0.0
			var flicker: float = lerpf(0.82, 1.0, strength)
			energy = (HELD_ENERGY + TRANSFER_ENERGY * charge) * flicker
			energy += (FLASH_ENERGY - HELD_ENERGY) * flash
