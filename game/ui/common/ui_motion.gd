class_name UiMotion
## The interface's few movements (doc 20 §6): paper slides in, stamps are struck, needles
## tremble. Everything lasts 150-250 ms and eases out; nothing overshoots or bounces, so
## [constant Tween.TRANS_BACK], [constant Tween.TRANS_ELASTIC] and
## [constant Tween.TRANS_BOUNCE] are never used.
## [br][br]
## Tweens are created on the node they animate, so they pause with it and die with it.


## Fades [param item] to [param alpha] and returns the tween.
static func fade(item: CanvasItem, alpha: float, duration: float = UiStyle.MOTION_BASE) -> Tween:
	var tween: Tween = item.create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(item, ^"modulate:a", alpha, duration)
	return tween


## Shows [param control] by sliding it from [param offset] away to where it is, fading in.
## The control must not be laid out by a container (its position is animated).
static func slide_in(
	control: Control, offset: Vector2, duration: float = UiStyle.MOTION_BASE
) -> Tween:
	var rest: Vector2 = control.position
	control.position = rest + offset
	control.modulate.a = 0.0
	control.visible = true
	var tween: Tween = control.create_tween().set_parallel()
	tween.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, ^"position", rest, duration)
	tween.tween_property(control, ^"modulate:a", 1.0, duration * 0.8)
	return tween


## Strikes [param control] like a rubber stamp: it comes down from slightly larger and
## turned, lands hard (ease in) and settles. Set [member Control.pivot_offset] first.
static func strike(control: Control, final_rotation: float = 0.0) -> Tween:
	control.visible = true
	control.scale = Vector2(1.18, 1.18)
	control.rotation = final_rotation + deg_to_rad(4.0)
	control.modulate.a = 0.0
	var tween: Tween = control.create_tween().set_parallel()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(control, ^"scale", Vector2.ONE, UiStyle.MOTION_STAMP)
	tween.tween_property(control, ^"rotation", final_rotation, UiStyle.MOTION_STAMP)
	tween.tween_property(control, ^"modulate:a", 1.0, UiStyle.MOTION_STAMP * 0.6)
	return tween


## Needle tremble in pixels at time [param t] (seconds): a small, deterministic,
## non-repeating wobble for markers that are moving under load.
static func jitter(t: float, amplitude: float = 0.6) -> float:
	return amplitude * (0.6 * sin(t * 61.0) + 0.3 * sin(t * 113.0 + 1.3) + 0.1 * sin(t * 197.0))


## Exponential approach of [param current] to [param target] over [param delta] seconds at
## [param rate] per second (frame-rate independent).
static func approach(current: float, target: float, delta: float, rate: float = 16.0) -> float:
	return lerpf(current, target, 1.0 - exp(-rate * delta))
