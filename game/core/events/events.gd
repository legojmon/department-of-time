class_name EventBus
extends Node
## Autoload [code]Events[/code]: cross-system signal bus. Signals only; no state, no logic.
##
## The list is fixed by docs/tech/CONTRACTS.md §4. Node-typed arguments are declared
## [Node] and may be [code]null[/code]. Emitters and listeners live in other files, so the
## unused-signal warning is switched off for this block.

@warning_ignore_start("unused_signal")
## The aim probe's focus moved. [param vessel] is a TimeVessel and [param interactable]
## an Interactable; either may be null.
signal focus_changed(vessel: Node, interactable: Node)
## The T-01 coupling changed. Each argument is a TimeVessel or null.
signal coupling_changed(past: Node, future: Node)
## The T-01 fired its beam. [param rewind] is true for the past (left) emitter.
signal beam_fired(rewind: bool, hit_position: Vector3, vessel: Node)
## A transfer session started between two vessels.
signal transfer_started(past: Node, future: Node)
## Total milliseconds moved so far in the running transfer session.
signal transfer_progress(moved_ms: int)
## The transfer session ended. [param reason] is a TransferSession.Stop value.
signal transfer_stopped(moved_ms: int, reason: int)
## A stage scene was mounted and is ready to play.
signal stage_loaded(stage_id: StringName)
## The room ledger was restored to its entry snapshot.
signal stage_reset(stage_id: StringName)
## An objective of the current stage changed state.
signal objective_changed(stage_id: StringName, objective_id: StringName, done: bool)
## The end-of-stage remittance started.
signal remit_started(stage_id: StringName)
## The remittance finished; [param amount_ms] went to the bureau.
signal remitted(stage_id: StringName, amount_ms: int)
## Every objective of the stage is done and the remittance is complete.
signal stage_completed(stage_id: StringName)
## Show a short notice. [param text_key] is a translation key.
signal notice(text_key: String, seconds: float)
## Show a subtitle line. Both keys are translation keys.
signal subtitle(speaker_key: String, text_key: String, seconds: float)
## The rendering quality tier changed (a Quality.Tier value).
signal quality_changed(tier: int)
@warning_ignore_restore("unused_signal")
