# Engineering contracts (binding)

This file fixes the names, paths and signatures that modules share. Every implementer builds against it. If something here is wrong or missing, do not silently diverge: implement the closest thing, and report the change you needed so the integrator can update this file.

Sources this contract was derived from, all in `docs/tech/research/`: `architecture.md` (layout §13, autoloads §14, project.godot §15, commands §16, reference code §17), `rendering.md` (stack §11, shader layout §9.3, mirrors §3.3), `spike.md` (Appendix A, code that ran on the dev GPU), `assets.md`, `imagegen.md`. Game rules come from `docs/story/00-world.md` (laws), `docs/story/04-time-units.md` (units, rates, chroma mapping) and `docs/design/10-time-exchange.md`.

## 0. Ground rules

- Engine: Godot **4.8-stable**, standard build, Forward+, **Vulkan pinned** (`rendering/rendering_device/driver.windows="vulkan"`). D3D12 is unusable on the dev GPU.
- Language: statically typed GDScript. Warnings-as-errors block from `architecture.md` §5/§15. No untyped declarations.
- Code comments and identifiers in English. Player-facing text only through translation keys (`loc/`), Korean is the source locale.
- Godot project root is `game/` (`res://`). Layout is `architecture.md` §13 with the additions in §1 below.
- Dependency direction: `app` → `core`, `stages`, `ui`. `stages`/`entities` → `core`, `sim`, `rendering`. `sim` → nothing. `core` never imports `entities`, `stages`, `ui`. `ui` talks to gameplay only through the `Events` autoload and read-only getters on objects it receives in signals.
- `sim/` contains no `Node` subclasses. Time amounts are **integer milliseconds** (`int`), never floats.
- The `TimeLedger` is the only writer of object ages.
- Never edit `game/project.godot` from a feature module. Report needed changes instead.
- Godot CLI always with a shell timeout. Godot exits 0 on script errors: use the check scripts and the `Log` error counter, not the exit code alone.

## 1. Paths added to the research layout

```
game/
  entities/
    architecture/        room_shell.gd, conduit.gd, door_frame, light fixtures (procedural kit)
    components/          time_vessel.gd, temporal_prop.gd, interactable.gd, chroma_driver.gd, port_fitting.tscn
    objects/<name>/      one folder per prop: scene, script, meshes, textures
    player/  t01_tool/
  core/stage/            stage_director.gd (autoload Stages), stage_root.gd
  rendering/
    shaders/             chroma.gdshaderinc, world_mono.gdshader, chroma_object.gdshader, mirror.gdshader, ...
    quality/             quality.gd
    mirrors/             planar_mirror.gd, planar_mirror.tscn
    environments/        *.tres
    post/                grain/vignette overlay
  assets/                third-party CC0 files placed by tools/assets (materials/, models/, hdri/)
  assets/generated/      promoted generated images only (tools/imagegen)
tools/assets/            manifest, fetcher, glTF patcher, import sidecar writer, credits
tools/imagegen/          request manifests, providers, post-processing, provenance
tools/bake/              lightmap bake driver
art/                     generated and source art outside res://
```

## 2. Project settings fixed by the foundation

Input actions (exact names): `move_forward`, `move_back`, `move_left`, `move_right`, `sprint`, `jump`, `select_past` (LMB), `select_future` (RMB), `transfer` (F, hold), `swap_targets` (Q), `interact` (E), `drop` (G), `badge` (Tab), `hint` (H), `reset_room` (R, hold 1 s), `pause` (Esc).

3D render layers: 1 `world`, 2 `props`, 3 `viewmodel`, 4 `body` (hidden from the main camera, visible to mirror cameras), 5 `body_shadow_proxy`, 6 `mirror_surface` (never rendered by mirror cameras), 7 `ui_3d`.

3D physics layers: 1 `world`, 2 `player`, 3 `interactable` (aim ray target), 4 `props_dynamic`, 5 `triggers`.

Groups: `player`, `stage_root`, `time_vessels`, `interactables`, `mirrors`.

Autoloads in order: `Log`, `Settings`, `Events`, `Database`, `SaveGame`, `Stages`, `DebugTools`.

Base resolution 1920×1080, stretch `canvas_items`, aspect `expand`. Jolt physics, 60 ticks, physics interpolation on.

## 3. `sim/` (pure rules)

```gdscript
# res://sim/units/time_units.gd
class_name TimeUnits
const MS_PER_SECOND: int = 1000
const MS_PER_MINUTE: int = 60_000
const MS_PER_HOUR: int = 3_600_000
const MS_PER_SHIFT: int = 32_400_000      # 근: 9 hours
const MS_PER_DAY: int = 86_400_000
const MS_PER_YEAR: int = 31_536_000_000   # 365 days
static func format_amount(ms: int, signed: bool = false) -> String   # "2년 114일", "3시간 20분", "4.2초"; sign prefix "−"/"+" when signed
static func format_ledger(ms: int) -> String                         # "0006.114:07:30:00"
static func format_clock(ms_of_day: int) -> String                   # "17:52"
static func parse(text: String) -> int                               # "6y", "2d", "3h20m", "4.5s", "250ms" → ms; -1 on error

# res://sim/classification/object_class.gd
class_name ObjectClass
enum Kind { BREAKABLE, CONSUMABLE, GROWING, DEVICE, STORAGE, IRREVERSIBLE, PERSON }

# res://sim/time_exchange/scale_class.gd
class_name ScaleClass
enum Scale { SECONDS, HOURS, DAYS, YEARS, CENTURIES }
static func rate_ms_per_s(scale: Scale) -> int   # 2 s, 30 min, 2 d, 1 y, 25 y per real second

# res://sim/time_exchange/lifeline_event.gd
class_name LifelineEvent extends Resource
@export var at_ms: int
@export var id: StringName
@export var label_key: String

# res://sim/time_exchange/lifeline.gd
class_name Lifeline extends Resource
@export var life_ms: int                      # end of the line; cannot receive beyond it
@export var events: Array[LifelineEvent]      # sorted by at_ms
@export var irreversible: bool = false        # time received can never be rewound out (law 5)
func level(age_ms: int) -> float              # age / life, 0..1
func chroma(age_ms: int) -> float             # 0 when age == 0, else lerp(0.15, 1.0, pow(level, 0.6))
func phase_at(age_ms: int) -> StringName      # id of the last event with at_ms <= age, &"" before the first
func validate() -> PackedStringArray

# res://sim/time_exchange/vessel_state.gd
class_name VesselState extends RefCounted
signal age_changed(old_ms: int, new_ms: int)
var id: StringName
var kind: ObjectClass.Kind
var lifeline: Lifeline
var age_ms: int                # read-only outside TimeLedger
var registered: bool = true    # has a port
var locked: bool = false       # safety lock (people, living things before act 2)
var rewind_floor_ms: int = 0   # cannot be rewound below this; rises with age when lifeline.irreversible
var exempt_from_remit: bool = false   # the unregistered pocket watch
func rewindable_ms() -> int    # age_ms - rewind_floor_ms
func headroom_ms() -> int      # lifeline.life_ms - age_ms
func level() -> float
func chroma() -> float
func phase() -> StringName

# res://sim/time_exchange/exchange_check.gd
class_name ExchangeCheck
enum Reason { OK, MISSING, SAME_OBJECT, NOT_REGISTERED, LOCKED, PAST_EMPTY, FUTURE_FULL }
static func evaluate(past: VesselState, future: VesselState) -> Reason
static func max_transfer_ms(past: VesselState, future: VesselState) -> int

# res://sim/time_exchange/time_ledger.gd
class_name TimeLedger extends RefCounted
signal transferred(past_id: StringName, future_id: StringName, moved_ms: int)
signal remitted(amount_ms: int)
var remitted_ms: int
func register(state: VesselState) -> void
func unregister(id: StringName) -> void
func has_state(id: StringName) -> bool
func get_state(id: StringName) -> VesselState
func states() -> Array[VesselState]
func transfer(past_id: StringName, future_id: StringName, request_ms: int) -> int   # past rewinds, future advances; returns ms actually moved
func total_ms() -> int                       # sum of ages + remitted_ms; constant for the life of the ledger
func remit() -> int                          # rewinds every non-exempt registered vessel to its floor, adds to remitted_ms
func snapshot() -> Dictionary                # plain data
func restore(snapshot: Dictionary) -> void   # emits age_changed for every changed vessel

# res://sim/time_exchange/transfer_session.gd
class_name TransferSession extends RefCounted
enum Stop { RUNNING, RELEASED, PAST_EMPTY, FUTURE_FULL, INVALID }
func _init(ledger: TimeLedger, past_id: StringName, future_id: StringName, rate_ms_per_s: int) -> void
func step(delta_s: float) -> int             # ramps up over 0.4 s, carries the sub-millisecond remainder; returns ms moved this step
func release() -> void
var moved_ms: int
var stop: Stop
```

Invariants (unit-tested, including a randomized test over thousands of transfers): `total_ms()` never changes; no age leaves `[rewind_floor_ms, life_ms]`; `transfer` is exact in integers; `restore(snapshot())` is the identity.

## 4. `core/data` and autoloads

```gdscript
# res://core/data/object_archetype.gd
class_name ObjectArchetype extends Resource
@export var id: StringName
@export var display_name_key: String
@export var kind: ObjectClass.Kind
@export var scale: ScaleClass.Scale
@export var lifeline: Lifeline
@export var default_age: String              # TimeUnits.parse format
@export var scene_path: String               # res:// path of the prop scene
@export var dominant_color: Color            # colour of the flow particles
@export var locked_by_default: bool = false
func validate() -> PackedStringArray

# res://core/data/objective_def.gd
class_name ObjectiveDef extends Resource
@export var id: StringName
@export var text_key: String

# res://core/data/stage_def.gd
class_name StageDef extends Resource
@export var id: StringName
@export var title_key: String
@export var department_key: String
@export var floor_label: String              # "B1"
@export var scale: ScaleClass.Scale
@export var rate_override: String = ""       # per-real-second amount in TimeUnits.parse format, "" = scale default
@export var scene_path: String
@export var next_stage_id: StringName
@export var objectives: Array[ObjectiveDef]
func validate() -> PackedStringArray
```

Data lives in `res://data/archetypes/*.tres` and `res://data/stages/*.tres`. `Database.archetype(id: StringName) -> ObjectArchetype`, `Database.stage(id: StringName) -> StageDef`, `Database.stage_ids() -> Array[StringName]`.

`Events` (signals only). Node-typed arguments are declared `Node` and may be `null`.

```gdscript
signal focus_changed(vessel: Node, interactable: Node)
signal coupling_changed(past: Node, future: Node)              # TimeVessel or null
signal beam_fired(rewind: bool, hit_position: Vector3, vessel: Node)
signal transfer_started(past: Node, future: Node)
signal transfer_progress(moved_ms: int)
signal transfer_stopped(moved_ms: int, reason: int)            # TransferSession.Stop
signal stage_loaded(stage_id: StringName)
signal stage_reset(stage_id: StringName)
signal objective_changed(stage_id: StringName, objective_id: StringName, done: bool)
signal remit_started(stage_id: StringName)
signal remitted(stage_id: StringName, amount_ms: int)
signal stage_completed(stage_id: StringName)
signal notice(text_key: String, seconds: float)
signal subtitle(speaker_key: String, text_key: String, seconds: float)
signal quality_changed(tier: int)
```

`Stages.load_stage(id: StringName) -> void`, `Stages.current() -> StageRoot` (may be null), `Stages.unload() -> void`.

## 5. Stage and components

```gdscript
# res://core/stage/stage_root.gd — root script of every stage scene, in group "stage_root"
class_name StageRoot extends Node3D
@export var stage_id: StringName
var ledger: TimeLedger
func rate_ms_per_s() -> int                  # StageDef.rate_override or the scale default
func reset_room() -> void                    # ledger.restore(entry snapshot); emits Events.stage_reset
func set_objective(id: StringName, done: bool) -> void
func remit() -> int                          # emits remit_started, ledger.remit(), remitted, stage_completed
static func find(from: Node) -> StageRoot    # nearest ancestor in group "stage_root"

# res://entities/components/time_vessel.gd — child of a prop root; in group "time_vessels"
class_name TimeVessel extends Node
signal age_applied(age_ms: int, level: float, phase: StringName)
@export var archetype_id: StringName
@export var initial_age: String = ""         # "" = archetype default
@export var port: NodePath                   # Marker3D at the port fitting
var state: VesselState
var archetype: ObjectArchetype
func port_global_position() -> Vector3
func display_name() -> String                # translated
func dominant_color() -> Color
static func find_for(node: Node) -> TimeVessel   # walks up from a collider to the prop root and returns its vessel, or null

# res://entities/components/temporal_prop.gd — base script for prop roots
class_name TemporalProp extends Node3D
var vessel: TimeVessel
func _apply_age(age_ms: int, level: float, phase: StringName) -> void   # override: drive meshes, animation, lights by age

# res://entities/components/interactable.gd — in group "interactables"
class_name Interactable extends Node
signal interacted(actor: Node)
@export var verb_key: String = "verb.use"
@export var enabled: bool = true
func interact(actor: Node) -> void
static func find_for(node: Node) -> Interactable

# res://entities/components/chroma_driver.gd — owned by the rendering module
class_name ChromaDriver extends Node
func set_chroma(value: float) -> void                         # 0..1.5, applied to every GeometryInstance3D under the prop root
func begin_flow(outgoing: bool, port_world: Vector3, color: Color) -> void
func set_flow_amount(amount: float) -> void                   # 0..1
func end_flow() -> void
```

Rules:
- A prop scene root is a `Node3D` with a script extending `TemporalProp`, a `TimeVessel` child, a `ChromaDriver` child, a `Marker3D` port, a `PortFitting` instance at the port (brass fitting with a pilot light), and a collider on physics layer `interactable`.
- `TimeVessel._ready` builds its `VesselState` from the archetype, registers it with `StageRoot.find(self).ledger`, and applies the first age. On `state.age_changed` it calls `ChromaDriver.set_chroma(state.chroma())` and emits `age_applied`.
- Registered geometry uses `chroma_object.gdshader` and render layer `props`. Everything else uses `world_mono.gdshader` and layer `world`.
- Lights are neutral (white/grey). Colour enters only through chroma-bearing surfaces, conduits and the reservoir.

## 6. Player and tool

```gdscript
# res://entities/player/player.tscn: Player (CharacterBody3D, group "player") > Head (Node3D) > Camera3D > InteractionProbe, T01Tool
class_name PlayerController extends CharacterBody3D
func set_controls_enabled(enabled: bool) -> void
func camera() -> Camera3D

# res://entities/player/interaction_probe.gd
class_name InteractionProbe extends RayCast3D          # 12 m, mask = world | interactable
signal focus_changed(vessel: TimeVessel, interactable: Interactable)
var focused_vessel: TimeVessel
var focused_interactable: Interactable                 # only within 2 m
func hit_position() -> Vector3

# res://entities/t01_tool/t01_tool.gd
class_name T01Tool extends Node3D
signal coupling_changed(past: TimeVessel, future: TimeVessel)
var past_target: TimeVessel
var future_target: TimeVessel
func select_past(vessel: TimeVessel) -> void           # selecting the other side's target moves it; selecting the same target clears it
func select_future(vessel: TimeVessel) -> void
func swap() -> void
func clear() -> void
func is_transferring() -> bool
```

The tool mirrors its signals onto `Events`. While `transfer` is held and `ExchangeCheck.evaluate` is `OK`, it runs a `TransferSession` in `_physics_process` at `StageRoot.rate_ms_per_s()`.

## 7. Rendering

- Shaders: `rendering/shaders/chroma.gdshaderinc` (shared functions), `world_mono.gdshader` (static world, **no instance uniforms**), `chroma_object.gdshader` (instance uniforms `chroma`, `chroma_next`, `flow_plane`, `flow_color`, `flow_amount`, as in `spike.md` A.3), `mirror.gdshader`. Both PBR shaders accept `albedo_tex`, `normal_tex`, `orm_tex`, `albedo_tint`, `uv_scale`, triplanar switch, and emission.
- `rendering/quality/quality.gd`: `class_name Quality`, `enum Tier { LOW, DEFAULT, HIGH }`, `static func apply(tier: Tier, viewport: Viewport, environment: Environment) -> void`. Values from `spike.md` §7 and `rendering.md` §11.
- `rendering/mirrors/planar_mirror.tscn` + `planar_mirror.gd` (`class_name PlanarMirror extends MeshInstance3D`, exported `size: Vector2`, `max_height_px: int`), group `mirrors`, rules from `spike.md` §3 and `rendering.md` §3.4.
- GI: baked `LightmapGI` with `environment_mode = ENVIRONMENT_MODE_DISABLED`, `directional = true`, texel scale 4 at quality High. Fill lights `BAKE_STATIC` without shadows; one or two key lights per room `BAKE_DYNAMIC` with shadows. One box-projected `ReflectionProbe` (`UPDATE_ONCE`, interior) per room.
- Bake driver: `game/addons/dot_bake/` editor plugin and `tools/bake/bake.ps1`; it verifies the output files changed and scans the log, because the exit code is not reliable.
- Static world geometry must have UV2.

## 8. UI

- `ui/hud/hud.tscn` (`CanvasLayer`), subscribes to `Events` only. Widgets: `BadgePanel` (floor, department, objective), `ReturnClock`, `TargetReadout` (name, lifeline, event labels), `ExchangeMeter` (two lifelines, markers moving in opposite directions, signed amounts of equal size), `Reticle`, `Notice`, `Subtitles`.
- `ui/widgets/lifeline_bar.gd`: `class_name LifelineBar extends Control`, `func show_state(lifeline: Lifeline, age_ms: int) -> void`.
- Menus: `ui/menus/title.tscn`, `pause.tscn`, `settings.tscn`.
- Theme `ui/theme/bureau_theme.tres`; fonts and colours from `docs/design/20-ui-typography.md`. Blue `#67BAFF` and orange `#FFA659` mean past and future and nothing else.
- Strings in `loc/ui.csv` (keys, `ko`, `en`).

## 9. Tests and commands

- gdUnit4 suites under `game/tests/unit` and `game/tests/integration`; smoke scenes under `game/tests/smoke`; fixed-camera capture scenes under `game/tests/visual/scenes`.
- `tools/dev.ps1` subcommands: `import`, `check`, `test`, `capture`, `bake`, `export`. `tools/setup.ps1` installs the pinned Godot (sha256 `a7e86c1dcbf8a1846f5f26c3d35a2bdd222459b5fc74c52f13f4422941e38001` for `Godot_v4.8-stable_win64.exe.zip`) into `.tools/godot/`.
- A change is done when: scripts compile with warnings as errors, unit tests pass, the smoke scene passes with zero engine errors, and for anything visible a capture was taken and looked at.
