# T-01 hero asset build

Reproducible Blender Python that models the T-01 from the concept sheet
(`art/concepts/t01/final/t01_turnaround.png`), unwraps it, bakes its PBR textures and exports the game
model. Nothing is modelled by hand; every number is in `t01lib/parts.py`.

## Build

Blender 5.3, background mode only (CPU Cycles; about 25 minutes on a 6-core laptop):

```
"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup ^
    -P tools/blender/t01/build_t01.py -- ^
    --library C:/path/to/wave-assets-reviewed/game/assets/materials
```

Outputs:

| Path | Content |
| --- | --- |
| `game/entities/t01_tool/art/t01.glb` | geometry, named nodes, six named materials (no embedded images), triangulated with tangents |
| `game/entities/t01_tool/art/textures/t01_body_{albedo,orm,normal}.png` | 2048 atlas of the device |
| `game/entities/t01_tool/art/textures/t01_arm_{albedo,orm,normal}.png` | 1024 atlas of the forearm, hand and sleeve |
| `tools/blender/t01/out/` (ignored) | `turnaround_render.png`, `turnaround_compare.jpg` (concept left, model right), `beauty*.png`, `build_report.json` |

Draft loop (about two minutes): `--size 1024 --samples 4 --skip-renders`, then look at the result in Godot.

Options: `--skip-bake` (model and renders only), `--skip-renders`, `--beauty-only`, `--size 1024 --samples 4`
(draft bake), `--saturation` (colour kept in the shipped device albedo, default 0.22: the T-01 is unregistered
equipment and reads near monochrome in the game), `--save-blend`. Without `--library` the build still runs;
the metals just lose their photo detail.

The build stops with an error above 60 000 triangles (device plus arm). Current count: see
`out/build_report.json`.

## Pipeline

1. `extract_arm_source.py` (one-off, already run; output committed in `source/`): cuts the right forearm,
   hand and jacket sleeve out of the CC0 MakeHuman player body, poses the hand (relaxed, half open) and
   moves it into the device frame.
2. `t01lib/parts.py`: every part as a bevelled solid with face-weighted normals: receiver core and cladding,
   milled vent slots (boolean cuts), level-strip housing, rear dial with needle, knob and guard handles, rod
   shroud with the brass rotor, emitter rods with collars and hexagonal crystals, the segmented forearm cuff,
   junction block, braided cables, wrist port and sutures.
3. `t01lib/bake.py`: one atlas for the device (smart projection, true-to-size tube unrolls, stacked screw
   islands, dial face enlarged 2.6x), the MakeHuman islands repacked for the arm.
   Both atlas meshes are triangulated before baking, so the bake and the exported tangents agree.
4. `t01lib/materials.py`: an edge/cavity mask atlas is baked first (bevel node, ambient occlusion); the
   procedural surfaces read it back, so paint chips and edge wear have crisp borders. Channels are baked
   through emission (albedo, roughness/metallic), `NORMAL` and `AO`, then packed to albedo / ORM / normal.
5. `t01lib/dial_art.py`: the printed dial face, drawn analytically (arcs, ticks, numerals 0 2 4 6 8 10).
6. `t01lib/lookdev.py`: the four orthographic views of the concept sheet and the comparison strip.

## Device frame and nodes

Blender: +X wearer's right (little-finger side), +Y forward along the forearm, +Z out of the back of the
hand; the forearm axis is the Y axis, the wrist joint is at Y = 0.105 m. Exported Y-up, so in Godot the tool
points along **-Z**, up is +Y, the wearer's left (thumb side, the side the eye sees) is -X.

| Node | Parent | Note |
| --- | --- | --- |
| `Body` | root | receiver, cladding, dial housing, handles, shroud, junction block |
| `Rod_Past`, `Rod_Future` | `Body` | origin at the bracket; slide along Z for latch and recoil. Past is the lower rod |
| `Tip_Past`, `Tip_Future` | rod | hexagonal crystals, material `T01_Crystal` |
| `Muzzle_Past`, `Muzzle_Future` | tip | empties at the crystal apex, -Z out of the tip |
| `Barcode_Past`, `Barcode_Future` | `Body` | one quad each, UV 0..1, u = 0 at the outer end (front for past, rear for future) |
| `Dial_Needle`, `Dial_Knob`, `Rotor` | `Body` | origins on their axes; all three turn about Z |
| `Dial_Face` | `Body` | the printed face, material `T01_Dial` (same atlas; lit by a lamp in the game) |
| `Vent_L`, `Vent_R` | `Body` | empties on the side vents, -Z out of the vent |
| `Glass` | `Body` | dial glass and the two strip windows, material `T01_Glass` |
| `Cuff`, `Cables`, `WristPort`, `Arm` | root | `WristPort` origin is the centre of the port |

## Sources and licences

| Input | Source | Licence |
| --- | --- | --- |
| `source/arm_source.glb` | MakeHuman community base mesh, skin and suit as built by `tools/assets/dot_assets/character.py` on branch `wave/assets-reviewed` (`game/assets/characters/player_body`); the bare body was rebuilt with `spec["proxies"] = []` so the skin under the sleeve exists | CC0-1.0 |
| `steel_brushed` albedo (detail on gunmetal, steel, chrome) | ambientCG, via `game/assets/materials/steel_brushed` on `wave/assets-reviewed` | CC0-1.0 |
| `brass_worn` albedo (detail on brass) | ambientCG Metal048B, via `game/assets/materials/brass_worn` on `wave/assets-reviewed` | CC0-1.0 |
| Concept sheet | `art/concepts/t01/` (GPT Image 2.6, reference only, not shipped) | project-owned |

Everything else (geometry, wear, dial print, braid, fabric weave, scar) is generated by the scripts here.

## Deviations from the sheet

- Rods are stacked vertically and the strips are in line (the sheet contradicts itself; see the concept README).
- The gunmetal is modelled as a parkerised coating (metallic 0.5, bare steel on worn edges and scratches)
  and the plates as anodised aluminium: fully metallic flats turn black in the game's dim rooms.
- The dial needle is near black instead of red: on unregistered equipment only the strips and crystals carry colour.
- The wrist port sits on the thumb side of the wrist, turned 52 degrees from the back of the hand towards the
  inside, where the first-person camera can see it (the perspective concept and the target frame show it there;
  the front view of the sheet draws it straight underneath).
- The shipped albedo is desaturated to 22 %; the look-dev renders in `out/` show the full-colour surfaces.
