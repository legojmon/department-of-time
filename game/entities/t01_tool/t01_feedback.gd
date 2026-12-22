class_name T01Feedback
extends RefCounted
## Hit-feel hooks of the T-01: moments worth a sound, a spark, a rumble or a camera kick,
## each with a strength from 0 to 1. The [T01Tool] emits them the moment they happen (a
## latch and a transfer start on the frame of the press); the camera and the view model
## listen here, and audio and effects can do the same without touching the tool's rules:
## [codeblock]
## player.t01().feedback.latch.connect(_on_latch)
## [/codeblock]
## Sides are [constant T01Tool.SIDE_PAST] (0, the left emitter, blue) and
## [constant T01Tool.SIDE_FUTURE] (1, the right emitter, orange).

@warning_ignore_start("unused_signal")
## A target was coupled on [param side]: the arc bites. [param strength] is 1 for a fresh
## target and lower when a target only changed sides.
signal latch(side: int, strength: float)
## The target on [param side] was let go.
signal unlatch(side: int)
## Time started to flow. [param strength] is 1.
signal transfer_started(strength: float)
## Repeats while time flows, faster as the flow ramps up. [param strength] is the current
## rate as a fraction of the room's full rate.
signal transfer_pulse(strength: float)
## The flow ended. [param reason] is a [enum TransferSession.Stop]; [param strength] is 1
## when a bound stopped it (empty, full, struck off) and lower when the player let go.
signal transfer_stopped(reason: int, strength: float)
## A command could not be carried out (nothing aimed at, a refused target, a coupling that
## cannot transfer): the dry click. [param strength] is 1.
signal refused(strength: float)
@warning_ignore_restore("unused_signal")
