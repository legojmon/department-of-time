# ADR 0009: Time-exchange rules in exact integers, owned by the stage

Status: Accepted, 2026-12-21

## Context

The time-exchange rules (`docs/story/00-world.md` laws 3 and 5, `docs/design/10-time-exchange.md`,
`docs/story/04-time-units.md`) must conserve time to the millisecond on every physics tick,
including at 25 years per second and with 300-year lifelines. `docs/tech/CONTRACTS.md` §3-5
fixes the classes but leaves open how sessions integrate a ramping rate, what an irreversible
object starts with, who announces transfers on `Events`, and how bad data is reported.

## Decision

- `res://sim/` holds the rules as plain classes with no nodes and no project dependencies.
  Amounts are `int` milliseconds. `TimeLedger` is the only writer of ages; it clamps every
  transfer to `ExchangeCheck.max_transfer_ms()`, so no age leaves `[rewind_floor_ms, life_ms]`
  and `total_ms()` (ages plus `remitted_ms`) never changes.
- `TransferSession` computes the rate's integral from the total elapsed time, rounded to whole
  microseconds (a linear 0.4 s ramp, then the full rate in exact integer arithmetic), and
  moves the difference since the previous step. Fractions of a millisecond carry over without
  drift: after any steps the moved total is the floored integral of the elapsed time. Release
  stops the pair on the same tick; the 0.2 s slow-down in the design is presentation only.
- An irreversible vessel (kind `IRREVERSIBLE`, or a lifeline marked `irreversible`) starts
  with its floor at its age and the floor rises with every amount received, so it never gives
  time back (law 5). `PERSON` vessels start locked. `remit()` rewinds every registered vessel
  that is not exempt to its floor, as the contract says, locked ones included.
- Time display uses translation keys for unit names (`unit.year` ... `unit.second`), so
  `TimeUnits.format_amount()` follows the locale; the ledger and clock formats are neutral.
- The ledger belongs to `StageRoot`. `TimeVessel`s register in their `_ready()`, before the
  root's, so the root's entry snapshot holds every vessel of the scene; a vessel leaving the
  tree unregisters and joins the ledger of the stage it enters next, with its age.
- `TransferDriver` (`res://entities/components/`) runs one held transfer for the T-01: the
  session on the shared stage's ledger at `StageRoot.rate_ms_per_s()`, the
  `Events.transfer_started/progress/stopped` signals and the `ChromaDriver` flow on both
  props. The tool module uses it instead of driving a `TransferSession` itself.
- `Database` validates at start-up and logs each problem with `Log.error`, keeps them in
  `Database.problems()` and leaves invalid definitions out of the index. This replaces the
  "pushes an engine error" sentence of ADR 0006. Scenes a definition names that do not exist
  yet are warnings, because content is built after its definition. The smoke test fails when
  `problems()` is not empty, and `tools/ci/validate_data.gd` still fails CI.

## Consequences

- Conservation and bounds are properties of the ledger, not of callers; a randomized test
  (thousands of seeded transfers and sessions over every kind) checks them after every step.
- `Stages.current()` returns a `StageRoot`, so every stage scene, including test fixtures,
  needs a `StageRoot` root.
- A definition with a problem disappears from the game until it is fixed; the log says why.

## Alternatives considered

Float ages (drift, rounding at boundaries); per-step flooring without a carried remainder
(slow rates never move); the ledger as an autoload (state shared between rooms and tests);
emitting `Events` from `sim/` (breaks the no-dependency rule).

Sources: `docs/tech/CONTRACTS.md` §3-5, `docs/tech/research/architecture.md` sections 7.2 and 7.5.
