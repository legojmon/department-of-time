class_name RenderGlobals
extends RefCounted
## The project's global shader parameters and the room grade they carry.
##
## [code]world_chroma[/code] (float) is a floor of the saturation everywhere, for cutscenes and
## endings. [code]world_tint[/code] (vec3) is the 2 % temperature of the grey world: warm in
## living rooms, cool in dead zones (docs/art/style-bible.md section 2); it never tints an
## object's own colour. [code]dead_zone[/code] (float, 0 or 1) freezes the film grain and the
## hanging dust. All three must exist in Project Settings > Shader Globals; [method missing]
## lists the ones that do not.
## [br][br]
## Also the two accent colours of time effects ([constant PAST_COLOR],
## [constant FUTURE_COLOR]) and [method side_color].
## [br][br]
## Environments carry their grade as metadata ([constant META_WORLD_TINT],
## [constant META_DEAD_ZONE]); [method apply_environment] pushes it into the globals.

const WORLD_CHROMA: StringName = &"world_chroma"
const WORLD_TINT: StringName = &"world_tint"
const DEAD_ZONE: StringName = &"dead_zone"
## Every global shader parameter the rendering module's shaders read.
const NAMES: Array[StringName] = [WORLD_CHROMA, WORLD_TINT, DEAD_ZONE]

## Environment metadata: the [code]world_tint[/code] of the room ([Vector3]).
const META_WORLD_TINT: StringName = &"dot_world_tint"
## Environment metadata: true in a dead zone ([bool]).
const META_DEAD_ZONE: StringName = &"dot_dead_zone"

## No temperature.
const TINT_NEUTRAL: Vector3 = Vector3(1.0, 1.0, 1.0)
## Living rooms: about 2 % sepia, luminance kept.
const TINT_LIVING: Vector3 = Vector3(1.025, 1.0, 0.965)
## Dead zones: about 2 % blue-grey, luminance kept.
const TINT_DEAD: Vector3 = Vector3(0.975, 1.0, 1.035)

## Past (rewind) side of the T-01, #67BAFF. With [constant FUTURE_COLOR] the only two accent
## colours effects may use; they mean past and future and nothing else
## (docs/tech/CONTRACTS.md section 8).
const PAST_COLOR: Color = Color(0.404, 0.729, 1.0)
## Future (advance) side of the T-01, #FFA659.
const FUTURE_COLOR: Color = Color(1.0, 0.651, 0.349)


## Names of the globals missing from Project Settings. Shaders that read a missing global do
## not compile, so this should be empty.
static func missing() -> PackedStringArray:
	var out: PackedStringArray = []
	for parameter: StringName in NAMES:
		if not ProjectSettings.has_setting("shader_globals/%s" % parameter):
			out.append(String(parameter))
	return out


## Sets the temperature of the grey world.
static func set_world_tint(tint: Vector3) -> void:
	_set_global(WORLD_TINT, tint)


## Freezes (true) or releases the film grain and the hanging dust.
static func set_dead_zone(dead: bool) -> void:
	_set_global(DEAD_ZONE, 1.0 if dead else 0.0)


## Sets the saturation floor of the whole world, 0..1.5.
static func set_world_chroma(value: float) -> void:
	_set_global(WORLD_CHROMA, clampf(value, 0.0, 1.5))


## Applies the grade an environment carries in its metadata; neutral and living when it has
## none or is null.
static func apply_environment(environment: Environment) -> void:
	var tint: Vector3 = TINT_NEUTRAL
	var dead: bool = false
	if environment != null:
		var meta_tint: Variant = environment.get_meta(META_WORLD_TINT, TINT_NEUTRAL)
		var meta_dead: Variant = environment.get_meta(META_DEAD_ZONE, false)
		tint = meta_tint if meta_tint is Vector3 else TINT_NEUTRAL
		dead = meta_dead if meta_dead is bool else false
	set_world_tint(tint)
	set_dead_zone(dead)


## The accent colour of a side: blue for the past side (true), orange for the future side.
static func side_color(past: bool) -> Color:
	return PAST_COLOR if past else FUTURE_COLOR


static func _set_global(parameter: StringName, value: Variant) -> void:
	if ProjectSettings.has_setting("shader_globals/%s" % parameter):
		RenderingServer.global_shader_parameter_set(parameter, value)
