class_name PlaytestExit
extends CanvasLayer
## Leads from one play-test room to the next: when the room's [code]exit[/code] objective is
## done the picture fades to black and the next scene loads in, fading up again.

## The lift is felt moving for a moment before the picture goes.
const HOLD_S: float = 1.7
const FADE_S: float = 0.6

var _next_scene: String = ""
var _stage_id: StringName = &""
var _veil: ColorRect
var _leaving: bool = false


func _ready() -> void:
	layer = 60
	_veil = ColorRect.new()
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.color = Color.BLACK
	add_child(_veil)
	create_tween().tween_property(_veil, ^"color:a", 0.0, FADE_S)
	Events.objective_changed.connect(_on_objective_changed)


## Loads [param next_scene] once [param stage] is left through its exit.
func bind(stage: StageRoot, next_scene: String) -> void:
	_stage_id = stage.stage_id
	_next_scene = next_scene


func _on_objective_changed(stage_id: StringName, id: StringName, done: bool) -> void:
	if _leaving or not done or id != &"exit" or stage_id != _stage_id or _next_scene.is_empty():
		return
	_leaving = true
	var tween: Tween = create_tween()
	tween.tween_interval(HOLD_S)
	tween.tween_property(_veil, ^"color:a", 1.0, FADE_S)
	tween.tween_callback(_load_next)


func _load_next() -> void:
	var error: Error = get_tree().change_scene_to_file(_next_scene)
	if error != OK:
		Log.error(&"playtest", "cannot load %s: %s" % [_next_scene, error_string(error)])
		_leaving = false
		_veil.color.a = 0.0
