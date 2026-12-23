# Environments

| File | Room | Grade |
| --- | --- | --- |
| `living_office.tres` | Offices and training rooms where time runs | 2 % warm tint, thin haze (volumetric fog 0.004) |
| `dead_zone.tres` | Rooms whose time has stopped | 2 % cool tint, dense haze (0.035), exposure 0.95, grain and dust frozen |
| `reservoir.tres` | The reservoir | neutral tint, medium haze (0.015) |
| `mirror_linear.tres` | The camera of a `PlanarMirror` only | linear tonemap, nothing else: the main view tonemaps the mirror image once |

All rooms use the AgX tonemapper and a contrast adjustment (1.10 to 1.16). A room's tint and
its dead-zone switch are metadata (`dot_world_tint`, `dot_dead_zone`) that `QualityApplier`
pushes into the global shader parameters through `RenderGlobals.apply_environment()`.
`dot_fallback_fog_density` is the plain depth fog a tier without volumetric fog uses instead.
Environments are authored with every effect the room wants; `Quality` only switches effects off
per tier (`rendering/quality/quality.gd`).

## Glow

One glow for every room, so a time arc and the level strips of the T-01 bloom the same
everywhere:

| Setting | Value | Why |
| --- | --- | --- |
| `glow_enabled` | true | Also in dead zones: their dead fixtures emit nothing, so nothing of the room blooms there and the tool's light is the only glow. |
| `glow_blend_mode` | Screen (the default) | Adds light without lifting the greys the way Additive does. |
| `glow_hdr_threshold` | 1.2 | Lit plaster, the floor under the key light and white props stay below it (scene-linear values up to about 1.0), so the monochrome image never blooms by itself. Only emitters above 1.2 do. |
| `glow_hdr_scale` | 2.0 (default) | |
| `glow_intensity` | 0.5 | |
| `glow_levels/1..7` | 0, 0.6, 0.8, 0.6, 0.4, 0.2, 0 | No level 1 (the sharpest, which only doubles thin lines); the weight sits on levels 2 to 4, a tight halo of a few centimetres at arm's length; levels 5 and 6 add a faint wide falloff; level 7 would veil the whole frame. |
| `glow_bloom`, `glow_mix`, `glow_strength`, `glow_hdr_luminance_cap` | defaults (0, 0.05, 1, 12) | |

Per tier (`Quality.settings`): glow is on in all three; High upscales it bicubically, Low and
Default bilinearly (`RenderingServer.environment_glow_set_use_bicubic_upscale`).

### What must bloom, and at which energy

Emission energies are scene-linear multipliers of the colour, before the tonemapper.

| Emitter | Energy | Result with this glow |
| --- | --- | --- |
| TimeArc bolt (`rendering/vfx/time_arc/`, wave/time-arc) | core 3.3, coloured glow 2.0, haze 0.16; one fragment rolled off towards 2.3 | Thin core with a halo in the side's colour (blue past, orange future), not white. |
| T-01 level strips (`entities/t01_tool/art/barcode.gdshader`, wave/t01-art) | lit bars 4.2, unlit 0.07 | Lit bars carry a narrow halo; single bars stay readable. |
| `ImpactFlash` | 8 at the peak, 0.35 s | The brightest thing in a room for a moment. |
| Flow rim of `chroma_object.gdshader` | `flow_rim_energy` 5 x `flow_amount` | A thin line of the object's colour. |
| Pilot lens of `PortFitting` | 0.5 to 2.4 with the level, more above the full level | Blooms only near and above the full level. |
| Live conduit (`conduit_flow.gdshader`) | 3 x flow | Soft glow of the pipe's colour. |
| Lit ceiling panel, fluorescent tube (`light_panel.tres`, `fluorescent_diffuser.tres`) | 3.2, 5.0 | A soft white halo: the fixtures read as on. |

Keep new emitters in this range. Anything meant to bloom needs more than 1.2 after its colour
is applied (a saturated blue at energy 2 has a luminance well under 1, which is why the arc
carries its energy in a white-ish core). Anything not meant to bloom stays under 1.

### How it was tuned

`tests/visual/scenes/lookdev_vfx.tscn` holds a glow chart inside the baked lookdev chamber:
two stand-in arcs with the layers, energies and roll-off of the TimeArc ribbon, a barcode
strip at the T-01's energy, two impact flashes, the conduit and the fixtures. Captures at the
Default tier, 1920 x 1080 (`tests/visual/captures/rendering/`):

- `glow_chart_default.png`: the values above. Arcs and strips have a coloured halo; walls,
  floor and props keep their greys.
- Compared with intensity 0.8 and threshold 1.0: the arcs gain almost nothing (their fragments
  are capped at 2.3), while the ceiling panels start to veil the upper third of the frame. Rejected.
- Compared with glow off: arcs and strips look pasted on, flat lines of colour.

The arc and the T-01 strips were tuned by their own tracks against exactly these numbers
(`time_arc_demo_room.gd` copies them), so change them only together with those two.
