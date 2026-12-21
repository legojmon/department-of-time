class_name PlaytestAging
extends Node
## The wearer's body in the play-test room (C27): a [SenescenceController] that turns
## stature and age into the eye height, the head's tip, walking and jumping, the hand's
## tremble and the age vision on the player's camera, applied to the player every frame.
##
## In a room where the wearer is a registered vessel ([method follow]) the ledger drives the
## age: the T-01's self-payment (P33) ages the body and gives the years back. Elsewhere keys
## stand in for it: PageUp / PageDown age the wearer ten years or take ten back (31 to 90).
## Home / End change the stature by 5 cm.

const AGE_STEP_YEARS: float = 10.0
const STATURE_STEP_M: float = 0.05
const STATURE_RANGE_M: Vector2 = Vector2(1.5, 2.0)
const BASE_FOV_DEGREES: float = 70.0

var senescence: SenescenceController

var _player: PlayerController
## The wearer's vessel when the ledger drives the age; the age keys are off then.
var _wearer: WearerVessel
var _head: Node3D
## Walking, sprinting and jump values of the player's feel at full strength.
var _base_walk_speed: float = 0.0
var _base_sprint_speed: float = 0.0
var _base_jump_apex: float = 0.0


## Gives [param player] a body of [param stature_m] metres at the print age.
func bind(player: PlayerController, stature_m: float = BodyMetrics.DEFAULT_STATURE_M) -> void:
	_player = player
	_head = player.camera().get_parent() as Node3D
	_base_walk_speed = player.feel.walk_speed
	_base_sprint_speed = player.feel.sprint_speed
	_base_jump_apex = player.feel.jump_apex_height
	senescence = SenescenceController.new()
	senescence.name = "Senescence"
	senescence.stature_m = stature_m
	senescence.sink = _apply
	add_child(senescence)
	senescence.attach_camera(player.camera())
	_apply(senescence)


## Sets the age in years; with [param at_once] the body is there now, otherwise it sinks or
## straightens over a second or so.
func set_age(years: float, at_once: bool = false) -> void:
	senescence.set_age_years(years)
	if at_once:
		senescence.snap()
		senescence.advance(0.0)
		_apply(senescence)


## Lets the ledger drive the age: the body follows every age [param wearer] applies, easing
## into it as it does with the keys, so a transfer ages the view smoothly.
func follow(wearer: WearerVessel) -> void:
	_wearer = wearer
	wearer.age_applied.connect(_on_wearer_age)
	set_age(wearer.age_years(), true)


func age_years() -> float:
	return senescence.age_years


func set_stature(metres: float) -> void:
	senescence.stature_m = clampf(metres, STATURE_RANGE_M.x, STATURE_RANGE_M.y)


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if _wearer != null and key.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		return
	match key.keycode:
		KEY_PAGEUP:
			set_age(senescence.age_years + AGE_STEP_YEARS)
		KEY_PAGEDOWN:
			set_age(senescence.age_years - AGE_STEP_YEARS)
		KEY_HOME:
			set_stature(senescence.stature_m + STATURE_STEP_M)
		KEY_END:
			set_stature(senescence.stature_m - STATURE_STEP_M)
		_:
			return
	get_viewport().set_input_as_handled()


func _on_wearer_age(_age_ms: int, _level: float, _phase: StringName) -> void:
	set_age(_wearer.age_years())


func _apply(body: SenescenceController) -> void:
	if _player == null or not _player.is_node_ready():
		return
	# The eyes stand where stature and age put them; the legs and the jump weaken with age.
	_player.feel.eye_height = body.eye_height_m
	_head.position.y = body.eye_height_m
	_player.feel.walk_speed = _base_walk_speed * body.speed_scale
	_player.feel.sprint_speed = _base_sprint_speed * body.speed_scale
	_player.feel.jump_apex_height = _base_jump_apex * body.jump_scale
	_player.head_pitch_bias_degrees = body.head_pitch_deg
	_player.set_base_fov(BASE_FOV_DEGREES * body.fov_scale)
	var viewmodel: ViewmodelMotion = _player.viewmodel()
	viewmodel.tremor_position = body.tremor_position
	viewmodel.tremor_rotation_degrees = body.tremor_rotation_degrees
