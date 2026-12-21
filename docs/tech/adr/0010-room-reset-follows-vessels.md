# ADR 0010: Room reset follows vessels, ramp and totals stay exact

Status: Accepted, 2026-12-21. Amends [ADR 0009](0009-time-exchange-rules.md) where noted.

## Context

An adversarial pass over the time-exchange rules (`game/tests/unit/sim/adversarial_*.gd`)
found four ways the rules of ADR 0009 could make or lose time, or lose exactness:

1. `StageRoot.reset_room()` restored a snapshot keyed by ledger id, and a vessel's id is its
   prop's path. A prop moved inside the room (a new parent, so a new id) was left as it was
   while its trading partners went back to their entry ages: the room total changed.
2. A vessel that registered after the room's entry snapshot (a prop carried in from another
   room, or spawned) was not in the snapshot, so the same happened after it traded.
3. A prop renamed in place keeps its id; a new prop on the old path failed to register but
   kept the colliding id, so a `TransferDriver` built for it moved the other prop's time.
4. `TransferSession` computed the 0.4 s ramp in floats. At the year and century rates the
   floor came out one millisecond short at some instants (for example 137.5 ms at 1 y/s), so
   "the moved total is the floored integral" did not hold during the ramp. Separately,
   `TimeLedger.total_ms()` and `remit()` wrapped around silently once the ages of one room
   summed past the `int` range (about 292 million years; the story's 320 million years of
   the sealed city would not fit).

## Decision

- `StageRoot` records each vessel's entry age and floor keyed by its `VesselState`, not its
  id: all vessels at `_ready()`, and any vessel that registers later when it arrives
  (`TimeLedger` gains `signal registered(state)` for this). `reset_room()` restores every
  vessel in the ledger to its record and the remitted time to its entry value.
- `TimeVessel` registers under its prop path, or under the path with `:2`, `:3`, ... appended
  when another vessel already holds it. Node names cannot contain `:`.
- `TransferSession` computes the ramp integral `floor(R t^2 / 800 000 000 000)` (t in
  microseconds) in integers, splitting the rate so no product leaves the `int` range.
- `TimeLedger.register()` refuses, with an engine error, a vessel whose age would take
  `total_ms()` past the `int` range.

## Consequences

- Conservation through a reset now holds for props moved inside a room, carried in or
  spawned; the adversarial suites check each case.
- Still open, needs a design decision: a vessel that leaves the room's tree after trading
  (carried out while the room stays loaded) is not restored, so a later reset in that room
  changes the world's total. Options are to refuse R once a traded vessel left, or to take
  a new entry record of the whole room when one leaves.
- Remittance still rewinds locked people, as CONTRACTS §3 words it (open question from
  ADR 0009's report).
