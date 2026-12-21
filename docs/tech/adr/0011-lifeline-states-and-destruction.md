# ADR 0011: Lifeline states, destruction, remittance and the vessel limit

Status: Accepted, 2026-12-21. Amends [ADR 0009](0009-time-exchange-rules.md) (remittance)
and closes the last open item of [ADR 0010](0010-room-reset-follows-vessels.md).

## Context

docs/DECISIONS.md P29-P32 settled four rules that the code of ADR 0009 did not have or got
differently:

- P29: the remittance machine never takes people. `TimeLedger.remit()` rewound every
  registered, non-exempt vessel, locked people included.
- P30: crossing a destroying lifeline event (ash, dust, collapse beyond repair) strikes the
  object off the register. Nothing marked an event as destroying.
- P31: one vessel is an `int` of milliseconds, at most about 292 million years; the
  facility's large figures are counted apart. The limit existed only as a private constant.
- P32: an event applies from its own age on, and looks and objectives read the same state.
  The phase already used `at_ms <= age`, but the first room's `clear_door` objective was
  written as a raw age (`age <= 22y - 2d`), so at exactly 22 years minus 2 days the cabinet
  was shown fallen while the door already counted as clear.

## Decision

- **Lifeline state.** `LifelineEvent` gains `@export var destroys: bool = false` (and a fourth
  constructor argument). `Lifeline` gains `event_at(age)`, `find_event(id)`,
  `has_reached(id, age)` (`age >= at_ms`, the state `phase_at` shows), `destruction_ms()` (the
  earliest destroying event, -1 when none) and `is_struck_off_at(age)`. `VesselState` mirrors
  them (`has_reached`, `is_struck_off`, `until_struck_off_ms`).
- **Objectives read states.** `StageRoot.track_objective(objective_id, vessel, event_id,
  done_when_reached = false)` keeps an objective equal to the vessel's `has_reached` state
  and re-evaluates on every age change. The first room's door is clear while the cabinet has
  not reached `fallen`: one tick after exactly two days are moved (253 ticks at 60 Hz instead
  of 252, about 12 game minutes more), and the cabinet stands at that instant too.
- **Destruction.** `ExchangeCheck.Reason` gains `STRUCK_OFF`, appended so the other values
  stay stable, and checked after `NOT_REGISTERED` and before `LOCKED`.
  `ExchangeCheck.evaluate_selection(vessel)` tells the T-01 whether a single object can be
  selected at all. `max_transfer_ms()` also stops at the future's destruction, so a
  transfer or a held `TransferSession` stops exactly at the crossing: what moved stays moved,
  the total is unchanged, the session ends with the appended `Stop.STRUCK_OFF` and
  `TransferDriver` follows `Events.transfer_stopped` with `Events.notice("notice.struck_off")`.
  `VesselState.struck_off_changed(struck)` is emitted by the ledger right after the
  `age_changed` that crossed the destruction age, in a transfer or a restore; `TimeVessel`
  relays it as `struck_off_changed` and `TemporalProp._apply_struck_off(struck)` lets a prop
  show ash. Being struck off is a function of the age, so R (a restore of the baseline)
  un-strikes the object and announces `struck_off_changed(false)`.
- **Remittance.** `VesselState.is_remittable()` is registered, not exempt, not `PERSON` and not
  struck off; `remit()` takes exactly those. A struck-off object's age stays in the room as
  ash: the room total is unchanged and the bureau gets none of it.
- **Limit.** `TimeUnits.MAX_VESSEL_MS` (`int` max, 9 223 372 036 854 775 807 ms, about
  292 471 208 years) is the public bound; `TimeLedger.register()` refuses a vessel that would
  take the room total past it. The debt (410 000 years) and the people above ground
  (320 million years) are year-valued ledger figures, never vessels.
- **First-room data.** The cake's `dust` (12 days, the end of its line, eight days after
  mould) destroys it. The cabinet gains `rotted` (40 years, the end of its line: the wood rots
  through), which destroys it. The wall clock gets no destroying event: its 18-hour line is
  its storage dial (docs/design/30-stage-edu-01.md §2, 04 §3: "바늘만 돈다"), filling it is part
  of the split solution, and a destroying event on the dial would strike it off whenever it
  is full. The intended solution (cabinet −2 days, cake +2 days) ends nine days from the
  cake's destruction and 18 years from the cabinet's.

## Consequences

- New translation keys live in `game/loc/rules.csv`: `notice.carried_out`,
  `notice.struck_off`, `exchange.reason.struck_off` and `event.fallen_cabinet.rotted`. The
  project must list `res://loc/rules.ko.translation` and `res://loc/rules.en.translation` in
  `internationalization/locale/translations`.
- The HUD maps `Reason.STRUCK_OFF` to `ExchangeCheck.STRUCK_OFF_KEY`, and the prop's
  `ChromaDriver` greys a struck-off object (connected at integration from
  `TimeVessel.struck_off_changed`).
- Every lifeline event of the first room is tested at `at_ms - 1`, `at_ms` and `at_ms + 1`,
  and the look and the `clear_door` objective are tested to agree on both sides of the fall.
- docs/design/30-stage-edu-01.md §4 still words `clear_door` as `age ≤ 22년 − 2일`; the rule
  in force is "the cabinet has not reached `fallen`" (`age < 22년 − 2일`).
- Every consumer of `ExchangeCheck.Reason` must handle the appended `STRUCK_OFF`: a lookup
  table keyed by reason (the T-01's refusal notices) needs an entry for it, or the lookup
  fails at run time the first time a struck-off object is aimed at. Selection should ask
  `evaluate_selection()` rather than repeat its checks.
- A prop's look switches on the `phase` it is given, the state objectives read; a continuous
  blend must not show an event's state before the phase names it (CONTRACTS §5).
- P28 and P30 meet at the closing of the books: a carry-out takes the room as it is, dust
  included, so after it R no longer un-strikes an object destroyed before the carry-out
  (`game/tests/integration/room_exit_edge_test.gd`). A room that needs the destroyed object
  again then has no way back; designers decide whether that may happen
  (docs/design/30-stage-edu-01.md §4: "막다른 길은 없다").
- The books close only when a prop leaves the `StageRoot` subtree. A carrier that keeps the
  held prop in place under the room (as it must, CONTRACTS §5) never triggers P28 by itself:
  whatever takes the player through the exit has to move the held prop out of the room's
  subtree at the threshold.

## Alternatives considered

A separate struck-off flag on `VesselState` (it would have to be saved, restored and kept in
step with the age); clamping a destroying transfer just before the event (the object could
never be destroyed, against P30); moving the cabinet's `fallen` event one millisecond to keep
252 ticks (the data would no longer say "two days ago"); a destroying "rusted through" event
on the wall clock's 18-hour dial (it would strike the clock off whenever it is filled).

Sources: docs/DECISIONS.md P28-P32, docs/design/10-time-exchange.md §2 and §6,
docs/story/04-time-units.md §6, docs/design/30-stage-edu-01.md.
