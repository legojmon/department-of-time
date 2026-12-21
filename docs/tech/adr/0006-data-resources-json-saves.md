# ADR 0006: Designer data as Resource files, saves as versioned JSON

Status: Accepted, 2026-12-21

## Context

Object archetypes and stage definitions need types, ranges, enums, references to other
resources and inspector editing. Save files cross a trust boundary: loading a `.tres` runs
code embedded in it, and `str_to_var()` can construct objects. JSON returns every number as a
float.

## Decision

- Designer data shipped with the game are custom `Resource` classes in `res://core/data/`
  (`ObjectArchetype`, `StageDef`, `ObjectiveDef`), saved as text `.tres` under
  `res://data/archetypes` and `res://data/stages`. Each class has
  `validate() -> PackedStringArray`; `tools/ci/validate_data.gd` loads every file under
  `res://data`, runs `validate()` and checks that ids are unique, and the `Database` autoload
  pushes an engine error for every problem it sees at start-up.
- Definitions refer to scenes by path, not by `PackedScene`, so loading a definition does not
  load the scene. Files written by scripts get UIDs from `tools/ci/assign_uids.gd`.
- Saves are JSON text, one file per slot under `user://saves/`, shaped
  `{"format": <int>, "state": {...}}`, written to a temporary file and renamed. They are read
  with `JSON.parse_string()`, the shape and version are checked, and numbers that must be
  integers are rounded. A save is never read with `load()` or `ResourceLoader`.
- Time amounts are integer milliseconds in the game rules; in saves they are stored as JSON
  numbers and rounded on read (values stay far below 2^53).
- Interface strings come from `loc/ui.csv` (keys, `ko`, `en`); Korean is the source language.

## Consequences

- Data diffs are reviewable text, and broken data fails CI before it reaches a player.
- The save format is versioned; a format change needs a migration or an explicit refusal.

## Alternatives considered

JSON for designer data (untyped, numbers become floats, references are strings); `.tres` or
`store_var` for saves (can run code).

Sources: `docs/tech/research/architecture.md` sections 7.4, 7.5 and 8.2.
