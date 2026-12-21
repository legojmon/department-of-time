class_name ReturnClock
extends Control
## The return time in the top right corner (doc 20 §3, "오른쪽 위 반납 시각"): one number,
## the time of day the protagonist's own time runs out. Before act 2 it reads as decoration,
## so it is small and quiet; when it changes it flashes brass for a moment.

var _ms_of_day: int = PapersModel.DEFAULT_RETURN_MS_OF_DAY
var _time_label: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	var column: VBoxContainer = UiBuild.vbox(0)
	column.alignment = BoxContainer.ALIGNMENT_END
	column.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	column.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(column)
	var caption: Label = UiBuild.label("hud.clock.label", &"TrackedLabel")
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(caption)
	_time_label = UiBuild.value_label(UiFormat.clock(_ms_of_day), &"GaugeHeadingLabel")
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(_time_label)
	var rule: ColorRect = UiBuild.rule(Color(UiStyle.BRASS, 0.6))
	rule.custom_minimum_size = Vector2(72.0, 1.0)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_END
	column.add_child(rule)


## Shows [param ms_of_day] as the return time.
func set_time(ms_of_day: int) -> void:
	var changed: bool = ms_of_day != _ms_of_day
	_ms_of_day = ms_of_day
	_time_label.text = UiFormat.clock(ms_of_day)
	if changed:
		_time_label.modulate = UiStyle.BRASS.lightened(0.3)
		var tween: Tween = _time_label.create_tween()
		tween.tween_property(_time_label, ^"modulate", Color.WHITE, UiStyle.MOTION_SLOW * 3.0)


## The time shown, as text.
func shown_text() -> String:
	return _time_label.text
