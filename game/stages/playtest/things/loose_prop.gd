class_name LooseProp
extends RigidBody3D
## Anything small in a room that holds no time: cups, paper, books, chairs. It can be picked
## up (E), tossed (G), kicked aside by walking into it and knocked by the T-01's beam. The
## player passes through instead of standing on it (see [PlaytestThings]), so no pile of
## furniture is ever a way round a puzzle. R puts it back where it was.

## It hit something at [param speed] m/s at [param at] (for sounds).
signal knocked(speed: float, at: Vector3)

const GROUP: StringName = &"loose_props"
## Below this it settles without a noise.
const QUIET_SPEED: float = 0.5
## A prop that falls out of the room goes back to its place.
const LOST_BELOW: float = -12.0

## Half the footprint, in metres: how close a walker comes before kicking it.
var reach: float = 0.1
var height: float = 0.1

var _home: Transform3D
var _speed: float = 0.0


func _init() -> void:
	add_to_group(GROUP)
	set_meta(ItemCarrier.CARRIABLE, true)
	collision_layer = PlaytestKit.LAYER_INTERACTABLE
	collision_mask = PlaytestKit.LAYER_WORLD | PlaytestKit.LAYER_INTERACTABLE
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 2
	angular_damp = 0.6
	body_entered.connect(_on_body_entered)


func _ready() -> void:
	mark_home()
	sleeping = true


## Makes where it is now the place R returns it to.
func mark_home() -> void:
	_home = transform


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	_speed = state.linear_velocity.length()
	if state.transform.origin.y < LOST_BELOW:
		go_home.call_deferred()


## Back to where the room was dressed with it.
func go_home() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	transform = _home
	reset_physics_interpolation()
	sleeping = true


## Pushes it by [param velocity] m/s whatever it weighs, up to what a person could.
func nudge(velocity: Vector3) -> void:
	if freeze:
		return
	sleeping = false
	apply_impulse(velocity * minf(mass, 4.0), Vector3(0.0, height * 0.3, 0.0))


func _on_body_entered(_body: Node) -> void:
	if _speed > QUIET_SPEED:
		knocked.emit(_speed, global_position)
