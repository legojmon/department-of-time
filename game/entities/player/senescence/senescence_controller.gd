class_name SenescenceController
extends Node
## The wearer's body at its present age: where the eyes are, how fast the legs go, how
## steady the hand is and what the eyes and ears still take in.
##
## Something else decides the age (the T-01 paying with the wearer's own time, a settlement
## stand rewinding him) and calls [method set_age_years]; the age may jump by decades in a
## second, in either direction. This node turns the age into numbers the player rig can use
## and smooths them so a jump feels like sinking, not like a cut:
## [br]- camera: [member eye_height_m], [member head_pitch_deg], [member fov_scale]
## [br]- collision: [member capsule_height_m]
## [br]- movement: [member speed_scale], [member jump_scale], [member stride_scale]
## [br]- tool in the hand: [member sway_scale], [member tremor_position],
## [member tremor_rotation_degrees]
## [br]- sight: an [AgeVisionEffect] on the camera given to [method attach_camera]
## [br]- hearing: an [AgeHearing] on the bus given to [method attach_hearing]
## [br][br]
## It knows nothing about the player scene. The integrator either reads the members after
## [signal applied] or hands in one [member sink] callable; the exact wiring to
## [code]PlayerController[/code], [code]PlayerFeel[/code] and [code]ViewmodelMotion[/code]
## is in docs/design/46-senescence.md.

## The age passed a multiple of ten: [param decade] is that multiple (40 to 90). Emitted in
## the order the decades were passed, in either direction.
signal crossed_decade(decade: int)
## The age reached the end of the lifeline ([constant AgeProfile.END_AGE]).
signal reached_end
## The outputs changed this frame; read them from [param controller].
signal applied(controller: SenescenceController)
## One heartbeat loud enough to hear. Hook for sound: nothing plays here.
signal heartbeat(strength: float)
## One breath in or out loud enough to hear. Hook for sound: nothing plays here.
signal breath(inhale: bool, strength: float)

## Years per second of ageing at which the body is under full strain.
const FULL_STRAIN_RATE: float = 15.0
## Extra full-frame blur per unit of focus error while the eyes hunt for focus.
const HUNT_GAIN: float = 14.0
## Largest blur the hunting adds, 0 to 1 of the blur stack.
const HUNT_LIMIT: float = 0.55
## Degrees the head tips forward per metre per second of sinking.
const SINK_PITCH_PER_SPEED: float = 22.0
## Largest tip of the head from sinking, in degrees.
const SINK_PITCH_LIMIT: float = 3.5

## Curves the body follows. Null uses the built-in profile.
@export var profile: AgeProfile
## The player's accessibility choices. Null uses the defaults.
@export var settings: SenescenceSettings
## Stature of the body at the print age, in metres.
## Changing it at run time moves the eyes there through the body spring.
@export_range(1.4, 2.1, 0.001, "suffix:m") var stature_m: float = BodyMetrics.DEFAULT_STATURE_M:
	set(value):
		stature_m = value
		if profile != null:
			_metrics = BodyMetrics.new(profile, stature_m)
			_dirty = true
## Age the body starts at.
@export_range(31.0, 90.0, 0.1, "suffix:years") var start_age_years: float = AgeProfile.PRINT_AGE
## Call [method advance] every frame. Turn off to drive it by hand (tests, cut-scenes).
@export var auto_advance: bool = true
## Spring of the eye height: a little under-damped so the body sinks and settles.
@export_range(0.3, 6.0, 0.05, "suffix:Hz") var body_spring_hz: float = 1.5
@export_range(0.3, 2.0, 0.05) var body_spring_damping: float = 0.85
## Show the blur level (red) and one-metre distance bands (green) instead of the view.
@export var debug_view: bool = false

## Present age in years, [constant AgeProfile.PRINT_AGE] to [constant AgeProfile.END_AGE].
var age_years: float = AgeProfile.PRINT_AGE:
	set = set_age_years
## Height of the eyes above the feet, in metres.
var eye_height_m: float = 0.0
## Height of the standing collision capsule, in metres.
var capsule_height_m: float = 0.0
## Height of the crouching collision capsule, in metres.
var crouch_capsule_height_m: float = 0.0
## Forward tip of the head in degrees; positive looks down. Add it to the camera's pitch.
var head_pitch_deg: float = 0.0
## Multiplier for walking and sprinting speed.
var speed_scale: float = 1.0
## Multiplier for the jump apex height.
var jump_scale: float = 1.0
## Multiplier for the stride length (and with it the head bob's wavelength).
var stride_scale: float = 1.0
## Multiplier for the tool's sway lag.
var sway_scale: float = 1.0
## Multiplier for the camera's field of view.
var fov_scale: float = 1.0
## Size of the hand's tremble now, in metres and in degrees.
var tremor_amplitude_m: float = 0.0
var tremor_amplitude_deg: float = 0.0
## The hand's tremble this frame: add to the tool's position (metres, camera space).
var tremor_position: Vector3 = Vector3.ZERO
## The hand's tremble this frame: add to the tool's rotation (degrees).
var tremor_rotation_degrees: Vector3 = Vector3.ZERO
## Smoothed speed of ageing, in years per second; negative while growing younger.
var ageing_rate: float = 0.0
## Effort of the body, 0 to 1: standing strain of the age plus the shock of rapid ageing.
var effort: float = 0.0
## What the eyes do to the view this frame.
var vision: AgeVisionParams = AgeVisionParams.new()
## Called with this controller whenever [signal applied] fires. Optional.
var sink: Callable = Callable()

var _metrics: BodyMetrics
var _eye_spring: AgeSpring = AgeSpring.new()
var _pitch_spring: AgeSpring = AgeSpring.new(2.5, 1.0)
var _focus_spring: AgeSpring = AgeSpring.new(1.6, 0.3)
var _advanced_age: float = AgeProfile.PRINT_AGE
var _time: float = 0.0
var _beat_clock: float = 0.0
var _breath_clock: float = 0.0
var _inhale: bool = true
var _dirty: bool = true
var _ended: bool = false
var _silent: bool = false
var _effect: AgeVisionEffect
var _camera: Camera3D
var _hearing: AgeHearing = AgeHearing.new()


func _init() -> void:
	_rebuild()


func _ready() -> void:
	_rebuild()
	_silent = true
	age_years = start_age_years
	_silent = false
	snap()


func _exit_tree() -> void:
	detach_camera()
	_hearing.detach()


func _process(delta: float) -> void:
	if auto_advance:
		advance(delta)


## Sets the age, limited to 31 to 90. Emits [signal crossed_decade] for every multiple of
## ten passed on the way and [signal reached_end] on arriving at 90.
func set_age_years(years: float) -> void:
	var old_age: float = age_years
	var new_age: float = AgeProfile.clamp_age(years)
	if is_equal_approx(old_age, new_age):
		return
	age_years = new_age
	_dirty = true
	if _silent:
		_ended = new_age >= AgeProfile.END_AGE
		return
	if new_age > old_age:
		var decade: int = floori(old_age / 10.0) * 10 + 10
		while float(decade) <= new_age:
			crossed_decade.emit(decade)
			decade += 10
	else:
		var decade: int = ceili(old_age / 10.0) * 10 - 10
		if is_equal_approx(old_age, float(decade + 10)):
			decade += 10
		while float(decade) > new_age:
			crossed_decade.emit(decade)
			decade -= 10
	var at_end: bool = new_age >= AgeProfile.END_AGE
	if at_end and not _ended:
		reached_end.emit()
	_ended = at_end


## Puts every smoothed output at rest for the present age: no sinking, no hunting. Use
## after a teleport, a load or a cut.
func snap() -> void:
	_rebuild()
	_advanced_age = age_years
	ageing_rate = 0.0
	_eye_spring.snap(_eye_target())
	_pitch_spring.snap(_pitch_rest())
	_focus_spring.snap(_focus_target())
	_dirty = true
	advance(0.0)


## Advances the body by [param delta] seconds and updates every output.
func advance(delta: float) -> void:
	var options: SenescenceSettings = _options()
	if delta > 0.0:
		_time += delta
		var rate: float = (age_years - _advanced_age) / delta
		ageing_rate = lerpf(ageing_rate, rate, 1.0 - exp(-delta / 0.12))
	_advanced_age = age_years

	_eye_spring.frequency_hz = body_spring_hz
	_eye_spring.damping_ratio = body_spring_damping
	_eye_spring.target = _eye_target()
	eye_height_m = _eye_spring.step(delta)
	var fixed: bool = options.fixed_camera_height
	var body_age: float = AgeProfile.PRINT_AGE if fixed else age_years
	capsule_height_m = maxf(
		_metrics.capsule_height_m(body_age), eye_height_m + BodyMetrics.MIN_HEADROOM_M
	)
	crouch_capsule_height_m = capsule_height_m * BodyMetrics.CROUCH_FRACTION
	var sinking: float = clampf(
		-_eye_spring.velocity * SINK_PITCH_PER_SPEED, -SINK_PITCH_LIMIT, SINK_PITCH_LIMIT
	)
	_pitch_spring.target = _pitch_rest() + sinking
	head_pitch_deg = _pitch_spring.step(delta)

	var age: float = age_years
	speed_scale = profile.speed_scale.sample(age)
	jump_scale = profile.jump_scale.sample(age)
	stride_scale = profile.stride_scale.sample(age)
	sway_scale = profile.sway_scale.sample(age)
	fov_scale = lerpf(1.0, profile.fov_scale.sample(age), options.vision_strength)
	_update_tremor()
	_update_vitals(delta)
	_update_vision(delta)
	_hearing.apply_age(profile, age)

	var moving: bool = not (
		_eye_spring.is_settled()
		and _pitch_spring.is_settled(0.01)
		and _focus_spring.is_settled()
		and absf(ageing_rate) < 0.01
	)
	if _dirty or moving or tremor_amplitude_m > 0.0:
		_dirty = false
		applied.emit(self)
		if sink.is_valid():
			sink.call(self)


## Puts the age vision on [param camera] (its [member Camera3D.compositor] is created or
## extended). Only that camera sees through old eyes; mirror cameras do not.
func attach_camera(camera: Camera3D) -> void:
	detach_camera()
	if camera == null:
		return
	_camera = camera
	_effect = AgeVisionEffect.new()
	if camera.compositor == null:
		camera.compositor = Compositor.new()
	var effects: Array[CompositorEffect] = []
	effects.assign(camera.compositor.compositor_effects)
	effects.append(_effect)
	camera.compositor.compositor_effects = effects
	_effect.set_params(vision)


## Takes the age vision off the camera again.
func detach_camera() -> void:
	if is_instance_valid(_camera) and _camera.compositor != null and _effect != null:
		var effects: Array[CompositorEffect] = []
		effects.assign(_camera.compositor.compositor_effects)
		effects.erase(_effect)
		_camera.compositor.compositor_effects = effects
	_camera = null
	_effect = null


## The effect on the attached camera, or null.
func vision_effect() -> AgeVisionEffect:
	return _effect


## Puts old ears on audio bus [param bus]. Returns false when there is no such bus.
func attach_hearing(bus: StringName) -> bool:
	var attached: bool = _hearing.attach(bus)
	_hearing.apply_age(profile, age_years)
	return attached


## The ears: cut-off, level and the ringing level.
func hearing() -> AgeHearing:
	return _hearing


## Where the eyes are, by age, for this body.
func metrics() -> BodyMetrics:
	return _metrics


func _rebuild() -> void:
	if profile == null:
		profile = AgeProfile.new()
	if _metrics == null or _metrics.profile != profile or _metrics.stature_m != stature_m:
		_metrics = BodyMetrics.new(profile, stature_m)
		_eye_spring.snap(_eye_target())


func _options() -> SenescenceSettings:
	if settings == null:
		settings = SenescenceSettings.new()
	return settings


func _eye_target() -> float:
	var fixed: bool = settings != null and settings.fixed_camera_height
	return _metrics.eye_height_m(AgeProfile.PRINT_AGE if fixed else age_years)


func _pitch_rest() -> float:
	if settings != null and settings.fixed_camera_height:
		return 0.0
	return profile.stoop_pitch_deg.sample(age_years)


func _focus_target() -> float:
	return inverse_lerp(AgeProfile.PRINT_AGE, AgeProfile.END_AGE, age_years)


func _update_tremor() -> void:
	tremor_amplitude_m = profile.tremor_position_m.sample(age_years)
	tremor_amplitude_deg = profile.tremor_rotation_deg.sample(age_years)
	if tremor_amplitude_m <= 0.0 and tremor_amplitude_deg <= 0.0:
		tremor_position = Vector3.ZERO
		tremor_rotation_degrees = Vector3.ZERO
		return
	# Two close frequencies beat against each other, so the tremble swells and fades.
	var phase: float = TAU * profile.tremor_hz.sample(age_years) * _time
	var swell: float = 0.65 + 0.35 * sin(phase * 0.11)
	tremor_position = (
		Vector3(sin(phase), 0.8 * sin(phase * 1.13 + 1.3), 0.3 * sin(phase * 0.87 + 2.1))
		* (tremor_amplitude_m * swell)
	)
	tremor_rotation_degrees = (
		Vector3(0.6 * sin(phase * 1.07 + 0.5), 0.4 * sin(phase * 0.93 + 4.0), sin(phase + 0.9))
		* (tremor_amplitude_deg * swell)
	)


func _update_vitals(delta: float) -> void:
	var shock: float = clampf(absf(ageing_rate) / FULL_STRAIN_RATE, 0.0, 1.0)
	var wanted: float = clampf(profile.strain.sample(age_years) + shock, 0.0, 1.0)
	# Effort jumps up with a shock and takes seconds to calm down.
	var pace: float = 0.15 if wanted > effort else 2.5
	effort = lerpf(effort, wanted, 1.0 - exp(-delta / pace)) if delta > 0.0 else effort
	if effort < 0.05 or delta <= 0.0:
		return
	_beat_clock += delta * lerpf(62.0, 118.0, effort) / 60.0
	if _beat_clock >= 1.0:
		_beat_clock = fmod(_beat_clock, 1.0)
		heartbeat.emit(effort)
	_breath_clock += delta / lerpf(2.1, 1.0, effort)
	if _breath_clock >= 1.0:
		_breath_clock = fmod(_breath_clock, 1.0)
		breath.emit(_inhale, effort)
		_inhale = not _inhale


func _update_vision(delta: float) -> void:
	var options: SenescenceSettings = _options()
	vision = AgeVisionParams.from_profile(profile, age_years, options)
	# The focus follows the age on a loose spring: while it lags or swings past, the eyes
	# hunt and the whole view blurs.
	_focus_spring.target = _focus_target()
	_focus_spring.step(delta)
	var hunting: float = absf(_focus_spring.position - _focus_spring.target) * HUNT_GAIN
	vision.add_pulse(minf(hunting, HUNT_LIMIT), options)
	vision.time_s = _time
	vision.debug_view = 1.0 if debug_view else 0.0
	if _effect != null:
		_effect.set_params(vision)
