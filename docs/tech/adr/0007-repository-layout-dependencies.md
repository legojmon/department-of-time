# ADR 0007: Repository layout and dependency rules

Status: Accepted, 2026-12-21

## Context

Several people and agents build modules in parallel against fixed contracts. Rules must stay
testable without a scene tree, generated files must not leak into the build, and tools that do
not need the engine must not live inside the Godot project.

## Decision

- The Godot project root is `game/` (`res://`). Layout as in architecture.md section 13 with
  the additions in CONTRACTS.md section 1: `app/` (composition root and state machine),
  `core/` (services and data classes), `sim/` (pure rules), `entities/`, `stages/`, `data/`,
  `rendering/`, `ui/`, `loc/`, `tools/` (engine scripts for CI and capture), `tests/`.
- Root `tools/` holds what runs without Godot (`setup.ps1`, `dev.ps1`, asset and image
  tools); `.tools/` (ignored) holds the Godot binary and the Python environment; `build/`
  (ignored) holds logs, reports, captures and exports; source art stays outside `game/`.
- Dependency direction: `app` uses `core`, `stages` and `ui`; `stages` and `entities` use
  `core`, `sim` and `rendering`; `sim` uses nothing else; `core` never uses `entities`,
  `stages` or `ui`; `ui` sees gameplay only through the `Events` autoload and read-only
  getters on objects it receives in signals.
- `sim/` has no `Node` subclasses and measures time in integer milliseconds.
- Exactly seven autoloads, in this order: `Log`, `Settings`, `Events`, `Database`,
  `SaveGame`, `Stages`, `DebugTools`. Game rules are never autoloads; the time ledger belongs
  to the stage root. `App` owns `Input.mouse_mode`.
- Feature modules do not edit `game/project.godot`; they report needed changes.
- Code style: statically typed GDScript, `gdformat` and `gdlint` (gdtoolkit 4.8.0) with the
  root `gdformatrc` and `gdlintrc`, English identifiers and comments, player-facing text only
  through translation keys. Text files use LF; PowerShell and batch files use CRLF; binaries go
  through Git LFS.

## Consequences

- Rules run in milliseconds in unit tests, and modules can be built in parallel.
- `tests/`, `tools/` and `addons/gdUnit4/` are excluded from exports by the preset filter.

Sources: `docs/tech/research/architecture.md` sections 7, 13 and 14; `docs/tech/CONTRACTS.md`
sections 0 to 2.
