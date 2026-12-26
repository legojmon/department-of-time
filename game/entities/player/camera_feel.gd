class_name CameraFeel
extends RefCounted
## The camera's small reactions, on springs: the dip on landing, a tiny kick when a target
## latches or a transfer starts, and a field-of-view punch of at most
## [constant PlayerFeel.MAX_FOV_PUNCH_DEGREES].
##
## The kick and the punch are multiplied by [member shake_scale] (the screen shake setting,
## 0 turns them off); the landing dip by [member bob_scale] (the view bob setting). The
## owner calls [method step] once per rendered frame and adds [method position_offset],
## [method rotation_offset] and [method fov_offset] to the camera.

## Section and keys of the optional settings behind [member shake_scale] and
## [member bob_scale]: a float 0..1 or a bool each. Until Settings has them, both are 1.
const SETTING_SECTION: StringName = &"accessibility"
const SETTING_SCREEN_SHAKE: StringName = &"screen_shake"
const SETTING_VIEW_BOB: StringName = &"view_bob"

## Tunables. Never null.
var feel: PlayerFeel
## Screen shake setting, 0 (off) to 1.
var shake_scale: float = 1.0
## View bob setting, 0 (off) to 1.
var bob_scale: float = 1.0

var _dip: ViewSpring = ViewSpring.new()
var _kick: ViewSpring = ViewSpring.new()
var _fov: ViewSpring = ViewSpring.new()


func _init(player_feel: PlayerFeel = null) -> void:
	feel = player_feel if player_feel != null else PlayerFeel.new()


## The strength 0..1 a setting value stands for: a bool is off or full, a number is
## clamped, and anything else (null included: the setting does not exist) is full.
static func scale_of(value: Variant) -> float:
	if value is bool:
		var on: bool = value
		return 1.0 if on else 0.0
	if value is float or value is int:
		var amount: float = value
		return clampf(amount, 0.0, 1.0)
	return 1.0


## Takes [member shake_scale] and [member bob_scale] from Settings, where they exist.
func read_settings() -> void:
	shake_scale = scale_of(_setting(SETTING_SCREEN_SHAKE))
	bob_scale = scale_of(_setting(SETTING_VIEW_BOB))


## The player landed after falling at [param fall_speed] m/s: the eye dips in proportion
## and springs back. Falls slower than [member PlayerFeel.landing_min_fall_speed] do nothing.
func land(fall_speed: float) -> void:
	if fall_speed < feel.landing_min_fall_speed or bob_scale <= 0.0:
		return
	var depth: float = minf(fall_speed * feel.landing_dip_per_speed, feel.landing_dip_max)
	_dip.frequency_hz = feel.landing_spring_hz
	_dip.kick_to_peak(Vector3(0.0, -depth * bob_scale, 0.0))


## A target latched on the past ([param side] 0, the left emitter) or future (1) side with
## [param strength] 0..1: the view nudges up and away from that emitter.
func latch(side: int, strength: float = 1.0) -> void:
	# Rotation y is yaw to the left: the left (past) emitter pushes the view to the right.
	var sideways: float = feel.latch_kick_side * (-1.0 if side == 0 else 1.0)
	_kick_degrees(Vector3(1.0, sideways, 0.0) * feel.latch_kick_degrees * strength)
	punch_fov(feel.latch_fov_punch_degrees * strength)


## A transfer started with [param strength] 0..1.
func transfer_start(strength: float = 1.0) -> void:
	_kick_degrees(Vector3(feel.transfer_kick_degrees * strength, 0.0, 0.0))
	punch_fov(feel.transfer_fov_punch_degrees * strength)


## Widens the field of view for an instant by up to [param degrees].
func punch_fov(degrees: float) -> void:
	if shake_scale <= 0.0 or degrees <= 0.0:
		return
	_fov.frequency_hz = feel.fov_spring_hz
	_fov.kick_to_peak(Vector3(minf(degrees, PlayerFeel.MAX_FOV_PUNCH_DEGREES) * shake_scale, 0, 0))


## Advances the springs by [param delta] seconds.
func step(delta: float) -> void:
	_dip.frequency_hz = feel.landing_spring_hz
	_dip.damping_ratio = feel.landing_spring_damping
	_kick.frequency_hz = feel.kick_spring_hz
	_kick.damping_ratio = feel.kick_spring_damping
	_fov.frequency_hz = feel.fov_spring_hz
	_fov.damping_ratio = feel.fov_spring_damping
	_dip.step(delta)
	_kick.step(delta)
	_fov.step(delta)


## Offset of the eye in metres (the landing dip, never deeper than the configured maximum).
func position_offset() -> Vector3:
	return Vector3(0.0, clampf(_dip.value.y, -feel.landing_dip_max, feel.landing_dip_max), 0.0)


## Extra camera rotation in radians (x pitch up, y yaw left, z roll).
func rotation_offset() -> Vector3:
	return _kick.value


## Extra field of view in degrees, within plus or minus the hard ceiling.
func fov_offset() -> float:
	var limit: float = PlayerFeel.MAX_FOV_PUNCH_DEGREES
	return clampf(_fov.value.x, -limit, limit)


## Stops every reaction at once (teleports, cut-scene cuts).
func reset() -> void:
	_dip.snap()
	_kick.snap()
	_fov.snap()


func _setting(key: StringName) -> Variant:
	if not Settings.has_setting(SETTING_SECTION, key):
		return null
	return Settings.get_value(SETTING_SECTION, key)


func _kick_degrees(peak_degrees: Vector3) -> void:
	if shake_scale <= 0.0:
		return
	_kick.frequency_hz = feel.kick_spring_hz
	_kick.kick_to_peak(peak_degrees * (PI / 180.0) * shake_scale)
