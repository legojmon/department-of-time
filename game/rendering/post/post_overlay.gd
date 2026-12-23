class_name PostOverlay
extends CanvasLayer
## Film grain and vignette over the whole view (docs/art/style-bible.md section 2): one
## full-screen [code]blend_mul[/code] pass, drawn under the HUD. The grain freezes when the
## global shader parameter [code]dead_zone[/code] is 1 (see [RenderGlobals]).

## Canvas layer the overlay draws on: above the 3D view, below HUD layers (which use 10+).
const LAYER: int = 5

## Strength of the grain, 0..0.3.
@export_range(0.0, 0.3, 0.005) var grain_amount: float = 0.04:
	set(value):
		grain_amount = value
		_push(&"grain_amount", value)
## Strength of the vignette, 0..1.
@export_range(0.0, 1.0, 0.01) var vignette_strength: float = 0.32:
	set(value):
		vignette_strength = value
		_push(&"vignette_strength", value)


func _ready() -> void:
	layer = LAYER
	_push(&"grain_amount", grain_amount)
	_push(&"vignette_strength", vignette_strength)


func _push(parameter: StringName, value: float) -> void:
	var rect: ColorRect = get_node_or_null(^"Grain") as ColorRect
	if rect != null and rect.material is ShaderMaterial:
		(rect.material as ShaderMaterial).set_shader_parameter(parameter, value)
