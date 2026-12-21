# Architecture and tooling research: Godot 4.8 project setup

Research date: 2026-12-21. Engine under test: `Godot_v4.8-stable_win64_console.exe`, reported version `4.8.stable.official.6b1d9928d` (4.8-stable was published 2026-12-10). Machine: Windows 11, Ryzen 5 4500U, integrated Radeon, Vulkan 1.2.133.

This report covers testing, lint and format, CI, repository layout, data definitions, stage streaming, saves, the first-person controller, localization and UI scaling, screenshot capture, and logging. It ends with a repository layout, an autoload list, a `project.godot` baseline, the exact commands, and reference code that was compiled and run on 4.8.

## 0. Decisions at a glance

| Area | Decision | Confidence |
| --- | --- | --- |
| Test framework | gdUnit4. Pin `v6.2.3` and run the five-minute acceptance check in section 18. If it fails on 4.8, pin master commit `0cd4eb79` (v7.0.0-dev), which upstream CI runs against 4.8-stable. | Medium until the acceptance check is run |
| Lint and format | `gdtoolkit==4.8.0` (`gdformat --check`, `gdlint`), plus the engine's own GDScript warnings raised to errors as the type gate | High for the engine gate, medium for gdtoolkit (not run here) |
| Renderer driver on Windows | Set `rendering/rendering_device/driver.windows="vulkan"` explicitly. D3D12, the default for projects created in 4.6+, loses its device within three frames on this machine (first seen as failed texture readback; see finding 1 in section 2). | High (reproduced on every D3D12 run, by the author and again by the verifier) |
| Physics | `physics/3d/physics_engine="Jolt Physics"`, 60 ticks per second, `physics/common/physics_interpolation=true` | High |
| Data definitions | Custom `Resource` classes saved as `.tres` for stage and object definitions; CSV and PO for text; JSON only for save files | High |
| Saves | Versioned JSON under `user://`. Never `load()` a save. | High (exploit reproduced) |
| View model | `BaseMaterial3D.use_fov_override` and `use_z_clip_scale` (or the same vertex code in a custom shader). No SubViewport. | High that it works; mirror interaction still to design |
| Visual regression | Capture on a real GPU with `--fixed-fps`, compare with a small Python script, baselines change only through an explicit approve step | High |
| CI | GitHub Actions on `ubuntu-24.04` for lint and headless tests, `windows-latest` for the release export; visual tests stay on the development machine | Medium (workflow file not executed) |
| Autoloads | Seven: `Log`, `Settings`, `Events`, `Database`, `SaveGame`, `Stages`, `DebugTools`. Game rules are not autoloads. | Design judgement |

## 1. Evidence labels and test bench

Every claim carries one of three labels.

- **[LOCAL]**: checked by running the 4.8 binary on this machine. The scratch projects are under `C:/Users/최재원/AppData/Local/Temp/claude/s/380161780023/scratchpad/architecture/` (`strict`, `shot`, `data`, `i18n`, `arch`, `probe`, `ref`).
- **[SOURCE]**: read in a primary source: the 4.8 documentation, engine source at tag `4.8-stable`, or the upstream project's repository, release notes or CI. The link follows the claim or is in section 20.
- **[UNVERIFIED]**: not checked. Treat as a hypothesis.

What was not run locally: GUT, gdUnit4, gdtoolkit, the GDQuest formatter, an export with templates, and the GitHub Actions workflow. The first five need a download of third-party code, and I did not download or execute any in this pass; the workflow needs a push to GitHub. Section 18 lists each file with its source and size so the downloads can be approved, with the commands that settle each open point.

## 2. What running 4.8 showed that changes the plan

These came out of experiments, not documentation. All are **[LOCAL]** unless marked.

1. **D3D12 loses its device on this machine; screenshot readback is where it shows.** With `--rendering-driver d3d12`, `Viewport.get_texture().get_image()` fails with `Can't create buffer of size: 3686400, error 0x887a0005` and returns no image (both capture runs), and `--write-movie` crashes with exit code 139. With `--rendering-driver vulkan` both work. The engine's built-in default for `rendering/rendering_device/driver.windows` is `"vulkan"`, but the Project Manager writes `"d3d12"` into new projects. Set it to `"vulkan"` in `project.godot`. The GPU driver here reports Vulkan 1.2.133, which is old; a driver update may change the D3D12 result.

   Corrected by verifier: the original heading read "D3D12 breaks screenshot readback", which understates the fault. `0x887a0005` is `DXGI_ERROR_DEVICE_REMOVED`: the D3D12 device itself is reported lost, and readback is only the first call that notices. In an independent scene (`scratchpad/architecture-verify/render`), a readback on frame 1 or 2 returned without error but the image was entirely black (Vulkan returns the lit scene on frame 1), and every readback from frame 3 onward failed with this error, at 1280x720 and at 320x180, with and without shadows, V-Sync and `--fixed-fps` (11 failing runs out of 11). `--write-movie` on D3D12 wrote two files and then crashed with exit code 139, while Vulkan wrote all 20 frames. A 600-frame D3D12 run that never read back printed no error and exited 0, so the loss is silent unless something allocates a buffer. Treat D3D12 as unusable for rendering on this GPU and driver, not as a capture-only problem. The window was not inspected by eye. **[LOCAL]**

2. **A hand-written `project.godot` does not get the new-project defaults.** `EditorNode::get_initial_settings()` applies seven settings only when the Project Manager creates a project or when a non-headless editor opens an empty `project.godot` **[SOURCE]** ([editor_node.cpp](https://github.com/godotengine/godot/blob/4.8-stable/editor/editor_node.cpp)). A project file written by a script or an agent starts with GodotPhysics3D, stretch mode `disabled`, and no multi-bounce occlusion. The seven settings are listed in section 15; write them explicitly.
3. **`physics/3d/physics_engine="DEFAULT"` still means GodotPhysics3D.** A falling capsule comes to rest at the same height with `DEFAULT` and `GodotPhysics3D` (y = -0.0004) and at a different one with `Jolt Physics` (y = 0.0001). The class reference says the same **[SOURCE]**.
4. **Headless mode cannot render, and waiting for a frame hangs.** Under `--headless`, `get_image()` returns null and `RenderingServer.frame_post_draw` never fires, so `await RenderingServer.frame_post_draw` blocks forever. `RenderingServer.get_current_rendering_driver_name()` still answers `vulkan`; detect headless with `DisplayServer.get_name() == "headless"`.
5. **Script errors do not fail a run by themselves.** A runtime error inside a called function prints `SCRIPT ERROR`, the caller continues, and the process exits 0. A runtime error that stops execution before `quit()` leaves the process running until it is killed. Every automated run needs an outer timeout and an error counter that sets the exit code (the `Log` autoload in section 17 does this).
6. **`-s` scripts see autoloads late.** In a `SceneTree` script run with `-s`, the root has no children during `_init()`; autoloads exist by `_initialize()`. A `-s` script that names an autoload singleton (`Stages`, `Log`) does not compile at all: `Identifier not found: Stages`. Tool scripts should work in `_initialize()` and reach autoloads through `root.get_node()`; tests that use autoloads should be scenes.
7. **`--import` is required after a fresh clone, and its exit code says little.** Without `.godot/global_script_class_cache.cfg`, any script that uses a `class_name` type fails with `Could not find type`. `--import` built the cache in about 9 seconds on an empty project. It exits 0 even when an autoload script fails to compile, so the compile check is a separate step.
8. **Loading a `.tres` runs code.** A resource file with an embedded GDScript sub-resource executed its `_init()` when passed to `ResourceLoader.load()`. `str_to_var("Object(Node,...)")` also constructs an object. Save files must not go through either.
9. **Scenes and resources written outside the editor have no UID.** Files saved with `ResourceSaver.save()` from a script, or written by hand, have no `uid=` in their header and `--import` does not add one. Scripts do get a `.gd.uid` sidecar on import. `ResourceSaver.set_uid(path, ResourceUID.create_id())` stamps a UID from a headless script.
10. **Images under `res://` are imported and exported.** Screenshots written into the project folder were picked up as textures and packed into the export. Keep captures and baselines outside `game/`.
11. **Two settings named in older guides no longer exist**: `debug/gdscript/warnings/exclude_addons` and `debug/gdscript/warnings/treat_warnings_as_errors`. 4.8 has `debug/gdscript/warnings/directory_rules` and a three-level value (Ignore, Warn, Error) on each warning.
12. **`game/override.cfg` overrides project settings at run time.** A two-line file changed the project name and the tick rate without touching `project.godot`. It is the place for per-machine settings and should be ignored by Git.

## 3. Unit and integration testing: gdUnit4 or GUT

### 3.1 State of each project on 2026-12-21

| | gdUnit4 | GUT |
| --- | --- | --- |
| Repository | [godot-gdunit-labs/gdUnit4](https://github.com/godot-gdunit-labs/gdUnit4) | [bitwes/Gut](https://github.com/bitwes/Gut) |
| Latest tagged release | `v6.2.3`, 2026-11-01 | `v9.7.1`, 2026-07-10 |
| Godot versions the README lists for that release | 4.5 to 4.7.1 | 4.7.x |
| Evidence for 4.8 | Branch `v6.2.x` CI matrix includes `4.8-dev7`. Master (`7.0.0` in `plugin.cfg`) has tested `4.8-stable` since [PR #1568](https://github.com/godot-gdunit-labs/gdUnit4/pull/1568), merged 2026-12-15; the job `@Godot_4.8-stable` passed in [run 50579629518](https://github.com/godot-gdunit-labs/gdUnit4/actions/runs/50579629518) on 2026-12-20. | None. Branches are `main` (4.6.x) and `godot_4_7`; the last commit on either is from August 2026. Each of 4.5, 4.6 and 4.7 needed its own GUT release (9.5.0, 9.6.0, 9.7.0), and 9.7.0 was a breaking change to doubles caused by an engine change. |
| Command-line runner | `addons/gdUnit4/runtest.cmd` or `.sh`, or `godot -s -d res://addons/gdUnit4/bin/GdUnitCmdTool.gd` | `godot -d -s addons/gut/gut_cmdln.gd` |
| Exit codes | 0 pass, 100 failures, 101 warnings, 103 headless refused, 104 Godot too old, 105 script errors | 0 pass, 1 any failure |
| JUnit XML | Always written as `results.xml` beside an HTML report, in `res://reports/` unless `-rd` is given | `-gjunit_xml_file=<path>` |
| Headless | v6 refuses headless with exit 103 unless `--ignoreHeadlessMode` is passed; v7 runs headless by default | Runs headless; since 9.6.0 it ignores pauses and exits by itself when headless |
| Scene tests | `scene_runner("res://x.tscn")` with frame stepping, time factor and simulated input | `InputSender`, `wait_physics_frames`, doubles and spies |
| GitHub Action | [gdUnit4-action](https://github.com/godot-gdunit-labs/gdUnit4-action) `v1.4.3` | None official |

All rows are **[SOURCE]**: READMEs, release notes, branch lists, CI configuration and `GdUnitTestSessionRunner.gd` / `GdUnitTestCIRunner.gd` at tag `v6.2.3`, plus the GUT and gdUnit4 command-line documentation. Neither framework was executed here.

Verifier note: [run 50579629518](https://github.com/godot-gdunit-labs/gdUnit4/actions/runs/50579629518) is a `pull_request` run for a Dependabot branch (head `010f8ee4`), not a run of master commit `0cd4eb79` itself. The two differ in one file, `Directory.Build.props` (a NuGet version bump), so the GDScript addon that passed on 4.8-stable is the same as at `0cd4eb79`. Only the pull-request workflow (`ci-pr.yml`, matrix `['4.7', '4.7.2', '4.8']`) covers 4.8-stable; the push-to-master workflow (`ci-dev.yml`, matrix `['4.7', '4.7.2']`) does not, so a commit merged to master is not retested on 4.8 after the merge. **[SOURCE]** (GitHub API: run, compare and workflow files at `0cd4eb79`)

### 3.2 Pick: gdUnit4

Three reasons. Upstream runs its whole suite against 4.8-stable on every pull request, while GUT has no 4.8 release and a history of needing one per minor version. The scene runner fits this game: load a room, press an action for sixty ticks, assert on object ages. Exit codes distinguish test failures from script errors, which matters given finding 5 in section 2.

The one weak point is version choice. The tagged release (`v6.2.3`, commit `f2e4f867`) predates 4.8-stable and was only tested against `4.8-dev7`; the version tested against 4.8-stable (`7.0.0`) is not tagged yet. `v6.2.3` has only a minimum-version gate (`Engine.get_version_info().hex < 0x40500` in `plugin.gd`), so it will start on 4.8. Whether all of it works there is **[UNVERIFIED]**.

Plan: vendor `v6.2.3` into `game/addons/gdUnit4/`, run the acceptance check in section 18, and keep it if the check passes. If it does not, vendor master at `0cd4eb79228fb36f61200905fa4c02afc8cfee10` and move to the `v7.0.0` tag when it appears. Commit the addon to the repository so CI and every clone use the same bytes.

### 3.3 Commands

Local, Windows, with a window (the upstream wrapper; input simulation works):

```powershell
$env:GODOT_BIN = "C:\Users\최재원\Desktop\department-of-time\.tools\godot\Godot_v4.8-stable_win64_console.exe"
cd game
.\addons\gdUnit4\runtest.cmd -a res://tests/unit -a res://tests/integration -c
```

Headless, for CI or a quick local run (v6 syntax):

```bash
godot --headless --path game -s -d --remote-debug tcp://127.0.0.1:0 \
  res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
  --ignoreHeadlessMode -c -a res://tests/unit -a res://tests/integration -rd res://reports
```

`--remote-debug tcp://127.0.0.1:0` is what the upstream wrapper passes so that a parse error does not drop into the interactive `debug>` prompt and stall **[SOURCE]** (`runtest.sh` at `v6.2.3`). `-c` runs the whole set; without it the run stops at the first failure. In headless mode Godot does not deliver `InputEvent`s, so tests that simulate key or mouse events belong in the windowed run **[SOURCE]** (message text in `GdUnitTestCIRunner.gd`). `Input.action_press()` does work headless **[LOCAL]** (section 17.6 uses it).

A test suite looks like this (API as documented by gdUnit4; not executed here):

```gdscript
extends GdUnitTestSuite


func test_transfer_conserves_total_time() -> void:
	var ledger: TimeLedger = auto_free(TimeLedger.new())
	ledger.register(&"door", 600.0, 900.0)
	ledger.register(&"cake", 0.0, 900.0)
	ledger.transfer(&"door", &"cake", 250.0)
	assert_float(ledger.age_of(&"door") + ledger.age_of(&"cake")).is_equal_approx(600.0, 0.0001)
```

### 3.4 Test tiers

| Tier | What | Runs where | Tool |
| --- | --- | --- | --- |
| Compile | Every script compiles with warnings as errors | CI, pre-push | `tools/ci/check_scripts.gd` **[LOCAL]** |
| Data | Every `.tres` under `res://data` loads and passes `validate()` | CI, pre-push | `tools/ci/validate_data.gd` **[LOCAL]** |
| Unit | Pure rules in `sim/` (time exchange, units, classification) with no nodes | CI, headless | gdUnit4 |
| Integration | Scenes with physics and autoloads, driven by actions | CI, headless | gdUnit4 scene runner, or a plain test scene as in section 17.6 **[LOCAL]** |
| Visual | Fixed camera shots compared with approved baselines | Development machine with a GPU | `tools/capture` and `tools/visual/compare.py` **[LOCAL]** |

Keep the rules of time exchange in plain `RefCounted` classes with no scene tree access. They then run in milliseconds and need no engine features beyond GDScript.

## 4. Lint and format

### 4.1 gdtoolkit

[gdtoolkit](https://github.com/Scony/godot-gdscript-toolkit) `4.8.0` was published on 2026-12-13 (PyPI wheel 66,409 bytes, requires Python 3.11 or newer; this machine has 3.12.10). **[SOURCE]** Its grammar at tag `4.8.0` accepts the syntax added since 4.4: typed dictionaries (`Dictionary[StringName, int]`), variadic parameters (`...args`) and `@abstract` functions. The 4.8.0 notes also list a fix for `gdformat` rewriting LF to CRLF on Windows, which matters for this repository's `eol=lf` rule. I did not run it, so its behaviour on this code base is **[UNVERIFIED]**.

I found no new GDScript syntax in the 4.8 release notes; the GDScript items are a new warning for strings used as comments, multi-pass shutdown, and editor display of errors **[SOURCE]** ([4.8 release page](https://godotengine.org/releases/4.8/)). I did not audit the full changelog.

Commands **[SOURCE]** (usage text in `gdtoolkit/formatter/__main__.py` and `linter/__main__.py`):

```bash
pip install "gdtoolkit==4.8.0"
gdformat --check game      # exit code is non-zero when a file would change
gdformat --diff game       # show the changes without writing
gdformat game              # rewrite in place
gdlint game                # exit 1 and "Failure: N problems found" when anything is reported
```

Both tools look for a YAML file named `gdlintrc` or `.gdlintrc` (and `gdformatrc` or `.gdformatrc`) starting in the current directory and walking upward. Put both at the repository root. `gdlint -d` and `gdformat --dump-default-config` write a file with every default, which is the safest starting point; the two below show only the intended differences.

`gdformatrc`:

```yaml
excluded_directories: !!set
  .git: null
  .godot: null
  addons: null
line_length: 100
```

`gdlintrc` (defaults kept except where noted):

```yaml
excluded_directories: !!set
  .git: null
  .godot: null
  addons: null
max-line-length: 100
max-file-lines: 600          # default 1000
max-public-methods: 20
max-returns: 6
function-arguments-number: 6 # default 10
disable: []
```

The defaults already enforce the official style guide's names and member order (`class-definitions-order`: tools, class_name, extends, docstring, signals, enums, constants, static variables, exports, public, private, onready, then functions). In 4.8.0 `# gdformat: off` and `# gdformat: on` fence a block the formatter must leave alone, and `# gdlint: disable=<check>` silences a check for a region.

### 4.2 The alternative

[GDQuest GDScript-formatter](https://github.com/GDQuest/GDScript-formatter) `0.28.0` (2026-10-30) is a single Rust binary of about 0.9 MiB that formats in milliseconds, has a `--check` mode, a `lint` subcommand, reads `.editorconfig`, and ships an editor add-on with format on save **[SOURCE]**. It is still below 1.0 and released roughly monthly, so its output can change between versions. Use one formatter, not both. gdtoolkit is the recommendation because one pinned pip package gives format, lint and a complexity report, and its version number tracks the engine. If editor format-on-save becomes important, switching is a one-commit reformat.

Godot 4.8 itself has no formatter command: the `--help` output lists none **[LOCAL]**, and the release notes mention none.

## 5. Typed GDScript: which warnings to raise to errors

The engine is the type checker. Each setting under `debug/gdscript/warnings/` takes 0 (Ignore), 1 (Warn) or 2 (Error) **[LOCAL]** (dumped from the binary). At level 2 the script does not compile, and `godot --headless --check-only -s <file>` exits 1 **[LOCAL]**.

Five warnings are off by default and carry the typing discipline:

| Setting | Default | Recommended | Effect when broken **[LOCAL]** |
| --- | --- | --- | --- |
| `untyped_declaration` | 0 | 2 | `Variable "amount" has no static type.` |
| `unsafe_property_access` | 0 | 2 | `The property "missing_prop" is not present on the inferred type "Node"` |
| `unsafe_method_access` | 0 | 2 | `The method "some_missing_method()" is not present on the inferred type "Node"` |
| `unsafe_call_argument` | 0 | 2 | Passing a `Variant` where a typed parameter is expected |
| `unsafe_cast` | 0 | 2 | `Casting "Variant" to "float" is unsafe.` |
| `missing_await` | 0 | 2 | Calling a coroutine without `await` |
| `inferred_declaration` | 0 | 0 | Leave off: `var x := 1` stays legal |
| `return_value_discarded` | 0 | 0 | Leave off: `move_and_slide()` and `connect()` return values that are routinely ignored |

Raise every warning that defaults to 1 up to 2 as well. The full block is in section 15, and all reference code in section 17 compiles under it **[LOCAL]**.

Corrected by verifier: the block in section 15 as first written raised 37 of the 38 warnings that default to Warn in 4.8-stable and left out `confusable_temporary_modification` (a `Packed*Array` property modified through a temporary copy). It is now in the block, which makes 44 lines at level 2 (6 that default to Ignore plus all 38 that default to Warn). The reference code still compiles with it (`check_scripts`: 19 checked, 0 failed) and the smoke test still passes. **[LOCAL]** (settings dump of the binary, and `default_warning_levels` in `modules/gdscript/gdscript_warning.h` at `4.8-stable`)

Patterns the strict set forces, learned while making the reference code compile **[LOCAL]**:

- A `Variant` cannot be narrowed with `as`. Assign it to a typed variable instead: `var script: Script = get_script()`, `var hidden: float = state.get("hidden_seconds", 0.0)`. The assignment is checked at run time.
- A deliberate fire-and-forget coroutine call needs `@warning_ignore("missing_await")` on the line above it.
- A signal bus declares signals it never emits. Fence them with `@warning_ignore_start("unused_signal")` and `@warning_ignore_restore("unused_signal")`.
- Unused parameters of virtual overrides take a leading underscore (`_delta`).

`debug/gdscript/warnings/directory_rules` defaults to `{ "res://addons": 0 }`, which excludes third-party addons from the project's warning levels **[LOCAL]**. Leave it; the class reference warns that strict levels can break addons **[SOURCE]**.

## 6. CI, Git LFS and repository hygiene

### 6.1 Actions that support 4.8

| Purpose | Action or image | Version | Notes **[SOURCE]** |
| --- | --- | --- | --- |
| Install Godot | [chickensoft-games/setup-godot](https://github.com/chickensoft-games/setup-godot) | `v2.5.0` (2026-12-11) | Linux, macOS and Windows runners; `version: 4.8.0`; `use-dotnet: false`; `include-templates: true` downloads export templates; caches downloads; puts `godot` on PATH |
| Run gdUnit4 | [gdUnit4-action](https://github.com/godot-gdunit-labs/gdUnit4-action) | `v1.4.3` (2026-11-17) | Installs Godot and gdUnit4, runs under `xvfb-run`, publishes a report. `headless: true` needs gdUnit4 v7; with v6 pass `arguments: '--ignoreHeadlessMode'` |
| Container | [barichello/godot-ci](https://hub.docker.com/r/barichello/godot-ci) | tag `4.8` (2026-12-14), about 2.5 GiB | Godot plus export templates in one image |
| Export | [firebelley/godot-export](https://github.com/firebelley/godot-export) | `v8.0.0` (2026-05-28) | Exports every preset; not needed if the workflow calls `--export-release` itself |
| Install gdtoolkit | `Scony/godot-gdscript-toolkit` composite action, or plain `pip` | `4.8.0` | The action only wraps `pip install`; plain pip with a pinned requirements file is simpler |
| Base actions | `actions/checkout` `v7.0.1`, `actions/cache` `v6.1.0`, `actions/upload-artifact` `v7.0.2`, `actions/setup-python` `v7.1.0` | | Latest releases on 2026-12-21 |

### 6.2 Workflow

Not executed; the individual Godot commands were run on Windows **[LOCAL]**, the YAML and the Linux runs are **[UNVERIFIED]**.

```yaml
# .github/workflows/ci.yml
name: ci
on:
  push:
    branches: [main]
  pull_request:
concurrency:
  group: ci-${{ github.ref }}
  cancel-in-progress: true
env:
  GODOT_VERSION: "4.8.0"

jobs:
  lint:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v7
      - uses: actions/setup-python@v7
        with:
          python-version: "3.12"
          cache: pip
          cache-dependency-path: tools/requirements-dev.txt
      - run: pip install -r tools/requirements-dev.txt
      - run: gdformat --check game
      - run: gdlint game

  test:
    runs-on: ubuntu-24.04
    timeout-minutes: 20
    steps:
      - uses: actions/checkout@v7
        with:
          lfs: true
      - uses: chickensoft-games/setup-godot@v2
        with:
          version: ${{ env.GODOT_VERSION }}
          use-dotnet: false
          include-templates: false
      - uses: actions/cache@v6
        with:
          path: game/.godot
          key: godot-cache-${{ env.GODOT_VERSION }}-${{ hashFiles('game/**/*.import', 'game/project.godot') }}
      - name: Import
        run: timeout 600 godot --headless --path game --import
      - name: Compile every script with warnings as errors
        run: timeout 300 godot --headless --path game -s res://tools/ci/check_scripts.gd
      - name: Validate data
        run: timeout 300 godot --headless --path game -s res://tools/ci/validate_data.gd
      - name: Smoke test
        run: timeout 300 godot --headless --fixed-fps 60 --path game res://tests/smoke/skeleton_smoke.tscn
      - name: Unit and integration tests
        run: >
          timeout 900 godot --headless --path game -s -d --remote-debug tcp://127.0.0.1:0
          res://addons/gdUnit4/bin/GdUnitCmdTool.gd
          --ignoreHeadlessMode -c -a res://tests/unit -a res://tests/integration
      - uses: actions/upload-artifact@v7
        if: always()
        with:
          name: test-reports
          path: game/reports/
```

```yaml
# .github/workflows/release.yml
name: release
on:
  push:
    tags: ["v*"]
jobs:
  windows:
    runs-on: windows-latest
    timeout-minutes: 45
    defaults:
      run:
        shell: bash
    steps:
      - uses: actions/checkout@v7
        with:
          lfs: true
      - uses: chickensoft-games/setup-godot@v2
        with:
          version: "4.8.0"
          use-dotnet: false
          include-templates: true
      - run: mkdir -p build/windows
      - run: godot --headless --path game --import
      - run: godot --headless --path game --export-release "Windows Desktop" ../build/windows/DepartmentOfTime.exe
      - uses: actions/upload-artifact@v7
        with:
          name: DepartmentOfTime-windows-${{ github.ref_name }}
          path: build/windows/
```

Points behind the workflow:

- Every Godot step has a `timeout`, because a script error can leave the process running (finding 5).
- `--import` comes first on a fresh checkout (finding 7). `--export-debug` and `--export-pack` imply it, per the command-line tutorial **[SOURCE]**; the explicit step keeps the order obvious.
- GitHub-hosted runners are assumed to have no usable GPU **[UNVERIFIED]**, and rendered output from a software rasterizer would not match baselines made on the Radeon. Visual tests stay local until there is a self-hosted runner.
- `lfs: true` downloads LFS objects on every run and counts against the monthly bandwidth quota (section 6.5). If that becomes a problem, cache `.git/lfs` with `actions/cache`.

### 6.3 Export presets and templates

- `--export-pack "Windows Desktop" out.pck` works with no templates installed and took 17 seconds on the test project **[LOCAL]**.
- `--export-release` without templates exits 1 and names the files it wants: `%APPDATA%\Godot\export_templates\4.8.stable\windows_release_x86_64.exe` and `windows_debug_x86_64.exe` **[LOCAL]**. A preset name that does not exist also exits 1 and lists the presets found.
- The template archive is `Godot_v4.8-stable_export_templates.tpz`, 1288.5 MiB, on the [4.8-stable release page](https://github.com/godotengine/godot-builds/releases/tag/4.8-stable) **[SOURCE]**. Since 4.7 the editor can download templates for one platform only (Editor > Manage Export Templates) **[SOURCE]** ([4.7 release page](https://godotengine.org/releases/4.7/)).
- The output path is relative to the folder that holds `project.godot`, and the target directory must already exist **[SOURCE]** (`--help` text).
- `export_presets.cfg` belongs in the repository. The version-control page says Godot 4.1 and later no longer keep credentials in it **[SOURCE]**. Signing settings can come from environment variables (`GODOT_WINDOWS_CODESIGN_IDENTITY_TYPE`, `GODOT_WINDOWS_CODESIGN_IDENTITY`, `GODOT_WINDOWS_CODESIGN_PASSWORD`) **[SOURCE]** ([Exporting for Windows](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_windows.html)).
- `exclude_filter="tests/*,addons/gdUnit4/*,tools/*"` in the preset keeps test and tool files out of the build. With the filter, `res://tests/*` was absent from the pack; without it, the test scripts were inside **[LOCAL]**.
- Exported scripts become `.gdc` and text scenes become binary `.scn` **[LOCAL]**. Code that opens `.tscn` or `.tres` files with `FileAccess` will not find them in a build; use `load()` or `ResourceLoader` **[SOURCE]** (`editor/export/convert_text_resources_to_binary`).

The preset used for the local `--export-pack` test, with its filters adapted to the layout in section 13 (**[LOCAL]** for the format, **[UNVERIFIED]** for the adapted filter values):

```ini
[preset.0]

name="Windows Desktop"
platform="Windows Desktop"
runnable=true
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter=""
exclude_filter="tests/*,addons/gdUnit4/*,tools/*"
export_path="../build/windows/DepartmentOfTime.exe"
encryption_include_filters=""
encryption_exclude_filters=""
encrypt_pck=false
encrypt_directory=false
script_export_mode=2

[preset.0.options]

binary_format/embed_pck=false
binary_format/architecture="x86_64"
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
application/modify_resources=false
```

Create the real preset once in the editor so every option is present, then commit the file. `application/modify_resources=false` skips icon and version metadata; whether enabling it on a Linux runner needs extra tools in 4.8 is **[UNVERIFIED]**, which is one reason the release job runs on Windows.

### 6.4 What Git should track

| Path | Track? | Why |
| --- | --- | --- |
| `game/.godot/` | No | Import cache, class cache, shader cache. Rebuilt by `--import` **[LOCAL]** |
| `*.import` | Yes | Import settings and the asset's UID (`uid="uid://..."` is inside the file) **[LOCAL]** |
| `*.gd.uid`, `*.gdshader.uid` | Yes | Created beside each script on import **[LOCAL]**. The 4.4 announcement says to commit them and not to ignore `*.uid` **[SOURCE]** ([UID changes in 4.4](https://godotengine.org/article/uid-changes-coming-to-godot-4-4/)). Move or delete the `.uid` with its script when working outside the editor. |
| `*.translation` | No | Generated from CSV next to the source file **[LOCAL]**; listed as an ignore in the documentation **[SOURCE]** |
| `game/export_presets.cfg` | Yes | See 6.3 |
| `game/override.cfg` | No | Per-machine overrides (finding 12) |
| `game/reports/` | No | gdUnit4 report output |
| `build/` | No | Exports and captures |
| `.tools/` | No | Local Godot binary, templates, Python environment |

The repository already has a `.gitignore` and `.gitattributes` (commit `f62e672`). They match the documentation's advice (`* text=auto eol=lf`, LFS for binaries). Suggested additions, to be applied by whoever owns those files:

```gitignore
# add to .gitignore
game/override.cfg
game/reports/
build/
```

```gitattributes
# add to .gitattributes
*.csv   text eol=lf
*.po    text eol=lf
*.pot   text eol=lf
*.cfg   text eol=lf
*.svg   text eol=lf
*.res   filter=lfs diff=lfs merge=lfs -text
*.scn   filter=lfs diff=lfs merge=lfs -text
*.mesh  filter=lfs diff=lfs merge=lfs -text
*.tga   filter=lfs diff=lfs merge=lfs -text
*.dds   filter=lfs diff=lfs merge=lfs -text
*.psd   filter=lfs diff=lfs merge=lfs -text
*.woff2 filter=lfs diff=lfs merge=lfs -text
*.ogv   filter=lfs diff=lfs merge=lfs -text
*.zip   filter=lfs diff=lfs merge=lfs -text
```

The existing `game/.import/` ignore line is the Godot 3 folder name and can stay or go. The documentation's own LFS example also lists `svg`, `material`, `anim` and `ico` **[SOURCE]**; SVG is kept as text here because icons are small and diff well.

Text versus binary in a Godot project: `.gd`, `.gdshader`, `.tscn`, `.tres`, `.godot`, `.cfg`, `.import`, `.uid`, `.csv`, `.po` are text and merge normally. `.scn`, `.res`, `.mesh`, `.lmbake`, textures, models, audio and fonts are binary. Save scenes as `.tscn` and resources as `.tres` so they can be reviewed; let large generated data (baked lightmaps, big meshes) be binary and go to LFS.

### 6.5 Git LFS limits

On GitHub Free, LFS includes 10 GiB of storage and 10 GiB of download bandwidth per month, and one LFS file may be up to 2 GB **[SOURCE]** ([billing](https://docs.github.com/en/billing/concepts/product-billing/git-lfs), [about LFS](https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-git-large-file-storage)). When the quota runs out and no payment method is set, pushes of new LFS files are refused and clones receive pointer files. Three habits keep usage down: commit source art (`.blend`, layered images) under `art_src/` only when it is the version the game asset was exported from; keep baked lightmaps out of history churn by re-baking deliberately, not on every lighting tweak; and set up LFS before the first binary is committed, because files committed earlier have to be removed and re-added or migrated with `git lfs migrate` **[SOURCE]**.

Windows clones: the documentation recommends `git config --global core.autocrlf input`; with `* text=auto eol=lf` in `.gitattributes` the repository already forces LF regardless **[SOURCE]**.

## 7. Project structure, autoloads, composition and data

### 7.1 Feature folders, with three exceptions

The documentation's advice is to keep assets beside the scenes that use them and to name files and folders in `snake_case`, nodes in `PascalCase`, with third-party code under `addons/` **[SOURCE]** ([Project organization](https://docs.godotengine.org/en/stable/tutorials/best_practices/project_organization.html)). Lowercase names also avoid the case-sensitivity trap: Windows ignores case, the exported PCK does not.

So a door lives in one folder with its scene, script, mesh and textures. Three kinds of content are grouped by type instead, because they are shared across features or consumed by tools: `core/` (services), `data/` (designer-authored definitions that validators walk), and `rendering/` (shaders and materials used everywhere). The full tree is in section 13.

A folder that Godot should not import gets an empty `.gdignore` file; resources inside it cannot be loaded **[SOURCE]**. Anything that is not game content (source art, captures, baselines, documents) stays outside `game/`, which is simpler than `.gdignore`.

### 7.2 Autoload discipline

The documentation's position: an autoload is global state with global access, so a bug in it surfaces everywhere and its callers are hard to trace; prefer scene-owned nodes, `static func` and `static var` on a `class_name` script, or a shared `Resource`. Autoloads suit systems with wide scope that manage their own data and do not reach into other objects **[SOURCE]** ([Autoloads versus regular nodes](https://docs.godotengine.org/en/stable/tutorials/best_practices/autoloads_versus_regular_nodes.html)).

Rules for this project:

1. An autoload is a service whose lifetime equals the application's: logging, settings, persistence, definitions, streaming. The list is in section 14.
2. Game rules are never autoloads. The time-exchange ledger belongs to the stage scene, so a test can create one, and two stages cannot leak state into each other.
3. Autoloads do not hold references to gameplay nodes. They expose typed methods and signals; gameplay calls in.
4. `Events` carries signals only. If a signal has one emitter and one listener in the same scene, connect them directly instead.
5. Constants and pure helpers use `class_name` with `static func`, not an autoload.

Autoloads are created in the order listed in `[autoload]`, before the main scene, and they are present for a scene started by path or with `--scene` **[LOCAL]**. `Log` goes first so later autoloads can log from `_init()`.

### 7.3 Composition over inheritance

Design judgement, not a documentation claim. Build entities from small component nodes, each a `class_name` script with exported properties: `TimeVessel` (holds age and vessel size), `ChromaDriver` (pushes the chroma level into the material), `Registrant` (the tag and port that make an object targetable), `Interactable`. A door scene is then a mesh plus the components it needs, and a new object type is a new arrangement, not a new subclass.

Use scene inheritance for variants of one thing only (three door skins sharing one door scene), one level deep. Keep script inheritance shallow: an `@abstract` base where it defines a contract, concrete leaves below it, nothing deeper. `@abstract` classes and functions compile on 4.8 with untyped declarations treated as errors **[LOCAL]**. Components find each other through exported node references set in the scene, not through `get_parent()` chains or string paths.

### 7.4 Resources or JSON for designer data

| | Custom `Resource` in `.tres` | JSON |
| --- | --- | --- |
| Typing | `@export` fields with types, ranges, enums; typed arrays and dictionaries serialize as `Array[...]` and `Dictionary[StringName, String]({...})` **[LOCAL]** | Numbers are floats: an integer written as `3` comes back as `TYPE_FLOAT` **[LOCAL]** |
| Editing | Inspector, with range sliders and resource pickers | Text editor only |
| References | Other resources and scenes by path or UID; nested resources become `ext_resource` lines **[LOCAL]** | Strings that code must resolve and check |
| Loading | `load()`; cached; works with threaded loading | `JSON.parse_string()` plus hand-written mapping |
| Review | Text, diffs well | Text, diffs well |
| Safety for untrusted input | Unsafe: can carry a script that runs on load **[LOCAL]** | Safe: data only |

Use `.tres` for everything shipped inside the game: object archetypes, stage definitions, unit tables, dialogue metadata. Use JSON for what crosses the trust boundary (saves) and for interchange with outside tools.

A `.tres` written by 4.8 for a stage definition **[LOCAL]**:

```ini
[gd_resource type="Resource" script_class="StageDef" format=3]

[ext_resource type="Script" path="res://core/data/object_archetype.gd" id="1_yb2ae"]
[ext_resource type="Resource" path="res://data/archetypes/rusty_door.tres" id="2_oebrs"]
[ext_resource type="Resource" path="res://data/archetypes/birthday_cake.tres" id="3_tbiqu"]
[ext_resource type="Script" path="res://core/data/stage_def.gd" id="4_bqw20"]

[resource]
script = ExtResource("4_bqw20")
id = &"edu_01"
title_key = "STAGE_EDU_01"
rooms = Dictionary[StringName, String]({
&"room_a": "res://stages/edu_01/rooms/room_a.tscn",
&"room_b": "res://stages/edu_01/rooms/room_b.tscn"
})
entry_room = &"room_a"
quota_seconds = 3600.0
archetypes = Array[ExtResource("1_yb2ae")]([ExtResource("2_oebrs"), ExtResource("3_tbiqu")])
```

When an agent or a script authors these files, generate them through the engine (`ResourceSaver.save()` from a `-s` script) instead of typing the format by hand: the engine writes the ids and type annotations correctly. Then stamp UIDs with `ResourceSaver.set_uid()` (finding 9).

### 7.5 Schema validation

Godot has no schema language for resources. The working pattern **[LOCAL]** is three layers:

1. **Types and ranges on the class**: `@export_range(1.0, 1.0e10, 1.0, "exp", "suffix:s") var vessel_seconds: float`. The inspector enforces these while editing.
2. **A `validate() -> PackedStringArray` method on each definition class** for what types cannot say: non-empty ids, cross-references, scene paths that exist, unique ids within a stage.
3. **A tool that walks `res://data`, loads every `.tres`, calls `validate()` and exits 1 on any problem** (`tools/ci/validate_data.gd`, section 17.8). On the sample data it reported 0 problems; after breaking the entry room and a scene path by hand it printed both problems and exited 1.

If JSON is used for interchange, validate it in Python with a JSON Schema in the same CI job. The save reader in section 17.5 shows the in-engine equivalent: check the shape, then assign into typed variables.

### 7.6 Hot reload

- **Scripts and scenes**: the editor's Debug menu has Synchronize Script Changes and Synchronize Scene Changes, which push edits into the running game **[SOURCE]** ([Overview of debugging tools](https://docs.godotengine.org/en/stable/tutorials/scripting/debug/overview_of_debugging_tools.html)). The page does not list their limits. The Remote scene tree edits live node properties.
- **Data**: `ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)` re-reads the file and updates the cached instance in place. After editing a `.tres` on disk, the object already held by the game showed the new value, and it was still the same instance **[LOCAL]**. Bind this to a debug key in `DebugTools` to reload all definitions without restarting. `CACHE_MODE_REUSE` returned the stale value; `CACHE_MODE_IGNORE` returned a fresh, separate instance.
- **Settings**: `game/override.cfg` changes settings for the next run without a commit (finding 12).

## 8. Stage streaming and saves

### 8.1 Loading rooms additively

A stage is a `StageDef` resource that maps room ids to scene paths. Rooms are separate scenes mounted under one node; neighbours load ahead of the player and rooms two doors away unload.

API facts for 4.8:

- `ResourceLoader.load_threaded_request(path, type_hint = "", use_sub_threads = false, cache_mode = CACHE_MODE_REUSE)` queues a background load. `load_threaded_get_status(path, progress)` returns `THREAD_LOAD_INVALID_RESOURCE`, `THREAD_LOAD_IN_PROGRESS`, `THREAD_LOAD_FAILED` or `THREAD_LOAD_LOADED`. `load_threaded_get(path)` returns the resource and blocks if it is not ready. **[SOURCE]** for the signatures (class reference), **[LOCAL]** for the enum names and for a threaded load of a saved scene completing in headless mode.
- `use_sub_threads = true` loads faster but can slow the main thread **[SOURCE]**. Leave it off during play; turn it on behind a loading screen.
- Building or instantiating a scene chunk outside the active tree is allowed on a thread; touching the active tree is not, so attach with `add_child.call_deferred()`. Use one loading thread, not several **[SOURCE]** ([Thread-safe APIs](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html)).
- After mounting or teleporting, call `reset_physics_interpolation()` on the node, after moving it, so nothing streaks across the screen **[SOURCE]**.

The reference `Stages` autoload (section 17.3) requests through the loader thread, instantiates at most one room per frame on the main thread, mounts it, resets interpolation and emits `room_loaded`. The smoke test streams two rooms in, unloads one and checks the tree **[LOCAL]**.

Patterns to keep:

- Store scene paths in the stage definition, not `PackedScene` references. An exported `PackedScene` loads the whole room as soon as the definition loads.
- Each room scene has one `Node3D` root with a small script that exposes its doors and spawn points. The stage root owns the cross-room state (the ledger), so unloading a room cannot lose time.
- A room that is unloaded and reloaded rebuilds from the ledger, not from its own saved fields. This is also what makes checkpoints simple.
- First-use shader and pipeline compilation hitches are a rendering concern and were not measured here **[UNVERIFIED]**.

`SceneTree.change_scene_to_file()` and `change_scene_to_node()` replace the whole current scene and free the old one at the end of the frame **[SOURCE]**. Use them only for title-to-game transitions; inside the game the main scene stays and rooms come and go beneath it.

### 8.2 Saves and checkpoints

What not to do, each reproduced on 4.8 **[LOCAL]** unless marked:

| Call on untrusted data | Result |
| --- | --- |
| `ResourceLoader.load("user://save.tres")` | An embedded GDScript sub-resource ran its `_init()` during the load |
| `str_to_var(text)` | `"Object(Node,...)"` produced a live object |
| `FileAccess.get_var(true)`, `bytes_to_var_with_objects()` | Documented as able to execute code **[SOURCE]** |

What is safe:

| Call | Result |
| --- | --- |
| `JSON.parse_string(text)` | Plain dictionaries, arrays, strings, floats, booleans |
| `FileAccess.store_var(value, false)` and `get_var(false)` | Round trip kept the integer type; objects are refused |
| `bytes_to_var(bytes)` | Rejected an object payload with `ERR_UNAUTHORIZED` |
| `JSON.from_native()` and `JSON.to_native()` with the default `false` flags | Typed values such as vectors and colors through JSON, objects ignored **[SOURCE]** |

Recommendation: JSON text, one file per slot under `user://saves/`, with a `format` number at the top. Write to a temporary file and rename, so a crash cannot corrupt the previous save. On read, check the shape and the version, then copy fields into typed variables; round numbers that should be integers. Save only ledger state and progress (stage id, checkpoint id, each registered object's age, hidden seconds, story flags), never node paths or scene contents. Section 17.5 has the code; the round trip is part of the smoke test **[LOCAL]**.

A checkpoint is the same dictionary held in memory: the stage root hands it back to the ledger to restart a room. Because the game is about moving time between objects, the ledger is the save.

Set `application/config/use_custom_user_dir=true` and `application/config/custom_user_dir_name="DepartmentOfTime"` so saves are not filed under the generic Godot folder. Both settings exist in 4.8 **[LOCAL]**; the resulting path on Windows is **[UNVERIFIED]**.

## 9. First-person controller, physics, input and view model

### 9.1 Physics engine and tick

- Jolt is built in, no longer experimental as of 4.6, and is what the Project Manager selects for new 3D projects **[SOURCE]** ([4.6 release page](https://godotengine.org/releases/4.6/), [Using Jolt Physics](https://docs.godotengine.org/en/stable/tutorials/physics/using_jolt_physics.html)). Select it explicitly with `physics/3d/physics_engine="Jolt Physics"` (finding 3).
- Keep `physics/common/physics_ticks_per_second=60` and turn on `physics/common/physics_interpolation=true`. With interpolation on, the engine sets `Engine.physics_jitter_fix` to 0 by itself **[LOCAL]**, as the class reference says it will **[SOURCE]**. At the 40 to 50 frames per second this machine reaches, the game runs one or two ticks per frame and interpolation hides the mismatch.
- `physics/common/max_physics_steps_per_frame` defaults to 8 **[LOCAL]**. Leave it.
- Leave `physics/3d/run_on_separate_thread=false`. With Jolt, the separate thread removes node names from physics errors **[SOURCE]**, and the Jolt page calls that mode experimental.
- Jolt differences that touch this game **[SOURCE]**: ray casts return `face_index = -1` unless `physics/jolt_physics_3d/queries/enable_ray_cast_face_index` is on (about 25% more memory for concave shapes); a frozen kinematic `RigidBody3D` does not report contacts with static bodies unless `physics/jolt_physics_3d/simulation/generate_all_kinematic_contacts` is on; some joint soft-limit properties are ignored.
- 4.8 adds non-allocating space queries. `intersect_ray_into()` and its siblings exist in the binary **[LOCAL]**, and the release page reports large speedups **[SOURCE]**. The T-01 aim ray runs every tick, so use them there.

All gameplay state changes on the physics tick (`_physics_process`), including time transfer, so results do not depend on frame rate. Rendering reads interpolated transforms.

### 9.2 Node layout and interpolation

The documentation's layout for a first-person camera **[SOURCE]** ([Advanced physics interpolation](https://docs.godotengine.org/en/stable/tutorials/physics/interpolation/advanced_physics_interpolation.html)):

```
Player (CharacterBody3D)            interpolation On (inherited)
├── CollisionShape3D                capsule, radius 0.35, height 1.8
└── Head (Node3D)                   interpolation Off; yaw
    └── Camera3D                    interpolation Inherit; pitch
```

The body moves on the tick and is interpolated. `Head` inherits the body's interpolated position, and its own rotation is applied the moment the mouse moves, so look has no added latency. The page notes that before 4.5 a non-interpolated child did not inherit the parent's interpolated transform, which is why older tutorials detach the camera with `top_level`; that workaround is no longer needed.

Mouse look uses `InputEventMouseMotion.screen_relative`. The class reference says to prefer it over `relative` for captured-mouse aiming, because `relative` is scaled by the stretch mode and makes sensitivity depend on resolution **[SOURCE]**. `Input.use_accumulated_input` is on by default and merges mouse events to one per rendered frame **[SOURCE]**; keep it.

The controller in section 17.4 follows this. In the smoke test, on Jolt with interpolation on, the body landed, covered 3.467 m in sixty ticks at a 3.6 m/s walk speed, stopped within thirty ticks of release, moved along +X after a 90 degree right turn, and clamped pitch at 86 degrees **[LOCAL]**.

`CharacterBody3D` settings used: `floor_snap_length = 0.2` and `floor_constant_speed = true` so ramps neither launch nor slow the player; `floor_stop_on_slope` stays at its default `true`; `safe_margin` stays at `0.001`. Property meanings are **[SOURCE]** (class reference). Stair stepping is not built in; add it with a shape cast when the first staircase is built. The best method on Jolt is **[UNVERIFIED]**.

### 9.3 Input

- Define actions in the Input Map and read only actions in code: `move_forward`, `move_back`, `move_left`, `move_right`, `jump`, `sprint`, `crouch`, `interact`, `tool_mark_past`, `tool_mark_future`, `tool_transfer`, `tool_swap`, `notes`, `pause`. The tool actions follow the controls proposed in the design documents (left click past, right click future, hold F to transfer, Q to swap).
- `Input.get_vector()` for movement; `Input.is_action_just_pressed()` is safe inside `_physics_process`.
- One owner sets `Input.mouse_mode`: the application state machine captures the mouse when play starts and releases it on pause, menus and focus loss. Gameplay nodes never set it.
- Camera look goes through `_unhandled_input`, so interface controls that consumed the event block it.
- Projects made in the editor get `input_devices/joypads/ignore_joypad_on_unfocused_application=true`; set it by hand (finding 2).

### 9.4 Rendering the held tool

4.8 has two `BaseMaterial3D` properties made for this. They are present in the binary **[LOCAL]** and described in the class reference **[SOURCE]**:

- `use_fov_override` with `fov_override` (degrees): the mesh is projected with its own field of view, so the tool keeps its shape when the player changes the camera FOV.
- `use_z_clip_scale` with `z_clip_scale` (0.01 to 1.0): the mesh is scaled toward the camera in clip space so it does not poke through walls. Lighting and shadows keep working; the reference warns that SSAO and SSR can break at low values and says to stay close to 1.0.

A test on this GPU put a 0.6 m bar in front of a 90 degree camera standing 0.35 m from a wall. With both flags off, the wall cut the bar. With `fov_override = 50` and `z_clip_scale = 0.3`, the whole bar, including its end face, drew in front of the wall **[LOCAL]** (`arch/out/vm_compare.png` in the scratch folder).

The tool will use a custom shader for the chroma effect. The standard material implements the two features in its vertex function with lines that a custom spatial shader can copy **[SOURCE]** ([material.cpp](https://github.com/godotengine/godot/blob/4.8-stable/scene/resources/material.cpp)):

```glsl
uniform float z_clip_scale : hint_range(0.01, 1.0, 0.01) = 0.6;
uniform float fov_override : hint_range(1.0, 179.0, 0.1) = 55.0;

void vertex() {
	Z_CLIP_SCALE = z_clip_scale;
	if (!IN_SHADOW_PASS) {
		float flip_y = sign(PROJECTION_MATRIX[1][1]);
		float aspect = PROJECTION_MATRIX[1][1] / PROJECTION_MATRIX[0][0];
		float f = flip_y / tan(fov_override * PI / 360.0);
		PROJECTION_MATRIX[0][0] = f / aspect;
		PROJECTION_MATRIX[1][1] = f;
	}
}
```

The uniform defaults above are placeholders. This approach adds no render pass. The older method, a second camera in a `SubViewport` composited over the main view, renders the tool in a second pass and is worth avoiding on an integrated GPU that also has to render mirrors.

One consequence to design for: the override applies to whichever camera draws the mesh, so a mirror's camera would draw the held tool with the wrong projection. Put the view-model meshes on their own visual layer, leave that layer out of the mirror cameras' `cull_mask`, and give mirrors a normal world-space model of the body and tool on a layer the main camera does not draw. This is reasoning from how the feature works, not a test **[UNVERIFIED]**.

## 10. Localization, fonts, theme and UI scale

### 10.1 Translations

- CSV: a file `ui.csv` with the header `keys,en,ko` imports into `ui.en.translation` and `ui.ko.translation` beside it, plus `ui.csv.import` **[LOCAL]**. Since 4.6 a CSV can carry `?context` and `?plural` columns **[SOURCE]**.
- PO: a `.po` file listed in `internationalization/locale/translations` loads directly, and `msgctxt` works through `tr(key, context)` **[LOCAL]**.
- `internationalization/locale/fallback="ko"`: an unsupported locale (`ja` in the test) fell back to Korean **[LOCAL]**.
- Placeholders: `tr("HUD_TRANSFER").format({"amount": text})` with named fields, so translators can reorder them **[LOCAL]**, and the documentation recommends the same **[SOURCE]**.
- `godot --language en` starts in a given locale **[SOURCE]**. 4.8 has pseudolocalization settings under `internationalization/pseudolocalization/` **[LOCAL]**; they stress layout but say nothing about Hangul coverage.

Split by who edits: `loc/ui.csv` for interface strings (short, tabular), `loc/story.<locale>.po` for narrative text (long, with context and translator comments). Keys are uppercase identifiers (`UI_START`, `BROADCAST_0001`); Korean is the source language. `Control` nodes translate their text automatically when it matches a key **[SOURCE]**, so scenes store keys, not Korean sentences.

The `.translation` files are generated and ignored by Git, so a fresh clone has none until `--import` runs.

### 10.2 Korean fonts

- The built-in fallback font is Open Sans SemiBold and has no Hangul: `ThemeDB.fallback_font.has_char("한")` is false **[LOCAL]**.
- A `Label` with Korean text still rendered, because the engine borrows a system font, here Malgun Gothic **[LOCAL]** (screenshot). That depends on what the player's machine has installed, and it makes screenshots differ between machines. Ship the fonts.
- From the documentation: system-font fallback is automatic on desktop platforms; `Font.fallbacks` chains fonts for missing glyphs; `FontVariation` selects variable-font axes, spacing and OpenType features; `SystemFont` picks installed fonts by name **[SOURCE]** ([Using fonts](https://docs.godotengine.org/en/stable/tutorials/ui/gui_using_fonts.html)). Resource remaps do not work for fonts; use fallbacks.

Setup for the five families in the design document (Pretendard, MaruBuri, IBM Plex Mono, Barlow Condensed, Nanum Pen Script):

1. Put the font files and their licence texts in `game/ui/fonts/<family>/`.
2. For each Latin-only family (IBM Plex Mono, Barlow Condensed), open Advanced Import Settings and add Pretendard under Fallbacks, so a stray Korean character still renders in a consistent face.
3. Turn off `allow_system_fallback` in the import settings of the shipped fonts, so a missing glyph shows up in testing instead of silently borrowing a system font. The option exists **[SOURCE]**; its exact effect was not tested **[UNVERIFIED]**.
4. Create one `FontVariation` resource per role (body, official, gauge, display digits, handwriting) and reference those from the theme, never the raw font files. Weight changes then happen in one place.
5. Keep multichannel signed distance field rendering off for interface text. It keeps large text sharp but has no hinting at small sizes, and fonts with self-intersecting outlines render incorrectly **[SOURCE]**. Whether these five families are affected is **[UNVERIFIED]**. Try it later for in-world signage.
6. `gui/fonts/dynamic_fonts/use_oversampling` is on by default **[LOCAL]**, so text is rasterized at the scaled size instead of being stretched.

### 10.3 Theme

One `Theme` resource at `res://ui/theme/bureau_theme.tres`, set in `gui/theme/custom`. It defines the default font and size, the type scale from the design document (13, 15, 18, 22, 28, 40, 64 at 1080p) as named type variations (`LabelCaption`, `LabelBody`, `LabelGauge`, `HeaderStamp`), and the palette as theme colors. Scenes pick a variation with `theme_type_variation` and do not override fonts or colors per node. A second theme can replace it wholesale for a high-contrast option. The methods involved (`Theme.set_type_variation`, `set_default_font`, `set_default_font_size`, `Control.set_theme_type_variation`) exist in 4.8 **[LOCAL]**.

4.8 adds sound items to themes, so a button press can play a stream defined by the theme, and an auto-fit font size for `Label` **[SOURCE]** ([4.8 release page](https://godotengine.org/releases/4.8/)). Both suit the stamp and gauge widgets; neither was tested.

### 10.4 Scaling from 1080p to 4K

Documentation recommendation for a desktop game that is not pixel art **[SOURCE]** ([Multiple resolutions](https://docs.godotengine.org/en/stable/tutorials/rendering/multiple_resolutions.html)): base size 1920 by 1080, `display/window/stretch/mode="canvas_items"`, `display/window/stretch/aspect="expand"`, anchors and containers for layout, hiDPI left enabled, exclusive fullscreen instead of plain fullscreen.

- With `canvas_items`, 2D is drawn at the window's real resolution and scaled from the base size, so 4K gives a factor of 2 with sharp text. 3D is unaffected by the stretch mode.
- With `expand`, a wider window shows more instead of black bars. Anchor HUD parts to corners and edges and test at 16:10 and 21:9.
- A player-facing interface scale is `get_tree().root.content_scale_factor` **[SOURCE]**. The design calls for subtitles up to 1.5 times.
- A separate 3D render scale (`rendering/scaling_3d/scale`, `Viewport.scaling_3d_scale`) lets the integrated GPU render 3D below native while the interface stays sharp. The setting and method exist **[LOCAL]**; choosing the mode belongs to the rendering research.
- `display/window/dpi/allow_hidpi` is `true` by default **[LOCAL]**.

## 11. Screenshots from the command line and headless runs

### 11.1 Capturing

Requirements **[LOCAL]**: a real display and GPU (no `--headless`), the Vulkan driver on this machine, and a fixed time step for repeatability.

```bash
"$GODOT" --path game --rendering-driver vulkan --resolution 1920x1080 --fixed-fps 60 --disable-vsync \
  res://tools/capture/capture.tscn -- \
  --scene=res://tests/visual/scenes/lit_box.tscn \
  --out="C:/Users/최재원/Desktop/department-of-time/build/captures/lit_box.png" --frames=30
```

- Arguments after `--` reach the script through `OS.get_cmdline_user_args()` **[LOCAL]**.
- The capture script waits a fixed number of process frames, awaits `RenderingServer.frame_post_draw`, then calls `get_viewport().get_texture().get_image().save_png()`.
- `--fixed-fps 60` advances time by exactly 1/60 s per frame regardless of real time. Three captures of a scene with a rotating box under a shadowed spot light were byte-identical (same SHA-256) **[LOCAL]**. Identical output across driver versions or machines is not expected.
- A capture took 2 to 3 seconds of wall time including startup **[LOCAL]**.
- Exit codes of the harness: 0 saved, 2 bad arguments, 3 no renderer or readback failed, 4 scene failed to load. Under `--headless` it returned 3 at once instead of hanging **[LOCAL]**.

`--write-movie <path>.png --fixed-fps 30 --quit-after 20` wrote twenty numbered PNG frames and a WAV file and printed render and encode times **[LOCAL]**. Use it to review motion, such as a transfer effect over twenty frames; use the harness for single stills. `--quit-after N` alone ends a run after N iterations **[LOCAL]**.

### 11.2 Comparing

`tools/visual/compare.py` (section 17.9; needs Pillow and NumPy, both already on this machine) compares each PNG in a captures folder with the file of the same name in a baselines folder. It reports the share of pixels whose largest channel difference exceeds a tolerance, writes a heat-map image for mismatches, and exits 1 on a mismatch or a missing baseline. `--approve <name>` copies a capture into the baselines and is the only way a baseline changes. That matches the rule in the earlier repository's graphics guidelines: a new build does not replace a baseline automatically. The script was run through the missing, approved and re-captured cases **[LOCAL]**.

Baselines live in `tests_visual/baselines/` at the repository root, tracked with LFS, outside `game/` (finding 10). Captures go to `build/captures/`, which Git ignores.

For each visual test scene, fix everything that can vary: camera transform, random seeds, animation time (advance by frame count, not wall time), and fonts (shipped, with system fallback off). The guidelines ask for the closest viewpoint and the normal play viewpoint of each new scene; give each visual test scene two named cameras and capture both.

### 11.3 Logic without a window

```bash
timeout 300 "$GODOT" --headless --fixed-fps 60 --path game res://tests/smoke/skeleton_smoke.tscn
```

The reference smoke test (two streamed rooms, landing, walking, turning, a save round trip; eighteen checks) ran in under one second with exit code 0 **[LOCAL]**. With `--headless --fixed-fps 60` the loop does not wait for real time, so sixty ticks are simulated as fast as the CPU allows. Rules for such scenes:

- Count ticks with `await get_tree().physics_frame`; never wait on wall-clock timers.
- Drive input with `Input.action_press()` and `Input.action_release()`.
- End with `get_tree().quit(code)`, and make the code depend on both assertion failures and `Log.engine_error_count()`.
- Wrap the command in a timeout (finding 5).
- `--log-file <path>` writes the run's output to a chosen file **[LOCAL]**.

## 12. Debugging, profiling and logging

### 12.1 Logging

Engine facts:

- File logging is on by default on desktop (`debug/file_logging/enable_file_logging.pc=true`), writes `user://logs/godot.log`, and keeps 5 rotated files **[LOCAL]** (settings dump).
- Since 4.5 a script can subclass `Logger` and register it with `OS.add_logger()`. `_log_error()` receives engine errors, `push_error()` and `push_warning()`, with script backtraces; `_log_message()` receives `print()` output. Both can be called from any thread, and neither may print **[SOURCE]** ([Logging](https://docs.godotengine.org/en/stable/tutorials/scripting/logging.html)).
- GDScript backtraces are recorded in the editor and in debug builds; release builds need `debug/settings/gdscript/always_track_call_stacks=true` **[SOURCE]**.
- `--log-file`, `--verbose`, `--quiet` and `--print-fps` are command-line switches **[LOCAL]** (`--help`).

Approach: one `Log` autoload with four levels and a channel tag, as in `Log.info(&"stage", "...")`. It prints through `print()` and `printerr()`, so messages reach the console, the editor Output panel and the rotating file without extra code. A private `Logger` subclass counts engine errors and warnings under a mutex, and tools and tests read the counts to decide exit codes. In a test, one `push_error`, one null access in a called function and one `push_warning` gave counts of 2 errors and 1 warning, and a `Log.warn()` line did not change them **[LOCAL]**. Channels are `StringName` values: `boot`, `stage`, `exchange`, `save`, `input`, `ui`, `audio`. Per-channel minimum levels can come later from `override.cfg`.

Never log inside the `Logger` callbacks, and remove the logger on shutdown; the reference does it in `NOTIFICATION_PREDELETE`.

### 12.2 Debugging and profiling aids in 4.8

| Aid | Use | Evidence |
| --- | --- | --- |
| Editor debugger: breakpoints, stack, Step Out (4.6), clickable error locations | Day-to-day script debugging | **[SOURCE]** 4.6 release page |
| Remote scene tree | Inspect and edit the running scene | **[SOURCE]** debugging tools page |
| Profiler, Visual Profiler and Monitors tabs | Script time, CPU and GPU time per render stage, counters | **[UNVERIFIED]** in this pass |
| `Performance.add_custom_monitor()` | Game counters in the Monitors tab: registered objects, active transfers, loaded rooms | **[LOCAL]** method exists |
| `RenderingServer.viewport_set_measure_render_time()` with `viewport_get_measured_render_time_gpu()` | In-game frame-time overlay | **[LOCAL]** methods exist |
| `--print-fps`, `--gpu-profile`, `--benchmark`, `--benchmark-file` | Numbers from a command-line run | **[LOCAL]** in `--help` |
| `--debug-collisions`, `--debug-paths` | Show collision shapes in a command-line run | **[LOCAL]** in `--help` |
| `--gpu-validation`, `--generate-spirv-debug-info` | Graphics API validation; shader source in RenderDoc | **[LOCAL]** in `--help` |
| ObjectDB snapshots (4.6) | Find objects left alive after a room unloads | **[SOURCE]** 4.6 release page |
| Tracing profilers (Tracy, Perfetto) for GDScript (4.6) | Deep timing | **[SOURCE]** 4.6 release page; whether official binaries include it is **[UNVERIFIED]** |
| `--remote-debug`, `--debug-server`, `--dap-port`, `--lsp-port` | Attach an external editor or debugger | **[LOCAL]** in `--help` |

`DebugTools`, the last autoload, holds the in-game side: a frame-time overlay, custom monitors, a data reload key (section 7.6), a free camera, and stage jump commands. It checks `OS.is_debug_build()` and frees itself in release builds. Running the editor binary reports the feature tags `editor` and `debug` as true and `template` and `release` as false **[LOCAL]**.

## 13. Recommended repository layout

```
department-of-time/
├── .github/
│   └── workflows/
│       ├── ci.yml                    lint, import, compile check, data check, tests
│       └── release.yml               Windows export on a version tag
├── .gitattributes                    exists; additions in section 6.4
├── .gitignore                        exists; additions in section 6.4
├── .editorconfig                     charset utf-8, tabs for .gd, LF
├── gdformatrc                        section 4.1
├── gdlintrc                          section 4.1
├── README.md
├── docs/
│   ├── story/  design/               exist
│   └── tech/
│       ├── research/                 this file and its siblings
│       └── adr/                      one short record per engineering decision
├── tools/                            everything that is not Godot content
│   ├── requirements-dev.txt          gdtoolkit==4.8.0, pillow, numpy (pinned)
│   ├── setup.ps1                     fetch the pinned Godot and templates into .tools/
│   ├── dev.ps1                       import, check, test, capture, export as subcommands
│   └── visual/
│       └── compare.py                section 17.9
├── art_src/                          source art (.blend, layered images), LFS, never imported
├── tests_visual/
│   └── baselines/                    approved PNGs, LFS, outside game/ on purpose
├── build/                            ignored: exports, captures, reports
├── .tools/                           ignored: Godot binary, export templates, Python venv
└── game/                             the Godot project (res://)
    ├── project.godot
    ├── export_presets.cfg
    ├── default_bus_layout.tres
    ├── addons/
    │   └── gdUnit4/                  vendored and committed; third-party code only
    ├── app/                          composition root
    │   ├── app.tscn                  main scene: World mount, UI layers, state machine
    │   ├── app.gd
    │   └── states/                   boot, title, playing, paused, loading
    ├── core/                         services; no game rules; most are autoloads
    │   ├── log/  settings/  events/  save/  stage/  debug/
    │   └── data/                     Resource classes: object_archetype.gd, stage_def.gd
    ├── sim/                          game rules as plain classes, no nodes
    │   ├── time_exchange/            ledger, transfer, conservation checks
    │   ├── units/                    time units and formatting
    │   └── classification/           the seven object classes
    ├── entities/                     one folder per thing, scene and assets together
    │   ├── player/                   player.tscn, player_controller.gd
    │   ├── t01_tool/                 view model, aim, coupling beam
    │   ├── components/               time_vessel.gd, chroma_driver.gd, registrant.gd
    │   └── objects/
    │       └── rusty_door/           rusty_door.tscn, .gd, .glb, textures
    ├── stages/
    │   └── edu_01/
    │       ├── edu_01.tscn           stage root: ledger, lighting, mounts
    │       ├── rooms/                room_a.tscn, room_b.tscn
    │       └── bake/                 lightmaps (.lmbake, .exr), LFS
    ├── data/                         designer-authored .tres, walked by validate_data.gd
    │   ├── archetypes/
    │   └── stages/
    ├── rendering/                    shared shaders, materials, environments
    │   ├── shaders/                  chroma.gdshader, view_model.gdshaderinc
    │   ├── materials/
    │   └── mirrors/
    ├── ui/
    │   ├── theme/                    bureau_theme.tres
    │   ├── fonts/                    one folder per family, with licences
    │   ├── hud/  menus/  widgets/
    ├── audio/                        buses, music, shared sounds
    ├── loc/                          ui.csv, story.ko.po, story.en.po
    ├── tools/                        res://tools: scripts that need the engine
    │   ├── ci/                       check_scripts.gd, validate_data.gd, assign_uids.gd
    │   └── capture/                  capture.tscn, capture.gd
    └── tests/
        ├── unit/                     gdUnit4 suites for sim/ and core/
        ├── integration/              gdUnit4 scene-runner suites
        ├── smoke/                    plain test scenes (section 17.6)
        └── visual/
            └── scenes/               fixed-camera scenes for capture
```

Notes on the tree:

- Two `tools` folders on purpose. `tools/` at the root holds what runs without Godot (Python, PowerShell). `game/tools/` holds scripts that must be inside `res://` to run. The export preset excludes `tools/*` and `tests/*`.
- `sim/` has no `Node` subclasses. That boundary is what keeps the rules testable in milliseconds and independent of the scene tree.
- Dependency direction: `app` uses `core`, `stages`, `ui`. `stages` and `entities` use `core`, `sim`, `rendering`. `sim` uses nothing but itself. `core` never imports from `entities`, `stages` or `ui`.
- The repository's `.gitignore` already mentions `tools/setup`; `.tools/` is where the binary used in this research sits.

## 14. Autoloads

In load order. Each is a script (`*res://...gd`), not a scene, unless it needs child nodes.

| # | Name | Path | Owns | Must not |
| --- | --- | --- | --- | --- |
| 1 | `Log` | `res://core/log/log.gd` | Leveled, channel-tagged output; engine error and warning counts through a `Logger` | Depend on any other autoload |
| 2 | `Settings` | `res://core/settings/settings.gd` | Player settings in `user://settings.cfg` (`ConfigFile`): video, audio, input bindings, locale, interface scale, 3D render scale. Applies them to the engine and emits `changed(section, key)` | Hold gameplay state |
| 3 | `Events` | `res://core/events/events.gd` | Cross-system signals: transfer started and finished, checkpoint reached, stage completed | Hold state or logic |
| 4 | `Database` | `res://core/data/database.gd` | Loads and validates archetypes and stage definitions at boot; lookups by `StringName` id; debug reload | Be written to at run time |
| 5 | `SaveGame` | `res://core/save/save_game.gd` | Slot files as versioned JSON; atomic write; shape checks on read | Know what the fields mean |
| 6 | `Stages` | `res://core/stage/stage_director.gd` | Threaded room loading, mounting, unloading; emits `room_loaded`, `room_unloaded`, `room_load_failed` | Own the ledger or any rule |
| 7 | `DebugTools` | `res://core/debug/debug_tools.gd` | Overlay, custom monitors, data reload, free camera, stage jump; removes itself when `OS.is_debug_build()` is false | Be called by gameplay code |

Not autoloads, by design:

- **The ledger** (`TimeLedger` in `sim/time_exchange/`), owned by each stage root. It is the only writer of object ages.
- **The application state machine**, part of `app/app.tscn`, the main scene. It owns `Input.mouse_mode`, pausing and the title-to-game transition.
- **Audio**. Start with bus layout and per-scene players; add an `Audio` autoload only when music has to persist across stages.
- **Constants and helpers**: `class_name` scripts with `static func`, for example `TimeUnits.format_seconds()`.

`Log`, `Events`, `SaveGame` and `Stages` exist as reference code in section 17 and ran together in the smoke test **[LOCAL]**. `Settings`, `Database` and `DebugTools` are specified here and not written.

## 15. `project.godot` baseline

Every setting name below was read from the 4.8 binary **[LOCAL]**. The `[debug]` block is the one the reference code compiles under.

```ini
config_version=5

[application]

config/name="시간 관리국"
config/version="0.1.0"
run/main_scene="res://app/app.tscn"
config/features=PackedStringArray("4.8", "Forward Plus")
config/use_custom_user_dir=true
config/custom_user_dir_name="DepartmentOfTime"

[autoload]

Log="*res://core/log/log.gd"
Settings="*res://core/settings/settings.gd"
Events="*res://core/events/events.gd"
Database="*res://core/data/database.gd"
SaveGame="*res://core/save/save_game.gd"
Stages="*res://core/stage/stage_director.gd"
DebugTools="*res://core/debug/debug_tools.gd"

[debug]

gdscript/warnings/untyped_declaration=2
gdscript/warnings/unsafe_property_access=2
gdscript/warnings/unsafe_method_access=2
gdscript/warnings/unsafe_cast=2
gdscript/warnings/unsafe_call_argument=2
gdscript/warnings/missing_await=2
gdscript/warnings/unused_variable=2
gdscript/warnings/unused_local_constant=2
gdscript/warnings/unused_private_class_variable=2
gdscript/warnings/unused_parameter=2
gdscript/warnings/unused_signal=2
gdscript/warnings/shadowed_variable=2
gdscript/warnings/shadowed_variable_base_class=2
gdscript/warnings/shadowed_global_identifier=2
gdscript/warnings/unreachable_code=2
gdscript/warnings/unreachable_pattern=2
gdscript/warnings/standalone_expression=2
gdscript/warnings/standalone_ternary=2
gdscript/warnings/incompatible_ternary=2
gdscript/warnings/static_called_on_instance=2
gdscript/warnings/redundant_await=2
gdscript/warnings/assert_always_true=2
gdscript/warnings/assert_always_false=2
gdscript/warnings/integer_division=2
gdscript/warnings/narrowing_conversion=2
gdscript/warnings/int_as_enum_without_cast=2
gdscript/warnings/int_as_enum_without_match=2
gdscript/warnings/enum_variable_without_default=2
gdscript/warnings/confusable_identifier=2
gdscript/warnings/confusable_local_declaration=2
gdscript/warnings/confusable_local_usage=2
gdscript/warnings/confusable_capture_reassignment=2
gdscript/warnings/confusable_temporary_modification=2
gdscript/warnings/unassigned_variable=2
gdscript/warnings/unassigned_variable_op_assign=2
gdscript/warnings/property_used_as_function=2
gdscript/warnings/constant_used_as_function=2
gdscript/warnings/function_used_as_property=2
gdscript/warnings/empty_file=2
gdscript/warnings/deprecated_keyword=2
gdscript/warnings/onready_with_cast=2
gdscript/warnings/redundant_static_unload=2
gdscript/warnings/missing_tool=2
gdscript/warnings/unsafe_void_return=2

[display]

window/size/viewport_width=1920
window/size/viewport_height=1080
window/stretch/mode="canvas_items"
window/stretch/aspect="expand"

[gui]

common/auto_focus_strategy=1
theme/custom="res://ui/theme/bureau_theme.tres"

[input_devices]

joypads/ignore_joypad_on_unfocused_application=true

[internationalization]

locale/translations=PackedStringArray("res://loc/ui.ko.translation", "res://loc/ui.en.translation", "res://loc/story.ko.po", "res://loc/story.en.po")
locale/fallback="ko"

[physics]

3d/physics_engine="Jolt Physics"
common/physics_ticks_per_second=60
common/physics_interpolation=true

[rendering]

rendering_device/driver.windows="vulkan"
lights_and_shadows/multi_bounce_occlusion/enabled=true
```

The seven settings that the editor would have written for a new project, and that a hand-written file must carry itself **[SOURCE]** (`EditorNode::get_initial_settings()` at `4.8-stable`):

| Setting | New-project value | In the baseline |
| --- | --- | --- |
| `display/window/stretch/mode` | `"canvas_items"` | Same |
| `display/window/stretch/aspect` | `"expand"` | Same |
| `gui/common/auto_focus_strategy` | Balloon (1) | Same |
| `input_devices/joypads/ignore_joypad_on_unfocused_application` | `true` | Same |
| `physics/3d/physics_engine` | `"Jolt Physics"` | Same |
| `rendering/rendering_device/driver.windows` | `"d3d12"` | `"vulkan"`, because of finding 1 |
| `rendering/lights_and_shadows/multi_bounce_occlusion/enabled` | `true` | Same; whether to keep it is a rendering decision |

Corrected by verifier: `gdscript/warnings/confusable_temporary_modification=2` was missing from the `[debug]` block above and has been added, so that every warning that defaults to Warn in 4.8-stable is raised (see section 5).

Four warnings that default to Error already (`get_node_default_without_onready`, `inference_on_variant`, `native_method_override`, `onready_with_export`) are left at their defaults. `inferred_declaration` and `return_value_discarded` stay at 0. Input actions are added through the editor's Input Map, which writes the `[input]` section in a verbose serialized form; an action written by hand in that form did load **[LOCAL]**.

The `[gui]` theme line and the `[internationalization]` list refer to files that do not exist yet; add each line when its file does, or the engine logs a load error at start.

## 16. Command reference

Bash syntax, which works in Git Bash on the development machine and on CI runners. In PowerShell, call the binary with `& $GODOT ...` and read `$LASTEXITCODE`.

```bash
ROOT="C:/Users/최재원/Desktop/department-of-time"
GODOT="$ROOT/.tools/godot/Godot_v4.8-stable_win64_console.exe"
cd "$ROOT"
```

| Task | Command | Exit code | Evidence |
| --- | --- | --- | --- |
| Import after clone or asset change | `timeout 600 "$GODOT" --headless --path game --import` | 0 even if scripts fail | **[LOCAL]** |
| Compile every script, warnings as errors | `timeout 300 "$GODOT" --headless --path game -s res://tools/ci/check_scripts.gd` | 0 or 1 | **[LOCAL]** |
| Check one script | `"$GODOT" --headless --path game --check-only -s res://entities/player/player_controller.gd` | 0 or 1 | **[LOCAL]**; a script that names an autoload fails this check, use the batch tool |
| Validate data | `timeout 300 "$GODOT" --headless --path game -s res://tools/ci/validate_data.gd` | 0 or 1 | **[LOCAL]** |
| Smoke test | `timeout 300 "$GODOT" --headless --fixed-fps 60 --path game res://tests/smoke/skeleton_smoke.tscn` | 0 pass, 1 assertion, 2 engine errors | **[LOCAL]** |
| Unit and integration tests, headless | `timeout 900 "$GODOT" --headless --path game -s -d --remote-debug tcp://127.0.0.1:0 res://addons/gdUnit4/bin/GdUnitCmdTool.gd --ignoreHeadlessMode -c -a res://tests/unit -a res://tests/integration` | 0, 100, 101, 103, 104, 105 | **[SOURCE]**, not run |
| Tests with a window | `cd game && GODOT_BIN="$GODOT" ./addons/gdUnit4/runtest.sh -a res://tests -c` | same | **[SOURCE]**, not run |
| Format check | `gdformat --check game` | non-zero if a file would change | **[SOURCE]**, not run |
| Format | `gdformat game` | | **[SOURCE]**, not run |
| Lint | `gdlint game` | 0 or 1 | **[SOURCE]**, not run |
| Run the game | `"$GODOT" --path game` | | **[LOCAL]** |
| Run one scene with arguments | `"$GODOT" --path game res://stages/edu_01/edu_01.tscn -- --checkpoint=2` | | **[LOCAL]** for the mechanism |
| Run in English | `"$GODOT" --path game --language en` | | **[SOURCE]** |
| Open the editor | `"$GODOT" -e --path game` | | **[LOCAL]** flag in `--help` |
| Screenshot | `timeout 120 "$GODOT" --path game --rendering-driver vulkan --resolution 1920x1080 --fixed-fps 60 --disable-vsync res://tools/capture/capture.tscn -- --scene=res://tests/visual/scenes/lit_box.tscn --out="$ROOT/build/captures/lit_box.png" --frames=30` | 0, 2, 3, 4 | **[LOCAL]** |
| Compare with baselines | `python tools/visual/compare.py --current build/captures --baseline tests_visual/baselines --diff build/visual_diff` | 0 or 1 | **[LOCAL]** |
| Approve a baseline | `python tools/visual/compare.py --current build/captures --baseline tests_visual/baselines --approve lit_box.png` | 0 | **[LOCAL]** |
| Frame sequence | `timeout 300 "$GODOT" --path game --rendering-driver vulkan --resolution 1920x1080 --write-movie "$ROOT/build/movie/f.png" --fixed-fps 30 --quit-after 60 res://tests/visual/scenes/transfer.tscn` | 0 | **[LOCAL]** for the flags |
| Data-only pack | `mkdir -p build/windows && timeout 600 "$GODOT" --headless --path game --export-pack "Windows Desktop" ../build/windows/game.pck` | 0 or 1 | **[LOCAL]** with an absolute output path |
| Windows release build | `mkdir -p build/windows && timeout 1800 "$GODOT" --headless --path game --export-release "Windows Desktop" ../build/windows/DepartmentOfTime.exe` | 0 or 1 | **[LOCAL]** that it exits 1 without templates; success path not run |
| Debug build | same with `--export-debug` | | **[SOURCE]** |

Files that a running game writes are given as absolute Windows-style paths (`"$ROOT/..."`), which is what was tested; relative output paths were not. Export output paths are relative to `game/`.

## 17. Reference code, compiled and run on 4.8

Every GDScript file below compiled under the warning block in section 15 (`check_scripts.gd` reported 0 failures) and was exercised as described in its heading **[LOCAL]**. The files live in the scratch project `ref/`; none of them is in the repository yet. They are a starting skeleton. They have not been through `gdformat`, so expect whitespace changes when the formatter is adopted.

Three things the code depends on that are easy to miss:

- `Log` is the first autoload, and the other autoloads name it directly.
- Tool scripts run with `-s` do their work in `_initialize()`, not `_init()`, and do not name autoloads (finding 6).
- Test scenes end with `get_tree().quit(code)` and are run under a timeout.

### 17.1 `res://core/log/log.gd` (autoload `Log`)

Counts verified: one `push_error`, one null access and one `push_warning` gave 2 errors and 1 warning.

```gdscript
extends Node
## Autoload `Log`: leveled, channel-tagged logging plus an engine-error counter.
##
## Everything goes through print()/printerr() so it lands in stdout and in the
## engine's rotating log file (`debug/file_logging/*`). A [Logger] sink counts
## engine errors and warnings so tools and tests can turn them into exit codes.

enum Level { DEBUG, INFO, WARN, ERROR }

const _LEVEL_TAGS: PackedStringArray = ["DEBUG", "INFO", "WARN", "ERROR"]

var min_level: Level = Level.DEBUG
var _sink: _ErrorSink = _ErrorSink.new()


class _ErrorSink:
	extends Logger

	var _mutex: Mutex = Mutex.new()
	var _error_count: int = 0
	var _warning_count: int = 0

	# Called from any thread. Must not call print()/push_error() (recursion).
	func _log_error(
			_function: String,
			_file: String,
			_line: int,
			_code: String,
			_rationale: String,
			_editor_notify: bool,
			error_type: int,
			_script_backtraces: Array[ScriptBacktrace]
	) -> void:
		_mutex.lock()
		if error_type == Logger.ERROR_TYPE_WARNING:
			_warning_count += 1
		else:
			_error_count += 1
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func counts() -> Vector2i:
		_mutex.lock()
		var result: Vector2i = Vector2i(_error_count, _warning_count)
		_mutex.unlock()
		return result


func _init() -> void:
	OS.add_logger(_sink)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		OS.remove_logger(_sink)


func debug(channel: StringName, message: String) -> void:
	_write(Level.DEBUG, channel, message)


func info(channel: StringName, message: String) -> void:
	_write(Level.INFO, channel, message)


func warn(channel: StringName, message: String) -> void:
	_write(Level.WARN, channel, message)


func error(channel: StringName, message: String) -> void:
	_write(Level.ERROR, channel, message)


## Number of engine/script errors seen since startup (push_error, SCRIPT ERROR, ERR_FAIL_*).
func engine_error_count() -> int:
	return _sink.counts().x


func engine_warning_count() -> int:
	return _sink.counts().y


func _write(level: Level, channel: StringName, message: String) -> void:
	if level < min_level:
		return
	var line: String = "%8.3f %-5s [%s] %s" % [
		Time.get_ticks_msec() / 1000.0, _LEVEL_TAGS[level], channel, message,
	]
	if level >= Level.WARN:
		printerr(line)
	else:
		print(line)
```

### 17.2 `res://core/events/events.gd` (autoload `Events`)

Shows the `@warning_ignore_start` fence that a signal bus needs when `unused_signal` is an error.

```gdscript
extends Node
## Autoload `Events`: cross-system signal bus. Signals only; no state, no logic.
## Emitters and listeners are in other files, so the unused-signal check is off here.

@warning_ignore_start("unused_signal")
signal transfer_started(source_id: StringName, sink_id: StringName)
signal transfer_finished(source_id: StringName, sink_id: StringName, seconds_moved: float)
signal checkpoint_reached(stage_id: StringName, checkpoint_id: StringName)
@warning_ignore_restore("unused_signal")
```

### 17.3 `res://core/stage/stage_director.gd` (autoload `Stages`)

Verified by the smoke test: two rooms requested, both mounted, one unloaded.

```gdscript
extends Node
## Autoload `Stages`: additive room streaming with threaded loading.
##
## Rooms are PackedScenes mounted under one Node3D. Loading happens on the engine's
## loader thread; instancing and add_child() happen on the main thread, one room per frame.

signal room_loaded(room_id: StringName, room: Node3D)
signal room_load_failed(room_id: StringName, scene_path: String)
signal room_unloaded(room_id: StringName)

var _mount: Node3D
var _pending: Dictionary[StringName, String] = {}
var _rooms: Dictionary[StringName, Node3D] = {}


func _ready() -> void:
	set_process(false)


## Sets the node that loaded rooms are parented to. Call once from the stage root.
func set_mount(mount: Node3D) -> void:
	_mount = mount


func is_room_loaded(room_id: StringName) -> bool:
	return _rooms.has(room_id)


func request_room(room_id: StringName, scene_path: String) -> Error:
	if _rooms.has(room_id) or _pending.has(room_id):
		return OK
	var err: Error = ResourceLoader.load_threaded_request(scene_path, "PackedScene")
	if err != OK:
		Log.error(&"stage", "cannot request %s (%s): %s" % [room_id, scene_path, error_string(err)])
		return err
	_pending[room_id] = scene_path
	set_process(true)
	return OK


func unload_room(room_id: StringName) -> void:
	if not _rooms.has(room_id):
		return
	var room: Node3D = _rooms[room_id]
	_rooms.erase(room_id)
	room.queue_free()
	room_unloaded.emit(room_id)


func _process(_delta: float) -> void:
	for room_id: StringName in _pending.keys():
		var scene_path: String = _pending[room_id]
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(scene_path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_pending.erase(room_id)
		if status != ResourceLoader.THREAD_LOAD_LOADED:
			Log.error(&"stage", "load failed for %s (%s)" % [room_id, scene_path])
			room_load_failed.emit(room_id, scene_path)
			continue
		var packed: PackedScene = ResourceLoader.load_threaded_get(scene_path) as PackedScene
		var room: Node3D = packed.instantiate() as Node3D
		if room == null or _mount == null:
			Log.error(&"stage", "%s: root is not Node3D or no mount set" % room_id)
			room_load_failed.emit(room_id, scene_path)
			continue
		_mount.add_child(room)
		room.reset_physics_interpolation()
		_rooms[room_id] = room
		room_loaded.emit(room_id, room)
		break  # At most one instantiate per frame keeps the hitch bounded.
	if _pending.is_empty():
		set_process(false)
```

### 17.4 `res://entities/player/player_controller.gd`

Verified by the smoke test on Jolt with physics interpolation on: landing, 3.467 m in sixty ticks, stop on release, turn, pitch clamp.

```gdscript
class_name PlayerController
extends CharacterBody3D
## First-person character controller.
##
## Scene layout (physics interpolation mode in brackets):
##   Player (CharacterBody3D) [inherit = On]   moves on the physics tick
##   ├── CollisionShape3D (CapsuleShape3D)
##   └── Head (Node3D) [Off]                   yaw, applied the moment the mouse moves
##       └── Camera3D [Inherit]                pitch
## Head inherits the body's interpolated position (Godot 4.5+) while its own
## rotation is never interpolated, so mouse look has no added latency.

@export_group("Movement")
@export_range(0.5, 10.0, 0.1, "suffix:m/s") var walk_speed: float = 3.6
@export_range(0.5, 12.0, 0.1, "suffix:m/s") var sprint_speed: float = 5.4
@export_range(1.0, 100.0, 0.5, "suffix:m/s²") var ground_acceleration: float = 40.0
@export_range(0.0, 40.0, 0.5, "suffix:m/s²") var air_acceleration: float = 6.0
@export_range(0.0, 10.0, 0.05, "suffix:m/s") var jump_velocity: float = 4.2

@export_group("Look")
## Degrees of rotation per mouse count. Uses screen_relative, so it does not change with resolution.
@export_range(0.01, 1.0, 0.005) var mouse_sensitivity: float = 0.12
@export_range(60.0, 89.0, 1.0, "degrees") var pitch_limit_degrees: float = 86.0

var _yaw: float = 0.0
var _pitch: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera3D


func _ready() -> void:
	_head.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	floor_snap_length = 0.2
	floor_constant_speed = true


func _unhandled_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion == null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	add_look(motion.screen_relative * mouse_sensitivity)


## Applies a look delta in degrees (x = yaw right, y = pitch down).
func add_look(delta_degrees: Vector2) -> void:
	var limit: float = deg_to_rad(pitch_limit_degrees)
	_yaw = wrapf(_yaw - deg_to_rad(delta_degrees.x), -PI, PI)
	_pitch = clampf(_pitch - deg_to_rad(delta_degrees.y), -limit, limit)
	_head.rotation.y = _yaw
	_camera.rotation.x = _pitch


func _physics_process(delta: float) -> void:
	var input_vector: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var wish_direction: Vector3 = Basis(Vector3.UP, _yaw) * Vector3(input_vector.x, 0.0, input_vector.y)
	var target_speed: float = sprint_speed if Input.is_action_pressed(&"sprint") else walk_speed
	var acceleration: float = ground_acceleration if is_on_floor() else air_acceleration
	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(wish_direction * target_speed, acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if is_on_floor():
		if Input.is_action_just_pressed(&"jump"):
			velocity.y = jump_velocity
	else:
		velocity.y -= _gravity * delta
	move_and_slide()
```

### 17.5 `res://core/save/save_game.gd` (autoload `SaveGame`)

Verified by the smoke test: write, read back, missing slot. Note the typed assignment from `Variant` in place of an `as` cast.

```gdscript
extends Node
## Autoload `SaveGame`: versioned JSON save files under user://.
##
## Saves are plain data. Never load a save with load()/ResourceLoader: a .tres/.res
## can embed a script that runs on load.

const FORMAT_VERSION: int = 1
const _SAVE_DIR: String = "user://saves"


func write_slot(slot: int, state: Dictionary) -> Error:
	var dir_err: Error = DirAccess.make_dir_recursive_absolute(_SAVE_DIR)
	if dir_err != OK:
		return dir_err
	var payload: Dictionary = {"format": FORMAT_VERSION, "state": state}
	var final_path: String = _slot_path(slot)
	var tmp_path: String = final_path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	# Write-then-rename so a crash mid-write cannot corrupt the previous save.
	return DirAccess.rename_absolute(tmp_path, final_path)


## Returns the saved state, or an empty Dictionary when the slot is missing or invalid.
func read_slot(slot: int) -> Dictionary:
	var path: String = _slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is not Dictionary:
		Log.warn(&"save", "slot %d: root is not an object" % slot)
		return {}
	var root: Dictionary = parsed
	var format: Variant = root.get("format")
	var state: Variant = root.get("state")
	# JSON numbers arrive as float, so the version is compared after rounding.
	if format is not float or state is not Dictionary:
		Log.warn(&"save", "slot %d: malformed header" % slot)
		return {}
	var format_number: float = format
	if roundi(format_number) != FORMAT_VERSION:
		Log.warn(&"save", "slot %d: unsupported format %d" % [slot, roundi(format_number)])
		return {}
	return state


func _slot_path(slot: int) -> String:
	return "%s/slot_%02d.json" % [_SAVE_DIR, slot]
```

### 17.6 `res://tests/smoke/skeleton_smoke.gd` (root script of `skeleton_smoke.tscn`)

The eighteen-check headless test. It is also the template for integration tests that do not use an addon. The scene file is a single `Node` with this script. For the probe it writes two throwaway room scenes before streaming them; the real test should stream committed rooms.

```gdscript
extends Node
## Headless end-to-end smoke test of the reference skeleton.
## Usage: godot --headless --fixed-fps 60 --path game res://tests/smoke/skeleton_smoke.tscn
## Exit code 0 = pass, 1 = assertion failures, 2 = engine errors were logged.
##
## This is a scene, not a `-s` script: a `-s` script is compiled before autoloads are
## registered, so it cannot name `Stages`, `SaveGame` or `Log`.

var _failures: PackedStringArray = []


func _ready() -> void:
	@warning_ignore("missing_await")  # Deliberate fire-and-forget; _run() ends with quit().
	_run()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures.append(label)
		printerr("  FAIL ", label)


func _run() -> void:
	for action: StringName in [&"move_left", &"move_right", &"move_forward", &"move_back", &"sprint", &"jump"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)

	var world: Node3D = Node3D.new()
	world.name = "World"
	add_child(world)

	var floor_body: StaticBody3D = StaticBody3D.new()
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	var floor_box: BoxShape3D = BoxShape3D.new()
	floor_box.size = Vector3(40.0, 1.0, 40.0)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	world.add_child(floor_body)

	# --- Rooms: saved once, then streamed in through the Stages autoload.
	for room_name: String in ["room_a", "room_b"]:
		var room_root: Node3D = Node3D.new()
		room_root.name = room_name.to_pascal_case()
		var mesh: MeshInstance3D = MeshInstance3D.new()
		mesh.name = "Wall"
		mesh.mesh = BoxMesh.new()
		room_root.add_child(mesh)
		mesh.owner = room_root
		var packed: PackedScene = PackedScene.new()
		packed.pack(room_root)
		room_root.free()
		_check(ResourceSaver.save(packed, "res://stages/edu_01/rooms/%s.tscn" % room_name) == OK, "saved %s" % room_name)
	Stages.set_mount(world)
	_check(Stages.request_room(&"room_a", "res://stages/edu_01/rooms/room_a.tscn") == OK, "request room_a")
	_check(Stages.request_room(&"room_b", "res://stages/edu_01/rooms/room_b.tscn") == OK, "request room_b")
	var frames_waited: int = 0
	while not (Stages.is_room_loaded(&"room_a") and Stages.is_room_loaded(&"room_b")) and frames_waited < 600:
		frames_waited += 1
		await get_tree().process_frame
	_check(Stages.is_room_loaded(&"room_a") and Stages.is_room_loaded(&"room_b"), "both rooms streamed in (%d frames)" % frames_waited)
	_check(world.has_node(^"RoomA/Wall") and world.has_node(^"RoomB/Wall"), "rooms mounted under World")
	Stages.unload_room(&"room_a")
	await get_tree().process_frame
	_check(not world.has_node(^"RoomA") and world.has_node(^"RoomB"), "room_a unloaded, room_b kept")

	# --- Player: land, walk forward one second, turn right, walk again.
	var player: PlayerController = PlayerController.new()
	player.name = "Player"
	var capsule_shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	capsule_shape.shape = capsule
	capsule_shape.position = Vector3(0.0, 0.9, 0.0)
	player.add_child(capsule_shape)
	var head: Node3D = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, 1.62, 0.0)
	var camera: Camera3D = Camera3D.new()
	camera.name = "Camera3D"
	head.add_child(camera)
	player.add_child(head)
	player.position = Vector3(0.0, 0.5, 0.0)
	world.add_child(player)
	for tick: int in 60:
		await get_tree().physics_frame
	_check(player.is_on_floor(), "player landed (y=%.3f)" % player.global_position.y)
	_check(head.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF, "head rig is not interpolated")
	_check(player.is_physics_interpolated_and_enabled(), "body is interpolated")

	var start: Vector3 = player.global_position
	Input.action_press(&"move_forward")
	for tick: int in 60:
		await get_tree().physics_frame
	Input.action_release(&"move_forward")
	var moved: Vector3 = player.global_position - start
	_check(moved.z < -3.2 and moved.z > -3.7 and absf(moved.x) < 0.01, "walked 1 s forward: dz=%.3f dx=%.3f" % [moved.z, moved.x])
	for tick: int in 30:
		await get_tree().physics_frame
	_check(player.velocity.length() < 0.01, "stops after release (v=%.4f)" % player.velocity.length())

	player.add_look(Vector2(90.0, 0.0))
	start = player.global_position
	Input.action_press(&"move_forward")
	for tick: int in 60:
		await get_tree().physics_frame
	Input.action_release(&"move_forward")
	moved = player.global_position - start
	_check(moved.x > 3.2 and absf(moved.z) < 0.01, "after 90 deg right turn, forward is +X: dx=%.3f dz=%.3f" % [moved.x, moved.z])
	player.add_look(Vector2(0.0, 500.0))
	_check(is_equal_approx(camera.rotation.x, -deg_to_rad(86.0)), "pitch clamps at -86 deg")

	# --- Save round trip.
	var state: Dictionary = {"stage": "edu_01", "hidden_seconds": 5400.5, "checkpoint": 3}
	_check(SaveGame.write_slot(99, state) == OK, "save written")
	var loaded: Dictionary = SaveGame.read_slot(99)
	var loaded_stage: String = loaded.get("stage", "")
	var loaded_hidden: float = loaded.get("hidden_seconds", 0.0)
	_check(loaded_stage == "edu_01" and is_equal_approx(loaded_hidden, 5400.5), "save read back")
	_check(typeof(loaded.get("checkpoint")) == TYPE_FLOAT, "JSON turned int 3 into float (cast on read)")
	_check(SaveGame.read_slot(98).is_empty(), "missing slot returns empty state")

	var engine_errors: int = Log.engine_error_count()
	print("failures=%d engine_errors=%d engine_warnings=%d" % [_failures.size(), engine_errors, Log.engine_warning_count()])
	if not _failures.is_empty():
		get_tree().quit(1)
	elif engine_errors > 0:
		get_tree().quit(2)
	else:
		get_tree().quit(0)
```

### 17.7 `res://tools/ci/check_scripts.gd`

Verified: 0 failures on the reference project, exit 1 with the offending path after adding an untyped variable.

```gdscript
extends SceneTree
## Compiles every GDScript in the project with the project's warning levels.
## Usage: godot --headless --path game -s res://tools/ci/check_scripts.gd
## Exit code 0 = all scripts compile, 1 = at least one failed.
##
## Runs in _initialize(), not _init(): autoload singletons are registered only after
## _init() returns, and scripts that mention them fail to compile before that.

const _SKIP_DIRS: PackedStringArray = ["res://addons", "res://.godot"]


func _initialize() -> void:
	var self_script: Script = get_script()
	var self_path: String = self_script.resource_path
	var failed: PackedStringArray = []
	var paths: PackedStringArray = _collect("res://")
	for path: String in paths:
		if path == self_path:
			continue  # Reloading the running script corrupts the VM state.
		var script: GDScript = ResourceLoader.load(path, "GDScript") as GDScript
		if script == null or not (script.can_instantiate() or script.is_abstract()):
			failed.append(path)
	for path: String in failed:
		printerr("COMPILE FAIL: ", path)
	print("check_scripts: %d checked, %d failed" % [paths.size(), failed.size()])
	quit(1 if not failed.is_empty() else 0)


func _collect(dir_path: String) -> PackedStringArray:
	var found: PackedStringArray = []
	if dir_path in _SKIP_DIRS:
		return found
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return found
	for file_name: String in dir.get_files():
		if file_name.ends_with(".gd"):
			found.append(dir_path.path_join(file_name))
	for sub_dir: String in dir.get_directories():
		found.append_array(_collect(dir_path.path_join(sub_dir)))
	return found
```

### 17.8 Data definitions and their validator

`res://core/data/object_archetype.gd`:

```gdscript
class_name ObjectArchetype
extends Resource
## Definition of one kind of registered (time-bearing) object. Authored as .tres in res://data/archetypes.

@export var id: StringName = &""
## Translation key for the display name.
@export var name_key: String = ""
## Vessel size: how much time the object can hold, in seconds.
@export_range(1.0, 1.0e10, 1.0, "exp", "suffix:s") var vessel_seconds: float = 3600.0
## Age at stage start as a fraction of the vessel (0 = brand new, 1 = spent).
@export_range(0.0, 1.0, 0.001) var initial_age_ratio: float = 0.5
## Scene instanced for this object.
@export var scene: PackedScene


## Returns human-readable problems; empty when the definition is valid.
func validate() -> PackedStringArray:
	var problems: PackedStringArray = []
	if id == &"":
		problems.append("id is empty")
	if name_key.is_empty():
		problems.append("name_key is empty")
	if vessel_seconds <= 0.0:
		problems.append("vessel_seconds must be positive")
	return problems
```

`res://core/data/stage_def.gd`:

```gdscript
class_name StageDef
extends Resource
## Definition of one stage (a dead zone). Authored as .tres in res://data/stages.

@export var id: StringName = &""
@export var title_key: String = ""
## Room id -> scene path. Paths (not PackedScene references) keep rooms out of memory until streamed.
@export var rooms: Dictionary[StringName, String] = {}
@export var entry_room: StringName = &""
## Time the player must pay in at the end of the stage, in seconds.
@export_range(0.0, 1.0e10, 1.0, "exp", "suffix:s") var quota_seconds: float = 0.0
@export var archetypes: Array[ObjectArchetype] = []


func validate() -> PackedStringArray:
	var problems: PackedStringArray = []
	if id == &"":
		problems.append("id is empty")
	if rooms.is_empty():
		problems.append("no rooms")
	if not rooms.has(entry_room):
		problems.append("entry_room '%s' is not in rooms" % entry_room)
	for room_id: StringName in rooms:
		var scene_path: String = rooms[room_id]
		if not ResourceLoader.exists(scene_path, "PackedScene"):
			problems.append("room '%s': missing scene %s" % [room_id, scene_path])
	var seen: Dictionary[StringName, bool] = {}
	for archetype: ObjectArchetype in archetypes:
		if archetype == null:
			problems.append("archetypes contains an empty slot")
		elif seen.has(archetype.id):
			problems.append("duplicate archetype id '%s'" % archetype.id)
		else:
			seen[archetype.id] = true
	return problems
```

`res://tools/ci/validate_data.gd`. Verified: 0 problems on valid data, 2 problems and exit 1 after breaking the stage by hand.

```gdscript
extends SceneTree
## Loads every .tres under res://data and runs validate() on resources that define it.
## Usage: godot --headless --path game -s res://tools/ci/validate_data.gd
## Exit code 0 = all valid, 1 = problems found.

const _DATA_ROOT: String = "res://data"


func _initialize() -> void:
	var problem_count: int = 0
	var checked: int = 0
	for path: String in _collect(_DATA_ROOT):
		checked += 1
		var resource: Resource = ResourceLoader.load(path)
		if resource == null:
			problem_count += 1
			printerr("%s: failed to load" % path)
			continue
		if not resource.has_method(&"validate"):
			continue
		var problems: PackedStringArray = resource.call(&"validate")
		for problem: String in problems:
			problem_count += 1
			printerr("%s: %s" % [path, problem])
	print("validate_data: %d files, %d problems" % [checked, problem_count])
	quit(1 if problem_count > 0 else 0)


func _collect(dir_path: String) -> PackedStringArray:
	var found: PackedStringArray = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return found
	for file_name: String in dir.get_files():
		if file_name.ends_with(".tres"):
			found.append(dir_path.path_join(file_name))
	for sub_dir: String in dir.get_directories():
		found.append_array(_collect(dir_path.path_join(sub_dir)))
	return found
```

### 17.9 Capture harness and comparison

`res://tools/capture/capture.gd` (root script of `capture.tscn`). Verified exit codes 0, 2 and 3.

```gdscript
extends Node
## Screenshot harness. Instances a target scene, lets it settle for a fixed number of
## frames, saves the root viewport as PNG and quits.
##
## Usage (real GPU required; the headless display driver cannot render):
##   godot --path game --rendering-driver vulkan --resolution 1920x1080 --fixed-fps 60 \
##         --disable-vsync res://tools/capture/capture.tscn -- \
##         --scene=res://tests/visual/scenes/lit_box.tscn --out=C:/abs/path/lit_box.png --frames=30
## Exit codes: 0 saved, 2 bad arguments, 3 no renderer or readback failed, 4 scene failed to load.

const _DEFAULT_FRAMES: int = 30

var _scene_path: String = ""
var _out_path: String = ""
var _frames: int = _DEFAULT_FRAMES


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--scene="):
			_scene_path = argument.trim_prefix("--scene=")
		elif argument.begins_with("--out="):
			_out_path = argument.trim_prefix("--out=")
		elif argument.begins_with("--frames="):
			_frames = maxi(argument.trim_prefix("--frames=").to_int(), 1)
	if _scene_path.is_empty() or _out_path.is_empty():
		printerr("capture: --scene=<res path> and --out=<file.png> are required")
		get_tree().quit(2)
		return
	if DisplayServer.get_name() == "headless":
		# frame_post_draw never fires here, so awaiting it would hang forever.
		printerr("capture: headless display driver cannot render; run without --headless")
		get_tree().quit(3)
		return
	var packed: PackedScene = load(_scene_path) as PackedScene
	if packed == null:
		printerr("capture: cannot load ", _scene_path)
		get_tree().quit(4)
		return
	add_child(packed.instantiate())
	@warning_ignore("missing_await")
	_capture_after_settle()


func _capture_after_settle() -> void:
	for frame: int in _frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		printerr("capture: viewport readback returned no image")
		get_tree().quit(3)
		return
	var err: Error = image.save_png(_out_path)
	print("capture: %s -> %s (%dx%d) %s" % [_scene_path, _out_path, image.get_width(), image.get_height(), error_string(err)])
	get_tree().quit(0 if err == OK else 3)
```

`tools/visual/compare.py` (repository root, outside the Godot project). Verified through the missing, approved and re-captured cases.

```python
"""Compare captured screenshots against approved baselines.

Usage:
  python tools/visual/compare.py --current DIR --baseline DIR --diff DIR [--tolerance 8] [--max-ratio 0.001]
  python tools/visual/compare.py --current DIR --baseline DIR --approve NAME [NAME ...]

Baselines change only through --approve, which a person runs after looking at the image.
Exit codes: 0 all match, 1 at least one mismatch or missing baseline, 2 usage error.
"""

import argparse
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image


def compare(current: Path, baseline: Path, diff_out: Path, tolerance: int) -> tuple[float, int]:
    a = np.asarray(Image.open(current).convert("RGB"), dtype=np.int16)
    b = np.asarray(Image.open(baseline).convert("RGB"), dtype=np.int16)
    if a.shape != b.shape:
        return 1.0, 255
    delta = np.abs(a - b).max(axis=2)
    over = delta > tolerance
    if over.any():
        diff_out.parent.mkdir(parents=True, exist_ok=True)
        heat = np.zeros_like(a, dtype=np.uint8)
        heat[..., 0] = np.clip(delta * 8, 0, 255)
        heat[..., 1] = (b.mean(axis=2) / 3).astype(np.uint8)
        Image.fromarray(heat).save(diff_out)
    return float(over.mean()), int(delta.max())


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--current", type=Path, required=True)
    parser.add_argument("--baseline", type=Path, required=True)
    parser.add_argument("--diff", type=Path)
    parser.add_argument("--tolerance", type=int, default=8)
    parser.add_argument("--max-ratio", type=float, default=0.001)
    parser.add_argument("--approve", nargs="+")
    args = parser.parse_args()

    if args.approve:
        args.baseline.mkdir(parents=True, exist_ok=True)
        for name in args.approve:
            shutil.copyfile(args.current / name, args.baseline / name)
            print(f"approved {name}")
        return 0
    if args.diff is None:
        parser.error("--diff is required when comparing")

    failures = 0
    for current in sorted(args.current.glob("*.png")):
        baseline = args.baseline / current.name
        if not baseline.exists():
            print(f"MISSING  {current.name}: no approved baseline")
            failures += 1
            continue
        ratio, peak = compare(current, baseline, args.diff / current.name, args.tolerance)
        status = "ok      " if ratio <= args.max_ratio else "MISMATCH"
        print(f"{status} {current.name}: {ratio:.4%} of pixels differ by more than {args.tolerance} (peak {peak})")
        failures += ratio > args.max_ratio
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
```

A UID stamping tool (`res://tools/ci/assign_uids.gd` in the tree) is not written. The call it rests on was tested on one file **[LOCAL]**:

```gdscript
var err: Error = ResourceSaver.set_uid("res://data/archetypes/birthday_cake.tres", ResourceUID.create_id())
# err == OK; the file header became:
# [gd_resource type="Resource" script_class="ObjectArchetype" format=3 uid="uid://oy5sp66j246x"]
```

## 18. Not done in this pass, and what needs approval

I did not download or run third-party code. Each item below is a download that someone has to approve; the check after it settles the open point.

| Item | File | Source | Size | Needed for |
| --- | --- | --- | --- | --- |
| gdUnit4 `v6.2.3` | `gdUnit4-6.2.3.zip` (only `addons/gdUnit4/` is copied into `game/`) | `https://github.com/godot-gdunit-labs/gdUnit4/archive/refs/tags/v6.2.3.zip` | Not reported by the server | Unit and integration tests |
| gdtoolkit `4.8.0` | `gdtoolkit-4.8.0-py3-none-any.whl` and its dependencies (`lark[regex]==1.2.2`, `docopt-ng==0.9.0`, `pyyaml`, `radon==6.0.1`) | PyPI | 66,409 bytes for the wheel | Format and lint |
| Export templates | `Godot_v4.8-stable_export_templates.tpz` | `https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz` | 1288.5 MiB | Windows build. The editor's per-platform downloader is the smaller alternative. |
| Optional: GDQuest formatter `0.28.0` | `gdscript-formatter-0.28.0-windows-x86_64.exe.zip` | GitHub releases of `GDQuest/GDScript-formatter` | 0.86 MiB | Only if gdtoolkit disappoints |
| Optional: GUT `9.7.1` | `Gut-9.7.1.zip` | `https://github.com/bitwes/Gut/archive/refs/tags/v9.7.1.zip` | Not reported by the server | Only if gdUnit4 fails the check |

### 18.1 gdUnit4 acceptance check on 4.8 (about five minutes)

1. Copy `addons/gdUnit4/` from the archive into a scratch copy of the reference project. Add `[editor_plugins]` with `enabled=PackedStringArray("res://addons/gdUnit4/plugin.cfg")` to `project.godot`.
2. Run `--headless --import` twice. The install page recommends an editor restart after adding the plugin because of class-cache issues.
3. Add one suite with a passing test and a failing test. Run the headless command from section 3.3.
4. Expect: exit code 100, a `results.xml` under `reports/`, both tests listed, and no `SCRIPT ERROR` line whose path starts with `res://addons/gdUnit4`.
5. Remove the failing test. Expect exit code 0.
6. Add a scene-runner test that loads `res://tests/smoke/skeleton_smoke.tscn` or a player scene, holds `move_forward` for sixty frames, and asserts on position. Run it with a window through `runtest.cmd`.
7. Open the editor once and confirm the gdUnit4 inspector panel loads without errors.

If any step fails on `v6.2.3`, repeat with master at `0cd4eb79228fb36f61200905fa4c02afc8cfee10`, dropping `--ignoreHeadlessMode` because v7 runs headless by default.

### 18.2 gdtoolkit check

1. `python -m venv .tools/venv`, then `pip install "gdtoolkit==4.8.0"` inside it.
2. Run `gdformat --diff` and `gdlint` on the GDScript files in section 17. They use typed dictionaries, a nested class, `@warning_ignore_start`, multi-line parameter lists and `is not`. A parse failure on any of them is a blocker for that syntax.
3. Run `gdformat` for real, confirm with `git diff` that line endings stayed LF, then run `check_scripts.gd` to confirm the formatted code still compiles.
4. Record the reformatting as one commit so later diffs are clean.

### 18.3 Other gaps

- The GitHub Actions workflows were written, not run. First run them on a branch.
- A Windows export with templates, and what `application/modify_resources=true` needs, were not tested.
- `Settings`, `Database` and `DebugTools` are specified in section 14 but have no reference code.
- Stair stepping, the mirror-safe view model, shader compilation hitches during room streaming, and the font import options were reasoned about, not tested.
- The D3D12 failure (device reported removed, `DXGI_ERROR_DEVICE_REMOVED`) was seen with one driver (the one reporting Vulkan 1.2.133). Update the GPU driver and repeat the two D3D12 capture commands before treating it as permanent.

## 19. Risks

1. **Test framework on a new engine.** gdUnit4's tagged release predates 4.8-stable, and the version tested upstream against 4.8-stable is unreleased. Mitigation: the acceptance check, a vendored and pinned copy, and the plain-scene smoke tier that needs no addon.
2. **Formatter and linter unproven here.** gdtoolkit 4.8.0 was not executed. It may reject or reshape some constructs. Mitigation: the check in 18.2 before adopting it as a CI gate.
3. **Runs that never end.** A script error before `quit()` leaves Godot running. One missing timeout can stall a CI job until the job limit. Mitigation: `timeout` on every invocation, `timeout-minutes` on every job.
4. **Errors that do not fail.** Script errors leave the exit code at 0. Mitigation: the `Log` error counter in every test scene's exit code, and gdUnit4's exit code 105.
5. **Renderer driver.** Forcing Vulkan fixes this machine and may not suit every player GPU. Mitigation: a driver choice in `Settings` written to `override.cfg`, and a retest of D3D12 after a driver update.
6. **Visual tests are machine-bound.** Baselines made on this Radeon will not match another GPU or driver, and CI has no GPU. Mitigation: treat visual comparison as a local gate, regenerate baselines deliberately after driver updates, keep tolerances small but not zero.
7. **Files written outside the editor.** No UIDs on scenes and resources, so references are by path and renames break them silently until load time. Mitigation: `assign_uids.gd`, the data validator, and renaming through the editor.
8. **Strict warnings.** Five typing warnings as errors make some idioms longer, and code pasted from tutorials will not compile unchanged. Mitigation: the patterns in section 5; `directory_rules` already exempts `addons/`.
9. **Git LFS quota.** 10 GiB of storage and 10 GiB of monthly bandwidth on the free plan, shared by textures, models, lightmaps and baselines, and CI downloads count. Mitigation: bake deliberately, cache LFS in CI, watch usage before the first lightmap commit.
10. **System font fallback.** Korean renders today only because Windows has Malgun Gothic. Mitigation: ship the five families before any interface work is judged by screenshot.
11. **View model and mirrors.** The FOV and clip-scale override applies in every camera, including mirror cameras, and low clip scales can disturb SSAO and SSR. Mitigation: layer separation as described in 9.4, tested when the first mirror exists.
12. **Engine age.** 4.8.0 is eleven days old. Mitigation: pin the exact binary in `.tools/`, rerun the compile check, the smoke test and the captures before moving to any 4.8.x.
13. **JSON numbers.** Integers come back as floats, and values beyond 2^53 lose precision. Mitigation: round on read; store time as float seconds, which the design already implies.

## 20. Sources

Engine and documentation (4.8):

- 4.8 release page: https://godotengine.org/releases/4.8/
- 4.7 release page: https://godotengine.org/releases/4.7/
- 4.6 release page: https://godotengine.org/releases/4.6/
- 4.8-stable builds and export templates: https://github.com/godotengine/godot-builds/releases/tag/4.8-stable
- `ProjectSettings` class reference source: https://github.com/godotengine/godot/blob/4.8-stable/doc/classes/ProjectSettings.xml
- Other class reference sources read at the same tag: `BaseMaterial3D.xml`, `InputEventMouseMotion.xml`, `Input.xml`, `SceneTree.xml`, `ResourceLoader.xml`, `FileAccess.xml`, `Node.xml`, `CharacterBody3D.xml`, `JSON.xml`, `@GlobalScope.xml` under https://github.com/godotengine/godot/tree/4.8-stable/doc/classes
- New-project settings: https://github.com/godotengine/godot/blob/4.8-stable/editor/editor_node.cpp (`get_initial_settings`) and https://github.com/godotengine/godot/blob/4.8-stable/editor/project_manager/project_dialog.cpp
- Generated VCS metadata: https://github.com/godotengine/godot/blob/4.8-stable/editor/version_control/editor_vcs_interface.cpp
- Standard material shader generation: https://github.com/godotengine/godot/blob/4.8-stable/scene/resources/material.cpp
- Static typing: https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/static_typing.html
- Warning system: https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/warning_system.html
- Version control systems: https://docs.godotengine.org/en/stable/tutorials/best_practices/version_control_systems.html
- Project organization: https://docs.godotengine.org/en/stable/tutorials/best_practices/project_organization.html
- Autoloads versus regular nodes: https://docs.godotengine.org/en/stable/tutorials/best_practices/autoloads_versus_regular_nodes.html
- Advanced physics interpolation: https://docs.godotengine.org/en/stable/tutorials/physics/interpolation/advanced_physics_interpolation.html
- Using Jolt Physics: https://docs.godotengine.org/en/stable/tutorials/physics/using_jolt_physics.html
- Saving games: https://docs.godotengine.org/en/stable/tutorials/io/saving_games.html
- Background loading: https://docs.godotengine.org/en/stable/tutorials/io/background_loading.html
- Thread-safe APIs: https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html
- Multiple resolutions: https://docs.godotengine.org/en/stable/tutorials/rendering/multiple_resolutions.html
- Using fonts: https://docs.godotengine.org/en/stable/tutorials/ui/gui_using_fonts.html
- Internationalizing games: https://docs.godotengine.org/en/stable/tutorials/i18n/internationalizing_games.html
- Logging: https://docs.godotengine.org/en/stable/tutorials/scripting/logging.html
- Overview of debugging tools: https://docs.godotengine.org/en/stable/tutorials/scripting/debug/overview_of_debugging_tools.html
- Command line tutorial: https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html
- Exporting for Windows: https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_windows.html
- UID changes in 4.4: https://godotengine.org/article/uid-changes-coming-to-godot-4-4/

Tools:

- gdUnit4 repository, README and releases: https://github.com/godot-gdunit-labs/gdUnit4
- gdUnit4 CI matrix change for 4.8-stable: https://github.com/godot-gdunit-labs/gdUnit4/pull/1568
- gdUnit4 CI run with the 4.8-stable job: https://github.com/godot-gdunit-labs/gdUnit4/actions/runs/50579629518
- gdUnit4 command-line documentation: https://godot-gdunit-labs.github.io/gdUnit4/latest/advanced_testing/cmd/
- gdUnit4 scene runner documentation: https://godot-gdunit-labs.github.io/gdUnit4/latest/advanced_testing/sceneRunner/
- gdUnit4 runner sources at `v6.2.3`: `addons/gdUnit4/src/core/runners/GdUnitTestCIRunner.gd`, `GdUnitTestSessionRunner.gd`, `addons/gdUnit4/runtest.sh`, `runtest.cmd`
- gdUnit4-action: https://github.com/godot-gdunit-labs/gdUnit4-action
- GUT repository, README and releases: https://github.com/bitwes/Gut
- GUT command line: https://gut.readthedocs.io/en/latest/Command-Line.html
- gdtoolkit repository and releases: https://github.com/Scony/godot-gdscript-toolkit
- gdtoolkit on PyPI: https://pypi.org/project/gdtoolkit/4.8.0/
- gdtoolkit grammar at `4.8.0`: https://github.com/Scony/godot-gdscript-toolkit/blob/4.8.0/gdtoolkit/parser/gdscript.lark
- GDQuest GDScript-formatter: https://github.com/GDQuest/GDScript-formatter
- setup-godot: https://github.com/chickensoft-games/setup-godot
- godot-export: https://github.com/firebelley/godot-export
- godot-ci: https://github.com/abarichello/godot-ci and https://hub.docker.com/r/barichello/godot-ci
- Git LFS billing: https://docs.github.com/en/billing/concepts/product-billing/git-lfs
- About Git LFS: https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-git-large-file-storage

Local test projects, all under `C:/Users/최재원/AppData/Local/Temp/claude/s/380161780023/scratchpad/architecture/`:

| Folder | What it tested |
| --- | --- |
| `probe/` | Settings dump, class and method existence, enum names |
| `strict/` | Warnings as errors, `--check-only`, class cache with and without `--import` |
| `shot/` | Vulkan and D3D12 capture, repeatability, headless behaviour, movie writer, physics engine identity, threaded loading, export commands |
| `data/` | Custom resources, code execution from a `.tres`, safe serialization, `Logger`, cache modes |
| `i18n/` | CSV and PO import, fallback locale, font classes |
| `arch/` | Autoload timing, scene launch flags, feature tags, runtime-error exit codes, view-model flags, export filter |
| `ref/` | The reference skeleton in section 17, its compile check, smoke test, data validation, capture and compare |

## Verification

Checked on 2026-12-21 by a second agent whose task was to refute the eight claims this architecture leans on most. Sources were fetched directly, not through summaries: the GitHub REST API, raw files at tags `4.8-stable` (commit `6b1d9928daae3867beddb1110a99468b4b09cf34`, the hash the local binary reports), `v6.2.3` and `4.8.0`, the PyPI JSON API and docs.github.com. Local tests were written from scratch and run with the same binary, `4.8.stable.official.6b1d9928d`. They are under `C:/Users/최재원/AppData/Local/Temp/claude/s/380161780023/scratchpad/architecture-verify/` (`probe`, `render`, `cli`, `cli_bad`, `data`, `phys`, `interp`, `ref_copy`, `web`). No third-party code was downloaded or run, so gdUnit4 and gdtoolkit are still unexecuted.

Result: six claims confirmed, one confirmed with a correction to how the fault is described (5), one refuted in part and corrected (3).

| # | Claim | Verdict | Evidence |
| --- | --- | --- | --- |
| 1 | gdUnit4: latest tag is `v6.2.3` (2026-11-01, commit `f2e4f867`), its README lists Godot up to 4.7.1, master is `7.0.0` at `0cd4eb79`, PR #1568 merged 2026-12-15 put 4.8-stable in CI, the `@Godot_4.8-stable` job passed in run 50579629518, exit codes are 0/100/101/103/104/105, v6 needs `--ignoreHeadlessMode`. GUT's newest release `v9.7.1` (2026-07-10) targets 4.7.x. | **Confirmed, with a caveat** | GitHub API: `releases/latest` gives `v6.2.3`, `2026-11-01T19:59:42Z`; tag ref gives `f2e4f8679e...`; PR 1568 `merged_at 2026-12-15T19:34:19Z`; run 50579629518 `conclusion: success` with jobs `@Godot_4.8-stable` and `@Godot_4.8-stable.Net` both `success`; `plugin.cfg` is `7.0.0` on master and `6.2.3` at the tag; the six `RETURN_*` constants in `GdUnitTestSessionRunner.gd` at `v6.2.3`; on master the flag is described as "Deprecated, has no effect anymore". Caveat (see the verifier note in 3.1): the run is a pull-request run one NuGet-only commit ahead of `0cd4eb79`, and the push-to-master workflow does not test 4.8. GUT: README table and release list. Whether `v6.2.3` works on 4.8-stable is still **unverifiable** without running it. |
| 2 | gdtoolkit `4.8.0` was published 2026-12-13, the wheel is 66,409 bytes, it needs Python 3.11 or newer, its grammar accepts typed dictionaries, variadics and `@abstract`, it fixes LF-to-CRLF rewriting on Windows, and the config keys and defaults in section 4.1 are right. | **Confirmed** (metadata and source); behaviour on this code base **unverifiable** | PyPI JSON: `gdtoolkit-4.8.0-py3-none-any.whl`, size 66409, uploaded `2026-12-13T10:57:05Z`, `requires_python >=3.11`, dependencies `lark[regex]==1.2.2`, `docopt-ng==0.9.0`, `pyyaml>=5.1`, `radon==6.0.1`, licence MIT. Grammar at tag `4.8.0`: `TYPE_HINT: TYPE ["[" TYPE [[" "] "," [" "] TYPE] "]"]`, `func_arg_variadic`, `abstract_func_def`, `"is not"`. Release notes: "Fixed `gdformat` converting LF line endings to CRLF on Windows (#414)" and the `# gdformat: off` / `on` comments. `DEFAULT_CONFIG`: `max-file-lines` 1000, `function-arguments-number` 10, `max-returns` 6, `max-public-methods` 20, `max-line-length` 100, formatter `line_length` 100. `gdlint` exits 1 with "Failure: N problems found". |
| 3 | The engine is the type gate: the 43-line `[debug]` block raises the six chosen Ignore-by-default warnings and every Warn-by-default warning to Error, `--check-only` exits 1 on a violation, `exclude_addons` and `treat_warnings_as_errors` no longer exist, `directory_rules` defaults to `{ "res://addons": 0 }`. | **Refuted in part, corrected** | Every one of the 43 names exists in the binary with the stated default, the two old settings are absent, `directory_rules` is as stated, and `--check-only -s` on an untyped variable printed `Variable "amount" has no static type. (Warning treated as error.)` and exited 1 (0 for the typed version). But 4.8-stable has 38 Warn-by-default warnings (`default_warning_levels` in `gdscript_warning.h`, and the settings dump) and the block listed 37: `confusable_temporary_modification` was missing. Added in sections 5 and 15. With it at 2, the reference project still gives `check_scripts: 19 checked, 0 failed` and `failures=0 engine_errors=0 engine_warnings=0` in the smoke test. |
| 4 | A hand-written `project.godot` gets none of the seven new-project settings; they come from `EditorNode::get_initial_settings()`, used by the Project Manager and by a non-headless editor opening an empty file. The built-in Windows driver default is `"vulkan"` while new projects get `"d3d12"`. `physics/3d/physics_engine="DEFAULT"` is GodotPhysics3D. | **Confirmed** | `editor/editor_node.cpp` at `4.8-stable`, line 8552: exactly the seven settings, including `"rendering/rendering_device/driver.windows" = "d3d12"`; line 1093: applied only `if (!cmdline_mode)` and the file is under 10 bytes; `project_dialog.cpp` line 601 merges the same map. Settings dump with a minimal project: stretch `disabled`/`keep`, `auto_focus_strategy` 0 (hint `Legacy,Balloon`), joypad flag `false`, physics `DEFAULT`, driver `vulkan`, multi-bounce `false`. `modules/godot_physics_3d/register_types.cpp` calls `set_default_server(GODOT_PHYSICS_3D_NAME)`. Local discriminator: a ray on a concave shape returns `face_index` 1 with `DEFAULT`, with `GodotPhysics3D` and with the setting absent, and -1 with `Jolt Physics`; a capsule rests at y = 0.89 in the first three cases and 0.90 on Jolt. |
| 5 | D3D12 fails viewport readback on this GPU with error `0x887a0005` and crashes `--write-movie` (exit 139); Vulkan works; so set the Windows driver to `"vulkan"`. | **Confirmed; description corrected** | Reproduced in a new scene: `Can't create buffer of size: 3686400, error 0x887a0005`, harness exit 3. The fault is wider than readback: the code is `DXGI_ERROR_DEVICE_REMOVED`, frames 1 and 2 read back as all-black images (mean pixel value 0.0; Vulkan gives 90.27 on frame 1), every readback from frame 3 on fails (11 of 11 runs, two resolutions, shadows on and off, V-Sync on and off, with and without `--fixed-fps`), and a 600-frame run without readback reports nothing and exits 0. `--write-movie` on D3D12: segmentation fault, exit 139, two files written; on Vulkan: 20 frames plus WAV, exit 0. Three Vulkan captures had the same SHA-256. Finding 1 in section 2 and the row in section 0 were reworded. The decision stands and is stronger. Not retested after a GPU driver update. |
| 6 | The held tool can be drawn with `BaseMaterial3D.use_fov_override` / `fov_override` and `use_z_clip_scale` / `z_clip_scale`, or with the same lines in a custom spatial shader (`Z_CLIP_SCALE`, `IN_SHADOW_PASS`, `PROJECTION_MATRIX`), without a SubViewport. | **Confirmed** | All four properties are in `ClassDB` and in `BaseMaterial3D.xml` at `4.8-stable`; the generated code is at `material.cpp` lines 1449 to 1460. Local render on Vulkan, camera FOV 90, wall face 0.35 m away, 0.6 m bar: with the flags off the bar ends at the wall (its far corner projects to pixel (717, 437), which is the z = -0.35 intersection); with `fov_override = 50`, `z_clip_scale = 0.3` the far corner is at (723, 443), which is the bar's true end at z = -0.7 under a 50 degree projection. The custom shader from section 9.4 compiled without a shader error and its image was pixel-identical to the standard-material image (0 differing pixels). Mirror cameras and SSAO/SSR interaction remain **untested**. |
| 7 | First-person rig: `CharacterBody3D` (interpolated) > `Head` with `physics_interpolation_mode` Off > `Camera3D`; since 4.5 the non-interpolated child still follows the parent's interpolated position. Mouse look uses `screen_relative`. Interpolation sets jitter fix to 0. | **Confirmed** | Docs source `advanced_physics_interpolation.rst` (branch `4.8`): the same three-level layout, and "Prior to Godot 4.5, parent nodes did not propagate physics-interpolated transforms ... This behavior was fixed in Godot 4.5." Local render at 10 physics ticks per second and 60 frames per second, body moving 2 m/s: a marker under the Off node and a marker under the body both moved exactly 6.00 pixels on each of 18 consecutive frames (36 pixels per tick, so six sub-steps), and `get_global_transform_interpolated()` matched for both. `InputEventMouseMotion.xml`: `screen_relative` "should be preferred over `relative` for mouse aiming when using `MOUSE_MODE_CAPTURED`". `Engine.physics_jitter_fix` printed 0.0 with interpolation on while the project setting stayed 0.5. |
| 8 | Automation behaviour of the 4.8 command line: a script error leaves the exit code at 0; an error before `quit()` leaves the process running; a `-s` script cannot name an autoload and sees none in `_init()`; a fresh clone needs `--import` for `class_name` types; `--import` exits 0 even when an autoload does not compile; `--headless` cannot render and `await RenderingServer.frame_post_draw` never returns. | **Confirmed** | New project `cli`: error in a called function, then `quit(0)`: `SCRIPT ERROR` printed, "caller continued after error", exit 0. Error before `quit()`: still running after 20 s, killed by `timeout` (exit 124). `-s` script naming autoload `Svc`: `Compile Error: Identifier not found: Svc`, exit 1. `_init`: root has 0 children; `_initialize`: `Svc` present. Without `.godot/`: `Could not find type "Thing" in the current scope`, exit 1; after `--import` (4 s): exit 0. Project `cli_bad`: `--import` printed `Failed to create an autoload, script 'res://svc.gd' is not compiling.` and exited 0. Headless: `get_image()` returned null, the await never fired (exit 124), `get_current_rendering_driver_name()` said `vulkan` and `DisplayServer.get_name()` said `headless`. |

Other claims checked while doing this, all confirmed:

- Saves: `ResourceLoader.load()` on a `.tres` with an embedded GDScript ran its `_init()` and wrote a file to `user://`; `str_to_var("Object(Node,...)")` returned a live `Node`; `bytes_to_var()` rejected an object payload with `ERR_UNAUTHORIZED`; a JSON `3` came back as `TYPE_FLOAT`. **[LOCAL]**
- UIDs: `ResourceSaver.save()` from a script wrote `[gd_resource type="Resource" script_class="ItemDef" format=3]` and `[gd_scene format=3]` with no `uid=`; `ResourceSaver.set_uid()` returned `OK` and added one. **[LOCAL]**
- Logging: a `Logger` subclass registered with `OS.add_logger()` counted 2 errors and 1 warning for `push_error`, a null access and `push_warning`. `CACHE_MODE_REPLACE` updated the cached instance in place. **[LOCAL]**
- Git LFS on GitHub Free: 10 GiB storage, 10 GiB bandwidth per month, 2 GB per file. **[SOURCE]** (the two docs.github.com pages in section 20)
- CI inputs: `chickensoft-games/setup-godot` `v2.5.0` (2026-12-11; inputs `version`, `use-dotnet` default true, `include-templates` default false; version string must be major.minor.patch, so `4.8.0` is right), `actions/checkout` `v7.0.1`, `actions/cache` `v6.1.0`, `actions/upload-artifact` `v7.0.2`, `actions/setup-python` `v7.1.0`, `gdUnit4-action` `v1.4.3`, `godot-export` `v8.0.0`; the major tags `v7`, `v6` and `v2` used in the workflow exist. **[SOURCE]** (GitHub API)
- Godot 4.8-stable was published 2026-12-10 and `Godot_v4.8-stable_export_templates.tpz` is 1,351,038,273 bytes (1288.5 MiB). **[SOURCE]** (GitHub API)
- The reference skeleton was re-run from a copy: compile check 0 failures, smoke test exit 0. **[LOCAL]**

Still open after this pass: gdUnit4 and gdtoolkit have not been executed on 4.8 (sections 18.1 and 18.2 remain the gate), the workflow YAML has not run, no export with templates has been made, the view model has not been tried with a mirror camera, and the D3D12 result has not been retested with a newer GPU driver.
