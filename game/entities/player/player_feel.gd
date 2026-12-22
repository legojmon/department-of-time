class_name PlayerFeel
extends Resource
## Every number that decides how the player feels to control: walking, the jump arc, the
## late-jump and early-jump allowances, the camera's small reactions, the way the T-01 moves
## in the hand and the hit-feel kicks. One resource, so feel is tuned in one place and a
## variant (for a cut-scene, an accessibility preset, a test) is one file.
##
## Springs are given as a natural frequency in hertz and a damping ratio: 1.0 is critically
## damped (returns as fast as possible without overshoot, the default), below 1.0 overshoots
## and wobbles, above 1.0 creeps back. They are integrated in closed form ([ViewSpring]), so
## the motion is the same at any frame rate.
##
## Times that the rules count in physics ticks (the late-jump and jump-buffer windows) are
## given in seconds here and turned into whole ticks by [JumpModel].

## Hard ceiling of the field-of-view punch, in degrees (the brief's accessibility limit).
const MAX_FOV_PUNCH_DEGREES: float = 1.5

@export_group("Walk")
## Walking speed.
@export_range(0.5, 10.0, 0.1, "suffix:m/s") var walk_speed: float = 3.2
## Sprinting speed (Shift, forwards only).
@export_range(0.5, 12.0, 0.1, "suffix:m/s") var sprint_speed: float = 5.2
## How fast the player reaches the wanted speed on the ground.
@export_range(1.0, 100.0, 0.5, "suffix:m/s²") var ground_acceleration: float = 22.0
## How fast the player stops, or turns around, on the ground.
@export_range(1.0, 100.0, 0.5, "suffix:m/s²") var ground_deceleration: float = 28.0
## Share of the ground acceleration available in the air: steering, not flying.
@export_range(0.0, 1.0, 0.01) var air_control: float = 0.35
## Tallest step or kerb walked up without jumping.
@export_range(0.0, 0.6, 0.01, "suffix:m") var max_step_height: float = 0.3

@export_group("Jump")
## Height the feet reach at the top of a jump.
@export_range(0.1, 2.5, 0.01, "suffix:m") var jump_apex_height: float = 1.0
## Time from take-off to the top. Shorter is snappier (and needs more gravity).
@export_range(0.1, 1.0, 0.01, "suffix:s") var jump_rise_time: float = 0.32
## Gravity while falling, as a multiple of the gravity while rising: the fall is faster
## than the rise, which is what makes the arc feel tight.
@export_range(1.0, 4.0, 0.05) var fall_gravity_scale: float = 1.6
## Fastest fall.
@export_range(5.0, 100.0, 0.5, "suffix:m/s") var terminal_fall_speed: float = 40.0
## Late jump ("coyote time"): a jump still works this long after walking off an edge.
@export_range(0.0, 0.5, 0.005, "suffix:s") var coyote_time: float = 0.12
## Early jump: a press this long before landing jumps on landing.
@export_range(0.0, 0.5, 0.005, "suffix:s") var jump_buffer_time: float = 0.12

@export_group("Look")
## How far the view can pitch up or down.
@export_range(60.0, 89.0, 1.0, "degrees") var pitch_limit_degrees: float = 86.0
## Deliver every mouse event on its own instead of one merged event per frame
## ([member Input.use_accumulated_input] off) while the player exists.
@export var unmerged_mouse_events: bool = true

@export_group("View")
## Height of the eye above the feet.
@export_range(1.0, 2.0, 0.01, "suffix:m") var eye_height: float = 1.62
## Sideways and vertical head bob at walking speed. Kept very small.
@export var bob_amplitude: Vector2 = Vector2(0.0045, 0.009)
## Distance covered per footstep at walking speed.
@export_range(0.3, 1.5, 0.01, "suffix:m") var stride_length: float = 0.74
## How fast the eye catches up after the feet went up or down a step, as a multiple of the
## remaining gap per second.
@export_range(2.0, 40.0, 0.5) var step_smoothing: float = 14.0
## Camera dip on landing per metre per second of fall speed.
@export_range(0.0, 0.05, 0.0005, "suffix:m per m/s") var landing_dip_per_speed: float = 0.0085
## Deepest landing dip.
@export_range(0.0, 0.4, 0.005, "suffix:m") var landing_dip_max: float = 0.13
## Falls slower than this land without a dip (steps, kerbs).
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var landing_min_fall_speed: float = 2.0
## Spring that brings the eye back up after a landing.
@export_range(0.5, 12.0, 0.1, "suffix:Hz") var landing_spring_hz: float = 3.4
@export_range(0.2, 2.0, 0.05) var landing_spring_damping: float = 1.0

@export_group("Hit feel: camera")
## Upward camera kick when a target latches, in degrees.
@export_range(0.0, 2.0, 0.01, "degrees") var latch_kick_degrees: float = 0.32
## Sideways share of the latch kick: away from the emitter that fired.
@export_range(0.0, 1.0, 0.01) var latch_kick_side: float = 0.5
## Upward camera kick when a transfer starts, in degrees.
@export_range(0.0, 2.0, 0.01, "degrees") var transfer_kick_degrees: float = 0.45
## Field-of-view punch on a latch, in degrees (wider for an instant).
@export_range(0.0, 1.5, 0.01, "degrees") var latch_fov_punch_degrees: float = 0.6
## Field-of-view punch when a transfer starts, in degrees.
@export_range(0.0, 1.5, 0.01, "degrees") var transfer_fov_punch_degrees: float = 1.2
## Spring that returns the camera kick.
@export_range(1.0, 20.0, 0.1, "suffix:Hz") var kick_spring_hz: float = 7.0
@export_range(0.2, 2.0, 0.05) var kick_spring_damping: float = 1.0
## Spring that returns the field-of-view punch.
@export_range(1.0, 20.0, 0.1, "suffix:Hz") var fov_spring_hz: float = 5.5
@export_range(0.2, 2.0, 0.05) var fov_spring_damping: float = 1.0

@export_group("Hit feel: transfer")
## Seconds between transfer pulses at the full rate. Pulses come slower while the flow
## ramps up; sounds and vent puffs hang on them.
@export_range(0.03, 1.0, 0.005, "suffix:s") var transfer_pulse_interval: float = 0.12

@export_group("Viewmodel: sway and bob")
## Share of a view turn the tool stays behind by before its spring catches up.
@export_range(0.0, 1.0, 0.01) var sway_lag: float = 0.22
## Largest lag, in degrees.
@export_range(0.0, 15.0, 0.1, "degrees") var sway_max_degrees: float = 4.5
## Spring that brings the tool back behind the view.
@export_range(1.0, 20.0, 0.1, "suffix:Hz") var sway_spring_hz: float = 5.0
@export_range(0.2, 2.0, 0.05) var sway_spring_damping: float = 1.0
## Metres the tool slides per degree of lag (it also turns by the lag itself).
@export_range(0.0, 0.01, 0.0001, "suffix:m/°") var sway_slide: float = 0.0016
## Sideways and vertical walk bob of the tool at walking speed.
@export var viewmodel_bob: Vector2 = Vector2(0.0055, 0.0032)
## Roll of the tool with each step, in degrees.
@export_range(0.0, 5.0, 0.05, "degrees") var viewmodel_bob_roll_degrees: float = 0.7
## Offset and turn (degrees) added while sprinting: the tool tilts down and in.
@export var sprint_offset: Vector3 = Vector3(-0.025, -0.03, 0.03)
@export var sprint_rotation_degrees: Vector3 = Vector3(-14.0, 18.0, 8.0)

@export_group("Viewmodel: jump and land")
## Metres the tool trails per metre per second of vertical speed: it hangs low on the way
## up and floats up while falling.
@export_range(0.0, 0.02, 0.0005, "suffix:m per m/s") var air_trail: float = 0.0045
## Largest trail.
@export_range(0.0, 0.1, 0.001, "suffix:m") var air_trail_max: float = 0.03
## Downward shove of the tool on landing per metre per second of fall speed.
@export_range(0.0, 0.02, 0.0005, "suffix:m per m/s") var land_shove: float = 0.004
## Spring of the vertical trail and the landing shove.
@export_range(1.0, 20.0, 0.1, "suffix:Hz") var air_spring_hz: float = 4.5
@export_range(0.2, 2.0, 0.05) var air_spring_damping: float = 1.0

@export_group("Viewmodel: latch, recoil and jitter")
## Peak shove back towards the shoulder when a target latches.
@export_range(0.0, 0.08, 0.001, "suffix:m") var latch_kick_back: float = 0.014
## Peak turn on a latch, in degrees: x lifts the nose, y twists away from the side that
## fired, z rolls.
@export var latch_kick_rotation_degrees: Vector3 = Vector3(1.6, 1.1, 1.4)
## Peak shove back when a transfer starts.
@export_range(0.0, 0.1, 0.001, "suffix:m") var recoil_kick_back: float = 0.024
## Peak nose lift when a transfer starts, in degrees.
@export_range(0.0, 10.0, 0.1, "degrees") var recoil_kick_pitch_degrees: float = 2.6
## Spring that returns latch and recoil kicks.
@export_range(1.0, 30.0, 0.1, "suffix:Hz") var kick_return_hz: float = 8.0
@export_range(0.2, 2.0, 0.05) var kick_return_damping: float = 1.0
## Tremble of the tool at the full transfer rate: metres and degrees.
@export_range(0.0, 0.005, 0.00005, "suffix:m") var jitter_position: float = 0.00045
@export_range(0.0, 2.0, 0.01, "degrees") var jitter_rotation_degrees: float = 0.15
## Steady push back and nose-down lean held while time flows.
@export_range(0.0, 0.03, 0.0005, "suffix:m") var transfer_brace_back: float = 0.006
@export_range(0.0, 5.0, 0.05, "degrees") var transfer_brace_pitch_degrees: float = 0.8

@export_group("Viewmodel: lowering and walls")
## Offset and turn (degrees) of the lowered tool: menus, cut-scenes, pause.
@export var lowered_offset: Vector3 = Vector3(0.03, -0.34, 0.08)
@export var lowered_rotation_degrees: Vector3 = Vector3(-38.0, -10.0, -12.0)
## Spring that lowers and raises the tool.
@export_range(0.5, 12.0, 0.1, "suffix:Hz") var lower_spring_hz: float = 2.6
@export_range(0.2, 2.0, 0.05) var lower_spring_damping: float = 1.0
## The tool starts pulling in when the aim ray hits something nearer than this.
@export_range(0.1, 2.0, 0.01, "suffix:m") var tuck_distance: float = 0.72
## Offset and turn (degrees) of the fully tucked tool.
@export var tuck_offset: Vector3 = Vector3(-0.02, -0.015, 0.09)
@export var tuck_rotation_degrees: Vector3 = Vector3(16.0, 6.0, 0.0)
## Point in eye space the kicks and the jitter turn the tool about: roughly the wrist.
@export var viewmodel_pivot: Vector3 = Vector3(0.2, -0.2, -0.3)


## Gravity while rising, derived from the apex height and the rise time, in m/s².
func rise_gravity() -> float:
	return 2.0 * jump_apex_height / (jump_rise_time * jump_rise_time)


## Gravity while falling, in m/s².
func fall_gravity() -> float:
	return rise_gravity() * fall_gravity_scale


## Upward speed at take-off that reaches [member jump_apex_height], in m/s.
func jump_speed() -> float:
	return 2.0 * jump_apex_height / jump_rise_time


## Acceleration available for steering in the air, in m/s².
func air_acceleration() -> float:
	return ground_acceleration * air_control


## Problems with the values that would break movement, empty when they are usable.
func validate() -> PackedStringArray:
	var problems: PackedStringArray = []
	if sprint_speed < walk_speed:
		problems.append("sprint_speed is below walk_speed")
	if jump_rise_time <= 0.0 or jump_apex_height <= 0.0:
		problems.append("jump_apex_height and jump_rise_time must be positive")
	if fall_gravity_scale < 1.0:
		problems.append("fall_gravity_scale below 1 makes the fall slower than the rise")
	if maxf(latch_fov_punch_degrees, transfer_fov_punch_degrees) > MAX_FOV_PUNCH_DEGREES:
		problems.append("a field-of-view punch exceeds %.1f degrees" % MAX_FOV_PUNCH_DEGREES)
	if stride_length <= 0.0:
		problems.append("stride_length must be positive")
	return problems
