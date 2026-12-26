class_name QualityApplier
extends Node
## Applies the quality tier to the viewport this node renders into and to a room's
## [WorldEnvironment], and keeps them in step with the player's setting
## ([signal Events.quality_changed]) and with window resizes (the 3D scale depends on the
## output height). Also pushes the room grade the environment carries (world tint, dead zone)
## into the global shader parameters, see [RenderGlobals].
## [br][br]
## Put one in every stage (and in look-development scenes) next to the WorldEnvironment.

## The room's environment; empty applies only the viewport and renderer settings.
@export var world_environment: WorldEnvironment
## Forces a tier (0 Low, 1 Default, 2 High) instead of the player's setting; -1 follows the
## setting.
@export_range(-1, 2, 1) var tier_override: int = -1

var _tier: Quality.Tier = Quality.Tier.DEFAULT


func _ready() -> void:
	Events.quality_changed.connect(_on_quality_changed)
	get_viewport().size_changed.connect(_reapply)
	apply_tier(_wanted_tier())


func _exit_tree() -> void:
	if Events.quality_changed.is_connected(_on_quality_changed):
		Events.quality_changed.disconnect(_on_quality_changed)
	if get_viewport().size_changed.is_connected(_reapply):
		get_viewport().size_changed.disconnect(_reapply)


## Applies [param next_tier] now.
func apply_tier(next_tier: Quality.Tier) -> void:
	_tier = next_tier
	var environment: Environment = (
		world_environment.environment if world_environment != null else null
	)
	Quality.apply(next_tier, get_viewport(), environment)
	Quality.apply_key_lights(next_tier, get_tree())
	RenderGlobals.apply_environment(environment)


## The tier last applied.
func tier() -> Quality.Tier:
	return _tier


## [param value] (a settings integer) as a tier, defaulting to [constant Quality.Tier.DEFAULT].
static func to_tier(value: int) -> Quality.Tier:
	match value:
		0:
			return Quality.Tier.LOW
		2:
			return Quality.Tier.HIGH
		_:
			return Quality.Tier.DEFAULT


func _wanted_tier() -> Quality.Tier:
	if tier_override >= 0:
		return to_tier(tier_override)
	return to_tier(Settings.get_int(&"video", &"quality_tier"))


func _on_quality_changed(tier_value: int) -> void:
	if tier_override < 0:
		apply_tier(to_tier(tier_value))


func _reapply() -> void:
	apply_tier(_tier)
