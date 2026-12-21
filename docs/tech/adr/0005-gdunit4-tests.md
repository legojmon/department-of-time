# ADR 0005: gdUnit4 for unit and integration tests, plain scenes for smoke tests

Status: Accepted, 2026-12-21

## Context

The rules of time exchange must be tested exactly (integer milliseconds, conservation of total
time), and scenes must be driven by input for integration tests. GUT has no 4.8 release and
has needed one per engine minor version. gdUnit4 runs its suite against 4.8-stable upstream,
has a scene runner with simulated input, and distinguishes test failures from script errors in
its exit codes. Godot exits 0 after script errors, so a test runner's own exit code matters.

## Decision

- gdUnit4 **v6.2.3** (tag commit `f2e4f867`) is vendored in `game/addons/gdUnit4/` and
  committed. Every vendored file is byte-identical to the tag (git blob hashes compared); the
  addon's own self-test folder `test/` and the upstream agent note `src/asserts/CLAUDE.md` are
  left out, and the `.uid` and `.import` files come from the 4.8 import. It passed the acceptance check of architecture.md section 18.1 on 4.8-stable
  on 2026-12-21: a failing test exits 100 with `results.xml`, the full set exits 0 headless
  with `--ignoreHeadlessMode`, scene-runner input tests pass in a window, and the editor plugin
  loads. If a later engine version breaks it, the fallback is master commit
  `0cd4eb79228fb36f61200905fa4c02afc8cfee10` (v7.0.0-dev), then the v7.0.0 tag.
- Suites live in `game/tests/unit` (no scene tree needed) and `game/tests/integration`
  (autoloads, scenes, scene runner). Tests that need real input events skip under
  `--headless` and run in the windowed run (`tools/dev.ps1 test -Windowed`).
- Smoke tests are plain scenes under `game/tests/smoke` that end with `quit(code)` and fail
  on assertion failures or on any engine error counted by the `Log` autoload.
- Reports go to `build/reports/`, outside `res://`, so they are never imported or exported.
- Every run has an outer timeout (`tools/dev.ps1`, CI `timeout`).

## Consequences

- One pinned copy of the framework for every clone and for CI.
- The upstream release predates 4.8-stable; the acceptance check is rerun on every engine or
  gdUnit4 update.

## Alternatives considered

GUT (no 4.8 release); plain test scenes only (no assertions library, no scene runner).

Sources: `docs/tech/research/architecture.md` sections 3 and 18.1.
